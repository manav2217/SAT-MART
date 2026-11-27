import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import '../widgets/status_views.dart';
import '../store.dart';
import '../widgets/cart_bar.dart';
import '../widgets/item_card.dart';
import 'item_list_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<List<Item>> _featured;
  int _seenVersion = 0;

  @override
  void initState() {
    super.initState();
    _featured = CatalogApi.items(featuredOnly: true, limit: 20);
  }

  Future<void> _refresh() async {
    final store = context.read<StoreState>();
    setState(() => _featured = CatalogApi.items(featuredOnly: true, limit: 20));
    await Future.wait([store.load(), _featured]);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<StoreState>();
    final t = Theme.of(context).textTheme;
    if (store.catalogVersion != _seenVersion) {
      // Owner changed items in the dashboard: refetch offers (keeps old list visible meanwhile).
      _seenVersion = store.catalogVersion;
      final next = CatalogApi.items(featuredOnly: true, limit: 20);
      next.then((_) {
        if (mounted) setState(() => _featured = next);
      }).catchError((_) {});
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(store.settings.storeName),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: TextField(
              readOnly: true,
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const ItemListScreen(
                          title: 'Search', searchMode: true))),
              decoration: const InputDecoration(
                hintText: 'Search atta, shampoo, lipstick…',
                prefixIcon: Icon(Icons.search),
                filled: true,
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: const CartBar(),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (!store.settings.isOpen)
              Container(
                color: Theme.of(context).colorScheme.errorContainer,
                padding: const EdgeInsets.all(12),
                child: const Text(
                    'The store is closed right now. You can browse, but ordering is paused.'),
              ),
            const OfflineBanner(),
            if (store.error != null && !store.offline)
              Padding(
                  padding: const EdgeInsets.all(16), child: Text(store.error!)),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text('Shop by category', style: t.titleMedium),
            ),
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: store.categories.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final c = store.categories[i];
                  return ActionChip(
                    label: Text(c.name),
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => ItemListScreen(
                                title: c.name, categoryId: c.id))),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
              child: Text('Best offers', style: t.titleMedium),
            ),
            FutureBuilder<List<Item>>(
              future: _featured,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()));
                }
                if (snap.hasError) {
                  WidgetsBinding.instance.addPostFrameCallback(
                      (_) => reportIfOffline(context, snap.error!));
                  return ErrorRetry(
                    error: snap.error!,
                    compact: true,
                    onRetry: () => setState(() => _featured =
                        CatalogApi.items(featuredOnly: true, limit: 20)),
                  );
                }
                final items = snap.data!;
                if (items.isEmpty) {
                  return const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('No offers right now.'));
                }
                return ItemGrid(items, shrinkWrap: true);
              },
            ),
          ],
        ),
      ),
    );
  }
}
