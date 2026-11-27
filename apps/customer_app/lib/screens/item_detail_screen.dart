import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';

import '../widgets/add_button.dart';
import '../widgets/cart_bar.dart';
import '../widgets/item_image.dart';

class ItemDetailScreen extends StatelessWidget {
  final Item item;
  const ItemDetailScreen(this.item, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(item.categoryName ?? '')),
      bottomNavigationBar: const CartBar(),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ItemImage(item.imageUrl, size: 240)),
          ),
          const SizedBox(height: 16),
          if (item.brand != null)
            Text(item.brand!,
                style: t.labelLarge?.copyWith(color: scheme.primary)),
          Text(item.name, style: t.headlineSmall),
          if (item.unit != null)
            Text(item.unit!,
                style: t.bodyMedium?.copyWith(color: scheme.outline)),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(rupees(item.price),
                  style:
                      t.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(width: 8),
              if (item.mrp > item.price) ...[
                Text('MRP ${rupees(item.mrp)}',
                    style: t.bodyMedium?.copyWith(
                        decoration: TextDecoration.lineThrough,
                        color: scheme.outline)),
                const SizedBox(width: 8),
                Text('${item.discountPercent}% off',
                    style: t.bodyMedium?.copyWith(color: scheme.tertiary)),
              ],
              const Spacer(),
              AddButton(item),
            ],
          ),
          Text('Inclusive of all taxes',
              style: t.bodySmall?.copyWith(color: scheme.outline)),
          if (item.inStock && item.stock <= 5)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Only ${formatQty(item.stock)} left',
                  style: TextStyle(color: scheme.error)),
            ),
          if (item.description?.isNotEmpty ?? false) ...[
            const SizedBox(height: 20),
            Text('About this product', style: t.titleMedium),
            const SizedBox(height: 6),
            Text(item.description!),
          ],
        ],
      ),
    );
  }
}
