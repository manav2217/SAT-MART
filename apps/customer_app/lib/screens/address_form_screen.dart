import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import '../services/order_service.dart';
import '../store.dart';

/// Add or edit an address. Pincode comes first: city, state and the list of
/// areas are filled in from India Post, and we warn right away if the store
/// doesn't deliver there. Every field stays editable if the lookup fails.
/// Pops with the saved [Address].
class AddressFormScreen extends StatefulWidget {
  final Address? existing;
  const AddressFormScreen({super.key, this.existing});

  @override
  State<AddressFormScreen> createState() => _AddressFormScreenState();
}

enum _Lookup { idle, loading, found, notFound }

class _AddressFormScreenState extends State<AddressFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _label =
      TextEditingController(text: widget.existing?.label ?? 'Home');
  late final _name =
      TextEditingController(text: widget.existing?.recipientName);
  late final _phone = TextEditingController(
      text: widget.existing?.phone ??
          supa.auth.currentUser?.phone?.replaceFirst(RegExp(r'^\+?91'), ''));
  late final _line1 = TextEditingController(text: widget.existing?.line1);
  late final _area = TextEditingController(text: widget.existing?.line2);
  late final _landmark = TextEditingController(text: widget.existing?.landmark);
  late final _city = TextEditingController(text: widget.existing?.city);
  late final _state = TextEditingController(text: widget.existing?.state);
  late final _pincode = TextEditingController(text: widget.existing?.pincode);
  late bool _isDefault = widget.existing?.isDefault ?? true;
  bool _saving = false;

  _Lookup _lookup = _Lookup.idle;
  List<String> _areas = [];
  String _lookedUpPin = '';

  @override
  void initState() {
    super.initState();
    // Editing an existing address: load its areas so the dropdown works.
    if (PincodeLookup.isValid(_pincode.text)) {
      _onPincode(_pincode.text, fillFields: false);
    }
  }

  Future<void> _onPincode(String pin, {bool fillFields = true}) async {
    if (!PincodeLookup.isValid(pin)) {
      setState(() {
        _lookup = _Lookup.idle;
        _areas = [];
        _lookedUpPin = '';
      });
      return;
    }
    if (pin == _lookedUpPin) return;
    _lookedUpPin = pin;
    setState(() => _lookup = _Lookup.loading);
    final info = await PincodeLookup.lookup(pin);
    if (!mounted || _pincode.text != pin) {
      return; // pincode changed while loading
    }
    setState(() {
      if (info == null) {
        _lookup = _Lookup.notFound;
        _areas = [];
        return;
      }
      _lookup = _Lookup.found;
      _areas = info.areas;
      if (fillFields) {
        _city.text = info.city;
        _state.text = info.state;
        if (!_areas.contains(_area.text)) _area.clear();
      }
    });
  }

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Required' : null;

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
        line2: _area.text.trim(),
        landmark: _landmark.text.trim(),
        city: _city.text.trim(),
        state: _state.text.trim().isEmpty ? null : _state.text.trim(),
        pincode: _pincode.text.trim(),
        isDefault: _isDefault,
      ));
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget? _pincodeStatus(StoreSettings settings) {
    final scheme = Theme.of(context).colorScheme;
    final pin = _pincode.text;
    if (!PincodeLookup.isValid(pin)) return null;

    final deliverable = settings.deliveryPincodes.isEmpty ||
        settings.deliveryPincodes.contains(pin);
    if (!deliverable) {
      return _StatusLine(
        icon: Icons.info_outline,
        color: scheme.error,
        text: settings.pickupEnabled
            ? 'Sorry, we don\'t deliver to $pin yet. You can still save it and choose store pickup.'
            : 'Sorry, we don\'t deliver to $pin yet.',
      );
    }
    return switch (_lookup) {
      _Lookup.loading =>
        const _StatusLine(icon: Icons.search, text: 'Finding your area…'),
      _Lookup.found => _StatusLine(
          icon: Icons.check_circle_outline,
          color: scheme.primary,
          text:
              '${_city.text}${_state.text.isEmpty ? '' : ', ${_state.text}'} · we deliver here',
        ),
      _Lookup.notFound => const _StatusLine(
          icon: Icons.edit_outlined,
          text:
              'Couldn\'t look up this pincode. Please enter city and area below.'),
      _Lookup.idle => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    final settings = context.watch<StoreState>().settings;
    final status = _pincodeStatus(settings);

    return Scaffold(
      appBar: AppBar(
          title:
              Text(widget.existing == null ? 'New address' : 'Edit address')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _pincode,
              autofocus: widget.existing == null,
              keyboardType: TextInputType.number,
              maxLength: 6,
              onChanged: _onPincode,
              decoration: InputDecoration(
                labelText: 'Pincode',
                counterText: '',
                suffixIcon: _lookup == _Lookup.loading
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2)),
                      )
                    : null,
              ),
              validator: (v) => PincodeLookup.isValid(v ?? '')
                  ? null
                  : 'Enter a valid 6-digit pincode',
            ),
            if (status != null)
              Padding(padding: const EdgeInsets.only(top: 6), child: status),
            gap,
            if (_areas.isNotEmpty)
              DropdownMenu<String>(
                controller: _area,
                expandedInsets: EdgeInsets.zero,
                enableFilter: true,
                requestFocusOnTap: true,
                label: const Text('Area / locality'),
                helperText: 'Pick from the list or type your society/area',
                dropdownMenuEntries: [
                  for (final a in _areas) DropdownMenuEntry(value: a, label: a)
                ],
              )
            else
              TextFormField(
                  controller: _area,
                  decoration:
                      const InputDecoration(labelText: 'Area / society')),
            gap,
            TextFormField(
              controller: _line1,
              decoration: const InputDecoration(
                  labelText: 'House / flat no., building, street'),
              validator: _required,
            ),
            gap,
            TextFormField(
                controller: _landmark,
                decoration:
                    const InputDecoration(labelText: 'Landmark (optional)')),
            gap,
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                      controller: _city,
                      decoration: const InputDecoration(labelText: 'City'),
                      validator: _required),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                      controller: _state,
                      decoration: const InputDecoration(labelText: 'State')),
                ),
              ],
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Full name'),
              validator: _required,
            ),
            gap,
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Mobile number'),
              validator: (v) =>
                  (v ?? '').replaceAll(RegExp(r'\D'), '').length < 10
                      ? 'Enter a valid number'
                      : null,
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
            FilledButton(
                onPressed: _saving ? null : _save,
                child: const Text('Save address')),
          ],
        ),
      ),
    );
  }
}

class _StatusLine extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? color;
  const _StatusLine({required this.icon, required this.text, this.color});

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: c),
        const SizedBox(width: 6),
        Expanded(child: Text(text, style: TextStyle(color: c, fontSize: 13))),
      ],
    );
  }
}
