import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';

import '../widgets/common.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  StoreSettings? _s;
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _fee = TextEditingController();
  final _freeAbove = TextEditingController();
  final _minOrder = TextEditingController();
  final _pincodes = TextEditingController();
  bool _saving = false;
  Object? _loadError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final s = await CatalogApi.settings();
      if (!mounted) return;
      setState(() {
        _s = s;
        _name.text = s.storeName;
        _phone.text = s.phone ?? '';
        _address.text = s.address ?? '';
        _fee.text = formatQty(s.deliveryFee);
        _freeAbove.text =
            s.freeDeliveryAbove == null ? '' : formatQty(s.freeDeliveryAbove!);
        _minOrder.text = formatQty(s.minOrderAmount);
        _pincodes.text = s.deliveryPincodes.join(', ');
      });
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  /// Blank -> null, otherwise a non-negative number; throws a message for staff.
  static double? _money(String label, String text, {bool optional = false}) {
    final t = text.trim();
    if (t.isEmpty) {
      if (optional) return null;
      return 0;
    }
    final v = double.tryParse(t);
    if (v == null || v < 0) {
      throw UserFacingException('$label must be a number like 20 or 49.50.');
    }
    return v;
  }

  /// Splits "380015, 380051 380009" into pincodes; rejects anything else.
  static List<String> _parsePincodes(String text) {
    final pins = text
        .split(RegExp(r'[,\s]+'))
        .where((p) => p.isNotEmpty)
        .toSet()
        .toList();
    final bad = pins.where((p) => !PincodeLookup.isValid(p)).toList();
    if (bad.isNotEmpty) {
      throw UserFacingException(
          'These pincodes are not valid: ${bad.take(5).join(', ')}. Use 6-digit pincodes.');
    }
    return pins;
  }

  Future<void> _save() async {
    final s = _s!;
    final double deliveryFee, minOrder;
    final double? freeAbove;
    final List<String> pincodes;
    try {
      deliveryFee = _money('Delivery fee', _fee.text)!;
      freeAbove =
          _money('Free delivery amount', _freeAbove.text, optional: true);
      minOrder = _money('Minimum order', _minOrder.text)!;
      pincodes = _parsePincodes(_pincodes.text);
      if (_name.text.trim().isEmpty) {
        throw const UserFacingException('Store name cannot be empty.');
      }
    } on UserFacingException catch (e) {
      showError(context, e);
      return;
    }
    setState(() => _saving = true);
    final updated = StoreSettings(
      storeName: _name.text.trim(),
      phone: _phone.text.trim().isEmpty ? null : _phone.text.trim(),
      address: _address.text.trim().isEmpty ? null : _address.text.trim(),
      isOpen: s.isOpen,
      deliveryEnabled: s.deliveryEnabled,
      pickupEnabled: s.pickupEnabled,
      codEnabled: s.codEnabled,
      onlinePaymentEnabled: s.onlinePaymentEnabled,
      deliveryFee: deliveryFee,
      freeDeliveryAbove: freeAbove,
      minOrderAmount: minOrder,
      deliveryPincodes: pincodes,
    );
    try {
      await supa.from('store_settings').update(updated.toJson()).eq('id', 1);
      if (mounted) {
        setState(() => _s = updated);
        showOk(context, 'Settings saved');
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  StoreSettings _copy(
      {bool? isOpen, bool? delivery, bool? pickup, bool? cod, bool? online}) {
    final s = _s!;
    return StoreSettings(
      storeName: s.storeName,
      phone: s.phone,
      address: s.address,
      isOpen: isOpen ?? s.isOpen,
      deliveryEnabled: delivery ?? s.deliveryEnabled,
      pickupEnabled: pickup ?? s.pickupEnabled,
      codEnabled: cod ?? s.codEnabled,
      onlinePaymentEnabled: online ?? s.onlinePaymentEnabled,
      deliveryFee: s.deliveryFee,
      freeDeliveryAbove: s.freeDeliveryAbove,
      minOrderAmount: s.minOrderAmount,
      deliveryPincodes: s.deliveryPincodes,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    if (s == null) {
      final err = _loadError;
      return err == null
          ? loadingView
          : ErrorState(error: err, where: 'settings', onRetry: _load);
    }
    const gap = SizedBox(height: 12);
    Widget toggle(bool value, ValueChanged<bool> onChanged, String title,
            [String? subtitle]) =>
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: value,
          onChanged: onChanged,
          title: Text(title),
          subtitle: subtitle == null ? null : Text(subtitle),
        );
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Card(
              color: s.isOpen ? SatColors.mint : const Color(0xFFFEF2F2),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                    color: s.isOpen
                        ? SatColors.mintBorder
                        : const Color(0xFFFECACA)),
              ),
              child: SwitchListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                value: s.isOpen,
                onChanged: (v) => setState(() => _s = _copy(isOpen: v)),
                secondary: Icon(
                    s.isOpen
                        ? Icons.storefront
                        : Icons.store_mall_directory_outlined,
                    color: s.isOpen
                        ? SatColors.evergreen
                        : const Color(0xFFB91C1C)),
                title: Text(
                    s.isOpen ? 'Store is open for orders' : 'Store is closed',
                    style: sectionTitleStyle.copyWith(
                        color: s.isOpen
                            ? SatColors.evergreen
                            : const Color(0xFFB91C1C))),
                subtitle: const Text(
                    'Turn off to pause new orders in the app. Click Save to apply.'),
              ),
            ),
            const SizedBox(height: 16),
            SectionCard(
              title: 'Store details',
              child: Column(
                children: [
                  TextField(
                      controller: _name,
                      decoration:
                          const InputDecoration(labelText: 'Store name')),
                  gap,
                  TextField(
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                          labelText: 'Phone shown to customers',
                          helperText:
                              'Customers see a "Call store" button when this is set.')),
                  gap,
                  TextField(
                      controller: _address,
                      maxLines: 2,
                      decoration:
                          const InputDecoration(labelText: 'Store address')),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SectionCard(
              title: 'Delivery & pickup',
              child: Column(
                children: [
                  toggle(
                      s.deliveryEnabled,
                      (v) => setState(() => _s = _copy(delivery: v)),
                      'Home delivery'),
                  toggle(
                      s.pickupEnabled,
                      (v) => setState(() => _s = _copy(pickup: v)),
                      'Store pickup'),
                  gap,
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      SizedBox(
                          width: 200,
                          child: TextField(
                              controller: _fee,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration: const InputDecoration(
                                  labelText: 'Delivery fee ₹'))),
                      SizedBox(
                        width: 200,
                        child: TextField(
                          controller: _freeAbove,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: const InputDecoration(
                              labelText: 'Free delivery above ₹',
                              hintText: 'blank = never'),
                        ),
                      ),
                      SizedBox(
                          width: 200,
                          child: TextField(
                              controller: _minOrder,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration: const InputDecoration(
                                  labelText: 'Minimum order ₹'))),
                    ],
                  ),
                  gap,
                  TextField(
                    controller: _pincodes,
                    decoration: const InputDecoration(
                      labelText: 'Delivery pincodes',
                      hintText: 'e.g. 380015, 380051',
                      helperText: 'Leave blank to deliver anywhere.',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SectionCard(
              title: 'Payments',
              child: Column(
                children: [
                  toggle(
                      s.onlinePaymentEnabled,
                      (v) => setState(() => _s = _copy(online: v)),
                      'Online payment',
                      'Razorpay: UPI, cards, netbanking'),
                  toggle(
                      s.codEnabled,
                      (v) => setState(() => _s = _copy(cod: v)),
                      'Cash / UPI on delivery',
                      'Also allows "Pay at store" for pickup'),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.save_outlined),
                label: Text(_saving ? 'Saving…' : 'Save settings'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
