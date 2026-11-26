import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';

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
  final Set<String> _seenNew = {};
  bool _firstEvent = true;
  StreamSubscription<List<Map<String, dynamic>>>? _sub;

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
    // Live count of new (unconfirmed) orders + a popup when one arrives.
    // Filter client-side: a server-side status filter would never drop an
    // order whose status changes away from "placed".
    _sub = supa
        .from('orders')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .limit(200)
        .listen((all) {
      final rows = all.where((r) => r['status'] == 'placed').toList();
      final ids = rows.map((r) => r['id'] as String).toSet();
      final fresh = ids.difference(_seenNew);
      if (!_firstEvent && fresh.isNotEmpty && mounted) {
        final o = Order.fromJson(rows.firstWhere((r) => fresh.contains(r['id'])));
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          duration: const Duration(seconds: 8),
          content: Text('New order ${o.displayNo} · ${rupees(o.total)} · ${o.customerName ?? ''}'),
          action: SnackBarAction(label: 'View', onPressed: () => setState(() => _index = 1)),
        ));
      }
      _firstEvent = false;
      _seenNew
        ..clear()
        ..addAll(ids);
      if (mounted) setState(() => _newOrders = ids.length);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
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
    if (i == 1 && _newOrders > 0) return Badge(label: Text('$_newOrders'), child: icon);
    return icon;
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final title = Text('${AppConfig.storeName} · ${_sections[_index].$2}');
    final account = PopupMenuButton<String>(
      icon: const Icon(Icons.account_circle_outlined),
      itemBuilder: (_) => [
        PopupMenuItem(enabled: false, child: Text(widget.profile.fullName ?? widget.profile.email ?? '')),
        const PopupMenuItem(value: 'out', child: Text('Sign out')),
      ],
      onSelected: (v) {
        if (v == 'out') supa.auth.signOut();
      },
    );

    if (!wide) {
      return Scaffold(
        appBar: AppBar(title: title, actions: [account]),
        drawer: NavigationDrawer(
          selectedIndex: _index,
          onDestinationSelected: (i) {
            setState(() => _index = i);
            Navigator.pop(context);
          },
          children: [
            const SizedBox(height: 16),
            for (var i = 0; i < _sections.length; i++)
              NavigationDrawerDestination(icon: _icon(i), label: Text(_sections[i].$2)),
          ],
        ),
        body: _page(),
      );
    }

    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            extended: MediaQuery.sizeOf(context).width >= 1200,
            selectedIndex: _index,
            onDestinationSelected: (i) => setState(() => _index = i),
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Icon(Icons.storefront, color: Theme.of(context).colorScheme.primary, size: 32),
            ),
            destinations: [
              for (var i = 0; i < _sections.length; i++)
                NavigationRailDestination(icon: _icon(i), label: Text(_sections[i].$2)),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: Scaffold(
              appBar: AppBar(title: title, actions: [account, const SizedBox(width: 8)]),
              body: _page(),
            ),
          ),
        ],
      ),
    );
  }
}
