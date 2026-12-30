import 'package:shared_preferences/shared_preferences.dart';

class AppConfig {
  static const _environmentUrl = String.fromEnvironment('FILEMOST_SERVER_URL');

  static String serverUrl = _environmentUrl;

  static bool get isConfigured {
    final parsed = Uri.tryParse(serverUrl);
    if (parsed == null || parsed.host.isEmpty) return false;
    if (parsed.scheme == 'https') return true;
    return parsed.scheme == 'http' &&
        (parsed.host == 'localhost' || parsed.host == '127.0.0.1');
  }

  static Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    if (serverUrl.isEmpty) {
      serverUrl = preferences.getString('filemost_server_url') ?? '';
    }
    serverUrl = serverUrl.trim().replaceAll(RegExp(r'/+$'), '');
  }

  static Future<void> save(String url) async {
    final normalizedUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
    final parsed = Uri.tryParse(normalizedUrl);
    final localDevelopmentHost = parsed != null &&
        parsed.scheme == 'http' &&
        (parsed.host == 'localhost' || parsed.host == '127.0.0.1');
    if (parsed == null ||
        parsed.host.isEmpty ||
        (parsed.scheme != 'https' && !localDevelopmentHost) ||
        parsed.userInfo.isNotEmpty) {
      throw const FormatException(
        'Укажите HTTPS-адрес FileMost Server. HTTP разрешён только для localhost.',
      );
    }

    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('filemost_server_url', normalizedUrl);
    serverUrl = normalizedUrl;
  }
}
