import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;

import '../image_upload.dart';
import '../widgets/common.dart';

/// Home-screen banners shown at the top of the customer app.
class BannersScreen extends StatefulWidget {
  const BannersScreen({super.key});

  @override
  State<BannersScreen> createState() => _BannersScreenState();
}

class _BannersScreenState extends State<BannersScreen> {
  late Future<(List<PromoBanner>, List<ProductCategory>)> _future = _load();

  Future<(List<PromoBanner>, List<ProductCategory>)> _load() async {
    final r = await Future.wait([
      CatalogApi.banners(activeOnly: false),
      CatalogApi.categories(activeOnly: false),
    ]);
    return (r[0] as List<PromoBanner>, r[1] as List<ProductCategory>);
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _edit(List<ProductCategory> categories, [PromoBanner? b]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => BannerEditDialog(banner: b, categories: categories),
    );
    if (saved == true) _reload();
  }

  Future<void> _setActive(PromoBanner b, bool v) async {
    try {
      await supa.from('banners').update({'is_active': v}).eq('id', b.id);
      _reload();
    } catch (e) {
      if (mounted) showError(context, e, where: 'banner visibility');
    }
  }

  Future<void> _delete(PromoBanner b) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this banner?'),
        content: const Text(
            'It disappears from the app straight away. This cannot be undone. '
            'To hide it for a while instead, switch it off.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Keep')),
          FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFB91C1C)),
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await supa.from('banners').delete().eq('id', b.id);
      if (mounted) showOk(context, 'Banner deleted');
      _reload();
    } catch (e) {
      if (mounted) showError(context, e, where: 'delete banner');
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(List<PromoBanner>, List<ProductCategory>)>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) {
          return ErrorState(
              error: snap.error!, where: 'banners', onRetry: _reload);
        }
        if (!snap.hasData) return loadingView;
        final (banners, categories) = snap.data!;
        final names = {for (final c in categories) c.id: c.name};
        return Scaffold(
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _edit(categories),
            icon: const Icon(Icons.add_photo_alternate_outlined),
            label: const Text('New banner'),
          ),
          body: banners.isEmpty
              ? const EmptyState(
                  icon: Icons.view_carousel_outlined,
                  title: 'No banners yet',
                  message:
                      'Banners appear at the top of the app\'s home screen. Use a wide image (1200 x 525) '
                      'and link it to a category to promote offers.')
              : ListView(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 96),
                  children: [
                    Align(
                      alignment: Alignment.topLeft,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 820),
                        child: SectionCard(
                          title: 'Home banners (${banners.length})',
                          trailing: const Text('Lower number shows first',
                              style: TextStyle(
                                  fontSize: 12, color: SatColors.muted)),
                          child: Column(
                            children: [
                              for (final b in banners)
                                _BannerRow(
                                  banner: b,
                                  categoryName: names[b.categoryId],
                                  onEdit: () => _edit(categories, b),
                                  onToggle: (v) => _setActive(b, v),
                                  onDelete: () => _delete(b),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }
}

class _BannerRow extends StatelessWidget {
  final PromoBanner banner;
  final String? categoryName;
  final VoidCallback onEdit;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;
  const _BannerRow({
    required this.banner,
    required this.categoryName,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final b = banner;
    return InkWell(
      onTap: onEdit,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Opacity(
                opacity: b.isActive ? 1 : 0.45,
                child: Image.network(b.imageUrl,
                    width: 160,
                    height: 70,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                        width: 160,
                        height: 70,
                        color: SatColors.mint,
                        child: const Icon(Icons.broken_image_outlined,
                            color: SatColors.muted))),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(b.title ?? 'Untitled banner',
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: b.isActive ? SatColors.ink : SatColors.faint)),
                  const SizedBox(height: 2),
                  Text(
                      [
                        'Order ${b.sortOrder}',
                        categoryName == null
                            ? 'Not linked'
                            : 'Opens $categoryName',
                      ].join(' · '),
                      style: const TextStyle(
                          fontSize: 13, color: SatColors.muted)),
                ],
              ),
            ),
            Tooltip(
              message: b.isActive ? 'Shown in app' : 'Hidden from app',
              child: Switch(value: b.isActive, onChanged: onToggle),
            ),
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline, color: SatColors.muted),
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}

/// Add or edit one banner: image, title, linked category, order, visibility.
class BannerEditDialog extends StatefulWidget {
  final PromoBanner? banner;
  final List<ProductCategory> categories;
  const BannerEditDialog({super.key, this.banner, required this.categories});

  @override
  State<BannerEditDialog> createState() => _BannerEditDialogState();
}

class _BannerEditDialogState extends State<BannerEditDialog> {
  late final _title = TextEditingController(text: widget.banner?.title);
  late final _sort =
      TextEditingController(text: '${widget.banner?.sortOrder ?? 0}');
  late String? _imageUrl = widget.banner?.imageUrl;
  late String? _categoryId = widget.banner?.categoryId;
  late bool _active = widget.banner?.isActive ?? true;
  bool _uploading = false;
  bool _saving = false;

  Future<void> _pickImage() async {
    final res = await FilePicker.platform
        .pickFiles(type: FileType.image, withData: true);
    final file = res?.files.single;
    if (file == null) return;
    final bytes = file.bytes;
    final String contentType;
    try {
      if (bytes == null) {
        throw const ImageCheckException(
            'Could not read this image. Please try another one.');
      }
      contentType =
          checkItemImage(fileName: file.name, sizeBytes: bytes.length);
    } on ImageCheckException catch (e) {
      if (mounted) showError(context, e);
      return;
    }
    setState(() => _uploading = true);
    try {
      final path = itemImagePath(file.name, DateTime.now(), folder: 'banners');
      await supa.storage.from('product-images').uploadBinary(path, bytes,
          fileOptions: FileOptions(contentType: contentType));
      setState(() =>
          _imageUrl = supa.storage.from('product-images').getPublicUrl(path));
    } catch (e) {
      if (mounted) showError(context, e, where: 'banner upload');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _save() async {
    final image = _imageUrl;
    if (image == null) {
      showError(
          context, const UserFacingException('Please add a banner image.'));
      return;
    }
    final sort = int.tryParse(_sort.text.trim());
    if (sort == null) {
      showError(
          context,
          const UserFacingException(
              'Order must be a whole number, e.g. 0, 1, 2.'));
      return;
    }
    final values = PromoBanner(
      id: widget.banner?.id ?? '',
      title: _title.text.trim().isEmpty ? null : _title.text.trim(),
      imageUrl: image,
      categoryId: _categoryId,
      sortOrder: sort,
      isActive: _active,
    ).toJson();
    setState(() => _saving = true);
    try {
      if (widget.banner == null) {
        await supa.from('banners').insert(values);
      } else {
        await supa.from('banners').update(values).eq('id', widget.banner!.id);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showError(context, e, where: 'save banner');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    final known = widget.categories.any((c) => c.id == _categoryId);
    return AlertDialog(
      title: Text(widget.banner == null ? 'New banner' : 'Edit banner'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                onTap: _uploading ? null : _pickImage,
                borderRadius: BorderRadius.circular(14),
                child: AspectRatio(
                  aspectRatio: 16 / 7,
                  child: Container(
                    decoration: BoxDecoration(
                      color: SatColors.mint,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: SatColors.mintBorder),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: _uploading
                        ? loadingView
                        : _imageUrl == null
                            ? const Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.add_photo_alternate_outlined,
                                      color: SatColors.teal, size: 32),
                                  SizedBox(height: 6),
                                  Text('Add banner image',
                                      style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          color: SatColors.teal)),
                                  Text(
                                      'Wide image, 1200 x 525 · JPG/PNG, max 5 MB',
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: SatColors.muted)),
                                ],
                              )
                            : Image.network(_imageUrl!, fit: BoxFit.cover),
                  ),
                ),
              ),
              if (_imageUrl != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _uploading ? null : _pickImage,
                    icon: const Icon(Icons.swap_horiz),
                    label: const Text('Change image'),
                  ),
                ),
              gap,
              TextField(
                controller: _title,
                decoration: const InputDecoration(
                    labelText: 'Title (optional)',
                    helperText:
                        'For your reference and screen readers, e.g. "Diwali dry fruits"'),
              ),
              gap,
              DropdownButtonFormField<String?>(
                initialValue: known ? _categoryId : null,
                decoration: const InputDecoration(labelText: 'Opens category'),
                items: [
                  const DropdownMenuItem(
                      value: null, child: Text('Nothing (just an image)')),
                  for (final c in widget.categories)
                    DropdownMenuItem(value: c.id, child: Text(c.name)),
                ],
                onChanged: (v) => setState(() => _categoryId = v),
              ),
              gap,
              TextField(
                controller: _sort,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Order (lower shows first)'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _active,
                onChanged: (v) => setState(() => _active = v),
                title: const Text('Show in app'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel')),
        FilledButton(
          onPressed: _saving || _uploading ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Save'),
        ),
      ],
    );
  }
}
