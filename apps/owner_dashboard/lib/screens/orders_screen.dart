import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';

import '../widgets/common.dart';

enum _Filter {
  newOrders('New'),
  active('In progress'),
  completed('Completed'),
  cancelled('Cancelled'),
  awaitingPayment('Awaiting payment'),
  all('All');

  const _Filter(this.label);
  final String label;

  bool matches(Order o) => switch (this) {
        _Filter.newOrders => o.status == OrderStatus.placed,
        _Filter.active => o.status.isOpen && o.status != OrderStatus.placed,
        _Filter.completed => o.status == OrderStatus.completed,
        _Filter.cancelled => o.status == OrderStatus.cancelled,
        _Filter.awaitingPayment => o.status == OrderStatus.pendingPayment,
        _Filter.all => true,
      };
}

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  final _stream = supa
      .from('orders')
      .stream(primaryKey: ['id'])
      .order('created_at', ascending: false)
      .limit(300)
      .map((rows) => rows.map(Order.fromJson).toList());
  _Filter _filter = _Filter.newOrders;
  String? _selectedId;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    return StreamBuilder<List<Order>>(
      stream: _stream,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(child: Text(friendlyError(snap.error!)));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final all = snap.data!;
        final list = all.where(_filter.matches).toList();
        final selected = all.where((o) => o.id == _selectedId).firstOrNull;

        final listPane = Column(
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  for (final f in _Filter.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label:
                            Text('${f.label} (${all.where(f.matches).length})'),
                        selected: _filter == f,
                        onSelected: (_) => setState(() => _filter = f),
                      ),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: list.isEmpty
                  ? const Center(child: Text('No orders here'))
                  : ListView.separated(
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final o = list[i];
                        return ListTile(
                          selected: o.id == _selectedId,
                          leading: Icon(o.isDelivery
                              ? Icons.delivery_dining
                              : Icons.store),
                          title: Text(
                              '${o.displayNo} · ${o.customerName ?? 'Customer'} · ${rupees(o.total)}'),
                          subtitle: Text(
                              '${formatDateTime(o.createdAt)} · ${o.paymentLabel}${o.isPaid ? ' ✓' : ''}'),
                          trailing: StatusChip(o.status),
                          onTap: () {
                            if (wide) {
                              setState(() => _selectedId = o.id);
                            } else {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => Scaffold(
                                    appBar: AppBar(
                                        title: Text('Order ${o.displayNo}')),
                                    body: OrderDetail(orderId: o.id),
                                  ),
                                ),
                              );
                            }
                          },
                        );
                      },
                    ),
            ),
          ],
        );

        if (!wide) return listPane;
        return Row(
          children: [
            SizedBox(width: 520, child: listPane),
            const VerticalDivider(width: 1),
            Expanded(
              child: selected == null
                  ? const Center(child: Text('Select an order'))
                  // Key on status so the detail reloads when the order changes.
                  : OrderDetail(
                      key: ValueKey(
                          '${selected.id}-${selected.status.value}-${selected.paymentStatus}'),
                      orderId: selected.id,
                    ),
            ),
          ],
        );
      },
    );
  }
}

class OrderDetail extends StatefulWidget {
  final String orderId;
  const OrderDetail({super.key, required this.orderId});

  @override
  State<OrderDetail> createState() => _OrderDetailState();
}

class _OrderDetailState extends State<OrderDetail> {
  late Future<Order> _future = _load();
  bool _busy = false;

  Future<Order> _load() async {
    final row = await supa
        .from('orders')
        .select('*, order_items(*)')
        .eq('id', widget.orderId)
        .single();
    return Order.fromJson(row);
  }

