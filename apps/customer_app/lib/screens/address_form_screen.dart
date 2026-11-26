import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';

import '../services/order_service.dart';

/// Add or edit an address. Pops with the saved [Address].
class AddressFormScreen extends StatefulWidget {
  final Address? existing;
  const AddressFormScreen({super.key, this.existing});

  @override
  State<AddressFormScreen> createState() => _AddressFormScreenState();
}

class _AddressFormScreenState extends State<AddressFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _label = TextEditingController(text: widget.existing?.label ?? 'Home');
  late final _name = TextEditingController(text: widget.existing?.recipientName);
  late final _phone = TextEditingController(
      text: widget.existing?.phone ?? supa.auth.currentUser?.phone?.replaceFirst(RegExp(r'^\+?91'), ''));
  late final _line1 = TextEditingController(text: widget.existing?.line1);
  late final _line2 = TextEditingController(text: widget.existing?.line2);
  late final _landmark = TextEditingController(text: widget.existing?.landmark);
  late final _city = TextEditingController(text: widget.existing?.city);
  late final _pincode = TextEditingController(text: widget.existing?.pincode);
  late bool _isDefault = widget.existing?.isDefault ?? true;
  bool _saving = false;

  String? _required(String? v) => (v == null || v.trim().isEmpty) ? 'Required' : null;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final saved = await OrderService.saveAddress(Address(
        id: widget.existing?.id,
        label: _label.text.trim(),
        recipientName: _name.text.trim(),
        phone: _phone.text.trim(),
        line1: _line1.text.trim(),
        line2: _line2.text.trim(),
        landmark: _landmark.text.trim(),
        city: _city.text.trim(),
        pincode: _pincode.text.trim(),
        isDefault: _isDefault,
      ));
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    return Scaffold(
      appBar: AppBar(title: Text(widget.existing == null ? 'New address' : 'Edit address')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(controller: _name, decoration: const InputDecoration(labelText: 'Full name'), validator: _required),
            gap,
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Mobile number'),
              validator: (v) => (v ?? '').replaceAll(RegExp(r'\D'), '').length < 10 ? 'Enter a valid number' : null,
            ),
            gap,
            TextFormField(
                controller: _line1,
                decoration: const InputDecoration(labelText: 'House / flat no., building, street'),
                validator: _required),
            gap,
            TextFormField(controller: _line2, decoration: const InputDecoration(labelText: 'Area / society (optional)')),
            gap,
            TextFormField(controller: _landmark, decoration: const InputDecoration(labelText: 'Landmark (optional)')),
            gap,
            Row(
              children: [
                Expanded(
                    child: TextFormField(
                        controller: _city, decoration: const InputDecoration(labelText: 'City'), validator: _required)),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _pincode,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    decoration: const InputDecoration(labelText: 'Pincode', counterText: ''),
                    validator: (v) => RegExp(r'^\d{6}$').hasMatch(v ?? '') ? null : '6 digits',
                  ),
                ),
              ],
            ),
            gap,
            Wrap(
              spacing: 8,
              children: [
                for (final l in ['Home', 'Work', 'Other'])
                  ChoiceChip(
                    label: Text(l),
                    selected: _label.text == l,
                    onSelected: (_) => setState(() => _label.text = l),
                  ),
              ],
            ),
            SwitchListTile(
              value: _isDefault,
              onChanged: (v) => setState(() => _isDefault = v),
              title: const Text('Use as default address'),
              contentPadding: EdgeInsets.zero,
            ),
            const SizedBox(height: 12),
            FilledButton(onPressed: _saving ? null : _save, child: const Text('Save address')),
          ],
        ),
      ),
    );
  }
}
