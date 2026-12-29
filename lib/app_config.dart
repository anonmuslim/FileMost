import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class AppConfig {
  static const _environmentUrl = String.fromEnvironment('SUPABASE_URL');
  static const _environmentKey =
      String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  static String supabaseUrl = _environmentUrl;
  static String supabasePublishableKey = _environmentKey;

  static bool get isConfigured =>
      supabaseUrl.startsWith('https://') &&
      _isPublicKey(supabasePublishableKey);

  static bool _isPublicKey(String key) {
    if (key.startsWith('sb_publishable_')) return true;

    // Legacy Supabase anon keys are JWTs. Accept only the anon role,
    // never a service_role JWT that would grant administrator access.
    final parts = key.split('.');
    if (parts.length != 3) return false;
    try {
      final claims = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      return claims is Map && claims['role'] == 'anon';
    } catch (_) {
      return false;
    }
  }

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
        !_isPublicKey(normalizedKey)) {
      throw const FormatException(
        'Нужен HTTPS URL и Publishable key (или старый anon public key). '
        'Secret/service_role ключи приложение не принимает.',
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
