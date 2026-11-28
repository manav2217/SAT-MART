import 'dart:async';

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
    await Supabase.initialize(
        url: supabaseUrl, publishableKey: supabaseAnonKey);
  }
}

SupabaseClient get supa => Supabase.instance.client;

const offlineMessage =
    'No internet connection. Check your mobile data or Wi-Fi.';

/// True for "can't reach the server" failures (no network, DNS, timeouts),
/// as opposed to the server answering with an error. Checked by text so it
/// also works on web, where dart:io exceptions don't exist.
bool isNetworkError(Object e) {
  if (e is TimeoutException) return true;
  final s = e.toString();
  return s.contains('SocketException') ||
      s.contains('Failed host lookup') ||
      s.contains('Connection refused') ||
      s.contains('Connection reset') ||
      s.contains('Connection closed') ||
      s.contains('Network is unreachable') ||
      s.contains('XMLHttpRequest error') || // web
      s.contains('Failed to fetch') || // web
      (e is AuthRetryableFetchException);
}
