import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import '../store.dart';
import '../widgets/status_views.dart';
import '../services/order_service.dart';
import 'login_screen.dart';
import 'order_detail_screen.dart';

class OrdersScreen extends StatelessWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My orders')),
      body: StreamBuilder(
        stream: supa.auth.onAuthStateChange,
        builder: (context, _) {
          if (supa.auth.currentUser == null) {
            return Center(
              child: FilledButton(
                onPressed: () => LoginScreen.ensureSignedIn(context),
                child: const Text('Sign in to see your orders'),
              ),
            );
          }
          return const _OrderList();
        },
      ),
    );
  }
}

class _OrderList extends StatefulWidget {
  const _OrderList();

  @override
  State<_OrderList> createState() => _OrderListState();
}

class _OrderListState extends State<_OrderList> {
  // Live stream: status changes from the store show up without refreshing.
  var _stream = OrderService.myOrders();
  int? _seenVersion;
  bool _hadError = false;

  @override
  Widget build(BuildContext context) {
    // Back online after an error: reconnect the live feed by itself.
    final version = context.watch<StoreState>().catalogVersion;
    if (_seenVersion != null && version != _seenVersion && _hadError) {
      _hadError = false;
      _stream = OrderService.myOrders();
    }
    _seenVersion = version;
    return StreamBuilder<List<Order>>(
      stream: _stream,
      builder: (context, snap) {
        if (snap.hasError) {
          _hadError = true;
          WidgetsBinding.instance.addPostFrameCallback(
              (_) => reportIfOffline(context, snap.error!));
          return ErrorRetry(
            error: snap.error!,
            onRetry: () => setState(() => _stream = OrderService.myOrders()),
          );
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final orders = snap.data!;
        if (orders.isEmpty) return const Center(child: Text('No orders yet'));
        return RefreshIndicator(
          // Reconnects the live feed (e.g. after the phone was offline).
          onRefresh: () async =>
              setState(() => _stream = OrderService.myOrders()),
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: orders.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final o = orders[i];
              return ListTile(
                title: Text('Order ${o.displayNo} · ${rupees(o.total)}'),
                subtitle: Text(
                    '${formatDateTime(o.createdAt)}\n${o.isDelivery ? 'Delivery' : 'Pickup'} · ${o.paymentLabel}'),
                isThreeLine: true,
                trailing: StatusChip(o.status),
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => OrderDetailScreen(orderId: o.id))),
              );
            },
          ),
        );
      },
    );
  }
}

class StatusChip extends StatelessWidget {
  final OrderStatus status;
  const StatusChip(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = switch (status) {
      OrderStatus.cancelled => scheme.error,
      OrderStatus.completed => scheme.outline,
      OrderStatus.pendingPayment => scheme.tertiary,
      _ => scheme.primary,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(status.label, style: TextStyle(color: color, fontSize: 12)),
    );
  }
}
