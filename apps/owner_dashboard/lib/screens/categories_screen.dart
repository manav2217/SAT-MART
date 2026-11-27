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
    if (ok != true || name.text.trim().isEmpty) return;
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
            return Center(child: Text(friendlyError(snap.error!)));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final list = snap.data!;
          return ListView.separated(
            padding: const EdgeInsets.only(bottom: 80),
            itemCount: list.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final c = list[i];
              return ListTile(
                leading: CircleAvatar(child: Text('${c.sortOrder}')),
                title: Text(c.name),
                subtitle: Text(c.externalId == null
                    ? 'Created in dashboard'
                    : 'From Turnover Center · ${c.externalId}'),
                onTap: () => _edit(c),
                trailing: Switch(
                    value: c.isActive, onChanged: (v) => _setActive(c, v)),
              );
            },
          );
        },
      ),
    );
  }
}
