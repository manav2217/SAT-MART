import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import '../store.dart';
import '../widgets/status_views.dart';
import '../services/order_service.dart';
import 'orders_screen.dart';

class OrderDetailScreen extends StatefulWidget {
  final String orderId;
  final bool justPlaced;
  const OrderDetailScreen(
      {super.key, required this.orderId, this.justPlaced = false});

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  Order? _order;
  Object? _error;
  int? _seenVersion;
  StreamSubscription<List<Map<String, dynamic>>>? _live;

  @override
  void initState() {
    super.initState();
    _fetch();
    // Live status from the database. Compared with what is on screen (not with the
    // previous event), so the screen can never get stuck on an old status.
    _live = supa
        .from('orders')
        .stream(primaryKey: ['id'])
        .eq('id', widget.orderId)
        .listen((rows) {
          if (rows.isEmpty || !mounted) return;
          final o = _order;
          final row = rows.first;
          if (o == null ||
              row['status'] != o.status.value ||
              row['payment_status'] != o.paymentStatus) {
            _fetch();
          }
        }, onError: (_) {});
  }

  @override
  void dispose() {
    _live?.cancel();
    super.dispose();
  }

  /// Loads the order with its items. Used on open, pull-to-refresh and live changes.
  Future<void> _fetch() async {
    try {
      final o = await OrderService.orderWithItems(widget.orderId);
      if (mounted) {
        setState(() {
          _order = o;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e);
        reportIfOffline(context, e);
      }
    }
  }

  Future<void> _cancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Cancel this order?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('No')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Yes, cancel')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await OrderService.cancel(widget.orderId);
      await _fetch();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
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
    // Back online after a failed load: fetch again without waiting for a tap.
    final version = context.watch<StoreState>().catalogVersion;
    if (_seenVersion != null && version != _seenVersion && _error != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fetch());
    }
    _seenVersion = version;
    return Scaffold(
      appBar: AppBar(title: const Text('Order details')),
      body: Builder(
        builder: (context) {
          final o = _order;
          if (o == null && _error != null) {
            return ErrorRetry(error: _error!, onRetry: _fetch);
          }
          if (o == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final steps = o.isDelivery ? _deliverySteps : _pickupSteps;
          final current = steps.indexOf(o.status);

          return RefreshIndicator(
            onRefresh: _fetch,
            child: ListView(
              // Pull-to-refresh must work even when the order fits on one screen.
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                if (widget.justPlaced)
                  Card(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    child: const ListTile(
                      leading: Icon(Icons.check_circle, size: 36),
                      title: Text('Order placed!'),
                      subtitle:
                          Text('We will update you as your order moves along.'),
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
                          state:
                              i < current || o.status == OrderStatus.completed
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
                    subtitle: Text(
                        '${formatQty(l.qty)} × ${rupees(l.price)}${l.unit != null ? '  ·  ${l.unit}' : ''}'),
                    trailing: Text(rupees(l.lineTotal)),
                  ),
                const Divider(),
                _row('Item total', rupees(o.subtotal)),
                if (o.isDelivery)
                  _row('Delivery fee',
                      o.deliveryFee == 0 ? 'FREE' : rupees(o.deliveryFee)),
                _row('Total', rupees(o.total), bold: true),
                _row('Payment', '${o.paymentLabel}${o.isPaid ? ' ✓' : ''}'),
                if (o.address != null) ...[
                  const SizedBox(height: 12),
                  Text('Delivery address', style: t.titleSmall),
                  Text(
                      '${o.address!.recipientName}, ${o.address!.phone}\n${o.address!.oneLine}'),
                ],
                if (o.status == OrderStatus.placed ||
                    o.status == OrderStatus.pendingPayment) ...[
                  const SizedBox(height: 24),
                  if (!o.isPaid)
                    OutlinedButton(
                        onPressed: _cancel, child: const Text('Cancel order')),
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
      child:
          Row(children: [Text(a, style: s), const Spacer(), Text(b, style: s)]),
    );
  }
}
