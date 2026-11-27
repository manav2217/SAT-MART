import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';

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

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: () async {
        setState(() => _future = _load());
        await _future;
      },
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text(friendlyError(snap.error!)));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final runs = snap.data!;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: const Text('How sync works'),
                  subtitle: const Text(
                    'The SAT MART sync agent runs on the shop PC next to Turnover Center. Every few minutes it reads '
                    'items, prices and stock and updates the app. Photos, descriptions and offers you set here are kept.',
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.refresh),
                    onPressed: () => setState(() => _future = _load()),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (runs.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                      child: Text(
                          'No sync runs yet. Install the sync agent on the shop PC.')),
                ),
              for (final r in runs)
                ListTile(
                  leading: Icon(
                    r['status'] == 'ok'
                        ? Icons.check_circle_outline
                        : r['status'] == 'error'
                            ? Icons.error_outline
                            : Icons.sync,
                    color:
                        r['status'] == 'error' ? scheme.error : scheme.primary,
                  ),
                  title: Text(formatDateTime(toDate(r['started_at'])!)),
                  subtitle: Text([
                    '${r['items_upserted']} items updated',
                    if ((r['items_discontinued'] ?? 0) != 0)
                      '${r['items_discontinued']} removed',
                    if (r['message'] != null) '${r['message']}',
                  ].join(' · ')),
                ),
            ],
          );
        },
      ),
    );
  }
}
