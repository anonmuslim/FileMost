import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path_provider/path_provider.dart';

class TransferTarget {
  const TransferTarget({
    required this.host,
    required this.port,
    required this.token,
  });

  final String host;
  final int port;
  final String token;

  Uri get baseUri => Uri(scheme: 'http', host: host, port: port);

  static TransferTarget parse(String value) {
    final raw = value.trim();
    if (raw.isEmpty) throw const FormatException('Вставьте код подключения.');

    final uri = Uri.tryParse(raw);
    if (uri == null) {
      throw const FormatException('Не удалось прочитать код подключения.');
    }

    String host;
    int? port;
    String? token;

    if (uri.scheme == 'filemost') {
      host = uri.queryParameters['host'] ?? '';
      port = int.tryParse(uri.queryParameters['port'] ?? '');
      token = uri.queryParameters['token'];
    } else if (uri.scheme == 'http') {
      host = uri.host;
      port = uri.hasPort ? uri.port : 80;
      token = uri.queryParameters['token'];
    } else {
      throw const FormatException(
        'Нужен код FileMost или адрес http://… с токеном.',
      );
    }

    if (host.isEmpty || port == null || port < 1 || port > 65535) {
      throw const FormatException('В коде подключения неверный адрес.');
    }
    if (token == null || token.length < 24) {
      throw const FormatException('В коде отсутствует ключ подключения.');
    }
    return TransferTarget(host: host, port: port, token: token);
  }
}

class ReceivedTransfer {
  const ReceivedTransfer({
    required this.name,
    required this.path,
    required this.bytes,
    required this.receivedAt,
    this.text,
  });

  final String name;
  final String path;
  final int bytes;
  final DateTime receivedAt;
  final String? text;

  bool get isText => text != null;
}

class LanTransferService {
  HttpServer? _server;
  String? _token;
  String? _host;
  int? _port;

  final StreamController<ReceivedTransfer> _received =
      StreamController<ReceivedTransfer>.broadcast();

  Stream<ReceivedTransfer> get received => _received.stream;
  bool get isRunning => _server != null;
  String? get host => _host;
  int? get port => _port;

  String get pairingCode {
    final currentHost = _host;
    final currentPort = _port;
    final currentToken = _token;
    if (currentHost == null || currentPort == null || currentToken == null) {
      return '';
    }
    return Uri(
      scheme: 'filemost',
      host: 'connect',
      queryParameters: {
        'host': currentHost,
        'port': currentPort.toString(),
        'token': currentToken,
      },
    ).toString();
  }

  Future<void> start() async {
    await stop();
    final selectedHost = await _findLocalIpv4();
    final token = _newToken();
    final server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    server.listen(_handleRequest, onError: (Object _) {});
    _server = server;
    _host = selectedHost;
    _port = server.port;
    _token = token;
  }

  Future<void> stop() async {
    final oldServer = _server;
    _server = null;
    _host = null;
    _port = null;
    _token = null;
    if (oldServer != null) await oldServer.close(force: true);
  }

