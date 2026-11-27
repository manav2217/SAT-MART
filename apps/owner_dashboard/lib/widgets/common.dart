import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';

class StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final VoidCallback? onTap;
  final Color? color;
  const StatCard(
      {super.key,
      required this.label,
      required this.value,
      required this.icon,
      this.onTap,
      this.color});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = color ?? Theme.of(context).colorScheme.primary;
    return SizedBox(
      width: 220,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                CircleAvatar(
                    backgroundColor: c.withValues(alpha: 0.12),
                    child: Icon(icon, color: c)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(value,
                          style: t.titleLarge
                              ?.copyWith(fontWeight: FontWeight.bold)),
                      Text(label, style: t.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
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
      OrderStatus.placed => Colors.orange.shade800,
      OrderStatus.cancelled => scheme.error,
      OrderStatus.completed => scheme.outline,
      OrderStatus.pendingPayment => scheme.tertiary,
      _ => scheme.primary,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
          border: Border.all(color: color),
          borderRadius: BorderRadius.circular(12)),
      child: Text(status == OrderStatus.placed ? 'New' : status.label,
          style: TextStyle(color: color, fontSize: 12)),
    );
  }
}

void showError(BuildContext context, Object e) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(friendlyError(e)),
    backgroundColor: Theme.of(context).colorScheme.error,
  ));
}

void showOk(BuildContext context, String msg) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
}
