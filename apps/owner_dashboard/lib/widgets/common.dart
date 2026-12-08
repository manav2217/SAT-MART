import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';

/// Big number tile on the Overview page.
class StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final VoidCallback? onTap;

  /// Accent for the icon (defaults to brand teal).
  final Color? color;

  /// Mint background to draw attention (e.g. new orders waiting).
  final bool highlight;
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.onTap,
    this.color,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? SatColors.teal;
    return SizedBox(
      width: 220,
      child: Card(
        color: highlight ? SatColors.mint : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
              color: highlight ? SatColors.mintBorder : SatColors.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: c.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: c, size: 22),
                ),
                const SizedBox(height: 14),
                Text(value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontFamily: SatFonts.display,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                        color: SatColors.evergreen)),
                const SizedBox(height: 4),
                Text(label,
                    style: const TextStyle(
                        fontFamily: SatFonts.body,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: SatColors.muted)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Order status pill, same colours as the customer app's "My orders".
/// New (placed) orders are amber so staff notice them.
class StatusChip extends StatelessWidget {
  final OrderStatus status;
  const StatusChip(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      OrderStatus.placed => (const Color(0xFFFEF3C7), const Color(0xFF92400E)),
      OrderStatus.cancelled => (
          const Color(0xFFFEE2E2),
          const Color(0xFFB91C1C)
        ),
      OrderStatus.completed => (const Color(0xFFF2F4F6), SatColors.muted),
      OrderStatus.pendingPayment => (
          const Color(0xFFFFEDD5),
          const Color(0xFF9A5B00)
        ),
      _ => (const Color(0xFFD1FAE5), SatColors.evergreen),
    };
    return Pill(status == OrderStatus.placed ? 'New' : status.label,
        bg: bg, fg: fg);
  }
}

/// Small rounded label, e.g. "Paid", "Low stock".
class Pill extends StatelessWidget {
  final String text;
  final Color bg;
  final Color fg;
  const Pill(this.text, {super.key, required this.bg, required this.fg});

  const Pill.ok(this.text, {super.key})
      : bg = const Color(0xFFD1FAE5),
        fg = SatColors.evergreen;
  const Pill.warn(this.text, {super.key})
      : bg = const Color(0xFFFEF3C7),
        fg = const Color(0xFF92400E);
  const Pill.bad(this.text, {super.key})
      : bg = const Color(0xFFFEE2E2),
        fg = const Color(0xFFB91C1C);
  const Pill.muted(this.text, {super.key})
      : bg = const Color(0xFFF2F4F6),
        fg = SatColors.muted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: ShapeDecoration(color: bg, shape: const StadiumBorder()),
      child: Text(text,
          style: TextStyle(
              fontFamily: SatFonts.body,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: fg)),
    );
  }
}

/// White card with a heading, used to group content on every page.
class SectionCard extends StatelessWidget {
  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsetsGeometry padding;
  const SectionCard({
    super.key,
    this.title,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (title != null) ...[
              Row(
                children: [
                  Expanded(child: Text(title!, style: sectionTitleStyle)),
                  if (trailing != null) trailing!,
                ],
              ),
              const SizedBox(height: 12),
            ],
            child,
          ],
        ),
      ),
    );
  }
}

const sectionTitleStyle = TextStyle(
    fontFamily: SatFonts.display,
    fontSize: 18,
    fontWeight: FontWeight.w700,
    color: SatColors.evergreen);

/// Friendly "nothing here" message with an icon.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  const EmptyState(
      {super.key,
      required this.icon,
      required this.title,
      this.message,
      this.action});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                  color: SatColors.mint, shape: BoxShape.circle),
              child: Icon(icon, size: 34, color: SatColors.evergreen),
            ),
            const SizedBox(height: 16),
            Text(title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontFamily: SatFonts.display,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: SatColors.ink)),
            if (message != null) ...[
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Text(message!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: SatColors.muted)),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

/// Error with a friendly message and a "Try again" button. Technical details
/// are written to the browser console by [friendlyError], never shown here.
class ErrorState extends StatelessWidget {
  final Object error;
  final VoidCallback? onRetry;
  final String? where;
  const ErrorState({super.key, required this.error, this.onRetry, this.where});

  @override
  Widget build(BuildContext context) {
    final offline = isNetworkError(error);
    return EmptyState(
      icon: offline ? Icons.wifi_off_rounded : Icons.error_outline_rounded,
      title: offline ? "You're offline" : "Couldn't load this",
      message: friendlyError(error, where: where),
      action: onRetry == null
          ? null
          : OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again')),
    );
  }
}

const loadingView = Center(child: CircularProgressIndicator());

void showError(BuildContext context, Object e, {String? where}) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Row(
      children: [
        const Icon(Icons.error_outline, color: Color(0xFFFCA5A5), size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(friendlyError(e, where: where))),
      ],
    ),
  ));
}

void showOk(BuildContext context, String msg) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Row(
      children: [
        const Icon(Icons.check_circle_outline,
            color: SatColors.sprout, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(msg)),
      ],
    ),
  ));
}
