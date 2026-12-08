import 'dart:async';

import 'dart:js_interop';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:sat_core/sat_core.dart';
import 'package:web/web.dart' as web;

/// "New order" browser notifications for the owner dashboard (Firebase web push).
/// Configured through FIREBASE_* values in config/env.json; without them the
/// dashboard works as before and the alerts button stays hidden.
class DashboardPush extends ChangeNotifier {
  static const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const _appId = String.fromEnvironment('FIREBASE_APP_ID');
  static const _senderId =
      String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
  static const _projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const _authDomain = String.fromEnvironment('FIREBASE_AUTH_DOMAIN');
  static const _vapidKey = String.fromEnvironment('FIREBASE_VAPID_KEY');

  static bool get configured =>
      _apiKey.isNotEmpty &&
      _appId.isNotEmpty &&
      _senderId.isNotEmpty &&
      _projectId.isNotEmpty &&
      _vapidKey.isNotEmpty;

  /// Browser supports push and Firebase is configured.
  bool available = false;

  /// This browser is registered for new-order alerts.
  bool enabled = false;

  /// The user blocked notifications for this site in the browser.
  bool blocked = false;

  bool busy = false;
  String? error;
  String? _token;

  /// Called when a foreground notification is clicked (opens that order).
  void Function(String orderId)? onOpenOrder;

  Future<void> init() async {
    if (!configured) return;
    try {
      await Firebase.initializeApp(
        options: FirebaseOptions(
          apiKey: _apiKey,
          appId: _appId,
          messagingSenderId: _senderId,
          projectId: _projectId,
          authDomain: _authDomain.isEmpty ? null : _authDomain,
        ),
      );
      available = await FirebaseMessaging.instance.isSupported();
      if (!available) return notifyListeners();

      // With the dashboard tab open and focused, Firebase gives the message to
      // the page instead of showing a system notification, so show it here.
      FirebaseMessaging.onMessage.listen(_showForeground);

      // FCM delivers this browser's id (Firebase Installation ID) here after
      // register(), and again whenever it changes.
      FirebaseMessaging.instance.onRegistered.listen(_onRegistered);

      final settings =
          await FirebaseMessaging.instance.getNotificationSettings();
      blocked = settings.authorizationStatus == AuthorizationStatus.denied;
      // Already allowed earlier: refresh the token silently.
      if (settings.authorizationStatus == AuthorizationStatus.authorized) {
        await enable();
      }
    } catch (e) {
      logError(e, null, 'dashboard push init');
      available = false;
    }
    notifyListeners();
  }

  /// Ask the browser for permission and register for alerts.
  Future<void> enable() async {
    if (!available || busy) return;
    busy = true;
    error = null;
    notifyListeners();
    try {
      final s = await FirebaseMessaging.instance.requestPermission();
      blocked = s.authorizationStatus == AuthorizationStatus.denied;
      if (s.authorizationStatus == AuthorizationStatus.authorized) {
        _wanted = true;
        final pending = _pending = Completer<String>();
        await FirebaseMessaging.instance.register(vapidKey: _vapidKey);
        final id = await pending.future.timeout(const Duration(seconds: 20));
        await _register(id);
      }
    } catch (e) {
      error = friendlyError(e);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Alerts were turned on in this session (so a changed id is re-registered).
  bool _wanted = false;

  /// Set while enable() waits for the id from register().
  Completer<String>? _pending;

  Future<void> _onRegistered(String id) async {
    final pending = _pending;
    if (pending != null && !pending.isCompleted) {
      _pending = null;
      pending.complete(id);
      return;
    }
    if (!_wanted || id == _token) return;
    try {
      await _register(id);
    } catch (e, st) {
      logError(e, st, 'dashboard push re-register');
    }
  }

  Future<void> _register(String token) async {
    await supa.rpc('register_device_token',
        params: {'p_token': token, 'p_app': 'dashboard', 'p_platform': 'web'});
    _token = token;
    enabled = true;
    notifyListeners();
  }

  /// Turn alerts off for this browser (also used before signing out).
  Future<void> disable() async {
    final t = _token;
    if (t == null) return;
    try {
      await supa.rpc('unregister_device_token', params: {'p_token': t});
      await FirebaseMessaging.instance.unregister();
    } catch (e) {
      logError(e, null, 'push disable');
    }
    _token = null;
    _wanted = false;
    enabled = false;
    notifyListeners();
  }

  void _showForeground(RemoteMessage m) {
    final n = m.notification;
    if (n == null || web.Notification.permission != 'granted') return;
    final orderId = m.data['order_id'] as String?;
    final notification = web.Notification(
      n.title ?? 'SAT MART',
      web.NotificationOptions(
        body: n.body ?? '',
        icon: 'icons/Icon-192.png',
        tag: orderId ?? '',
      ),
    );
    notification.onclick = ((web.Event _) {
      web.window.focus();
      notification.close();
      if (orderId != null) onOpenOrder?.call(orderId);
    }).toJS;
  }
}
