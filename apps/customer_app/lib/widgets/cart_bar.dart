import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import '../cart.dart';
import '../screens/cart_screen.dart';

/// Floating "N items | ₹X  View cart" bar shown on browsing screens.
class CartBar extends StatelessWidget {
  const CartBar({super.key});

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<Cart>();
    if (cart.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Material(
          color: scheme.primary,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const CartScreen())),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Text(
                      '${cart.count} item${cart.count == 1 ? '' : 's'} | ${rupees(cart.subtotal)}',
                      style: TextStyle(
                          color: scheme.onPrimary,
                          fontWeight: FontWeight.bold)),
                  const Spacer(),
                  Text('View cart',
                      style: TextStyle(
                          color: scheme.onPrimary,
                          fontWeight: FontWeight.bold)),
                  Icon(Icons.chevron_right, color: scheme.onPrimary),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
