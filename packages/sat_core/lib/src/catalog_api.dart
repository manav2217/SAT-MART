import 'config.dart';
import 'models/category.dart';
import 'models/item.dart';
import 'models/profile.dart';
import 'models/store_settings.dart';

const itemSelect = '*, categories(name)';

/// Catalog queries shared by the customer app and the owner dashboard.
/// Row-level security decides what each user can see.
class CatalogApi {
  static Future<List<ProductCategory>> categories(
      {bool activeOnly = true}) async {
    var q = supa.from('categories').select();
    if (activeOnly) q = q.eq('is_active', true);
    final rows = await q.order('sort_order').order('name');
    return rows.map(ProductCategory.fromJson).toList();
  }

  static Future<List<Item>> items({
    String? categoryId,
    String? search,
    bool featuredOnly = false,
    bool customerView = true,
    int offset = 0,
    int limit = 40,
  }) async {
    var q = supa.from('items').select(itemSelect);
    if (customerView) q = q.eq('is_active', true).eq('discontinued', false);
    if (categoryId != null) q = q.eq('category_id', categoryId);
    if (featuredOnly) q = q.eq('is_featured', true);
    final s = search?.trim() ?? '';
    if (s.isNotEmpty) {
      final escaped = s.replaceAll(RegExp(r'[,()%]'), ' ');
      q = q.or(
          'name.ilike.%$escaped%,brand.ilike.%$escaped%,barcode.eq.$escaped');
    }
    final rows = await q.order('name').range(offset, offset + limit - 1);
    return rows.map(Item.fromJson).toList();
  }

  static Future<StoreSettings> settings() async {
    final row =
        await supa.from('store_settings').select().eq('id', 1).maybeSingle();
    return row == null ? const StoreSettings() : StoreSettings.fromJson(row);
  }

  static Future<Profile?> myProfile() async {
    final uid = supa.auth.currentUser?.id;
    if (uid == null) return null;
    final row =
        await supa.from('profiles').select().eq('id', uid).maybeSingle();
    return row == null ? null : Profile.fromJson(row);
  }
}
