import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';

import '../services/order_service.dart';
import 'orders_screen.dart';

class OrderDetailScreen extends StatefulWidget {
  final String orderId;
  final bool justPlaced;
  const OrderDetailScreen({super.key, required this.orderId, this.justPlaced = false});

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  late Future<Order> _future;

  @override
  void initState() {
    super.initState();
    _future = OrderService.orderWithItems(widget.orderId);
  }

  void _reload() => setState(() => _future = OrderService.orderWithItems(widget.orderId));

  Future<void> _cancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Cancel this order?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('No')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Yes, cancel')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await OrderService.cancel(widget.orderId);
      _reload();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  static const _deliverySteps = [
    OrderStatus.placed,
    OrderStatus.confirmed,
    OrderStatus.packed,
    OrderStatus.outForDelivery,
    OrderStatus.completed,
  ];
  static const _pickupSteps = [
    OrderStatus.placed,
    OrderStatus.confirmed,
    OrderStatus.packed,
    OrderStatus.readyForPickup,
    OrderStatus.completed,
  ];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Order details')),
      body: FutureBuilder<Order>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text(friendlyError(snap.error!)));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final o = snap.data!;
          final steps = o.isDelivery ? _deliverySteps : _pickupSteps;
          final current = steps.indexOf(o.status);

          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (widget.justPlaced)
                  Card(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    child: const ListTile(
                      leading: Icon(Icons.check_circle, size: 36),
                      title: Text('Order placed!'),
                      subtitle: Text('We will update you as your order moves along.'),
                    ),
                  ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text('Order ${o.displayNo}', style: t.titleLarge),
                    const Spacer(),
                    StatusChip(o.status),
                  ],
                ),
                Text(formatDateTime(o.createdAt), style: t.bodySmall),
                const SizedBox(height: 16),
                if (current >= 0)
                  Stepper(
                    physics: const NeverScrollableScrollPhysics(),
                    currentStep: current,
                    controlsBuilder: (_, __) => const SizedBox.shrink(),
                    steps: [
                      for (var i = 0; i < steps.length; i++)
                        Step(
                          title: Text(steps[i].label),
                          content: const SizedBox.shrink(),
                          isActive: i <= current,
                          state: i < current || o.status == OrderStatus.completed
                              ? StepState.complete
                              : StepState.indexed,
                        ),
                    ],
                  ),
                const Divider(),
                for (final l in o.lines)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.name),
                    subtitle: Text('${formatQty(l.qty)} × ${rupees(l.price)}${l.unit != null ? '  ·  ${l.unit}' : ''}'),
                    trailing: Text(rupees(l.lineTotal)),
                  ),
                const Divider(),
                _row('Item total', rupees(o.subtotal)),
                if (o.isDelivery) _row('Delivery fee', o.deliveryFee == 0 ? 'FREE' : rupees(o.deliveryFee)),
                _row('Total', rupees(o.total), bold: true),
                _row('Payment', '${o.paymentLabel}${o.isPaid ? ' ✓' : ''}'),
                if (o.address != null) ...[
                  const SizedBox(height: 12),
                  Text('Delivery address', style: t.titleSmall),
                  Text('${o.address!.recipientName}, ${o.address!.phone}\n${o.address!.oneLine}'),
                ],
                if (o.status == OrderStatus.placed || o.status == OrderStatus.pendingPayment) ...[
                  const SizedBox(height: 24),
                  if (!o.isPaid)
                    OutlinedButton(onPressed: _cancel, child: const Text('Cancel order')),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _row(String a, String b, {bool bold = false}) {
    final s = TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(children: [Text(a, style: s), const Spacer(), Text(b, style: s)]),
    );
  }
}
