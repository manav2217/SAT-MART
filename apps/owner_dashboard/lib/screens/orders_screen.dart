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
  late Stream<List<Order>> _stream = _open();

  Stream<List<Order>> _open() => supa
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
          return ErrorState(
              error: snap.error!,
              where: 'orders stream',
              onRetry: () => setState(() => _stream = _open()));
        }
        if (!snap.hasData) return loadingView;
        final all = snap.data!;
        final list = all.where(_filter.matches).toList();
        final selected = all.where((o) => o.id == _selectedId).firstOrNull;

        final listPane = Column(
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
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
            Expanded(
              child: list.isEmpty
                  ? EmptyState(
                      icon: Icons.receipt_long_outlined,
                      title: 'No orders here',
                      message: _filter == _Filter.newOrders
                          ? 'New orders from the app will appear here instantly.'
                          : null)
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, i) {
                        final o = list[i];
                        return _OrderCard(
                          order: o,
                          selected: o.id == _selectedId,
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
            SizedBox(width: 480, child: listPane),
            const VerticalDivider(width: 1, color: SatColors.line),
            Expanded(
              child: selected == null
                  ? const EmptyState(
                      icon: Icons.touch_app_outlined,
                      title: 'Select an order',
                      message: 'Order details and next steps show here.')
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
            ? 'This order was paid online (${rupees(o.total)}). The customer will be asked to visit the store to get the money back.'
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
            style:
                TextButton.styleFrom(foregroundColor: const Color(0xFFB91C1C)),
            onPressed: () => _cancel(o),
            child: const Text('Cancel order')),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Order>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) {
          return ErrorState(
              error: snap.error!,
              where: 'order detail',
              onRetry: () => setState(() => _future = _load()));
        }
        if (!snap.hasData) return loadingView;
        final o = snap.data!;
        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Order ${o.displayNo}',
                    style: const TextStyle(
                        fontFamily: SatFonts.display,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: SatColors.ink)),
                StatusChip(o.status),
              ],
            ),
            const SizedBox(height: 4),
            Text(formatDateTime(o.createdAt),
                style: const TextStyle(color: SatColors.muted)),
            const SizedBox(height: 16),
            Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: _actions(o)),
            const SizedBox(height: 20),
            SectionCard(
              title: o.isDelivery ? 'Home delivery' : 'Store pickup',
              trailing: Icon(
                  o.isDelivery
                      ? Icons.delivery_dining_outlined
                      : Icons.storefront_outlined,
                  color: SatColors.teal),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(o.customerName ?? 'Customer',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 15)),
                  if (o.customerPhone != null)
                    SelectableText(o.customerPhone!,
                        style: const TextStyle(color: SatColors.muted)),
                  if (o.address != null) ...[
                    const SizedBox(height: 6),
                    SelectableText(o.address!.oneLine),
                  ],
                  if (o.notes != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                          color: SatColors.mint,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: SatColors.mintBorder)),
                      child: Text('Note: ${o.notes}'),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                          child: Text(o.paymentMethod == 'online'
                              ? 'Online payment (Razorpay)'
                              : o.paymentLabel)),
                      _paymentPill(o.paymentStatus),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SectionCard(
              title: 'Items (${o.lines.length})',
              child: Column(
                children: [
                  for (final l in o.lines)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(l.name,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600)),
                                Text(
                                    [
                                      if (l.unit != null) l.unit!,
                                      '${formatQty(l.qty)} × ${rupees(l.price)}'
                                    ].join(' · '),
                                    style: const TextStyle(
                                        fontSize: 13, color: SatColors.muted)),
                              ],
                            ),
                          ),
                          Text(rupees(l.lineTotal),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  const Divider(height: 24),
                  _billRow('Item total', rupees(o.subtotal)),
                  if (o.isDelivery)
                    _billRow('Delivery fee',
                        o.deliveryFee == 0 ? 'FREE' : rupees(o.deliveryFee)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Expanded(
                          child: Text('Total',
                              style: TextStyle(
                                  fontFamily: SatFonts.display,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700))),
                      Text(rupees(o.total), style: SatText.priceHero),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _billRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Expanded(
                child: Text(label,
                    style: const TextStyle(color: SatColors.muted))),
            Text(value),
          ],
        ),
      );

  Widget _paymentPill(String status) => switch (status) {
        'paid' => const Pill.ok('Paid'),
        'failed' => const Pill.bad('Payment failed'),
        'refunded' => const Pill.muted('Refunded'),
        _ => const Pill.warn('Not paid yet'),
      };
}

/// One order in the list, styled like the customer app's order cards.
class _OrderCard extends StatelessWidget {
  final Order order;
  final bool selected;
  final VoidCallback onTap;
  const _OrderCard(
      {required this.order, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final o = order;
    return Card(
      color: selected ? SatColors.mint : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
            color: selected ? SatColors.evergreen : SatColors.line,
            width: selected ? 1.5 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(o.displayNo,
                      style: const TextStyle(
                          fontFamily: SatFonts.display,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: SatColors.ink)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('· ${formatDateTime(o.createdAt)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 13, color: SatColors.muted)),
                  ),
                  StatusChip(o.status),
                ],
              ),
              const SizedBox(height: 6),
              Text(o.customerName ?? 'Customer',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Row(
                children: [
                  Icon(
                      o.isDelivery
                          ? Icons.delivery_dining_outlined
                          : Icons.storefront_outlined,
                      size: 16,
                      color: SatColors.muted),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                        '${o.isDelivery ? 'Delivery' : 'Pickup'} · ${o.paymentLabel}${o.isPaid ? ' · Paid' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 13, color: SatColors.muted)),
                  ),
                  Text(rupees(o.total),
                      style: SatText.price.copyWith(fontSize: 18)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
