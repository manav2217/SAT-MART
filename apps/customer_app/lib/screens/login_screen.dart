import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Phone number + SMS OTP sign-in. Pops with `true` on success.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  /// Shows the login screen if needed. Returns true when the user is signed in.
  static Future<bool> ensureSignedIn(BuildContext context) async {
    if (supa.auth.currentUser != null) return true;
    final ok = await Navigator.push<bool>(
        context, MaterialPageRoute(builder: (_) => const LoginScreen()));
    return ok == true;
  }

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phone = TextEditingController();
  final _otp = TextEditingController();
  final _name = TextEditingController();
  bool _otpSent = false;
  bool _busy = false;
  String? _error;

  String get _e164 {
    final digits = _phone.text.replaceAll(RegExp(r'\D'), '');
    final local =
        digits.length > 10 ? digits.substring(digits.length - 10) : digits;
    return '+91$local';
  }

  Future<void> _sendOtp() async {
    if (_e164.length != 13) {
      setState(() => _error = 'Enter a valid 10-digit mobile number');
      return;
    }
    await _run(() async {
      await supa.auth.signInWithOtp(phone: _e164);
      setState(() => _otpSent = true);
    });
  }

  Future<void> _verify() async {
    await _run(() async {
      await supa.auth
          .verifyOTP(phone: _e164, token: _otp.text.trim(), type: OtpType.sms);
      final name = _name.text.trim();
      if (name.isNotEmpty) {
        await supa
            .from('profiles')
            .update({'full_name': name}).eq('id', supa.auth.currentUser!.id);
      }
      if (mounted) Navigator.pop(context, true);
    });
  }

  Future<void> _run(Future<void> Function() f) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await f();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Sign in')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text('Welcome to ${AppConfig.storeName}', style: t.headlineSmall),
          const SizedBox(height: 8),
          const Text('Sign in with your mobile number to place orders.'),
          const SizedBox(height: 24),
          TextField(
            controller: _phone,
            enabled: !_otpSent,
            keyboardType: TextInputType.phone,
            maxLength: 10,
            decoration: const InputDecoration(
                labelText: 'Mobile number',
                prefixText: '+91 ',
                counterText: ''),
          ),
          if (_otpSent) ...[
            const SizedBox(height: 16),
            TextField(
              controller: _otp,
              autofocus: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration:
                  const InputDecoration(labelText: 'OTP', counterText: ''),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration:
                  const InputDecoration(labelText: 'Your name (optional)'),
            ),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _busy ? null : (_otpSent ? _verify : _sendOtp),
            child: _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : Text(_otpSent ? 'Verify & continue' : 'Send OTP'),
          ),
          if (_otpSent)
            TextButton(
              onPressed: _busy ? null : () => setState(() => _otpSent = false),
              child: const Text('Change number'),
            ),
        ],
      ),
    );
  }
}
