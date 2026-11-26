import 'package:flutter_test/flutter_test.dart';
import 'package:sat_core/sat_core.dart';

void main() {
  test('order parses from Supabase row', () {
    final o = Order.fromJson({
      'id': 'o1',
      'order_no': 1001,
      'user_id': 'u1',
      'status': 'out_for_delivery',
      'fulfillment': 'delivery',
      'payment_method': 'cod',
      'payment_status': 'pending',
      'subtotal': 450,
      'delivery_fee': 20,
      'total': 470,
      'created_at': '2026-11-24T10:00:00Z',
      'order_items': [
        {'name': 'Tata Salt', 'price': 27, 'qty': 2, 'line_total': 54},
      ],
    });
    expect(o.status, OrderStatus.outForDelivery);
    expect(o.lines.single.lineTotal, 54);
    expect(o.displayNo, '#1001');
    expect(o.isPaid, isFalse);
  });

  test('free delivery threshold', () {
    const s = StoreSettings(deliveryFee: 20, freeDeliveryAbove: 499);
    expect(s.deliveryFeeFor(300), 20);
    expect(s.deliveryFeeFor(499), 0);
  });
}
