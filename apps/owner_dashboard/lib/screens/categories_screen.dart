import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';

import '../widgets/common.dart';

class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  late Future<List<ProductCategory>> _future =
      CatalogApi.categories(activeOnly: false);

  void _reload() =>
      setState(() => _future = CatalogApi.categories(activeOnly: false));

  Future<void> _edit([ProductCategory? c]) async {
    final name = TextEditingController(text: c?.name);
    final sort = TextEditingController(text: '${c?.sortOrder ?? 0}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(c == null ? 'New category' : 'Edit category'),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (c?.externalId != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text('Turnover Center group: ${c!.externalId}'),
                ),
              TextField(
                  controller: name,
                  decoration:
                      const InputDecoration(labelText: 'Name shown in app')),
              const SizedBox(height: 12),
              TextField(
                controller: sort,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Sort order (lower shows first)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save')),
        ],
      ),
    );
    if (ok != true) return;
    if (name.text.trim().isEmpty) {
      if (mounted) {
        showError(context,
            const UserFacingException('Please enter a category name.'));
      }
      return;
    }
    final values = {
      'name': name.text.trim(),
      'sort_order': int.tryParse(sort.text) ?? 0
    };
    try {
      if (c == null) {
        await supa.from('categories').insert(values);
      } else {
        await supa.from('categories').update(values).eq('id', c.id);
      }
      _reload();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _setActive(ProductCategory c, bool v) async {
    try {
      await supa.from('categories').update({'is_active': v}).eq('id', c.id);
      _reload();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('New category'),
      ),
      body: FutureBuilder<List<ProductCategory>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return ErrorState(
                error: snap.error!, where: 'categories', onRetry: _reload);
          }
          if (!snap.hasData) return loadingView;
          final list = snap.data!;
          if (list.isEmpty) {
            return const EmptyState(
                icon: Icons.category_outlined,
                title: 'No categories yet',
                message:
                    'Categories are created from Turnover Center groups on the first sync, or add one yourself.');
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 96),
            children: [
              Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: SectionCard(
                    title: 'Categories (${list.length})',
                    trailing: const Text('Lower number shows first',
                        style: TextStyle(fontSize: 12, color: SatColors.muted)),
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: Column(
                      children: [
                        for (final c in list) _row(c),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _row(ProductCategory c) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: CircleAvatar(
            backgroundColor:
                c.isActive ? SatColors.mint : const Color(0xFFF2F4F6),
            child: Text('${c.sortOrder}',
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color:
                        c.isActive ? SatColors.evergreen : SatColors.muted))),
        title: Text(c.name,
            style: TextStyle(color: c.isActive ? null : SatColors.faint)),
        subtitle: Text(c.externalId == null
            ? 'Created in dashboard'
            : 'From Turnover Center · ${c.externalId}'),
        onTap: () => _edit(c),
        trailing: Tooltip(
          message: c.isActive ? 'Shown in app' : 'Hidden from app',
          child: Switch(value: c.isActive, onChanged: (v) => _setActive(c, v)),
        ),
      );
}
