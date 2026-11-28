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

  void _retry() => setState(() => _future = _load());

  static String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _future,
      builder: (context, snap) {
        if (snap.hasError) {
          return ErrorState(
              error: snap.error!, onRetry: _retry, where: 'overview stats');
        }
        if (!snap.hasData) return loadingView;
        final s = snap.data!;
        final days = (s['last_7_days'] as List? ?? []).cast<Map>();
        final top = (s['top_items'] as List? ?? []).cast<Map>();
        final lastSync = s['last_sync'] as Map?;
        final newOrders = (s['new_orders'] as num?)?.toInt() ?? 0;
        final lowStock = (s['low_stock'] as num?)?.toInt() ?? 0;

        return RefreshIndicator(
          onRefresh: () async {
            _retry();
            await _future;
          },
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(_greeting(),
                  style: const TextStyle(
                      fontFamily: SatFonts.display,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: SatColors.evergreen)),
              const SizedBox(height: 4),
              Text(
                  newOrders == 0
                      ? 'No new orders waiting. Here is how the store is doing.'
                      : '$newOrders new ${newOrders == 1 ? 'order is' : 'orders are'} waiting to be confirmed.',
                  style: const TextStyle(color: SatColors.muted, fontSize: 15)),
              const SizedBox(height: 20),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  StatCard(
                    label: 'New orders',
                    value: '$newOrders',
                    icon: Icons.notifications_active_outlined,
                    color: const Color(0xFFB45309),
                    highlight: newOrders > 0,
                    onTap: widget.onOpenOrders,
                  ),
                  StatCard(
                    label: 'Open orders',
                    value: '${s['open_orders'] ?? 0}',
                    icon: Icons.local_shipping_outlined,
                    onTap: widget.onOpenOrders,
                  ),
                  StatCard(
                      label: "Today's orders",
                      value: '${s['today_orders'] ?? 0}',
                      icon: Icons.receipt_long_outlined),
                  StatCard(
                      label: "Today's sales",
                      value: rupees(toDouble(s['today_revenue'])),
                      icon: Icons.currency_rupee),
                  StatCard(
                    label: 'Low stock (5 or less)',
                    value: '$lowStock',
                    icon: Icons.warning_amber_rounded,
                    color: lowStock > 0 ? const Color(0xFFB91C1C) : null,
                  ),
                  StatCard(
                      label: 'Items in app',
                      value: '${s['total_items'] ?? 0}',
                      icon: Icons.inventory_2_outlined),
                  StatCard(
                      label: 'Customers',
                      value: '${s['customers'] ?? 0}',
                      icon: Icons.people_outline),
                ],
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  SizedBox(
                    width: 560,
                    child: SectionCard(
                      title: 'Sales · last 7 days',
                      child: _SalesBars(days),
                    ),
                  ),
                  SizedBox(
                    width: 420,
                    child: SectionCard(
                      title: 'Top items · 30 days',
                      child: top.isEmpty
                          ? const Padding(
                              padding: EdgeInsets.symmetric(vertical: 24),
                              child: Text('No sales yet',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: SatColors.muted)),
                            )
                          : Column(
                              children: [
                                for (var n = 0; n < top.length; n++)
                                  _TopItemRow(rank: n + 1, row: top[n]),
                              ],
                            ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _SyncCard(lastSync),
            ],
          ),
        );
      },
    );
  }
}

class _TopItemRow extends StatelessWidget {
  final int rank;
  final Map row;
  const _TopItemRow({required this.rank, required this.row});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
                color: SatColors.mint, shape: BoxShape.circle),
            child: Text('$rank',
                style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: SatColors.evergreen)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${row['name']}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                Text('Qty ${formatQty(toDouble(row['qty']))}',
                    style:
                        const TextStyle(fontSize: 12, color: SatColors.muted)),
              ],
            ),
          ),
          Text(rupees(toDouble(row['revenue'])),
              style: SatText.price.copyWith(fontSize: 16)),
        ],
      ),
    );
  }
}

class _SyncCard extends StatelessWidget {
  final Map? lastSync;
  const _SyncCard(this.lastSync);

  @override
  Widget build(BuildContext context) {
    final run = lastSync;
    final started = run == null ? null : toDate(run['started_at']);
    final status = run?['status'];
    final (icon, pill) = switch (status) {
      null => (Icons.sync_disabled, const Pill.muted('Not connected')),
      'ok' => (Icons.cloud_done_outlined, const Pill.ok('Working')),
      'error' => (Icons.sync_problem, const Pill.bad('Last sync failed')),
      _ => (Icons.sync, const Pill.warn('Running')),
    };
    return SectionCard(
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
                color: SatColors.mint, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: SatColors.evergreen),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Turnover Center sync', style: sectionTitleStyle),
                const SizedBox(height: 2),
                Text(
                  run == null
                      ? 'Items, prices and stock will update here once the sync agent runs on the shop PC.'
                      : 'Last run ${started == null ? '' : formatDateTime(started)} · ${run['items_upserted'] ?? 0} items',
                  style: const TextStyle(color: SatColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          pill,
        ],
      ),
    );
  }
}

class _SalesBars extends StatelessWidget {
  final List<Map> days;
  const _SalesBars(this.days);

  @override
  Widget build(BuildContext context) {
    final maxRev = days.fold<double>(
        0, (m, d) => toDouble(d['revenue']) > m ? toDouble(d['revenue']) : m);
    if (days.isEmpty) {
      return const SizedBox(
          height: 180,
          child: Center(
              child: Text('No sales yet',
                  style: TextStyle(color: SatColors.muted))));
    }
    return SizedBox(
      height: 190,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < days.length; i++)
            Expanded(
              child: Tooltip(
                message:
                    '${days[i]['orders']} orders · ${rupees(toDouble(days[i]['revenue']))}',
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      FittedBox(
                        child: Text(rupees(toDouble(days[i]['revenue'])),
                            style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: SatColors.muted)),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        height: maxRev == 0
                            ? 3
                            : 3 + 120 * toDouble(days[i]['revenue']) / maxRev,
                        decoration: BoxDecoration(
                          // Today in brand evergreen, earlier days lighter.
                          color: i == days.length - 1
                              ? SatColors.evergreen
                              : SatColors.teal.withValues(alpha: 0.35),
                          borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(8)),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                          toDate(days[i]['day']) == null
                              ? ''
                              : formatShortDate(toDate(days[i]['day'])!),
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: i == days.length - 1
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: i == days.length - 1
                                  ? SatColors.evergreen
                                  : SatColors.muted)),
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
