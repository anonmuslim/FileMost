import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_config.dart';

class FileMostApiException implements Exception {
  const FileMostApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class FileMostApi {
  FileMostApi._();

  static final FileMostApi instance = FileMostApi._();
  static final ValueNotifier<bool> authenticated = ValueNotifier(false);

  final HttpClient _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 20)
    ..idleTimeout = const Duration(minutes: 2)
    ..userAgent = 'FileMost/0.5';

  String? _token;
  String? _email;

  String get email => _email ?? '';
  bool get isAuthenticated => _token != null && _email != null;

  Future<void> restoreSession() async {
    final preferences = await SharedPreferences.getInstance();
    _token = preferences.getString('filemost_auth_token');
    _email = preferences.getString('filemost_auth_email');
    if (_token != null && AppConfig.isConfigured) {
      try {
        await getJson('v1/auth/me');
      } catch (_) {
        // A 401 already cleared the session in _request; keep the cached
        // session when the server is temporarily unreachable.
      }
    }
    authenticated.value = isAuthenticated;
  }

  Future<void> _clearSession() async {
    _token = null;
    _email = null;
    authenticated.value = false;
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.remove('filemost_auth_token');
      await preferences.remove('filemost_auth_email');
    } catch (_) {}
  }

  Future<void> requestEmailCode(String emailAddress) async {
    await postJson(
      'v1/auth/request-code',
      body: {'email': emailAddress.trim()},
      authenticatedRequest: false,
    );
  }

  Future<void> verifyEmailCode({
    required String emailAddress,
    required String code,
  }) async {
    final data = await postJson(
      'v1/auth/verify-code',
      body: {'email': emailAddress.trim(), 'code': code.trim()},
      authenticatedRequest: false,
    );
    final token = data['token'];
    final emailValue = data['email'];
    if (token is! String || token.isEmpty || emailValue is! String) {
      throw const FileMostApiException('Сервер вернул неполные данные входа.');
    }

    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('filemost_auth_token', token);
    await preferences.setString('filemost_auth_email', emailValue);
    _token = token;
    _email = emailValue;
    authenticated.value = true;
  }

  Future<void> signOut() async {
    try {
      await postJson('v1/auth/logout', body: const {});
    } finally {
      final preferences = await SharedPreferences.getInstance();
      await preferences.remove('filemost_auth_token');
      await preferences.remove('filemost_auth_email');
      _token = null;
      _email = null;
      authenticated.value = false;
    }
  }

  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, String>? query,
  }) async {
    final result = await _request('GET', path, query: query);
    return _asMap(result);
  }

  Future<List<Map<String, dynamic>>> getList(String path) async {
    final result = await _request('GET', path);
    if (result is! List) {
      throw const FileMostApiException('Сервер вернул неожиданный список.');
    }
    return result.map((item) {
      if (item is Map<String, dynamic>) return item;
      if (item is Map) return Map<String, dynamic>.from(item);
      throw const FileMostApiException('В списке есть неверная запись.');
    }).toList();
  }

  Future<Map<String, dynamic>> postJson(
    String path, {
    required Map<String, dynamic> body,
    bool authenticatedRequest = true,
  }) async {
    final result = await _request(
      'POST',
      path,
      jsonBody: body,
      authenticatedRequest: authenticatedRequest,
    );
    return _asMap(result);
  }

  Future<void> postBytes(
    String path, {
    required Map<String, String> query,
    required Uint8List bytes,
  }) async {
    await _request('POST', path, query: query, rawBody: bytes);
  }

  Future<void> postStream(
    String path, {
    required Map<String, String> query,
    required Stream<List<int>> stream,
    required int length,
  }) async {
    await _request(
      'POST',
      path,
      query: query,
      rawStream: stream,
      contentLength: length,
      requestTimeout: const Duration(minutes: 30),
    );
  }

  Future<Uint8List> getBytes(String path) async {
    final result = await _request('GET', path, expectBytes: true);
    if (result is Uint8List) return result;
    throw const FileMostApiException('Сервер не вернул файл.');
  }

  Future<void> downloadToFile(String path, File output) async {
    final uri = _buildUri(path, null);
    try {
      final request = await _http.openUrl('GET', uri).timeout(
            const Duration(seconds: 30),
          );
      request.headers.set(HttpHeaders.acceptHeader, '*/*');
      if (_token != null) {
        request.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer $_token',
        );
      }
      final response = await request.close().timeout(
            const Duration(minutes: 30),
          );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final buffer = await response.fold<BytesBuilder>(
          BytesBuilder(copy: false),
          (builder, chunk) => builder..add(chunk),
        ).timeout(const Duration(minutes: 3));
        if (response.statusCode == 401 && _token != null) {
          await _clearSession();
        }
        throw _errorFrom(response.statusCode, buffer.takeBytes());
      }
      final sink = output.openWrite();
      try {
        await sink.addStream(response).timeout(const Duration(minutes: 30));
        await sink.flush();
        await sink.close();
      } catch (_) {
        try {
          await sink.close();
        } catch (_) {}
        try {
          if (await output.exists()) await output.delete();
        } catch (_) {}
        rethrow;
      }
    } on FileMostApiException {
      rethrow;
    } on TimeoutException {
      throw const FileMostApiException(
        'Сервер не ответил вовремя. Проверьте подключение.',
      );
    } on SocketException {
      throw const FileMostApiException(
        'Не удаётся подключиться к FileMost Server.',
      );
    } on HttpException catch (error) {
      throw FileMostApiException('Ошибка сети: ${error.message}');
    }
  }

  Future<Map<String, dynamic>> deleteJson(String path) async {
    final result = await _request('DELETE', path);
    return _asMap(result);
  }

  Uri _buildUri(String path, Map<String, String>? query) {
    final base = AppConfig.serverUrl;
    if (base.isEmpty) {
      throw const FileMostApiException('Сначала укажите адрес FileMost Server.');
    }
    final root = Uri.parse('$base/');
    var uri = root.resolve(path.startsWith('/') ? path.substring(1) : path);
    if (query != null && query.isNotEmpty) {
      uri = uri.replace(queryParameters: query);
    }
    return uri;
  }

  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? jsonBody,
    Uint8List? rawBody,
    Stream<List<int>>? rawStream,
    int? contentLength,
    bool authenticatedRequest = true,
    bool expectBytes = false,
    Duration requestTimeout = const Duration(minutes: 3),
  }) async {
    final uri = _buildUri(path, query);
    try {
      final request = await _http.openUrl(method, uri).timeout(
            const Duration(seconds: 30),
          );
      request.headers.set(
        HttpHeaders.acceptHeader,
        expectBytes ? '*/*' : 'application/json',
      );
      if (authenticatedRequest && _token != null) {
        request.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer $_token',
        );
      }
      if (jsonBody != null) {
        request.headers.contentType = ContentType.json;
        final body = utf8.encode(jsonEncode(jsonBody));
        request.contentLength = body.length;
        request.add(body);
      } else if (rawBody != null) {
        request.headers.contentType = ContentType.binary;
        request.contentLength = rawBody.length;
        request.add(rawBody);
      } else if (rawStream != null) {
        request.headers.contentType = ContentType.binary;
        if (contentLength != null) request.contentLength = contentLength;
        await request.addStream(rawStream).timeout(requestTimeout);
      }

      final response = await request.close().timeout(requestTimeout);
      final buffer = await response.fold<BytesBuilder>(
        BytesBuilder(copy: false),
        (builder, chunk) => builder..add(chunk),
      ).timeout(requestTimeout);
      final bytes = buffer.takeBytes();

      if (response.statusCode < 200 || response.statusCode >= 300) {
        if (response.statusCode == 401 && authenticatedRequest && _token != null) {
          await _clearSession();
        }
        throw _errorFrom(response.statusCode, bytes);
      }

      if (expectBytes ||
          response.headers.contentType?.mimeType == 'application/octet-stream') {
        return Uint8List.fromList(bytes);
      }
      if (bytes.isEmpty) return <String, dynamic>{};
      try {
        return jsonDecode(utf8.decode(bytes));
      } on FormatException {
        throw const FileMostApiException('Сервер вернул некорректный ответ.');
      }
    } on FileMostApiException {
      rethrow;
    } on TimeoutException {
      throw const FileMostApiException(
        'Сервер не ответил вовремя. Проверьте подключение.',
      );
    } on SocketException {
      throw const FileMostApiException(
        'Не удаётся подключиться к FileMost Server.',
      );
    } on HttpException catch (error) {
      throw FileMostApiException('Ошибка сети: ${error.message}');
    }
  }

  FileMostApiException _errorFrom(int statusCode, List<int> bytes) {
    var message = 'Ошибка FileMost Server ($statusCode).';
    try {
      final payload = jsonDecode(utf8.decode(bytes));
      if (payload is Map && payload['error'] is String) {
        message = payload['error'] as String;
      }
    } catch (_) {
      if (statusCode == 413) {
        message = 'Файл больше разрешённого лимита.';
      } else if (statusCode == 503) {
        message = 'Сервер запускается или временно недоступен. Повторите через минуту.';
      }
    }
    return FileMostApiException(message, statusCode: statusCode);
  }

  Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    throw const FileMostApiException('Сервер вернул неожиданный ответ.');
  }
}
