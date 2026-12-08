import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';

import 'screens/login_screen.dart';
import 'theme.dart';
import 'screens/shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppConfig.initSupabase();
  ErrorReporter.install(app: 'dashboard');
  runApp(const OwnerDashboard());
}

class OwnerDashboard extends StatelessWidget {
  const OwnerDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '${AppConfig.storeName} Dashboard',
      debugShowCheckedModeBanner: false,
      theme: satDashboardTheme(),
      builder: satFixedTextScale,
      home: const AuthGate(),
    );
  }
}

/// Signed out -> login. Signed in but not staff -> no access. Staff -> dashboard.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  String? _uid;
  Future<Profile?>? _profile;

  /// Loads the profile once per signed-in user (token refreshes don't reload the dashboard).
  Future<Profile?> _profileFor(String uid) {
    if (_uid != uid || _profile == null) {
      _uid = uid;
      _profile = CatalogApi.myProfile();
    }
    return _profile!;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: supa.auth.onAuthStateChange,
      builder: (context, _) {
        final user = supa.auth.currentUser;
        if (user == null) return const LoginScreen();
        return FutureBuilder<Profile?>(
          future: _profileFor(user.id),
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Scaffold(
                  body: Center(child: CircularProgressIndicator()));
            }
            if (snap.hasError) {
              return _NoAccess(
                message:
                    'Could not load your profile: ${friendlyError(snap.error!)}',
                onRetry: () => setState(() => _profile = null),
              );
            }
            final profile = snap.data;
            if (profile == null || !profile.canUseDashboard) {
              return _NoAccess(onRetry: () => setState(() => _profile = null));
            }
            return DashboardShell(profile: profile);
          },
        );
      },
    );
  }
}

class _NoAccess extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _NoAccess({
    this.message =
        'This account does not have dashboard access. Ask an admin to add you on the Staff page.',
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline, size: 48),
              const SizedBox(height: 12),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 4),
              Text('Signed in as ${supa.auth.currentUser?.email ?? ''}'),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                children: [
                  FilledButton(
                      onPressed: onRetry, child: const Text('Try again')),
                  OutlinedButton(
                      onPressed: () => supa.auth.signOut(),
                      child: const Text('Sign out')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
