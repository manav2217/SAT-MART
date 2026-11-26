import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:sat_core/sat_core.dart';

/// Store-wide data that rarely changes: settings and categories.
class StoreState extends ChangeNotifier {
  StoreSettings settings = const StoreSettings();
  List<ProductCategory> categories = [];
  bool loading = true;
  String? error;

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final results = await Future.wait([CatalogApi.settings(), CatalogApi.categories()]);
      settings = results[0] as StoreSettings;
      categories = results[1] as List<ProductCategory>;
    } catch (e) {
      error = friendlyError(e);
    }
    loading = false;
    notifyListeners();
  }
}