  Future<void> dispose() async {
    await stop();
    await _received.close();
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final response = request.response;
    response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
    response.headers.set('X-Content-Type-Options', 'nosniff');

    if (_server == null ||
        _token == null ||
        request.uri.queryParameters['token'] != _token) {
      await _reply(response, HttpStatus.forbidden, {
        'ok': false,
        'error': 'Код подключения недействителен или уже закрыт.',
      });
      return;
    }

    try {
      if (request.method == 'GET' && request.uri.path == '/api/info') {
        await _reply(response, HttpStatus.ok, {
          'ok': true,
          'app': 'FileMost',
          'version': '0.2.0',
        });
        return;
      }

      if (request.method == 'POST' && request.uri.path == '/api/text') {
        if (request.contentLength > 1024 * 1024) {
          await _reply(response, HttpStatus.requestEntityTooLarge, {
            'ok': false,
            'error': 'Текст слишком большой (максимум 1 МБ).',
          });
          return;
        }
        final text = await utf8.decoder.bind(request).join();
        if (text.trim().isEmpty) {
          await _reply(response, HttpStatus.badRequest, {
            'ok': false,
            'error': 'Пустой текст.',
          });
          return;
        }
        _received.add(ReceivedTransfer(
          name: 'Текст',
          path: '',
          bytes: utf8.encode(text).length,
          receivedAt: DateTime.now(),
          text: text,
        ));
        await _reply(response, HttpStatus.ok, {'ok': true});
        return;
      }

      if (request.method == 'POST' && request.uri.path == '/api/upload') {
        if (request.contentLength > 8 * 1024 * 1024 * 1024) {
          await _reply(response, HttpStatus.requestEntityTooLarge, {
            'ok': false,
            'error': 'Файл превышает лимит 8 ГБ.',
          });
          return;
        }
        final name = safeFilename(
          request.uri.queryParameters['name'] ?? 'file',
        );
        final saved = await _saveUpload(request, name);
        _received.add(ReceivedTransfer(
          name: saved.name,
          path: saved.path,
          bytes: saved.bytes,
          receivedAt: DateTime.now(),
        ));
        await _reply(response, HttpStatus.ok, {
          'ok': true,
          'name': saved.name,
          'bytes': saved.bytes,
        });
        return;
      }

      await _reply(response, HttpStatus.notFound, {
        'ok': false,
        'error': 'Метод не найден.',
      });
    } catch (error) {
      try {
        await _reply(response, HttpStatus.internalServerError, {
          'ok': false,
          'error': 'Не удалось сохранить данные: $error',
        });
      } catch (_) {
        try {
          await response.close();
        } catch (_) {}
      }
    }
  }

  Future<_SavedFile> _saveUpload(HttpRequest request, String name) async {
    final directory = await _receiveDirectory();
    final output = await _uniqueFile(directory, name);
    final sink = output.openWrite();
    var total = 0;

    try {
      await for (final chunk in request) {
        total += chunk.length;
        if (total > 8 * 1024 * 1024 * 1024) {
          throw const HttpException('Файл превышает лимит 8 ГБ.');
        }
        sink.add(chunk);
      }
      await sink.flush();
      await sink.close();
      return _SavedFile(
        output.path,
        output.path.split(Platform.pathSeparator).last,
        total,
      );
    } catch (_) {
      await sink.close();
      if (await output.exists()) await output.delete();
      rethrow;
    }
  }

  static Future<Directory> _receiveDirectory() async {
    Directory? base;
    try {
      base = await getDownloadsDirectory();
    } catch (_) {
      base = null;
    }
    base ??= await getApplicationDocumentsDirectory();
    final directory = Directory(
      '\${base.path}\${Platform.pathSeparator}FileMost',
    );
    await directory.create(recursive: true);
    return directory;
  }

  static Future<File> _uniqueFile(Directory directory, String name) async {
    var candidate = File('\${directory.path}\${Platform.pathSeparator}$name');
    if (!await candidate.exists()) return candidate;

    final dot = name.lastIndexOf('.');
    final stem = dot > 0 ? name.substring(0, dot) : name;
    final extension = dot > 0 ? name.substring(dot) : '';
    for (var index = 1; index < 10000; index++) {
      candidate = File(
        '\${directory.path}\${Platform.pathSeparator}$stem ($index)$extension',
      );
      if (!await candidate.exists()) return candidate;
    }
    throw const FileSystemException('Не удалось подобрать имя файла.');
  }

