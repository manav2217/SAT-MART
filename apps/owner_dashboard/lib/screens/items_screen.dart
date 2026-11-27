import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;

import '../widgets/common.dart';

enum _ItemFilter { all, lowStock, outOfStock, hidden, featured, noImage }

class ItemsScreen extends StatefulWidget {
  const ItemsScreen({super.key});

  @override
  State<ItemsScreen> createState() => _ItemsScreenState();
}

class _ItemsScreenState extends State<ItemsScreen> {
  static const _page = 50;
  final List<Item> _items = [];
  List<ProductCategory> _categories = [];
  String _search = '';
  String? _categoryId;
  _ItemFilter _filter = _ItemFilter.all;
  bool _loading = false;
  bool _hasMore = true;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    CatalogApi.categories(activeOnly: false).then((c) {
      if (mounted) setState(() => _categories = c);
    });
    _reload();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _reload() async {
    _items.clear();
    _hasMore = true;
    await _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    setState(() => _loading = true);
    try {
      var q = supa.from('items').select(itemSelect);
      if (_categoryId != null) q = q.eq('category_id', _categoryId!);
      final s = _search.trim().replaceAll(RegExp(r'[,()%]'), ' ');
      if (s.isNotEmpty) {
        q = q.or(
            'name.ilike.%$s%,brand.ilike.%$s%,barcode.eq.$s,external_id.eq.$s');
      }
      switch (_filter) {
        case _ItemFilter.lowStock:
          q = q.gt('stock', 0).lte('stock', 5);
        case _ItemFilter.outOfStock:
          q = q.lte('stock', 0);
        case _ItemFilter.hidden:
          q = q.or('is_active.eq.false,discontinued.eq.true');
        case _ItemFilter.featured:
          q = q.eq('is_featured', true);
        case _ItemFilter.noImage:
          q = q.isFilter('image_url', null);
        case _ItemFilter.all:
          break;
      }
      final rows =
          await q.order('name').range(_items.length, _items.length + _page - 1);
      final page = rows.map(Item.fromJson).toList();
      if (!mounted) return;
      setState(() {
        _items.addAll(page);
        _hasMore = page.length == _page;
      });
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggle(Item item, String field, bool value) async {
    try {
      await supa.from('items').update({field: value}).eq('id', item.id);
      final row = await supa
          .from('items')
          .select(itemSelect)
          .eq('id', item.id)
          .single();
      final i = _items.indexWhere((x) => x.id == item.id);
      if (i >= 0 && mounted) setState(() => _items[i] = Item.fromJson(row));
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _edit([Item? item]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => ItemEditDialog(item: item, categories: _categories),
    );
    if (saved == true) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 300,
                child: TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Name, brand, barcode or TC code',
                  ),
                  onChanged: (v) {
                    _search = v;
                    _debounce?.cancel();
                    _debounce =
                        Timer(const Duration(milliseconds: 350), _reload);
                  },
                ),
              ),
              SizedBox(
                width: 220,
                child: DropdownButtonFormField<String?>(
                  initialValue: _categoryId,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: [
                    const DropdownMenuItem(
                        value: null, child: Text('All categories')),
                    for (final c in _categories)
                      DropdownMenuItem(value: c.id, child: Text(c.name)),
                  ],
                  onChanged: (v) {
                    _categoryId = v;
                    _reload();
                  },
                ),
              ),
              SegmentedButton<_ItemFilter>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: _ItemFilter.all, label: Text('All')),
                  ButtonSegment(
                      value: _ItemFilter.lowStock, label: Text('Low stock')),
                  ButtonSegment(
                      value: _ItemFilter.outOfStock,
                      label: Text('Out of stock')),
                  ButtonSegment(
                      value: _ItemFilter.hidden, label: Text('Hidden')),
                  ButtonSegment(
                      value: _ItemFilter.featured, label: Text('Offers')),
                  ButtonSegment(
                      value: _ItemFilter.noImage, label: Text('No photo')),
                ],
                selected: {_filter},
                onSelectionChanged: (v) {
                  _filter = v.first;
                  _reload();
                },
              ),
              FilledButton.icon(
                onPressed: () => _edit(),
                icon: const Icon(Icons.add),
                label: const Text('Add item'),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.pixels > n.metrics.maxScrollExtent - 300) {
                _loadMore();
              }
              return false;
            },
            child: ListView.separated(
              itemCount: _items.length + (_hasMore || _loading ? 1 : 0),
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) {
                if (i >= _items.length) {
                  return const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator()));
                }
                final it = _items[i];
                final hidden = !it.isActive || it.discontinued;
                return ListTile(
                  onTap: () => _edit(it),
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: it.imageUrl == null
                        ? Container(
                            width: 44,
                            height: 44,
                            color: scheme.surfaceContainerHighest,
                            child: const Icon(Icons.image_outlined))
                        : Image.network(it.imageUrl!,
                            width: 44, height: 44, fit: BoxFit.cover),
                  ),
                  title: Text(it.name,
                      style: TextStyle(color: hidden ? scheme.outline : null)),
                  subtitle: Text([
                    if (it.externalId != null) it.externalId!,
                    if (it.categoryName != null) it.categoryName!,
                    if (it.unit != null) it.unit!,
                    if (it.discontinued) 'Removed in Turnover Center',
                  ].join(' · ')),
                  trailing: Wrap(
                    spacing: 16,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(rupees(it.price),
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold)),
                          Text('Stock ${formatQty(it.stock)}',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: it.stock <= 5 ? scheme.error : null)),
                        ],
                      ),
                      Tooltip(
                        message: 'Show in offers',
                        child: IconButton(
                          icon: Icon(
                              it.isFeatured ? Icons.star : Icons.star_border,
                              color: Colors.amber.shade700),
                          onPressed: () =>
                              _toggle(it, 'is_featured', !it.isFeatured),
                        ),
                      ),
                      Tooltip(
                        message:
                            it.isActive ? 'Visible in app' : 'Hidden from app',
                        child: Switch(
                            value: it.isActive,
                            onChanged: (v) => _toggle(it, 'is_active', v)),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

/// Edit app-only details (photo, description, category, offers). Price, MRP and
/// stock of synced items come from Turnover Center and are read-only here.
class ItemEditDialog extends StatefulWidget {
  final Item? item;
  final List<ProductCategory> categories;
  const ItemEditDialog({super.key, this.item, required this.categories});

  @override
  State<ItemEditDialog> createState() => _ItemEditDialogState();
}

class _ItemEditDialogState extends State<ItemEditDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.item?.name);
  late final _brand = TextEditingController(text: widget.item?.brand);
  late final _unit = TextEditingController(text: widget.item?.unit);
  late final _desc = TextEditingController(text: widget.item?.description);
  late final _barcode = TextEditingController(text: widget.item?.barcode);
  late final _price = TextEditingController(
      text: widget.item == null ? '' : formatQty(widget.item!.price));
  late final _mrp = TextEditingController(
      text: widget.item == null ? '' : formatQty(widget.item!.mrp));
  late final _stock = TextEditingController(
      text: widget.item == null ? '' : formatQty(widget.item!.stock));
  late String? _categoryId = widget.item?.categoryId;
  late String? _imageUrl = widget.item?.imageUrl;
  late bool _featured = widget.item?.isFeatured ?? false;
  late bool _active = widget.item?.isActive ?? true;
  bool _saving = false;
  bool _uploading = false;

  bool get _synced => widget.item?.isSynced ?? false;

  Future<void> _pickImage() async {
    final res = await FilePicker.platform
        .pickFiles(type: FileType.image, withData: true);
    final file = res?.files.single;
    if (file == null || file.bytes == null) return;
    setState(() => _uploading = true);
    try {
      final ext = (file.extension ?? 'jpg').toLowerCase();
      final path =
          'items/${DateTime.now().millisecondsSinceEpoch}-${file.name.hashCode.abs()}.$ext';
      await supa.storage.from('product-images').uploadBinary(
            path,
            file.bytes!,
            fileOptions: FileOptions(
                contentType: 'image/${ext == 'jpg' ? 'jpeg' : ext}',
                upsert: true),
          );
      setState(() =>
          _imageUrl = supa.storage.from('product-images').getPublicUrl(path));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final values = <String, dynamic>{
      'brand': _brand.text.trim().isEmpty ? null : _brand.text.trim(),
      'unit': _unit.text.trim().isEmpty ? null : _unit.text.trim(),
      'description': _desc.text.trim().isEmpty ? null : _desc.text.trim(),
      'category_id': _categoryId,
      'image_url': _imageUrl,
      'is_featured': _featured,
      'is_active': _active,
      if (!_synced) ...{
        'name': _name.text.trim(),
        'barcode': _barcode.text.trim().isEmpty ? null : _barcode.text.trim(),
        'price': double.parse(_price.text),
        'mrp': double.tryParse(_mrp.text) ?? double.parse(_price.text),
        'stock': double.tryParse(_stock.text) ?? 0,
      },
    };
    try {
      if (widget.item == null) {
        await supa.from('items').insert({...values, 'source': 'manual'});
      } else {
        await supa.from('items').update(values).eq('id', widget.item!.id);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _number(String? v) =>
      double.tryParse(v ?? '') == null ? 'Enter a number' : null;

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    return AlertDialog(
      title: Text(widget.item == null ? 'Add item' : 'Edit item'),
      content: SizedBox(
        width: 520,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_synced)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                        'Synced from Turnover Center (${widget.item!.externalId}). '
                        'Name, price, MRP and stock are updated automatically. Change them in Turnover Center.'),
                  ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      onTap: _uploading ? null : _pickImage,
                      child: Container(
                        width: 110,
                        height: 110,
                        decoration: BoxDecoration(
                          border: Border.all(
                              color:
                                  Theme.of(context).colorScheme.outlineVariant),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: _uploading
                            ? const Center(child: CircularProgressIndicator())
                            : _imageUrl == null
                                ? const Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.add_a_photo_outlined),
                                      Text('Add photo')
                                    ],
                                  )
                                : Image.network(_imageUrl!, fit: BoxFit.cover),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        children: [
                          TextFormField(
                            controller: _name,
                            enabled: !_synced,
                            decoration:
                                const InputDecoration(labelText: 'Name'),
                            validator: (v) =>
                                (v ?? '').trim().isEmpty ? 'Required' : null,
                          ),
                          gap,
                          Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                    controller: _brand,
                                    decoration: const InputDecoration(
                                        labelText: 'Brand')),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: TextFormField(
                                    controller: _unit,
                                    decoration: const InputDecoration(
                                        labelText: 'Pack size',
                                        hintText: '500 g')),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                gap,
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _price,
                        enabled: !_synced,
                        decoration:
                            const InputDecoration(labelText: 'Selling price ₹'),
                        validator: _synced ? null : _number,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                          controller: _mrp,
                          enabled: !_synced,
                          decoration:
                              const InputDecoration(labelText: 'MRP ₹')),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                          controller: _stock,
                          enabled: !_synced,
                          decoration:
                              const InputDecoration(labelText: 'Stock')),
                    ),
                  ],
                ),
                gap,
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String?>(
                        initialValue:
                            widget.categories.any((c) => c.id == _categoryId)
                                ? _categoryId
                                : null,
                        decoration:
                            const InputDecoration(labelText: 'Category'),
                        items: [
                          const DropdownMenuItem(
                              value: null, child: Text('None')),
                          for (final c in widget.categories)
                            DropdownMenuItem(value: c.id, child: Text(c.name)),
                        ],
                        onChanged: (v) => setState(() => _categoryId = v),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                          controller: _barcode,
                          enabled: !_synced,
                          decoration:
                              const InputDecoration(labelText: 'Barcode')),
                    ),
                  ],
                ),
                gap,
                TextFormField(
                  controller: _desc,
                  maxLines: 3,
                  decoration: const InputDecoration(
                      labelText: 'Description shown in app'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _featured,
                  onChanged: (v) => setState(() => _featured = v),
                  title: const Text('Show in "Best offers"'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _active,
                  onChanged: (v) => setState(() => _active = v),
                  title: const Text('Visible in customer app'),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: _saving || _uploading ? null : _save,
            child: const Text('Save')),
      ],
    );
  }
}
