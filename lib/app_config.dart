import 'package:shared_preferences/shared_preferences.dart';

class AppConfig {
  static const _environmentUrl = String.fromEnvironment('SUPABASE_URL');
  static const _environmentKey =
      String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  static String supabaseUrl = _environmentUrl;
  static String supabasePublishableKey = _environmentKey;

  static bool get isConfigured =>
      supabaseUrl.startsWith('https://') &&
      supabasePublishableKey.startsWith('sb_publishable_') ||
      supabaseUrl.startsWith('https://') &&
          supabasePublishableKey.startsWith('eyJ');

  static Future<void> load() async {
    final preferences = await SharedPreferences.getInstance();
    if (supabaseUrl.isEmpty) {
      supabaseUrl = preferences.getString('supabase_url') ?? '';
    }
    if (supabasePublishableKey.isEmpty) {
      supabasePublishableKey =
          preferences.getString('supabase_publishable_key') ?? '';
    }
  }

  static Future<void> save(String url, String publishableKey) async {
    final normalizedUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
    final normalizedKey = publishableKey.trim();
    final parsed = Uri.tryParse(normalizedUrl);
    if (parsed == null ||
        parsed.scheme != 'https' ||
        parsed.host.isEmpty ||
        normalizedKey.isEmpty) {
      throw const FormatException(
        'Укажи корректный HTTPS URL проекта и публичный ключ Supabase.',
      );
    }

    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('supabase_url', normalizedUrl);
    await preferences.setString(
      'supabase_publishable_key',
      normalizedKey,
    );
    supabaseUrl = normalizedUrl;
    supabasePublishableKey = normalizedKey;
  }
}