  static String safeFilename(String input) {
    var name = input
        .split('/')
        .last
        .split(r'\')
        .last
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_')
        .trim();
    if (name.isEmpty || name == '.' || name == '..') name = 'file';
    if (name.length > 180) name = name.substring(0, 180);
    return name;
  }

  static Future<String> _findLocalIpv4() async {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
      includeLinkLocal: false,
    );
    final candidates = <({String name, String address})>[];

    for (final interface in interfaces) {
      for (final address in interface.addresses) {
        if (address.type != InternetAddressType.IPv4 || address.isLoopback) {
          continue;
        }
        final value = address.address;
        final parts = value.split('.').map(int.tryParse).toList();
        if (parts.length != 4 || parts.any((part) => part == null)) continue;
        final privateAddress = parts[0] == 10 ||
            (parts[0] == 172 && parts[1]! >= 16 && parts[1]! <= 31) ||
            (parts[0] == 192 && parts[1] == 168);
        if (privateAddress) {
          candidates.add((name: interface.name, address: value));
        }
      }
    }

    if (candidates.isEmpty) {
      throw const SocketException(
        'Не найдена локальная сеть. Подключите оба устройства к одной Wi‑Fi сети.',
      );
    }

    candidates.sort((a, b) {
      int score(String name) {
        final lower = name.toLowerCase();
        if (lower.contains('wlan') ||
            lower.contains('wi-fi') ||
            lower.contains('wifi')) return 0;
        if (lower.contains('en')) return 1;
        return 2;
      }
      return score(a.name).compareTo(score(b.name));
    });
    return candidates.first.address;
  }

  static String _newToken() {
    final random = Random.secure();
    return List<int>.generate(32, (_) => random.nextInt(256))
        .map((value) => value.toRadixString(16).padLeft(2, '0'))
        .join();
  }

  static Future<void> sendText(TransferTarget target, String text) async {
    final bytes = utf8.encode(text);
    if (bytes.length > 1024 * 1024) {
      throw const FormatException('Текст превышает лимит 1 МБ.');
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final uri = target.baseUri.replace(
        path: '/api/text',
        queryParameters: {'token': target.token},
      );
      final request = await client.postUrl(uri);
      request.headers.contentType = ContentType.text;
      request.contentLength = bytes.length;
      request.add(bytes);
      final response = await request.close();
      final responseText = await utf8.decoder.bind(response).join();
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          _errorFromResponse(responseText, 'Не удалось отправить текст.'),
          uri: uri,
        );
      }
    } finally {
      client.close(force: true);
    }
  }

  static Future<void> sendFile(
    TransferTarget target, {
    required String name,
    required int length,
    required Stream<List<int>> fileStream,
    void Function(double progress)? onProgress,
  }) async {
    if (length < 0) {
      throw const FormatException('Не удалось определить размер файла.');
    }
    if (length > 8 * 1024 * 1024 * 1024) {
      throw const FormatException('Файл превышает лимит 8 ГБ.');
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final uri = target.baseUri.replace(
        path: '/api/upload',
        queryParameters: {
          'token': target.token,
          'name': safeFilename(name),
        },
      );
      final request = await client.postUrl(uri);
      request.headers.contentType = ContentType.binary;
      request.contentLength = length;

      var sent = 0;
      final countedStream = fileStream.transform(
        StreamTransformer<List<int>, List<int>>.fromHandlers(
          handleData: (chunk, sink) {
            sent += chunk.length;
            onProgress?.call(length == 0 ? 1 : sent / length);
            sink.add(chunk);
          },
        ),
      );
      await request.addStream(countedStream);
      final response = await request.close();
      final responseText = await utf8.decoder.bind(response).join();
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException(
          _errorFromResponse(responseText, 'Не удалось отправить файл.'),
          uri: uri,
        );
      }
      onProgress?.call(1);
    } finally {
      client.close(force: true);
    }
  }

  static String _errorFromResponse(String body, String fallback) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic> && decoded['error'] is String) {
        return decoded['error'] as String;
      }
    } catch (_) {
      // Ignore a non-JSON error body.
    }
    return fallback;
  }

  static Future<bool> checkConnection(TransferTarget target) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 5);
    try {
      final uri = target.baseUri.replace(
        path: '/api/info',
        queryParameters: {'token': target.token},
      );
      final request = await client.getUrl(uri);
      final response = await request.close();
      await response.drain<void>();
      return response.statusCode == HttpStatus.ok;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  static Future<void> _reply(
    HttpResponse response,
    int status,
    Map<String, Object?> body,
  ) async {
    response.statusCode = status;
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(body));
    await response.close();
  }
}

class _SavedFile {
  const _SavedFile(this.path, this.name, this.bytes);

  final String path;
  final String name;
  final int bytes;
}
