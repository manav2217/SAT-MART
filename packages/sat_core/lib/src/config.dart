import 'package:supabase_flutter/supabase_flutter.dart';

/// Values come from `--dart-define-from-file=../../config/env.json`.
/// See config/env.example.json.
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const storeName =
      String.fromEnvironment('STORE_NAME', defaultValue: 'SAT MART');

  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  static Future<void> initSupabase() async {
    if (!isConfigured) {
      throw StateError(
        'Supabase is not configured. Run with '
        '--dart-define-from-file=../../config/env.json',
      );
    }
    // Accepts the new `sb_publishable_...` key (or a legacy anon key).
    await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseAnonKey);
  }
}

SupabaseClient get supa => Supabase.instance.client;

/// Turns Supabase/Postgres errors into a short message for the UI.
String friendlyError(Object e) {
  if (e is PostgrestException) return e.message;
  if (e is AuthException) return e.message;
  if (e is FunctionException) {
    final d = e.details;
    if (d is Map && d['error'] != null) return d['error'].toString();
    return 'Server error (${e.status})';
  }
  return e.toString();
}
