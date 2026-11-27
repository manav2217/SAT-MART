import 'package:sat_core/sat_core.dart';

class PlacedOrder {
  final String id;
  final int orderNo;
  final double total;

  /// Present only for online payment.
  final Map<String, dynamic>? razorpay;

  PlacedOrder(this.id, this.orderNo, this.total, this.razorpay);
}

class OrderService {
  static Future<PlacedOrder> createOrder({
    required List<Map<String, dynamic>> items,
    required String fulfillment,
    required String paymentMethod,
    String? addressId,
    String? notes,
  }) async {
    final res = await supa.functions.invoke('create-order', body: {
      'items': items,
      'fulfillment': fulfillment,
      'payment_method': paymentMethod,
      'address_id': addressId,
      'notes': notes,
    });
    final data = Map<String, dynamic>.from(res.data as Map);
    final o = Map<String, dynamic>.from(data['order'] as Map);
    return PlacedOrder(
      o['id'] as String,
      (o['order_no'] as num).toInt(),
      toDouble(o['total']),
      data['razorpay'] == null
          ? null
          : Map<String, dynamic>.from(data['razorpay'] as Map),
    );
  }

  static Future<void> verifyPayment({
    required String orderId,
    required String razorpayOrderId,
    required String paymentId,
    required String signature,
  }) async {
    await supa.functions.invoke('verify-payment', body: {
      'order_id': orderId,
      'razorpay_order_id': razorpayOrderId,
      'razorpay_payment_id': paymentId,
      'razorpay_signature': signature,
    });
  }

  static Future<void> cancel(String orderId) async {
    await supa.rpc('cancel_my_order', params: {'p_order_id': orderId});
  }

  static Stream<List<Order>> myOrders() {
    final uid = supa.auth.currentUser!.id;
    return supa
        .from('orders')
        .stream(primaryKey: ['id'])
        .eq('user_id', uid)
        .order('created_at', ascending: false)
        .limit(50)
        .map((rows) => rows.map(Order.fromJson).toList());
  }

  static Future<Order> orderWithItems(String id) async {
    final row = await supa
        .from('orders')
        .select('*, order_items(*)')
        .eq('id', id)
        .single();
    return Order.fromJson(row);
  }

  // ---- addresses ----
  static Future<List<Address>> addresses() async {
    final rows = await supa
        .from('addresses')
        .select()
        .order('is_default', ascending: false)
        .order('created_at');
    return rows.map(Address.fromJson).toList();
  }

  static Future<Address> saveAddress(Address a) async {
    final uid = supa.auth.currentUser!.id;
    if (a.isDefault) {
      await supa
          .from('addresses')
          .update({'is_default': false}).eq('user_id', uid);
    }
    final payload = {...a.toJson(), 'user_id': uid};
    final row = a.id == null
        ? await supa.from('addresses').insert(payload).select().single()
        : await supa
            .from('addresses')
            .update(payload)
            .eq('id', a.id!)
            .select()
            .single();
    return Address.fromJson(row);
  }

  static Future<void> deleteAddress(String id) async {
    await supa.from('addresses').delete().eq('id', id);
  }
}
