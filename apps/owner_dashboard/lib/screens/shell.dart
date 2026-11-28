import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';

import '../push.dart';
import '../widgets/notifications_button.dart';

import 'categories_screen.dart';
import 'items_screen.dart';
import 'orders_screen.dart';
import 'overview_screen.dart';
import 'settings_screen.dart';
import 'sync_screen.dart';

class DashboardShell extends StatefulWidget {
  final Profile profile;
  const DashboardShell({super.key, required this.profile});

  @override
  State<DashboardShell> createState() => _DashboardShellState();
}

class _DashboardShellState extends State<DashboardShell> {
  int _index = 0;
  int _newOrders = 0;
  int? _lastNotificationId;
  StreamSubscription<List<Map<String, dynamic>>>? _notifSub;
  StreamSubscription<List<Map<String, dynamic>>>? _sub;
  final _push = DashboardPush();

  void _onPushChanged() {
    if (mounted) setState(() {});
  }

  static const _sections = [
    (Icons.dashboard_outlined, 'Overview'),
    (Icons.receipt_long_outlined, 'Orders'),
    (Icons.inventory_2_outlined, 'Items'),
    (Icons.category_outlined, 'Categories'),
    (Icons.sync, 'Sync'),
    (Icons.settings_outlined, 'Settings'),
  ];

  @override
  void initState() {
    super.initState();
    _push.addListener(_onPushChanged);
    _push.onOpenOrder = (orderId) {
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => Scaffold(
            appBar: AppBar(title: const Text('Order')),
            body: OrderDetail(orderId: orderId),
          ),
        ),
      );
    };
    _push.init();
    // Live count of new (unconfirmed) orders for the Orders badge.
    // Filter client-side: a server-side status filter would never drop an
    // order whose status changes away from "placed".
    _sub = supa
        .from('orders')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .limit(200)
        .listen((all) {
          final count = all.where((r) => r['status'] == 'placed').length;
          if (mounted) setState(() => _newOrders = count);
        },
            onError: (Object e) => logError(e, null,
                'orders badge stream')); // offline: keep the last count

    // In-page bar for new notifications. Uses the notification list (written at
    // commit with the final total), not the raw order row, which is created
    // before its total is filled in and would show Rs 0.
    _notifSub = supa
        .from('staff_notifications')
        .stream(primaryKey: ['id'])
        .order('id', ascending: false)
        .limit(20)
        .listen((rows) {
          final maxId = rows.isEmpty ? 0 : (rows.first['id'] as num).toInt();
          final seen = _lastNotificationId;
          _lastNotificationId = maxId;
          if (seen == null || !mounted) {
            return; // first load: don't announce old ones
          }
          final fresh =
              rows.where((r) => (r['id'] as num).toInt() > seen).toList();
          if (fresh.isEmpty) return;
          final n = fresh.first;
          final orderId = n['order_id'] as String?;
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            duration: const Duration(seconds: 8),
            content:
                Text([n['title'], n['body']].whereType<String>().join(' · ')),
            action: orderId == null
                ? null
                : SnackBarAction(
                    label: 'View',
                    onPressed: () => _push.onOpenOrder?.call(orderId)),
          ));
        }, onError: (Object e) => logError(e, null, 'notifications stream'));
  }

  @override
  void dispose() {
    _sub?.cancel();
    _notifSub?.cancel();
    _push.removeListener(_onPushChanged);
    _push.dispose();
    super.dispose();
  }

  Widget _page() => switch (_index) {
        0 => OverviewScreen(onOpenOrders: () => setState(() => _index = 1)),
        1 => const OrdersScreen(),
        2 => const ItemsScreen(),
        3 => const CategoriesScreen(),
        4 => const SyncScreen(),
        _ => const SettingsScreen(),
      };

  Widget _icon(int i) {
    final icon = Icon(_sections[i].$1);
    if (i == 1 && _newOrders > 0) {
      return Badge(label: Text('$_newOrders'), child: icon);
    }
    return icon;
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 900;
    final extended = width >= 1200;
    final title = Text(_sections[_index].$2);
    final who = widget.profile.fullName ?? widget.profile.email ?? '';
    final account = PopupMenuButton<String>(
      tooltip: 'Account',
      icon: CircleAvatar(
        radius: 16,
        backgroundColor: SatColors.mint,
        child: Text(
          who.isEmpty ? '?' : who.characters.first.toUpperCase(),
          style: const TextStyle(
              fontWeight: FontWeight.w700, color: SatColors.evergreen),
        ),
      ),
      itemBuilder: (_) => [
        PopupMenuItem(
            enabled: false,
            child: Text(widget.profile.fullName ?? widget.profile.email ?? '')),
        const PopupMenuItem(value: 'out', child: Text('Sign out')),
      ],
      onSelected: (v) {
        if (v == 'out') {
          // Stop sending this account's order alerts to this browser.
          _push.disable().whenComplete(() => supa.auth.signOut());
        }
      },
    );

    if (!wide) {
      return Scaffold(
        appBar: AppBar(
            title: title, actions: [NotificationsButton(push: _push), account]),
        drawer: NavigationDrawer(
          selectedIndex: _index,
          onDestinationSelected: (i) {
            setState(() => _index = i);
            Navigator.pop(context);
          },
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 24, 28, 16),
              child: Image.asset(SatBrand.wordmarkHorizontal,
                  height: 36,
                  alignment: Alignment.centerLeft,
                  semanticLabel: AppConfig.storeName),
            ),
            for (var i = 0; i < _sections.length; i++)
              NavigationDrawerDestination(
                  icon: _icon(i), label: Text(_sections[i].$2)),
          ],
        ),
        body: _page(),
      );
    }

    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            extended: extended,
            minExtendedWidth: 220,
            selectedIndex: _index,
            onDestinationSelected: (i) => setState(() => _index = i),
            leading: Padding(
              padding: const EdgeInsets.fromLTRB(8, 20, 8, 20),
              child: extended
                  ? Image.asset(SatBrand.wordmarkHorizontal,
                      height: 40, semanticLabel: AppConfig.storeName)
                  : Image.asset(SatBrand.logoMark,
                      width: 44,
                      height: 44,
                      semanticLabel: AppConfig.storeName),
            ),
            destinations: [
              for (var i = 0; i < _sections.length; i++)
                NavigationRailDestination(
                    icon: _icon(i), label: Text(_sections[i].$2)),
            ],
          ),
          const VerticalDivider(width: 1, color: SatColors.line),
          Expanded(
            child: Scaffold(
              appBar: AppBar(title: title, actions: [
                NotificationsButton(push: _push),
                account,
                const SizedBox(width: 8)
              ]),
              body: _page(),
            ),
          ),
        ],
      ),
    );
  }
}
