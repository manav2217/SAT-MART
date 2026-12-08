import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:sat_core/sat_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgresChangeEvent, RealtimeChannel;

/// Store-wide data: settings and categories, plus a [catalogVersion] counter
/// that goes up whenever the owner changes items, categories or settings in the
/// dashboard. Screens that show items watch [catalogVersion] and reload.
class StoreState extends ChangeNotifier {
  StoreSettings settings = const StoreSettings();
  List<ProductCategory> categories = [];
  List<PromoBanner> banners = [];
  bool loading = true;
  String? error;
  int catalogVersion = 0;

  /// True while the server can't be reached. The app keeps retrying in the
  /// background and reloads everything by itself once the connection is back.
  bool offline = false;

  RealtimeChannel? _channel;
  AppLifecycleListener? _lifecycle;
  Timer? _debounce;
  Timer? _retry;
  int _retrySeconds = 2;

  StoreState() {
    // Live updates from the dashboard (and the Turnover Center sync).
    _channel = supa.channel('catalog-changes');
    for (final table in ['items', 'categories', 'store_settings', 'banners']) {
      _channel!.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: table,
        callback: (_) => _catalogChanged(),
      );
    }
    _channel!.subscribe();
    // Catch up on anything missed while the app was in the background.
    _lifecycle = AppLifecycleListener(onResume: _catalogChanged);
  }

  /// A sync can update hundreds of items at once; reload once after it settles.
  void _catalogChanged() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 800), () async {
      await load(silent: true);
      catalogVersion++;
      notifyListeners();
    });
  }

  Future<void> load({bool silent = false}) async {
    _retry?.cancel();
    if (!silent) {
      loading = true;
      error = null;
      notifyListeners();
    }
    try {
      final results =
          await Future.wait([CatalogApi.settings(), CatalogApi.categories()]);
      settings = results[0] as StoreSettings;
      categories = results[1] as List<ProductCategory>;
      // Banners are optional: a problem loading them never blocks the store.
      try {
        banners = await CatalogApi.banners();
      } catch (e, st) {
        logError(e, st, 'banners');
      }
      error = null;
      _retrySeconds = 2;
      if (offline) {
        // Back online: tell item screens to reload too.
        offline = false;
        catalogVersion++;
      }
    } catch (e) {
      if (isNetworkError(e)) {
        offline = true;
        error = offlineMessage;
        _scheduleRetry();
      } else if (!silent) {
        error = friendlyError(e);
      }
    }
    loading = false;
    notifyListeners();
  }

  /// Retry after 2, 4, 8, 16, then every 30 seconds until the server answers.
  void _scheduleRetry() {
    _retry?.cancel();
    _retry = Timer(Duration(seconds: _retrySeconds), () => load(silent: true));
    _retrySeconds = (_retrySeconds * 2).clamp(2, 30);
  }

  /// "Try again" button: retry right away.
  Future<void> retryNow() {
    _retrySeconds = 2;
    return load(silent: true);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _retry?.cancel();
    _lifecycle?.dispose();
    if (_channel != null) supa.removeChannel(_channel!);
    super.dispose();
  }
}
