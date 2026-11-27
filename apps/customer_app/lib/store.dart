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
  bool loading = true;
  String? error;
  int catalogVersion = 0;

  RealtimeChannel? _channel;
  AppLifecycleListener? _lifecycle;
  Timer? _debounce;

  StoreState() {
    // Live updates from the dashboard (and the Turnover Center sync).
    _channel = supa.channel('catalog-changes');
    for (final table in ['items', 'categories', 'store_settings']) {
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
      error = null;
    } catch (e) {
      if (!silent) error = friendlyError(e);
    }
    loading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _lifecycle?.dispose();
    if (_channel != null) supa.removeChannel(_channel!);
    super.dispose();
  }
}
