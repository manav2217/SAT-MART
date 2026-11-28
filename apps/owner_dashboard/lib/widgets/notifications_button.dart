import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';

import '../push.dart';
import '../screens/orders_screen.dart';

class StaffNotification {
  final int id;
  final DateTime createdAt;
  final String kind;
  final String? orderId;
  final String title;
  final String? body;
  final bool read;

  StaffNotification.fromJson(Map<String, dynamic> j)
      : id = (j['id'] as num).toInt(),
        createdAt = toDate(j['created_at']) ?? DateTime.now(),
        kind = j['kind'] as String,
        orderId = j['order_id'] as String?,
        title = j['title'] as String,
        body = j['body'] as String?,
        read = j['read_at'] != null;
}

/// Bell in the dashboard's top bar: unread badge + panel with recent
/// notifications and the browser "order alerts" switch.
class NotificationsButton extends StatefulWidget {
  final DashboardPush push;
  const NotificationsButton({super.key, required this.push});

  @override
  State<NotificationsButton> createState() => _NotificationsButtonState();
}

class _NotificationsButtonState extends State<NotificationsButton> {
  List<StaffNotification> _items = [];
  StreamSubscription<List<Map<String, dynamic>>>? _sub;

  int get _unread => _items.where((n) => !n.read).length;

  @override
  void initState() {
    super.initState();
    _sub = supa
        .from('staff_notifications')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .limit(50)
        .listen((rows) {
          if (mounted) {
            setState(
                () => _items = rows.map(StaffNotification.fromJson).toList());
          }
        }, onError: (Object e) => logError(e, null, 'notifications'));
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _markRead(Iterable<int> ids) async {
    final list = ids.toList();
    if (list.isEmpty) return;
    try {
      await supa.from('staff_notifications').update({
        'read_at': DateTime.now().toUtc().toIso8601String()
      }).inFilter('id', list);
    } catch (e) {
      logError(e, null, 'mark notifications read');
    }
  }

  void _open() {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black12,
      builder: (ctx) => Align(
        alignment: Alignment.topRight,
        child: Padding(
          padding: const EdgeInsets.only(top: 56, right: 8, left: 8),
          child: _NotificationsPanel(
            parent: this,
            onOpenOrder: (orderId) {
              Navigator.pop(ctx);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => Scaffold(
                    appBar: AppBar(title: const Text('Order')),
                    body: OrderDetail(orderId: orderId),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final unread = _unread;
    return IconButton(
      tooltip: 'Notifications',
      onPressed: _open,
      icon: Badge(
        isLabelVisible: unread > 0,
        label: Text(unread > 99 ? '99+' : '$unread'),
        child:
            Icon(unread > 0 ? Icons.notifications : Icons.notifications_none),
      ),
    );
  }
}

class _NotificationsPanel extends StatefulWidget {
  final _NotificationsButtonState parent;
  final ValueChanged<String> onOpenOrder;
  const _NotificationsPanel({required this.parent, required this.onOpenOrder});

  @override
  State<_NotificationsPanel> createState() => _NotificationsPanelState();
}

class _NotificationsPanelState extends State<_NotificationsPanel> {
  StreamSubscription<List<Map<String, dynamic>>>? _sub;

  DashboardPush get _push => widget.parent.widget.push;

  @override
  void initState() {
    super.initState();
    // Keep the open panel in sync with new notifications / read changes.
    _sub = supa
        .from('staff_notifications')
        .stream(primaryKey: ['id'])
        .limit(1)
        .listen((_) {
          if (mounted) setState(() {});
        }, onError: (Object e) => logError(e, null, 'notifications'));
    _push.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _sub?.cancel();
    _push.removeListener(_refresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final items = widget.parent._items;
    final unreadIds = items.where((n) => !n.read).map((n) => n.id);

    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 400,
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
              child: Row(
                children: [
                  Text('Notifications', style: t.titleMedium),
                  const Spacer(),
                  TextButton(
                    onPressed: unreadIds.isEmpty
                        ? null
                        : () => widget.parent._markRead(unreadIds),
                    child: const Text('Mark all read'),
                  ),
                ],
              ),
            ),
            if (_push.available) _alertsSwitch(scheme),
            const Divider(height: 1),
            Flexible(
              child: items.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(32),
                      child: Text(
                          'No notifications yet.\nNew orders will appear here.',
                          textAlign: TextAlign.center),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final n = items[i];
                        return ListTile(
                          tileColor: n.read
                              ? null
                              : scheme.primaryContainer.withValues(alpha: 0.35),
                          leading: Icon(
                            n.kind == 'cancelled'
                                ? Icons.cancel_outlined
                                : Icons.shopping_bag_outlined,
                            color: n.kind == 'cancelled'
                                ? scheme.error
                                : scheme.primary,
                          ),
                          title: Text(n.title,
                              style: TextStyle(
                                  fontWeight: n.read
                                      ? FontWeight.normal
                                      : FontWeight.bold)),
                          subtitle: Text([
                            if (n.body != null) n.body!,
                            formatDateTime(n.createdAt)
                          ].join('\n')),
                          isThreeLine: n.body != null,
                          onTap: () {
                            if (!n.read) widget.parent._markRead([n.id]);
                            if (n.orderId != null) {
                              widget.onOpenOrder(n.orderId!);
                            }
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _alertsSwitch(ColorScheme scheme) {
    final p = _push;
    final subtitle = p.blocked
        ? 'Blocked by the browser. Allow notifications for this site in the address bar, then reload.'
        : p.enabled
            ? 'You get a pop-up for new orders, even when this tab is closed.'
            : 'Get a pop-up for new orders, even when this tab is closed.';
    return SwitchListTile(
      dense: true,
      secondary: Icon(p.enabled
          ? Icons.notifications_active
          : Icons.notifications_off_outlined),
      title: const Text('Browser alerts on this device'),
      subtitle: Text(subtitle),
      value: p.enabled,
      onChanged:
          p.busy || p.blocked ? null : (on) => on ? p.enable() : p.disable(),
    );
  }
}
