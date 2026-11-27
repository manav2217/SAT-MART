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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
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
      if (mounted) showError(context, e);
    }
  }

  Future<void> _save() async {
    final s = _s!;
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
      deliveryFee: double.tryParse(_fee.text) ?? 0,
      freeDeliveryAbove: double.tryParse(_freeAbove.text),
      minOrderAmount: double.tryParse(_minOrder.text) ?? 0,
      deliveryPincodes: _pincodes.text
          .split(RegExp(r'[,\s]+'))
          .where((p) => p.isNotEmpty)
          .toList(),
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
    if (s == null) return const Center(child: CircularProgressIndicator());
    final t = Theme.of(context).textTheme;
    const gap = SizedBox(height: 12);
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Card(
              child: SwitchListTile(
                value: s.isOpen,
                onChanged: (v) => setState(() => _s = _copy(isOpen: v)),
                title: Text(
                    s.isOpen ? 'Store is open for orders' : 'Store is closed',
                    style: t.titleMedium),
                subtitle: const Text(
                    'Turn off to pause new orders in the app. Click Save to apply.'),
              ),
            ),
            const SizedBox(height: 20),
            Text('Store details', style: t.titleMedium),
            gap,
            TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Store name')),
            gap,
            TextField(
                controller: _phone,
                decoration: const InputDecoration(
                    labelText: 'Phone shown to customers')),
            gap,
            TextField(
                controller: _address,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Store address')),
            const SizedBox(height: 24),
            Text('Delivery & pickup', style: t.titleMedium),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: s.deliveryEnabled,
              onChanged: (v) => setState(() => _s = _copy(delivery: v)),
              title: const Text('Home delivery'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: s.pickupEnabled,
              onChanged: (v) => setState(() => _s = _copy(pickup: v)),
              title: const Text('Store pickup'),
            ),
            Row(
              children: [
                Expanded(
                    child: TextField(
                        controller: _fee,
                        decoration: const InputDecoration(
                            labelText: 'Delivery fee ₹'))),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _freeAbove,
                    decoration: const InputDecoration(
                        labelText: 'Free delivery above ₹',
                        hintText: 'blank = never'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                    child: TextField(
                        controller: _minOrder,
                        decoration: const InputDecoration(
                            labelText: 'Minimum order ₹'))),
              ],
            ),
            gap,
            TextField(
              controller: _pincodes,
              decoration: const InputDecoration(
                labelText: 'Delivery pincodes',
                hintText: 'e.g. 380015, 380051 (blank = deliver anywhere)',
              ),
            ),
            const SizedBox(height: 24),
            Text('Payments', style: t.titleMedium),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: s.onlinePaymentEnabled,
              onChanged: (v) => setState(() => _s = _copy(online: v)),
              title: const Text(
                  'Online payment (Razorpay: UPI, cards, netbanking)'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: s.codEnabled,
              onChanged: (v) => setState(() => _s = _copy(cod: v)),
              title: const Text('Cash / UPI on delivery, pay at store'),
            ),
            const SizedBox(height: 20),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: const Text('Save settings'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
