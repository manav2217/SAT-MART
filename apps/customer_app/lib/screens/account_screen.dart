import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import '../services/push_service.dart';
import '../store.dart';
import '../services/order_service.dart';
import 'address_form_screen.dart';
import 'login_screen.dart';

class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<StoreState>().settings;
    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: StreamBuilder(
        stream: supa.auth.onAuthStateChange,
        builder: (context, _) {
          final user = supa.auth.currentUser;
          return ListView(
            children: [
              if (user == null)
                ListTile(
                  leading: const Icon(Icons.login),
                  title: const Text('Sign in'),
                  subtitle: const Text('Use your mobile number'),
                  onTap: () => LoginScreen.ensureSignedIn(context),
                )
              else ...[
                const _ProfileTile(),
                ListTile(
                  leading: const Icon(Icons.location_on_outlined),
                  title: const Text('Saved addresses'),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const _AddressesScreen())),
                ),
              ],
              const Divider(),
              ListTile(
                leading: const Icon(Icons.store_outlined),
                title: Text(settings.storeName),
                subtitle: Text([settings.address, settings.phone]
                    .whereType<String>()
                    .join('\n')),
              ),
              if (user != null)
                ListTile(
                  leading: const Icon(Icons.logout),
                  title: const Text('Sign out'),
                  onTap: () async {
                    // Stop this phone getting the old account's order updates.
                    await PushService.unregister();
                    await supa.auth.signOut();
                  },
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ProfileTile extends StatefulWidget {
  const _ProfileTile();

  @override
  State<_ProfileTile> createState() => _ProfileTileState();
}

class _ProfileTileState extends State<_ProfileTile> {
  Profile? _profile;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await CatalogApi.myProfile();
    if (mounted) setState(() => _profile = p);
  }

  Future<void> _editName() async {
    final c = TextEditingController(text: _profile?.fullName);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Your name'),
        content: TextField(
            controller: c,
            autofocus: true,
            textCapitalization: TextCapitalization.words),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, c.text.trim()),
              child: const Text('Save')),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    await supa
        .from('profiles')
        .update({'full_name': name}).eq('id', supa.auth.currentUser!.id);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final user = supa.auth.currentUser;
    return ListTile(
      leading: const CircleAvatar(child: Icon(Icons.person)),
      title: Text(_profile?.fullName?.isNotEmpty == true
          ? _profile!.fullName!
          : 'Add your name'),
      subtitle: Text(user?.phone ?? user?.email ?? ''),
      trailing: const Icon(Icons.edit_outlined),
      onTap: _editName,
    );
  }
}

class _AddressesScreen extends StatefulWidget {
  const _AddressesScreen();

  @override
  State<_AddressesScreen> createState() => _AddressesScreenState();
}

class _AddressesScreenState extends State<_AddressesScreen> {
  late Future<List<Address>> _future = OrderService.addresses();

  void _reload() => setState(() => _future = OrderService.addresses());

  Future<void> _open([Address? a]) async {
    final saved = await Navigator.push<Address>(context,
        MaterialPageRoute(builder: (_) => AddressFormScreen(existing: a)));
    if (saved != null) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Saved addresses')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(),
        icon: const Icon(Icons.add),
        label: const Text('Add address'),
      ),
      body: FutureBuilder<List<Address>>(
        future: _future,
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final list = snap.data!;
          if (list.isEmpty) {
            return const Center(child: Text('No addresses yet'));
          }
          return ListView(
            children: [
              for (final a in list)
                ListTile(
                  title: Text(
                      '${a.label}${a.isDefault ? ' (default)' : ''} · ${a.recipientName}'),
                  subtitle: Text(a.oneLine),
                  onTap: () => _open(a),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      await OrderService.deleteAddress(a.id!);
                      _reload();
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