  Future<void> _update(Map<String, dynamic> values, String done) async {
    setState(() => _busy = true);
    try {
      await supa.from('orders').update(values).eq('id', widget.orderId);
      if (mounted) {
        showOk(context, done);
        setState(() => _future = _load());
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setStatus(OrderStatus s) =>
      _update({'status': s.value}, 'Order marked "${s.label}"');

  Future<void> _cancel(Order o) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Cancel order ${o.displayNo}?'),
        content: Text(o.isPaid
            ? 'This order was paid online. Refund ${rupees(o.total)} from the Razorpay dashboard after cancelling.'
            : 'The customer will see the order as cancelled.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Keep')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Cancel order')),
        ],
      ),
    );
    if (ok == true) await _setStatus(OrderStatus.cancelled);
  }

  /// The next step(s) the owner can take from the current status.
  List<Widget> _actions(Order o) {
    if (_busy) return [const CircularProgressIndicator()];
    final next = <(String, OrderStatus)>[
      if (o.status == OrderStatus.placed)
        ('Confirm order', OrderStatus.confirmed),
      if (o.status == OrderStatus.confirmed)
        ('Mark packed', OrderStatus.packed),
      if (o.status == OrderStatus.packed && o.isDelivery)
        ('Out for delivery', OrderStatus.outForDelivery),
      if (o.status == OrderStatus.packed && !o.isDelivery)
        ('Ready for pickup', OrderStatus.readyForPickup),
      if (o.status == OrderStatus.outForDelivery)
        ('Delivered', OrderStatus.completed),
      if (o.status == OrderStatus.readyForPickup)
        ('Picked up', OrderStatus.completed),
    ];
    return [
      for (final (label, s) in next)
        FilledButton(onPressed: () => _setStatus(s), child: Text(label)),
      if (o.paymentMethod == 'cod' &&
          !o.isPaid &&
          o.status != OrderStatus.cancelled)
        OutlinedButton.icon(
          onPressed: () =>
              _update({'payment_status': 'paid'}, 'Payment marked as received'),
          icon: const Icon(Icons.payments_outlined),
          label: const Text('Payment received'),
        ),
      if (o.status != OrderStatus.completed &&
          o.status != OrderStatus.cancelled)
        TextButton(
            onPressed: () => _cancel(o), child: const Text('Cancel order')),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return FutureBuilder<Order>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(child: Text(friendlyError(snap.error!)));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final o = snap.data!;
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Row(
              children: [
                Text('Order ${o.displayNo}', style: t.headlineSmall),
                const SizedBox(width: 12),
                StatusChip(o.status),
              ],
            ),
            Text(formatDateTime(o.createdAt)),
            const SizedBox(height: 16),
            Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: _actions(o)),
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(o.isDelivery ? 'Home delivery' : 'Store pickup',
                        style: t.titleMedium),
                    const SizedBox(height: 6),
                    SelectableText(
                        '${o.customerName ?? ''}  ${o.customerPhone ?? ''}'),
                    if (o.address != null) SelectableText(o.address!.oneLine),
                    if (o.notes != null) ...[
                      const SizedBox(height: 8),
                      Text('Note: ${o.notes}',
                          style: const TextStyle(fontStyle: FontStyle.italic)),
                    ],
                    const SizedBox(height: 8),
                    Text(
                        'Payment: ${o.paymentMethod == 'online' ? 'Online (Razorpay)' : 'Cash/UPI on delivery'} · '
                        '${o.paymentStatus.toUpperCase()}'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Column(
                children: [
                  for (final l in o.lines)
                    ListTile(
                      dense: true,
                      title: Text(l.name),
                      subtitle: Text([
                        if (l.unit != null) l.unit!,
                        '${formatQty(l.qty)} × ${rupees(l.price)}'
                      ].join(' · ')),
                      trailing: Text(rupees(l.lineTotal)),
                    ),
                  const Divider(height: 1),
                  ListTile(
                      dense: true,
                      title: const Text('Item total'),
                      trailing: Text(rupees(o.subtotal))),
                  if (o.isDelivery)
                    ListTile(
                        dense: true,
                        title: const Text('Delivery fee'),
                        trailing: Text(rupees(o.deliveryFee))),
                  ListTile(
                    title: const Text('Total',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    trailing: Text(rupees(o.total),
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
