import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
  CloudTransferService([SupabaseClient? client])
      : _client = client ?? Supabase.instance.client;

  static const int maxFileBytes = 50 * 1024 * 1024;
  static const int maxTextBytes = 1024 * 1024;
  static const String bucket = 'filemost-transfers';

  final SupabaseClient _client;

  Future<PairingSession> createPairing() async {
    final response = await _client.functions.invoke('create-pairing');
    final data = _asMap(response.data);
    return PairingSession(
      id: _string(data, 'session_id'),
      code: _string(data, 'code'),
      expiresAt: DateTime.parse(_string(data, 'expires_at')).toLocal(),
    );
  }

  Future<PairingSession> joinPairing(String rawCode) async {
    final code = rawCode.replaceAll(RegExp(r'\s+'), '');
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      throw const FormatException('Введите ровно 6 цифр.');
    }
    final response = await _client.functions.invoke(
      'join-pairing',
      body: {'code': code},
    );
    final data = _asMap(response.data);
    return PairingSession(
      id: _string(data, 'session_id'),
      code: code,
      expiresAt: DateTime.parse(_string(data, 'expires_at')).toLocal(),
    );
  }

  Future<Map<String, dynamic>> getSession(String sessionId) async {
    final row = await _client
        .from('transfer_sessions')
        .select('sender_id,status,expires_at')
        .eq('id', sessionId)
        .maybeSingle();
    if (row == null) {
      throw const FormatException('Сеанс передачи не найден или истёк.');
    }
    return Map<String, dynamic>.from(row);
  }

  Future<List<Map<String, dynamic>>> listTransfers(String sessionId) async {
    final rows = await _client
        .from('transfer_items')
        .select('id,storage_path,file_name,bytes,created_at')
        .eq('session_id', sessionId)
        .order('created_at');
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> sendFile({
    required String sessionId,
    required Uint8List bytes,
    required String fileName,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const FormatException('Сначала войдите в аккаунт.');
    }
    final length = bytes.length;
    if (length > maxFileBytes) {
      throw const FormatException(
        'Для интернет-передачи лимит одного файла — 50 МБ. '
        'Для больших файлов используйте локальную сеть.',
      );
    }
    final safeName = safeFilename(fileName);
    final path = '$sessionId/${_randomId()}_$safeName';
    await _client.storage.from(bucket).uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(
            cacheControl: '3600',
            upsert: false,
          ),
        );
    try {
      await _client.from('transfer_items').insert({
        'session_id': sessionId,
        'sender_id': userId,
        'storage_path': path,
        'file_name': safeName,
        'bytes': length,
      });
    } catch (_) {
      try {
        await _client.storage.from(bucket).remove([path]);
      } catch (_) {
        // Metadata insertion failed; an orphaned object can be cleaned later.
      }
      rethrow;
    }
  }

  Future<void> sendText({
    required String sessionId,
    required String text,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const FormatException('Сначала войдите в аккаунт.');
    }
    final bytes = utf8.encode(text);
    if (bytes.isEmpty || bytes.length > maxTextBytes) {
      throw const FormatException('Текст должен быть от 1 байта до 1 МБ.');
    }
    final name = 'Сообщение_${DateTime.now().millisecondsSinceEpoch}.txt';
    final path = '$sessionId/${_randomId()}_${safeFilename(name)}';
    await _client.storage.from(bucket).uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(
            cacheControl: '3600',
            contentType: 'text/plain',
            upsert: false,
          ),
        );
    try {
      await _client.from('transfer_items').insert({
        'session_id': sessionId,
        'sender_id': userId,
        'storage_path': path,
        'file_name': name,
        'bytes': bytes.length,
      });
    } catch (_) {
      await _client.storage.from(bucket).remove([path]);
      rethrow;
    }
  }

  Future<String> downloadAndSave(String sessionId, Map<String, dynamic> item) async {
    final path = item['storage_path'] as String;
    final name = safeFilename(item['file_name'] as String? ?? 'file');
    final bytes = await _client.storage.from(bucket).download(path);
    final directory = await _receiveDirectory();
    final output = await _uniqueFile(directory, name);
    await output.writeAsBytes(bytes, flush: true);

    // Remove the cloud copy once the receiver has a complete local copy.
    await _client.from('transfer_items').delete().eq('id', item['id'])
        .eq('session_id', sessionId);
    try {
      await _client.storage.from(bucket).remove([path]);
    } catch (_) {
      // The local copy is safe; an orphaned object can be cleaned later.
    }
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

  static Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    throw const FormatException('Сервер вернул неожиданный ответ.');
  }

  static String _string(Map<String, dynamic> map, String key) {
    final value = map[key];
    if (value is! String || value.isEmpty) {
      throw FormatException('В ответе сервера отсутствует поле $key.');
    }
    return value;
  }

  static String _randomId() {
    final random = Random.secure();
    final time = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
    final salt = List<int>.generate(16, (_) => random.nextInt(256))
        .map((value) => value.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${time}_$salt';
  }

  static Future<Directory> _receiveDirectory() async {
    Directory? base;
    try {
      base = await getDownloadsDirectory();
    } catch (_) {
      base = null;
    }
    base ??= await getApplicationDocumentsDirectory();
    final directory = Directory('${base.path}${Platform.pathSeparator}FileMost');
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
