import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../store.dart';
import '../widgets/cart_bar.dart';
import '../widgets/item_image.dart';
import 'item_list_screen.dart';

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<StoreState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Categories')),
      bottomNavigationBar: const CartBar(),
      body: store.loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: store.load,
              child: GridView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(12),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 160,
                  mainAxisExtent: 150,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                ),
                itemCount: store.categories.length,
                itemBuilder: (_, i) {
                  final c = store.categories[i];
                  return Card(
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => ItemListScreen(
                                  title: c.name, categoryId: c.id))),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: ItemImage(c.imageUrl, size: 72)),
                          const SizedBox(height: 8),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Text(c.name,
                                textAlign: TextAlign.center, maxLines: 2),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}
