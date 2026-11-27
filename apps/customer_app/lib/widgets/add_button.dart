import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import '../cart.dart';

/// "ADD" button that turns into a − qty + stepper once the item is in the cart.
class AddButton extends StatelessWidget {
  final Item item;
  const AddButton(this.item, {super.key});

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<Cart>();
    final qty = cart.qtyOf(item.id);
    final scheme = Theme.of(context).colorScheme;

    if (!item.inStock) {
      return Text('Out of stock',
          style: TextStyle(color: scheme.error, fontSize: 12));
    }

    void add() {
      if (!cart.add(item)) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
              content: Text('Only ${formatQty(item.stock)} available')));
      }
    }

    if (qty == 0) {
      return SizedBox(
        height: 32,
        child: OutlinedButton(
          onPressed: add,
          style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 16)),
          child: const Text('ADD'),
        ),
      );
    }

    return Container(
      height: 32,
      decoration: BoxDecoration(
          color: scheme.primary, borderRadius: BorderRadius.circular(16)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StepIcon(Icons.remove, () => cart.remove(item)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text('$qty',
                style: TextStyle(
                    color: scheme.onPrimary, fontWeight: FontWeight.bold)),
          ),
          _StepIcon(Icons.add, add),
        ],
      ),
    );
  }
}

class _StepIcon extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _StepIcon(this.icon, this.onTap);

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(icon,
              size: 18, color: Theme.of(context).colorScheme.onPrimary),
        ),
      );
}
