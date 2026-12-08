import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show UserAttributes;

import '../widgets/common.dart';

/// One person with dashboard access (from the staff_list() SQL function).
class StaffMember {
  final String id;
  final String? fullName;
  final String? email;
  final String? phone;
  final String role;
  const StaffMember(
      {required this.id,
      this.fullName,
      this.email,
      this.phone,
      required this.role});

  factory StaffMember.fromJson(Map<String, dynamic> j) => StaffMember(
        id: j['id'] as String,
        fullName: j['full_name'] as String?,
        email: j['email'] as String?,
        phone: j['phone'] as String?,
        role: j['role'] as String? ?? 'customer',
      );

  Profile get asProfile =>
      Profile(id: id, fullName: fullName, email: email, role: role);
  String get displayName => (fullName?.trim().isNotEmpty ?? false)
      ? fullName!.trim()
      : (email ?? phone ?? 'Unnamed');
}

/// Admins add people, choose Admin or Delivery, reset passwords, remove access.
class StaffScreen extends StatefulWidget {
  final Profile me;
  const StaffScreen({super.key, required this.me});

  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> {
  late Future<List<StaffMember>> _future = _load();

  Future<List<StaffMember>> _load() async {
    final rows = await supa.rpc('staff_list') as List;
    return rows
        .map((r) => StaffMember.fromJson(Map<String, dynamic>.from(r as Map)))
        .toList();
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _setRole(StaffMember m, String role) async {
    try {
      await supa
          .rpc('set_staff_role', params: {'p_user_id': m.id, 'p_role': role});
      if (mounted) {
        showOk(
            context,
            role == 'customer'
                ? '${m.displayName} no longer has dashboard access'
                : '${m.displayName} is now ${Profile(id: m.id, role: role).roleLabel}');
      }
      _reload();
    } catch (e) {
      if (mounted) showError(context, e, where: 'set staff role');
    }
  }

  Future<void> _remove(StaffMember m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Remove ${m.displayName}?'),
        content: const Text(
            'They will no longer be able to open the dashboard. Their account is kept, so you can add them back later.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Keep')),
          FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFB91C1C)),
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Remove access')),
        ],
      ),
    );
    if (ok == true) await _setRole(m, 'customer');
  }

  Future<void> _resetPassword(StaffMember m) async {
    final password = await showDialog<String>(
      context: context,
      builder: (_) =>
          _PasswordDialog(title: 'New password for ${m.displayName}'),
    );
    if (password == null) return;
    try {
      await supa.functions.invoke('manage-staff', body: {
        'action': 'reset_password',
        'user_id': m.id,
        'password': password
      });
      if (mounted)
        showOk(context,
            'Password changed. Tell ${m.displayName} the new password.');
    } catch (e) {
      if (mounted) showError(context, e, where: 'reset staff password');
    }
  }

  Future<void> _add() async {
    final added = await showDialog<bool>(
        context: context, builder: (_) => const _AddStaffDialog());
    if (added == true) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.person_add_alt_1_outlined),
        label: const Text('Add staff'),
      ),
      body: FutureBuilder<List<StaffMember>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return ErrorState(
                error: snap.error!, where: 'staff list', onRetry: _reload);
          }
          if (!snap.hasData) return loadingView;
          final staff = snap.data!;
          return ListView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 96),
            children: [
              Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: SatColors.mint,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: SatColors.mintBorder),
                        ),
                        child: const Text(
                            'Admin: everything in the dashboard.\n'
                            'Delivery: only sees home-delivery orders that are packed or on the way, '
                            'and marks them delivered and cash received.'),
                      ),
                      const SizedBox(height: 16),
                      SectionCard(
                        title: 'Staff (${staff.length})',
                        child: Column(
                          children: [
                            for (final m in staff)
                              _StaffRow(
                                member: m,
                                isMe: m.id == widget.me.id,
                                onRole: (r) => _setRole(m, r),
                                onRemove: () => _remove(m),
                                onReset: () => _resetPassword(m),
                              ),
                          ],
                        ),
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

class _StaffRow extends StatelessWidget {
  final StaffMember member;
  final bool isMe;
  final ValueChanged<String> onRole;
  final VoidCallback onRemove;
  final VoidCallback onReset;
  const _StaffRow({
    required this.member,
    required this.isMe,
    required this.onRole,
    required this.onRemove,
    required this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    final p = member.asProfile;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor:
                p.isDelivery ? const Color(0xFFFEF3C7) : SatColors.mint,
            child: Icon(
                p.isDelivery
                    ? Icons.delivery_dining_outlined
                    : Icons.admin_panel_settings_outlined,
                color: p.isDelivery
                    ? const Color(0xFF92400E)
                    : SatColors.evergreen),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(isMe ? '${member.displayName} (you)' : member.displayName,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(
                    [member.email, member.phone]
                        .whereType<String>()
                        .join(' · '),
                    style:
                        const TextStyle(fontSize: 13, color: SatColors.muted)),
              ],
            ),
          ),
          SizedBox(
            width: 150,
            child: DropdownButtonFormField<String>(
              initialValue: p.isAdmin ? 'owner' : 'delivery',
              decoration: const InputDecoration(labelText: 'Role'),
              items: const [
                DropdownMenuItem(value: 'owner', child: Text('Admin')),
                DropdownMenuItem(value: 'delivery', child: Text('Delivery')),
              ],
              // You can't demote yourself (the server refuses too).
              onChanged: isMe
                  ? null
                  : (v) {
                      if (v != null && v != (p.isAdmin ? 'owner' : 'delivery'))
                        onRole(v);
                    },
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (v) => v == 'reset' ? onReset() : onRemove(),
            itemBuilder: (_) => [
              const PopupMenuItem(
                  value: 'reset', child: Text('Set new password')),
              if (!isMe)
                const PopupMenuItem(
                    value: 'remove', child: Text('Remove access')),
            ],
          ),
        ],
      ),
    );
  }
}

