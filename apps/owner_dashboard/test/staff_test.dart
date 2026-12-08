import 'package:flutter_test/flutter_test.dart';
import 'package:owner_dashboard/screens/staff_screen.dart';

void main() {
  test('staff row parses and picks a display name', () {
    final m = StaffMember.fromJson(
        {'id': '1', 'full_name': ' Ravi ', 'email': 'r@x.in', 'phone': null, 'role': 'delivery'});
    expect(m.displayName, 'Ravi');
    expect(m.asProfile.isDelivery, isTrue);
    expect(m.asProfile.roleLabel, 'Delivery');
  });

  test('falls back to email, then phone', () {
    expect(StaffMember.fromJson({'id': '1', 'full_name': '  ', 'email': 'a@b.in', 'role': 'owner'}).displayName, 'a@b.in');
    expect(StaffMember.fromJson({'id': '1', 'phone': '9199', 'role': 'staff'}).displayName, '9199');
    expect(StaffMember.fromJson({'id': '1'}).displayName, 'Unnamed');
  });

  test('legacy staff role shows as Admin; missing role is customer', () {
    expect(StaffMember.fromJson({'id': '1', 'role': 'staff'}).asProfile.roleLabel, 'Admin');
    expect(StaffMember.fromJson({'id': '1'}).asProfile.canUseDashboard, isFalse);
  });
}
