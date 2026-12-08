import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';

import '../widgets/common.dart';

/// What a delivery person sees: home-delivery orders to take out, on the way,
/// and delivered in the last 24 hours. The database only sends these orders
/// to delivery accounts; actions go through delivery_update_order().
class DeliveryScreen extends StatefulWidget {
  const DeliveryScreen({super.key});

  @override
  State<DeliveryScreen> createState() => _DeliveryScreenState();
}

class _DeliveryScreenState extends State<DeliveryScreen> {
  late Stream<List<Order>> _stream = _open();
  final Set<String> _busy = {};

  Stream<List<Order>> _open() => supa
      .from('orders')
      .stream(primaryKey: ['id'])
      .order('created_at', ascending: true)
      .limit(200)
      .map((rows) =>
          rows.map(Order.fromJson).where((o) => o.isDelivery).toList());

  Future<void> _act(Order o, String action, String done) async {
    setState(() => _busy.add(o.id));
    try {
      await supa.rpc('delivery_update_order',
          params: {'p_order_id': o.id, 'p_action': action});
      if (mounted) showOk(context, done);
    } catch (e) {
      if (mounted) showError(context, e, where: 'delivery $action');
    } finally {
      if (mounted) setState(() => _busy.remove(o.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Order>>(
      stream: _stream,
      builder: (context, snap) {
        if (snap.hasError) {
          return ErrorState(
              error: snap.error!,
              where: 'delivery orders',
              onRetry: () => setState(() => _stream = _open()));
        }
        if (!snap.hasData) return loadingView;
        final all = snap.data!;
        final ready = all.where((o) => o.status == OrderStatus.packed).toList();
        final onTheWay =
            all.where((o) => o.status == OrderStatus.outForDelivery).toList();
        final done = all
            .where((o) => o.status == OrderStatus.completed)
            .toList()
            .reversed
            .toList();

        if (all.isEmpty) {
          return const EmptyState(
            icon: Icons.delivery_dining_outlined,
            title: 'Nothing to deliver right now',
            message: 'Orders appear here as soon as the shop packs them.',
          );
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _section(
                'Ready to deliver',
                ready,
                (o) => [
                      FilledButton.icon(
                        onPressed: () => _act(o, 'out_for_delivery',
                            'Order ${o.displayNo} is on the way'),
                        icon: const Icon(Icons.delivery_dining),
                        label: const Text('Start delivery'),
                      ),
                    ]),
            _section(
                'On the way',
                onTheWay,
                (o) => [
                      if (o.paymentMethod == 'cod' && !o.isPaid)
                        OutlinedButton.icon(
                          onPressed: () => _act(o, 'cash_received',
                              'Cash received for ${o.displayNo}'),
                          icon: const Icon(Icons.payments_outlined),
                          label: Text('Cash received ${rupees(o.total)}'),
                        ),
                      FilledButton.icon(
                        onPressed: () => _act(
                            o, 'delivered', 'Order ${o.displayNo} delivered'),
                        icon: const Icon(Icons.check_circle_outline),
                        label: const Text('Delivered'),
                      ),
                    ]),
            _section(
                'Delivered today',
                done,
                (o) => [
                      if (o.paymentMethod == 'cod' && !o.isPaid)
                        OutlinedButton.icon(
                          onPressed: () => _act(o, 'cash_received',
                              'Cash received for ${o.displayNo}'),
                          icon: const Icon(Icons.payments_outlined),
                          label: Text('Cash received ${rupees(o.total)}'),
                        ),
                    ]),
          ],
        );
      },
    );
  }

  Widget _section(
      String title, List<Order> orders, List<Widget> Function(Order) actions) {
    if (orders.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text('$title (${orders.length})', style: sectionTitleStyle),
          ),
          for (final o in orders)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _DeliveryCard(
                order: o,
                busy: _busy.contains(o.id),
                actions: actions(o),
              ),
            ),
        ],
      ),
    );
  }
}

class _DeliveryCard extends StatelessWidget {
  final Order order;
  final bool busy;
  final List<Widget> actions;
  const _DeliveryCard(
      {required this.order, required this.busy, required this.actions});

  @override
  Widget build(BuildContext context) {
    final o = order;
    final a = o.address;
    final cashDue = o.paymentMethod == 'cod' && !o.isPaid;
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(o.displayNo,
                  style: const TextStyle(
                      fontFamily: SatFonts.display,
                      fontSize: 20,
                      fontWeight: FontWeight.w800)),
              const SizedBox(width: 10),
              cashDue
                  ? Pill.warn('Collect ${rupees(o.total)}')
                  : const Pill.ok('Paid'),
              const Spacer(),
              Text(rupees(o.total),
                  style: SatText.price.copyWith(fontSize: 18)),
            ],
          ),
          const SizedBox(height: 8),
          SelectableText(
              a?.recipientName.isNotEmpty == true
                  ? a!.recipientName
                  : (o.customerName ?? 'Customer'),
              style:
                  const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          if ((a?.phone ?? o.customerPhone)?.isNotEmpty == true)
            SelectableText(
                '📞 ${a?.phone.isNotEmpty == true ? a!.phone : o.customerPhone}'),
          if (a != null) ...[
            const SizedBox(height: 4),
            SelectableText(a.oneLine,
                style: const TextStyle(color: SatColors.muted)),
          ],
          if (o.notes != null) ...[
            const SizedBox(height: 6),
            Text('Note: ${o.notes}',
                style: const TextStyle(fontStyle: FontStyle.italic)),
          ],
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 12),
            busy
                ? const SizedBox(
                    height: 40,
                    child: Center(child: CircularProgressIndicator()))
                : Wrap(spacing: 8, runSpacing: 8, children: actions),
          ],
        ],
      ),
    );
  }
}