class _AddStaffDialog extends StatefulWidget {
  const _AddStaffDialog();

  @override
  State<_AddStaffDialog> createState() => _AddStaffDialogState();
}

class _AddStaffDialogState extends State<_AddStaffDialog> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  String _role = 'delivery';
  bool _saving = false;

  Future<void> _save() async {
    final email = _email.text.trim();
    final password = _password.text;
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      showError(context,
          const UserFacingException('Please enter a valid email address.'));
      return;
    }
    if (password.length < 8) {
      showError(context,
          const UserFacingException('Password must be at least 8 characters.'));
      return;
    }
    setState(() => _saving = true);
    try {
      await supa.functions.invoke('manage-staff', body: {
        'action': 'create',
        'email': email,
        'password': password,
        'full_name': _name.text.trim(),
        'role': _role,
      });
      if (!mounted) return;
      showOk(context,
          'Added. They can sign in at this dashboard with $email and the password you chose.');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showError(context, e, where: 'add staff');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    return AlertDialog(
      title: const Text('Add staff'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Name')),
            gap,
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                  labelText: 'Email (used to sign in)',
                  helperText:
                      'Any email they can remember, e.g. ravi.satmart@gmail.com'),
            ),
            gap,
            TextField(
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(
                  labelText: 'Starting password',
                  helperText:
                      'At least 8 characters. Tell them; they can change it later.'),
            ),
            gap,
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                    value: 'delivery',
                    label: Text('Delivery'),
                    icon: Icon(Icons.delivery_dining_outlined)),
                ButtonSegment(
                    value: 'owner',
                    label: Text('Admin'),
                    icon: Icon(Icons.admin_panel_settings_outlined)),
              ],
              selected: {_role},
              onSelectionChanged: (v) => setState(() => _role = v.first),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel')),
        FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Adding…' : 'Add')),
      ],
    );
  }
}

/// Asks for a new password twice. Returns it, or null if cancelled.
class _PasswordDialog extends StatefulWidget {
  final String title;
  const _PasswordDialog({required this.title});

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _a = TextEditingController();
  final _b = TextEditingController();
  String? _error;

  void _ok() {
    if (_a.text.length < 8) {
      setState(() => _error = 'At least 8 characters.');
    } else if (_a.text != _b.text) {
      setState(() => _error = "The passwords don't match.");
    } else {
      Navigator.pop(context, _a.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: _a,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'New password')),
            const SizedBox(height: 12),
            TextField(
              controller: _b,
              obscureText: true,
              decoration: InputDecoration(
                  labelText: 'Type it again', errorText: _error),
              onSubmitted: (_) => _ok(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(onPressed: _ok, child: const Text('Save')),
      ],
    );
  }
}

/// Dashboard account menu: change your own password.
Future<void> changeMyPassword(BuildContext context) async {
  final password = await showDialog<String>(
    context: context,
    builder: (_) => const _PasswordDialog(title: 'Change your password'),
  );
  if (password == null || !context.mounted) return;
  try {
    await supa.auth.updateUser(UserAttributes(password: password));
    if (context.mounted) showOk(context, 'Password changed');
  } catch (e) {
    if (context.mounted) showError(context, e, where: 'change password');
  }
}
