import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';

import '../widgets/common.dart';

/// History of Turnover Center sync runs written by the sync agent on the shop PC.
class SyncScreen extends StatefulWidget {
  const SyncScreen({super.key});

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  late Future<List<Map<String, dynamic>>> _future = _load();

  Future<List<Map<String, dynamic>>> _load() => supa
      .from('sync_runs')
      .select()
      .order('started_at', ascending: false)
      .limit(100);

  void _reload() => setState(() => _future = _load());

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async {
        _reload();
        await _future;
      },
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return ErrorState(
                error: snap.error!, where: 'sync runs', onRetry: _reload);
          }
          if (!snap.hasData) return loadingView;
          final runs = snap.data!;
          return ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: SatColors.mint,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: SatColors.mintBorder),
                        ),
                        child: const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline,
                                color: SatColors.evergreen),
                            SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'The SAT MART sync agent runs on the shop PC next to Turnover Center. Every few minutes it reads '
                                'items, prices and stock and updates the app. Photos, descriptions and offers you set here are kept.',
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      SectionCard(
                        title: 'Recent sync runs',
                        trailing: IconButton(
                          tooltip: 'Refresh',
                          icon:
                              const Icon(Icons.refresh, color: SatColors.teal),
                          onPressed: _reload,
                        ),
                        child: runs.isEmpty
                            ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 24),
                                child: Text(
                                    'No sync runs yet. Install the sync agent on the shop PC.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: SatColors.muted)),
                              )
                            : Column(
                                children: [for (final r in runs) _RunRow(r)]),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _RunRow extends StatelessWidget {
  final Map<String, dynamic> run;
  const _RunRow(this.run);

  @override
  Widget build(BuildContext context) {
    final status = run['status'];
    final started = toDate(run['started_at']);
    final upserted = run['items_upserted'] ?? 0;
    final removed = run['items_discontinued'] ?? 0;
    final failed = status == 'error';
    if (failed && run['message'] != null) {
      // Technical reason stays in the browser console, not on screen.
      logError(
          'Sync run ${run['id']} failed: ${run['message']}', null, 'sync_runs');
    }
    final detail = failed
        ? 'Sync failed. Check that the shop PC is on and the sync agent is running.'
        : status == 'running'
            ? 'Running now…'
            : [
                '$upserted items updated',
                if (removed != 0) '$removed removed',
                if (run['message'] != null) '${run['message']}',
              ].join(' · ');
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        failed
            ? Icons.error_outline
            : status == 'ok'
                ? Icons.check_circle_outline
                : Icons.sync,
        color: failed ? const Color(0xFFB91C1C) : SatColors.sprout,
      ),
      title: Text(started == null ? 'Unknown time' : formatDateTime(started)),
      subtitle: Text(detail),
      trailing: failed
          ? const Pill.bad('Failed')
          : status == 'ok'
              ? const Pill.ok('OK')
              : const Pill.warn('Running'),
    );
  }
}
