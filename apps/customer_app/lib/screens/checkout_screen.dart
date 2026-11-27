import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import '../cart.dart';
import '../services/order_service.dart';
import '../services/payment_service.dart';
import '../store.dart';
import 'address_form_screen.dart';
import 'order_detail_screen.dart';

class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  late String _fulfillment;
  late String _payment;
  List<Address> _addresses = [];
  String? _addressId;
  final _notes = TextEditingController();
  bool _loadingAddresses = true;
  bool _placing = false;

  @override
  void initState() {
    super.initState();
    final s = context.read<StoreState>().settings;
    _fulfillment = s.deliveryEnabled ? 'delivery' : 'pickup';
    _payment = s.onlinePaymentEnabled ? 'online' : 'cod';
    _loadAddresses();
  }

  Future<void> _loadAddresses({String? select}) async {
    try {
      final list = await OrderService.addresses();
      if (!mounted) return;
      setState(() {
        _addresses = list;
        _addressId = select ??
            _addressId ??
            (list.isEmpty
                ? null
                : list
                    .firstWhere((a) => a.isDefault, orElse: () => list.first)
                    .id);
        _loadingAddresses = false;
      });
    } catch (e) {
      if (mounted) setState(() => _loadingAddresses = false);
    }
  }

  Future<void> _addAddress() async {
    final saved = await Navigator.push<Address>(
        context, MaterialPageRoute(builder: (_) => const AddressFormScreen()));
    if (saved != null) await _loadAddresses(select: saved.id);
  }

  void _toast(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _placeOrder() async {
    final cart = context.read<Cart>();
    final settings = context.read<StoreState>().settings;
    if (_fulfillment == 'delivery' && _addressId == null) {
      _toast('Please add a delivery address');
      return;
    }
    setState(() => _placing = true);
    try {
      final placed = await OrderService.createOrder(
        items: cart.toOrderPayload(),
        fulfillment: _fulfillment,
        paymentMethod: _payment,
        addressId: _fulfillment == 'delivery' ? _addressId : null,
        notes: _notes.text,
      );

      if (placed.razorpay != null) {
        final result = await PaymentService.pay(
          razorpay: placed.razorpay!,
          storeName: settings.storeName,
          description: 'Order #${placed.orderNo}',
        );
        if (!result.success) {
          // Free up the unpaid order; the cart stays so the customer can retry.
          await OrderService.cancel(placed.id).catchError((_) {});
          _toast(result.error ?? 'Payment was not completed');
          return;
        }
        try {
          await OrderService.verifyPayment(
            orderId: placed.id,
            razorpayOrderId:
                result.orderId ?? placed.razorpay!['order_id'] as String,
            paymentId: result.paymentId!,
            signature: result.signature!,
          );
        } catch (_) {
          // Payment went through at Razorpay; the webhook will confirm it.
        }
      }

      cart.clear();
      if (!mounted) return;
      Navigator.of(context).popUntil((r) => r.isFirst);
      Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) =>
                OrderDetailScreen(orderId: placed.id, justPlaced: true)),
      );
    } catch (e) {
      _toast(friendlyError(e));
    } finally {
      if (mounted) setState(() => _placing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<Cart>();
    final s = context.watch<StoreState>().settings;
    final t = Theme.of(context).textTheme;
    final fee =
        _fulfillment == 'delivery' ? s.deliveryFeeFor(cart.subtotal) : 0.0;
    final total = cart.subtotal + fee;

    return Scaffold(
      appBar: AppBar(title: const Text('Checkout')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('How do you want your order?', style: t.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(
                value: 'delivery',
                label: const Text('Home delivery'),
                icon: const Icon(Icons.delivery_dining),
                enabled: s.deliveryEnabled,
              ),
              ButtonSegment(
                value: 'pickup',
                label: const Text('Store pickup'),
                icon: const Icon(Icons.store),
                enabled: s.pickupEnabled,
              ),
            ],
            selected: {_fulfillment},
            onSelectionChanged: (v) => setState(() => _fulfillment = v.first),
          ),
          const SizedBox(height: 20),
          if (_fulfillment == 'delivery') ...[
            Row(
              children: [
                Text('Deliver to', style: t.titleMedium),
                const Spacer(),
                TextButton.icon(
                    onPressed: _addAddress,
                    icon: const Icon(Icons.add),
                    label: const Text('New address')),
              ],
            ),
            if (_loadingAddresses)
              const LinearProgressIndicator()
            else if (_addresses.isEmpty)
              const Text('No saved address yet. Add one to continue.')
            else
              RadioGroupList(
                addresses: _addresses,
                selectedId: _addressId,
                onChanged: (id) => setState(() => _addressId = id),
              ),
          ] else
            Card(
              child: ListTile(
                leading: const Icon(Icons.store),
                title: Text('Pick up from ${s.storeName}'),
                subtitle: Text(s.address ??
                    'We will notify you when your order is ready.'),
              ),
            ),
          const SizedBox(height: 20),
          Text('Payment', style: t.titleMedium),
          RadioGroup<String>(
            groupValue: _payment,
            onChanged: (v) => setState(() => _payment = v ?? _payment),
            child: Column(
              children: [
                if (s.onlinePaymentEnabled)
                  const RadioListTile<String>(
                    value: 'online',
                    title: Text('Pay online'),
                    subtitle: Text('UPI, cards, netbanking, wallets'),
                    contentPadding: EdgeInsets.zero,
                  ),
                if (s.codEnabled)
                  RadioListTile<String>(
                    value: 'cod',
                    title: Text(_fulfillment == 'delivery'
                        ? 'Cash / UPI on delivery'
                        : 'Pay at store'),
                    contentPadding: EdgeInsets.zero,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notes,
            maxLines: 2,
            decoration: const InputDecoration(
                labelText: 'Note for the store (optional)'),
          ),
          const Divider(height: 32),
          _line('Item total', rupees(cart.subtotal)),
          if (_fulfillment == 'delivery')
            _line('Delivery fee', fee == 0 ? 'FREE' : rupees(fee)),
          const SizedBox(height: 4),
          _line('To pay', rupees(total), bold: true),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton(
            onPressed: _placing ? null : _placeOrder,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: _placing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(_payment == 'online'
                      ? 'Pay ${rupees(total)}'
                      : 'Place order · ${rupees(total)}'),
            ),
          ),
        ),
      ),
    );
  }

  Widget _line(String a, String b, {bool bold = false}) {
    final style = TextStyle(
        fontWeight: bold ? FontWeight.bold : FontWeight.normal,
        fontSize: bold ? 16 : null);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(children: [
        Text(a, style: style),
        const Spacer(),
        Text(b, style: style)
      ]),
    );
  }
}

class RadioGroupList extends StatelessWidget {
  final List<Address> addresses;
  final String? selectedId;
  final ValueChanged<String?> onChanged;
  const RadioGroupList(
      {super.key,
      required this.addresses,
      required this.selectedId,
      required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return RadioGroup<String>(
      groupValue: selectedId,
      onChanged: onChanged,
      child: Column(
        children: [
          for (final a in addresses)
            RadioListTile<String>(
              value: a.id!,
              contentPadding: EdgeInsets.zero,
              title: Text('${a.label} · ${a.recipientName}'),
              subtitle: Text('${a.oneLine}\n${a.phone}'),
              isThreeLine: true,
            ),
        ],
      ),
    );
  }
}
