import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';

import '../screens/item_detail_screen.dart';
import 'add_button.dart';
import 'item_image.dart';

class ItemCard extends StatelessWidget {
  final Item item;
  const ItemCard(this.item, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => ItemDetailScreen(item))),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: ItemImage(item.imageUrl, size: 100),
                    ),
                  ),
                  if (item.discountPercent > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                          color: scheme.tertiary,
                          borderRadius: BorderRadius.circular(4)),
                      child: Text('${item.discountPercent}% OFF',
                          style: t.labelSmall?.copyWith(
                              color: scheme.onTertiary,
                              fontWeight: FontWeight.bold)),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(item.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodyMedium),
              if (item.unit != null)
                Text(item.unit!,
                    style: t.bodySmall?.copyWith(color: scheme.outline)),
              const Spacer(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(rupees(item.price),
                            style: t.titleSmall
                                ?.copyWith(fontWeight: FontWeight.bold)),
                        if (item.mrp > item.price)
                          Text(rupees(item.mrp),
                              style: t.bodySmall?.copyWith(
                                  decoration: TextDecoration.lineThrough,
                                  color: scheme.outline)),
                      ],
                    ),
                  ),
                  AddButton(item),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Responsive grid of item cards.
class ItemGrid extends StatelessWidget {
  final List<Item> items;
  final bool shrinkWrap;
  final ScrollController? controller;
  const ItemGrid(this.items,
      {super.key, this.shrinkWrap = false, this.controller});

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      controller: controller,
      shrinkWrap: shrinkWrap,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 200,
        mainAxisExtent: 250,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: items.length,
      itemBuilder: (_, i) => ItemCard(items[i]),
    );
  }
}
