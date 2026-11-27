import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;
import 'package:customer_app/cart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_core/sat_core.dart';

void main() {
  const atta = Item(id: 'a', name: 'Atta', price: 279, mrp: 305, stock: 2);

  test('cart respects stock and totals', () {
    final cart = Cart();
    expect(cart.add(atta), isTrue);
    expect(cart.add(atta), isTrue);
    expect(cart.add(atta), isFalse, reason: 'only 2 in stock');
    expect(cart.count, 2);
    expect(cart.subtotal, 558);
    expect(cart.savings, 52);
    cart.remove(atta);
    expect(cart.toOrderPayload(), [
      {'item_id': 'a', 'qty': 1}
    ]);
  });

  test('pincode response parsing', () {
    const body = '[{"Status":"Success","PostOffice":['
        '{"Name":"Manekbag","District":"Ahmedabad","State":"Gujarat"},'
        '{"Name":"Azad Society","District":"Ahmedabad","State":"Gujarat"},'
        '{"Name":"Manekbag","District":"Ahmedabad","State":"Gujarat"}]}]';
    final info = PincodeLookup.parse('380015', body)!;
    expect(info.city, 'Ahmedabad');
    expect(info.state, 'Gujarat');
    expect(info.areas, ['Azad Society', 'Manekbag']);
    expect(PincodeLookup.parse('999999', '[{"Status":"Error","PostOffice":null}]'), isNull);
    expect(PincodeLookup.isValid('380015'), isTrue);
    expect(PincodeLookup.isValid('012345'), isFalse);
  });

  test('friendly error messages', () {
    final dns = Exception("ClientException with SocketException: Failed host lookup: 'x.supabase.co'");
    expect(isNetworkError(dns), isTrue);
    expect(friendlyError(dns), offlineMessage);
    expect(friendlyError(const AuthException(
            'Error sending confirmation OTP to provider: auth account AC000 does not exist')),
        contains("couldn't send an OTP"));
    expect(friendlyError(const AuthException('Token has expired or is invalid')), contains('OTP is incorrect'));
    expect(friendlyError(const AuthException('Invalid login credentials')), 'Invalid login credentials');
    expect(isNetworkError(const AuthException('Invalid login credentials')), isFalse);
  });
}
