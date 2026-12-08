import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';

import '../push.dart';
import '../widgets/notifications_button.dart';

import 'banners_screen.dart';
import 'categories_screen.dart';
import 'delivery_screen.dart';
import 'items_screen.dart';
import 'orders_screen.dart';
import 'overview_screen.dart';
import 'settings_screen.dart';
import 'staff_screen.dart';
import 'sync_screen.dart';

enum _Section {
  overview(Icons.dashboard_outlined, 'Overview'),
  orders(Icons.receipt_long_outlined, 'Orders'),
  items(Icons.inventory_2_outlined, 'Items'),
  categories(Icons.category_outlined, 'Categories'),
  banners(Icons.view_carousel_outlined, 'Banners'),
  staff(Icons.badge_outlined, 'Staff'),
  sync(Icons.sync, 'Sync'),
  settings(Icons.settings_outlined, 'Settings'),
  deliveries(Icons.delivery_dining_outlined, 'Deliveries');

  const _Section(this.icon, this.label);
  final IconData icon;
  final String label;
}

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

  /// Admins see every page; delivery staff only their deliveries.
  late final List<_Section> _sections = widget.profile.isAdmin
      ? const [
          _Section.overview,
          _Section.orders,
          _Section.items,
          _Section.categories,
          _Section.banners,
          _Section.staff,
          _Section.sync,
          _Section.settings,
        ]
      : const [_Section.deliveries];

  @override
  void initState() {
    super.initState();
    _push.addListener(_onPushChanged);
    _push.onOpenOrder = (orderId) {
      if (!mounted) return;
      if (!widget.profile.isAdmin)
        return; // the Deliveries page already lists it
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
    if (!widget.profile.isAdmin)
      return; // order badge and staff alerts are admin-only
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

  Widget _page() => switch (_sections[_index]) {
        _Section.overview => OverviewScreen(
            onOpenOrders: () =>
                setState(() => _index = _sections.indexOf(_Section.orders))),
        _Section.orders => const OrdersScreen(),
        _Section.items => const ItemsScreen(),
        _Section.categories => const CategoriesScreen(),
        _Section.banners => const BannersScreen(),
        _Section.staff => StaffScreen(me: widget.profile),
        _Section.sync => const SyncScreen(),
        _Section.settings => const SettingsScreen(),
        _Section.deliveries => const DeliveryScreen(),
      };

  Widget _icon(int i) {
    final icon = Icon(_sections[i].icon);
    if (_sections[i] == _Section.orders && _newOrders > 0) {
      return Badge(label: Text('$_newOrders'), child: icon);
    }
    return icon;
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 900;
    final extended = width >= 1200;
    final title = Text(_sections[_index].label);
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
            child: Text(
                '${widget.profile.fullName ?? widget.profile.email ?? ''} · ${widget.profile.roleLabel}')),
        const PopupMenuItem(value: 'password', child: Text('Change password')),
        const PopupMenuItem(value: 'out', child: Text('Sign out')),
      ],
      onSelected: (v) {
        if (v == 'password') changeMyPassword(context);
        if (v == 'out') {
          // Stop sending this account's order alerts to this browser.
          _push.disable().whenComplete(() => supa.auth.signOut());
        }
      },
    );

    // A single page (delivery staff): no menu needed.
    if (_sections.length == 1) {
      return Scaffold(
        appBar: AppBar(
          title: Row(children: [
            Image.asset(SatBrand.logoMark, width: 32, height: 32),
            const SizedBox(width: 10),
            title,
          ]),
          actions: [
            NotificationsButton(push: _push),
            account,
            const SizedBox(width: 8)
          ],
        ),
        body: _page(),
      );
    }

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
                  icon: _icon(i), label: Text(_sections[i].label)),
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
                    icon: _icon(i), label: Text(_sections[i].label)),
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
