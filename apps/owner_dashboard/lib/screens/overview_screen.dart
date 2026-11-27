import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';

import '../widgets/common.dart';

class OverviewScreen extends StatefulWidget {
  final VoidCallback onOpenOrders;
  const OverviewScreen({super.key, required this.onOpenOrders});

  @override
  State<OverviewScreen> createState() => _OverviewScreenState();
}

class _OverviewScreenState extends State<OverviewScreen> {
  late Future<Map<String, dynamic>> _future = _load();

  Future<Map<String, dynamic>> _load() async {
    final res = await supa.rpc('dashboard_stats');
    return Map<String, dynamic>.from(res as Map);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return FutureBuilder<Map<String, dynamic>>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(child: Text(friendlyError(snap.error!)));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final s = snap.data!;
        final days = (s['last_7_days'] as List? ?? []).cast<Map>();
        final top = (s['top_items'] as List? ?? []).cast<Map>();
        final lastSync = s['last_sync'] as Map?;

        return RefreshIndicator(
          onRefresh: () async {
            setState(() => _future = _load());
            await _future;
          },
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  StatCard(
                    label: 'New orders',
                    value: '${s['new_orders']}',
                    icon: Icons.notifications_active_outlined,
                    color: Colors.orange.shade800,
                    onTap: widget.onOpenOrders,
                  ),
                  StatCard(
                    label: 'Open orders',
                    value: '${s['open_orders']}',
                    icon: Icons.local_shipping_outlined,
                    onTap: widget.onOpenOrders,
                  ),
                  StatCard(
                      label: "Today's orders",
                      value: '${s['today_orders']}',
                      icon: Icons.receipt_outlined),
                  StatCard(
                      label: "Today's sales",
                      value: rupees(toDouble(s['today_revenue'])),
                      icon: Icons.currency_rupee),
                  StatCard(
                    label: 'Low stock (≤ 5)',
                    value: '${s['low_stock']}',
                    icon: Icons.warning_amber_outlined,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  StatCard(
                      label: 'Items in app',
                      value: '${s['total_items']}',
                      icon: Icons.inventory_2_outlined),
                  StatCard(
                      label: 'Customers',
                      value: '${s['customers']}',
                      icon: Icons.people_outline),
                ],
              ),
              const SizedBox(height: 24),
              Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  SizedBox(
                    width: 520,
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Sales · last 7 days', style: t.titleMedium),
                            const SizedBox(height: 16),
                            _SalesBars(days),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 420,
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Top items · 30 days', style: t.titleMedium),
                            const SizedBox(height: 8),
                            if (top.isEmpty) const Text('No sales yet'),
                            for (final i in top)
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text('${i['name']}'),
                                subtitle: Text(
                                    'Qty ${formatQty(toDouble(i['qty']))}'),
                                trailing: Text(rupees(toDouble(i['revenue']))),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Card(
                child: ListTile(
                  leading: Icon(
                    lastSync == null
                        ? Icons.sync_disabled
                        : lastSync['status'] == 'error'
                            ? Icons.sync_problem
                            : Icons.cloud_done_outlined,
                  ),
                  title: const Text('Turnover Center sync'),
                  subtitle: Text(lastSync == null
                      ? 'Not connected yet'
                      : 'Last run ${formatDateTime(toDate(lastSync['started_at'])!)} · ${lastSync['status']} · '
                          '${lastSync['items_upserted']} items'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SalesBars extends StatelessWidget {
  final List<Map> days;
  const _SalesBars(this.days);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final maxRev = days.fold<double>(
        0, (m, d) => toDouble(d['revenue']) > m ? toDouble(d['revenue']) : m);
    return SizedBox(
      height: 180,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final d in days)
            Expanded(
              child: Tooltip(
                message:
                    '${d['orders']} orders · ${rupees(toDouble(d['revenue']))}',
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(rupees(toDouble(d['revenue'])),
                          style: const TextStyle(fontSize: 10)),
                      const SizedBox(height: 4),
                      Container(
                        height: maxRev == 0
                            ? 2
                            : 2 + 120 * toDouble(d['revenue']) / maxRev,
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4)),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(formatShortDate(toDate(d['day'])!),
                          style: const TextStyle(fontSize: 11)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
