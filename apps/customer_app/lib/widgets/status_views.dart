import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import '../store.dart';

/// Thin bar shown at the top of screens while the server can't be reached.
/// Disappears by itself once the connection is back.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<StoreState>();
    if (!store.offline) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.errorContainer,
      child: InkWell(
        onTap: store.retryNow,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Icon(Icons.wifi_off, size: 18, color: scheme.onErrorContainer),
              const SizedBox(width: 10),
              Expanded(
                child: Text('No internet connection. Retrying…',
                    style: TextStyle(color: scheme.onErrorContainer)),
              ),
              Text('Retry now',
                  style: TextStyle(
                      color: scheme.onErrorContainer,
                      fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Friendly error with an icon and a "Try again" button, used instead of raw errors.
class ErrorRetry extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;
  final bool compact;
  const ErrorRetry(
      {super.key,
      required this.error,
      required this.onRetry,
      this.compact = false});

  @override
  Widget build(BuildContext context) {
    final offline = isNetworkError(error);
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(compact ? 16 : 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(offline ? Icons.wifi_off : Icons.error_outline,
                size: compact ? 32 : 48, color: scheme.outline),
            const SizedBox(height: 12),
            Text(friendlyError(error), textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}

/// When a screen's own request fails because of the network, let the store
/// start its background retries; it reloads every screen once back online.
void reportIfOffline(BuildContext context, Object error) {
  if (!isNetworkError(error)) return;
  final store = context.read<StoreState>();
  if (!store.offline) store.load(silent: true);
}
