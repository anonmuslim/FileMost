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
  static const int maxFileBytes = 50 * 1000 * 1000;
  static const int maxTextBytes = 1024 * 1024;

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
    required Uint8List bytes,
    required String fileName,
  }) async {
    if (bytes.length > maxFileBytes) {
      throw const FormatException(
        'Лимит интернет-передачи одного файла — 50 МБ.',
      );
    }
    await _api.postBytes(
      'v1/sessions/${Uri.encodeComponent(sessionId)}/items',
      query: {'name': safeFilename(fileName)},
      bytes: bytes,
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
    final bytes = await _api.getBytes(
      'v1/sessions/${Uri.encodeComponent(sessionId)}'
      '/items/${Uri.encodeComponent(id)}/download',
    );
    final directory = await _receiveDirectory();
    final output = await _uniqueFile(directory, name);
    await output.writeAsBytes(bytes, flush: true);

    // Delete the private cloud copy only after the local file was written.
    await _api.deleteJson(
      'v1/sessions/${Uri.encodeComponent(sessionId)}'
      '/items/${Uri.encodeComponent(id)}',
    );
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
