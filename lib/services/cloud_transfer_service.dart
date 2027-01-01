import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'filemost_api.dart';

class PairingSession {
  const PairingSession({
    required this.id,
    required this.code,
    required this.expiresAt,
  });

  final String id;
  final String code;
  final DateTime expiresAt;
}

class CloudTransferService {
  static const int maxFileBytes = 1024 * 1024 * 1024;
  static const int maxTextBytes = 1024 * 1024;

  static String pairingQrData(String code) => 'filemost://pair?code=$code';

  static String? parsePairingCode(String raw) {
    final text = raw.trim();
    if (RegExp(r'^\d{6}$').hasMatch(text)) return text;
    final uri = Uri.tryParse(text);
    if (uri != null && uri.scheme == 'filemost') {
      final fromQuery = uri.queryParameters['code'];
      if (fromQuery != null && RegExp(r'^\d{6}$').hasMatch(fromQuery)) {
        return fromQuery;
      }
      if (uri.pathSegments.isNotEmpty &&
          RegExp(r'^\d{6}$').hasMatch(uri.pathSegments.last)) {
        return uri.pathSegments.last;
      }
    }
    return RegExp(r'\b(\d{6})\b').firstMatch(text)?.group(1);
  }

  final FileMostApi _api = FileMostApi.instance;

  Future<PairingSession> createPairing() async {
    final data = await _api.postJson('v1/pairings', body: const {});
    return PairingSession(
      id: _string(data, 'session_id'),
      code: _string(data, 'code'),
      expiresAt: _dateTime(data['expires_at']),
    );
  }

  Future<PairingSession> joinPairing(String rawCode) async {
    final code = rawCode.replaceAll(RegExp(r'\s+'), '');
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      throw const FormatException('Введите ровно 6 цифр.');
    }
    final data = await _api.postJson(
      'v1/pairings/join',
      body: {'code': code},
    );
    return PairingSession(
      id: _string(data, 'session_id'),
      code: code,
      expiresAt: _dateTime(data['expires_at']),
    );
  }

  Future<Map<String, dynamic>> getSession(String sessionId) {
    return _api.getJson('v1/sessions/${Uri.encodeComponent(sessionId)}');
  }

  Future<List<Map<String, dynamic>>> listTransfers(String sessionId) {
    return _api.getList(
      'v1/sessions/${Uri.encodeComponent(sessionId)}/items',
    );
  }

  Future<void> sendFile({
    required String sessionId,
    required Stream<List<int>> stream,
    required int length,
    required String fileName,
  }) async {
    if (length > maxFileBytes) {
      throw const FormatException(
        'Лимит интернет-передачи одного файла — 1 ГБ.',
      );
    }
    await _api.postStream(
      'v1/sessions/${Uri.encodeComponent(sessionId)}/items',
      query: {'name': safeFilename(fileName)},
      stream: stream,
      length: length,
    );
  }

  Future<void> sendText({
    required String sessionId,
    required String text,
  }) async {
    final bytes = Uint8List.fromList(utf8.encode(text));
    if (bytes.isEmpty || bytes.length > maxTextBytes) {
      throw const FormatException('Текст должен быть от 1 байта до 1 МБ.');
    }
    final name = 'Сообщение_${DateTime.now().millisecondsSinceEpoch}.txt';
    await _api.postBytes(
      'v1/sessions/${Uri.encodeComponent(sessionId)}/items',
      query: {'name': name},
      bytes: bytes,
    );
  }

  Future<String> downloadAndSave(
    String sessionId,
    Map<String, dynamic> item,
  ) async {
    final id = item['id'];
    if (id is! String || id.isEmpty) {
      throw const FormatException('У файла отсутствует идентификатор.');
    }
    final name = safeFilename(item['file_name'] as String? ?? 'file');
    final directory = await _receiveDirectory();
    final output = await _uniqueFile(directory, name);
    await _api.downloadToFile(
      'v1/sessions/${Uri.encodeComponent(sessionId)}'
      '/items/${Uri.encodeComponent(id)}/download',
      output,
    );

    // Best-effort cleanup: a failed DELETE must not duplicate a saved file.
    try {
      await _api.deleteJson(
        'v1/sessions/${Uri.encodeComponent(sessionId)}'
        '/items/${Uri.encodeComponent(id)}',
      );
    } catch (_) {}
    return output.path;
  }

  static String safeFilename(String input) {
    var name = input
        .split('/')
        .last
        .split(String.fromCharCode(92))
        .last
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_')
        .trim();
    if (name.isEmpty || name == '.' || name == '..') name = 'file';
    if (name.length > 180) name = name.substring(0, 180);
    return name;
  }

  static String _string(Map<String, dynamic> map, String key) {
    final value = map[key];
    if (value is! String || value.isEmpty) {
      throw FormatException('В ответе сервера отсутствует поле $key.');
    }
    return value;
  }

  static DateTime _dateTime(dynamic value) {
    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value * 1000).toLocal();
    }
    if (value is num) {
      return DateTime.fromMillisecondsSinceEpoch(value.toInt() * 1000).toLocal();
    }
    if (value is String) return DateTime.parse(value).toLocal();
    throw const FormatException('Сервер вернул неверное время сеанса.');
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
      '${base.path}${Platform.pathSeparator}FileMost',
    );
    await directory.create(recursive: true);
    return directory;
  }

  static Future<File> _uniqueFile(Directory directory, String name) async {
    var candidate = File('${directory.path}${Platform.pathSeparator}$name');
    if (!await candidate.exists()) return candidate;
    final dot = name.lastIndexOf('.');
    final stem = dot > 0 ? name.substring(0, dot) : name;
    final extension = dot > 0 ? name.substring(dot) : '';
    for (var index = 1; index < 10000; index++) {
      candidate = File(
        '${directory.path}${Platform.pathSeparator}$stem ($index)$extension',
      );
      if (!await candidate.exists()) return candidate;
    }
    throw const FileSystemException('Не удалось подобрать имя файла.');
  }
}
