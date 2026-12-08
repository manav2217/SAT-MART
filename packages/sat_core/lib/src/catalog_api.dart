import 'config.dart';
import 'models/banner.dart';
import 'models/category.dart';
import 'models/item.dart';
import 'models/profile.dart';
import 'models/store_settings.dart';

const itemSelect = '*, categories(name)';

/// Sort orders offered on product lists.
enum ItemSort {
  name('Name (A–Z)'),
  priceLow('Price: low to high'),
  priceHigh('Price: high to low');

  const ItemSort(this.label);
  final String label;
}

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
    ItemSort sort = ItemSort.name,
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
    final ordered = switch (sort) {
      ItemSort.name => q.order('name', ascending: true),
      ItemSort.priceLow =>
        q.order('price', ascending: true).order('name', ascending: true),
      ItemSort.priceHigh =>
        q.order('price', ascending: false).order('name', ascending: true),
    };
    final rows = await ordered.range(offset, offset + limit - 1);
    return rows.map(Item.fromJson).toList();
  }

  /// Current catalog rows for these item ids (used by "Reorder"). Inactive or
  /// discontinued items are left out.
  static Future<List<Item>> itemsByIds(List<String> ids) async {
    if (ids.isEmpty) return [];
    final rows = await supa
        .from('items')
        .select(itemSelect)
        .inFilter('id', ids)
        .eq('is_active', true)
        .eq('discontinued', false);
    return rows.map(Item.fromJson).toList();
  }

  /// Number of items customers can see in a category (or offers), for list headers.
  static Future<int> countItems(
      {String? categoryId, bool featuredOnly = false}) async {
    var q = supa
        .from('items')
        .count()
        .eq('is_active', true)
        .eq('discontinued', false);
    if (categoryId != null) q = q.eq('category_id', categoryId);
    if (featuredOnly) q = q.eq('is_featured', true);
    return await q;
  }

  /// Home-screen banners, in display order. Customers only see active ones
  /// (row-level security also hides inactive banners from them).
  static Future<List<PromoBanner>> banners({bool activeOnly = true}) async {
    var q = supa.from('banners').select();
    if (activeOnly) q = q.eq('is_active', true);
    final rows = await q.order('sort_order').order('created_at');
    return rows.map(PromoBanner.fromJson).toList();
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
