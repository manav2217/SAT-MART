import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import '../cart.dart';
import '../store.dart';
import '../widgets/add_button.dart';
import '../widgets/item_image.dart';
import 'checkout_screen.dart';
import 'login_screen.dart';

class CartScreen extends StatelessWidget {
  /// True when shown as a bottom-nav tab (no back button).
  final bool embedded;
  const CartScreen({super.key, this.embedded = false});

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<Cart>();
    final settings = context.watch<StoreState>().settings;
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    if (cart.isEmpty) {
      return Scaffold(
        appBar: AppBar(
            title: const Text('Cart'), automaticallyImplyLeading: !embedded),
        body: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.shopping_cart_outlined, size: 64),
              SizedBox(height: 12),
              Text('Your cart is empty'),
            ],
          ),
        ),
      );
    }

    final belowMin = cart.subtotal < settings.minOrderAmount;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cart'),
        automaticallyImplyLeading: !embedded,
        actions: [
          TextButton(onPressed: cart.clear, child: const Text('Clear'))
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          for (final line in cart.lines)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: ItemImage(line.item.imageUrl, size: 52),
              ),
              title: Text(line.item.name,
                  maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                  '${line.item.unit ?? ''}  ·  ${rupees(line.item.price)}'),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  AddButton(line.item),
                  const SizedBox(height: 2),
                  Text(rupees(line.total), style: t.labelMedium),
                ],
              ),
            ),
          const Divider(height: 32),
          _row('Item total', rupees(cart.subtotal)),
          if (cart.savings > 0)
            _row('You save', rupees(cart.savings), color: scheme.tertiary),
          if (settings.freeDeliveryAbove != null &&
              cart.subtotal < settings.freeDeliveryAbove!)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Add ${rupees(settings.freeDeliveryAbove! - cart.subtotal)} more for free home delivery',
                style: t.bodySmall?.copyWith(color: scheme.primary),
              ),
            ),
          if (belowMin)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Minimum order is ${rupees(settings.minOrderAmount)}',
                  style: TextStyle(color: scheme.error)),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton(
            onPressed: belowMin || !settings.isOpen
                ? null
                : () async {
                    if (!await LoginScreen.ensureSignedIn(context)) return;
                    if (!context.mounted) return;
                    Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const CheckoutScreen()));
                  },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                  settings.isOpen ? 'Proceed to checkout' : 'Store closed'),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(String label, String value, {Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Text(label, style: TextStyle(color: color)),
            const Spacer(),
            Text(value,
                style: TextStyle(color: color, fontWeight: FontWeight.w600)),
          ],
        ),
      );
}
