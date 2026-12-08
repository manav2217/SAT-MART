-- Database tests (pgTAP) for place_order, delivery staff and staff roles.
-- Run against a local database:  supabase start && supabase test db
-- Everything runs in one transaction and is rolled back at the end.
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;
select no_plan();

-- ---------------------------------------------------------------------------
-- Fixtures (as the database owner)
-- ---------------------------------------------------------------------------
insert into auth.users (id, email, phone, aud, role) values
  ('a0000000-0000-0000-0000-000000000001', 'admin@test.in', null, 'authenticated', 'authenticated'),
  ('a0000000-0000-0000-0000-000000000002', 'rider@test.in', null, 'authenticated', 'authenticated'),
  ('a0000000-0000-0000-0000-000000000003', null, '919000000003', 'authenticated', 'authenticated'),
  ('a0000000-0000-0000-0000-000000000004', null, '919000000004', 'authenticated', 'authenticated');

select is((select count(*)::int from profiles where id::text like 'a0000000-%'), 4,
  'a profile is created for every new user');

-- Only our admin counts as admin (seed data has none).
update profiles set role = 'customer' where role::text in ('owner', 'staff');
update profiles set role = 'owner'    where id = 'a0000000-0000-0000-0000-000000000001';
update profiles set role = 'delivery' where id = 'a0000000-0000-0000-0000-000000000002';

update store_settings set is_open = true, delivery_enabled = true, pickup_enabled = true,
  cod_enabled = true, online_payment_enabled = true, delivery_fee = 20,
  free_delivery_above = 499, min_order_amount = 0, delivery_pincodes = '{}' where id = 1;

insert into items (id, name, price, mrp, stock, is_active, discontinued, source) values
  ('b0000000-0000-0000-0000-000000000001', 'Test Atta',        100, 120,  10, true,  false, 'manual'),
  ('b0000000-0000-0000-0000-000000000002', 'Test Ghee',        250, 260,   2, true,  false, 'manual'),
  ('b0000000-0000-0000-0000-000000000003', 'Hidden item',       50,  50,  10, false, false, 'manual'),
  ('b0000000-0000-0000-0000-000000000004', 'Discontinued item', 50,  50,  10, true,  true,  'manual'),
  ('b0000000-0000-0000-0000-000000000005', 'Sold out item',     50,  50,   0, true,  false, 'manual'),
  ('b0000000-0000-0000-0000-000000000006', 'Bulk sugar',        10,  12, 5000, true, false, 'manual');

insert into addresses (id, user_id, recipient_name, phone, line1, city, pincode) values
  ('c0000000-0000-0000-0000-000000000003', 'a0000000-0000-0000-0000-000000000003', 'Cust Three', '9000000003', '1 Main Rd', 'Ahmedabad', '380015'),
  ('c0000000-0000-0000-0000-000000000004', 'a0000000-0000-0000-0000-000000000004', 'Cust Four',  '9000000004', '2 Main Rd', 'Ahmedabad', '380015');

-- ---------------------------------------------------------------------------
-- place_order as customer 3
-- ---------------------------------------------------------------------------
set local role authenticated;
set local request.jwt.claims to '{"sub":"a0000000-0000-0000-0000-000000000003","role":"authenticated"}';

select throws_ok($$ select place_order('[]'::jsonb, 'delivery', 'cod', 'c0000000-0000-0000-0000-000000000003') $$,
  'P0001', 'Your cart is empty', 'empty cart is refused');

select throws_ok($$ select place_order('[{"item_id":"b0000000-0000-0000-0000-000000000002","qty":3}]', 'pickup', 'cod') $$,
  'P0001', 'Only 2 left of Test Ghee', 'cannot order more than the stock');

select throws_ok($$ select place_order('[{"item_id":"b0000000-0000-0000-0000-000000000003","qty":1}]', 'pickup', 'cod') $$,
  'P0001', 'An item in your cart is no longer available', 'hidden items cannot be ordered');

select throws_ok($$ select place_order('[{"item_id":"b0000000-0000-0000-0000-000000000004","qty":1}]', 'pickup', 'cod') $$,
  'P0001', 'An item in your cart is no longer available', 'discontinued items cannot be ordered');

select throws_ok($$ select place_order('[{"item_id":"b0000000-0000-0000-0000-0000000000ff","qty":1}]', 'pickup', 'cod') $$,
  'P0001', 'An item in your cart is no longer available', 'unknown items cannot be ordered');

select throws_ok($$ select place_order('[{"item_id":"b0000000-0000-0000-0000-000000000005","qty":1}]', 'pickup', 'cod') $$,
  'P0001', 'Sold out item is out of stock', 'sold-out items cannot be ordered');

select throws_ok($$ select place_order('[{"item_id":"b0000000-0000-0000-0000-000000000001","qty":0}]', 'pickup', 'cod') $$,
  'P0001', 'Invalid quantity for Test Atta', 'zero quantity is refused');

select throws_ok($$ select place_order('[{"item_id":"b0000000-0000-0000-0000-000000000001","qty":-2}]', 'pickup', 'cod') $$,
  'P0001', 'Invalid quantity for Test Atta', 'negative quantity is refused');

select throws_ok($$ select place_order('[{"item_id":"b0000000-0000-0000-0000-000000000006","qty":1001}]', 'pickup', 'cod') $$,
  'P0001', 'Quantity too large for Bulk sugar', 'more than 1000 of one item is refused');

select throws_ok($$ select place_order('[{"item_id":"b0000000-0000-0000-0000-000000000001","qty":1}]', 'delivery', 'cod', 'c0000000-0000-0000-0000-000000000004') $$,
  'P0001', 'Please choose a delivery address', 'another customer''s address cannot be used');

select throws_ok($$ select place_order('[{"item_id":"b0000000-0000-0000-0000-000000000001","qty":1}]', 'delivery', 'cod') $$,
  'P0001', 'Please choose a delivery address', 'delivery needs an address');

select throws_ok($$ select place_order('[{"item_id":"b0000000-0000-0000-0000-000000000001","qty":1}]', 'drone', 'cod') $$,
  'P0001', 'Invalid delivery option', 'unknown delivery option');

select throws_ok($$ select place_order('[{"item_id":"b0000000-0000-0000-0000-000000000001","qty":1}]', 'pickup', 'bitcoin') $$,
  'P0001', 'Invalid payment method', 'unknown payment method');

select throws_ok($$ select place_order((select jsonb_agg(jsonb_build_object('item_id', gen_random_uuid(), 'qty', 1)) from generate_series(1, 101)), 'pickup', 'cod') $$,
  'P0001', 'Too many different items in one order (max 100)', 'more than 100 lines is refused');

-- Server prices: the client sends only ids and quantities.
select is(
  (select (place_order('[{"item_id":"b0000000-0000-0000-0000-000000000001","qty":2}]', 'delivery', 'cod',
                       'c0000000-0000-0000-0000-000000000003', '  ') ->> 'total')::numeric),
  220.00::numeric, 'delivery below 499: 2 x 100 + 20 fee');

select is((select row(subtotal, delivery_fee, total, status::text, notes) from orders
            where user_id = 'a0000000-0000-0000-0000-000000000003' order by created_at desc limit 1)::text,
  row(200.00::numeric, 20.00::numeric, 220.00::numeric, 'placed', null::text)::text,
  'order row has server totals, status placed, blank note stored as null');

select is((select (place_order('[{"item_id":"b0000000-0000-0000-0000-000000000002","qty":2}]', 'delivery', 'cod',
                               'c0000000-0000-0000-0000-000000000003') ->> 'total')::numeric),
  500.00::numeric, 'delivery at 499 or more is free');

select is((select (place_order('[{"item_id":"b0000000-0000-0000-0000-000000000001","qty":1}]', 'pickup', 'cod') ->> 'total')::numeric),
  100.00::numeric, 'pickup has no delivery fee');

select lives_ok($$ select place_order('[{"item_id":"b0000000-0000-0000-0000-000000000001","qty":1},
                                        {"item_id":"b0000000-0000-0000-0000-000000000001","qty":2}]', 'pickup', 'cod') $$,
  'repeated lines are accepted');
select is((select qty from order_items oi join orders o on o.id = oi.order_id
            where o.user_id = 'a0000000-0000-0000-0000-000000000003' order by o.created_at desc, o.order_no desc limit 1),
  3.000::numeric, 'repeated lines are merged into one');

-- Store-wide settings (changed as the owner, then checked as the customer).
reset role;
update store_settings set min_order_amount = 1000 where id = 1;
set local role authenticated;
select throws_ok($$ select place_order('[{"item_id":"b0000000-0000-0000-0000-000000000001","qty":1}]', 'pickup', 'cod') $$,
  'P0001', 'Minimum order amount is ₹1000.00', 'minimum order amount');

reset role;
update store_settings set min_order_amount = 0, delivery_pincodes = '{380001}' where id = 1;
set local role authenticated;
select throws_ok($$ select place_order('[{"item_id":"b0000000-0000-0000-0000-000000000001","qty":1}]', 'delivery', 'cod', 'c0000000-0000-0000-0000-000000000003') $$,
  'P0001', 'Sorry, we do not deliver to pincode 380015 yet', 'pincode outside the delivery area');

reset role;
update store_settings set delivery_pincodes = '{}', is_open = false where id = 1;
set local role authenticated;
select throws_ok($$ select place_order('[{"item_id":"b0000000-0000-0000-0000-000000000001","qty":1}]', 'pickup', 'cod') $$,
  'P0001', 'The store is not taking orders right now', 'closed store');

reset role;
update store_settings set is_open = true, delivery_enabled = false, cod_enabled = false where id = 1;
set local role authenticated;
select throws_ok($$ select place_order('[{"item_id":"b0000000-0000-0000-0000-000000000001","qty":1}]', 'delivery', 'online', 'c0000000-0000-0000-0000-000000000003') $$,
  'P0001', 'Home delivery is not available right now', 'delivery switched off');
select throws_ok($$ select place_order('[{"item_id":"b0000000-0000-0000-0000-000000000001","qty":1}]', 'pickup', 'cod') $$,
  'P0001', 'Cash on delivery is not available right now', 'cash switched off');

reset role;
update store_settings set delivery_enabled = true, cod_enabled = true where id = 1;

-- Customers can't change their own role (only name and phone are writable).
set local role authenticated;
select throws_ok($$ update profiles set role = 'owner' where id = 'a0000000-0000-0000-0000-000000000003' $$,
  '42501', null, 'customer cannot make themselves admin');

-- ---------------------------------------------------------------------------
-- Customer 4: online payment and the order rate limit (5 per 10 minutes)
-- ---------------------------------------------------------------------------
set local request.jwt.claims to '{"sub":"a0000000-0000-0000-0000-000000000004","role":"authenticated"}';
select is((select place_order('[{"item_id":"b0000000-0000-0000-0000-000000000001","qty":1}]', 'pickup', 'online') ->> 'status'),
  'pending_payment', 'online orders wait for payment');
select lives_ok($$ select place_order('[{"item_id":"b0000000-0000-0000-0000-000000000006","qty":1}]', 'pickup', 'cod') $$, 'order 2');
select lives_ok($$ select place_order('[{"item_id":"b0000000-0000-0000-0000-000000000006","qty":1}]', 'pickup', 'cod') $$, 'order 3');
select lives_ok($$ select place_order('[{"item_id":"b0000000-0000-0000-0000-000000000006","qty":1}]', 'pickup', 'cod') $$, 'order 4');
select lives_ok($$ select place_order('[{"item_id":"b0000000-0000-0000-0000-000000000006","qty":1}]', 'pickup', 'cod') $$, 'order 5');
select throws_ok($$ select place_order('[{"item_id":"b0000000-0000-0000-0000-000000000006","qty":1}]', 'pickup', 'cod') $$,
  'P0001', 'Too many orders in a short time. Please wait a few minutes and try again.', 'sixth order in 10 minutes is refused');

-- Not signed in.
reset role;
set local role anon;
set local request.jwt.claims to '{"role":"anon"}';
select throws_ok($$ select place_order('[{"item_id":"b0000000-0000-0000-0000-000000000001","qty":1}]', 'pickup', 'cod') $$,
  '42501', null, 'guests cannot place orders');

-- ---------------------------------------------------------------------------
-- Delivery staff
-- ---------------------------------------------------------------------------
reset role;
insert into orders (id, user_id, status, fulfillment, payment_method, payment_status, subtotal, total, customer_name, address) values
  ('d0000000-0000-0000-0000-000000000001', 'a0000000-0000-0000-0000-000000000003', 'packed',  'delivery', 'cod',    'pending', 300, 320, 'Cust Three', '{"recipient_name":"Cust Three","phone":"9000000003","line1":"1 Main Rd","city":"Ahmedabad","pincode":"380015"}'),
  ('d0000000-0000-0000-0000-000000000002', 'a0000000-0000-0000-0000-000000000003', 'packed',  'pickup',   'cod',    'pending', 100, 100, 'Cust Three', null),
  ('d0000000-0000-0000-0000-000000000003', 'a0000000-0000-0000-0000-000000000003', 'placed',  'delivery', 'cod',    'pending', 100, 120, 'Cust Three', null),
  ('d0000000-0000-0000-0000-000000000004', 'a0000000-0000-0000-0000-000000000003', 'packed',  'delivery', 'online', 'paid',    500, 500, 'Cust Three', null);
insert into orders (id, user_id, status, fulfillment, payment_method, payment_status, subtotal, total, updated_at) values
  ('d0000000-0000-0000-0000-000000000005', 'a0000000-0000-0000-0000-000000000003', 'completed', 'delivery', 'cod', 'paid', 100, 120, now() - interval '3 days');
insert into order_items (order_id, item_id, name, price, qty, line_total) values
  ('d0000000-0000-0000-0000-000000000001', 'b0000000-0000-0000-0000-000000000001', 'Test Atta', 100, 3, 300),
  ('d0000000-0000-0000-0000-000000000003', 'b0000000-0000-0000-0000-000000000001', 'Test Atta', 100, 1, 100);

set local role authenticated;
set local request.jwt.claims to '{"sub":"a0000000-0000-0000-0000-000000000002","role":"authenticated"}';

select ok(private.is_delivery(), 'rider is delivery staff');
select ok(not private.is_staff(), 'rider is not an admin');

select results_eq(
  $$ select id from orders where id::text like 'd0000000-%' order by id $$,
  $$ values ('d0000000-0000-0000-0000-000000000001'::uuid), ('d0000000-0000-0000-0000-000000000004'::uuid) $$,
  'rider sees only packed home-delivery orders (not pickup, not new, not old deliveries)');
select is((select count(*)::int from orders where user_id = 'a0000000-0000-0000-0000-000000000004'), 0,
  'rider does not see other customers'' new orders');
select is((select count(*)::int from order_items where order_id = 'd0000000-0000-0000-0000-000000000001'), 1,
  'rider sees the items of an order to deliver');
select is((select count(*)::int from order_items where order_id = 'd0000000-0000-0000-0000-000000000003'), 0,
  'rider cannot see items of other orders');

select throws_ok($$ select delivery_update_order('d0000000-0000-0000-0000-000000000001', 'delivered') $$,
  'P0001', 'Mark the order "Out for delivery" first', 'cannot deliver before going out');
select throws_ok($$ select delivery_update_order('d0000000-0000-0000-0000-000000000001', 'cash_received') $$,
  'P0001', 'Collect cash only when delivering the order', 'no cash before leaving');
select throws_ok($$ select delivery_update_order('d0000000-0000-0000-0000-000000000002', 'out_for_delivery') $$,
  'P0001', 'Order not found', 'pickup orders are not for delivery staff');
select throws_ok($$ select delivery_update_order('d0000000-0000-0000-0000-000000000003', 'out_for_delivery') $$,
  'P0001', 'This order is not packed yet', 'new orders cannot be taken out');
select throws_ok($$ select delivery_update_order('d0000000-0000-0000-0000-000000000004', 'teleport') $$,
  'P0001', 'Unknown action', 'unknown action');

select lives_ok($$ select delivery_update_order('d0000000-0000-0000-0000-000000000001', 'out_for_delivery') $$, 'start delivery');
select lives_ok($$ select delivery_update_order('d0000000-0000-0000-0000-000000000001', 'cash_received') $$, 'cash received');
select throws_ok($$ select delivery_update_order('d0000000-0000-0000-0000-000000000001', 'cash_received') $$,
  'P0001', 'Payment is already marked as received', 'cash cannot be received twice');
select lives_ok($$ select delivery_update_order('d0000000-0000-0000-0000-000000000001', 'delivered') $$, 'delivered');
select is((select status::text || '/' || payment_status::text from orders where id = 'd0000000-0000-0000-0000-000000000001'),
  'completed/paid', 'order is completed and paid');
select is((select count(*)::int from orders where id = 'd0000000-0000-0000-0000-000000000001'), 1,
  'rider still sees today''s delivered order');

select lives_ok($$ select delivery_update_order('d0000000-0000-0000-0000-000000000004', 'out_for_delivery') $$, 'start a paid delivery');
select throws_ok($$ select delivery_update_order('d0000000-0000-0000-0000-000000000004', 'cash_received') $$,
  'P0001', 'This order was paid online', 'no cash for online-paid orders');

-- No direct writes: RLS gives delivery staff no UPDATE rights on orders.
update orders set total = 1 where id = 'd0000000-0000-0000-0000-000000000004';
reset role;
select is((select total from orders where id = 'd0000000-0000-0000-0000-000000000004'), 500.00::numeric,
  'rider cannot edit orders directly');
set local role authenticated;

select throws_ok($$ select staff_list() $$, 'P0001', 'Not allowed', 'rider cannot list staff');
select throws_ok($$ select set_staff_role('a0000000-0000-0000-0000-000000000002', 'owner') $$,
  'P0001', 'Not allowed', 'rider cannot make themselves admin');
select throws_ok($$ select dashboard_stats() $$, 'P0001', 'Not allowed', 'rider cannot see sales figures');
select lives_ok($$ select register_device_token(repeat('f', 22), 'dashboard', 'web') $$,
  'rider can turn on dashboard notifications');

-- Customers can't use delivery actions or dashboard notifications.
set local request.jwt.claims to '{"sub":"a0000000-0000-0000-0000-000000000003","role":"authenticated"}';
select throws_ok($$ select delivery_update_order('d0000000-0000-0000-0000-000000000004', 'delivered') $$,
  'P0001', 'Not allowed', 'customer cannot use delivery actions');
select throws_ok($$ select register_device_token(repeat('e', 22), 'dashboard', 'web') $$,
  'P0001', 'Not allowed', 'customer cannot register for dashboard alerts');

-- ---------------------------------------------------------------------------
-- Staff roles (as the admin)
-- ---------------------------------------------------------------------------
set local request.jwt.claims to '{"sub":"a0000000-0000-0000-0000-000000000001","role":"authenticated"}';
select is((select count(*)::int from staff_list()), 2, 'staff list has the admin and the rider');
select throws_ok($$ select set_staff_role('a0000000-0000-0000-0000-000000000001', 'delivery') $$,
  'P0001', 'You cannot remove your own admin access', 'admin cannot demote themselves');
select throws_ok($$ select set_staff_role('a0000000-0000-0000-0000-000000000003', 'staff') $$,
  'P0001', 'Choose Admin or Delivery', 'only Admin, Delivery or removal');
select throws_ok($$ select set_staff_role('a0000000-0000-0000-0000-0000000000ff', 'delivery') $$,
  'P0001', 'This person was not found', 'unknown person');
select lives_ok($$ select set_staff_role('a0000000-0000-0000-0000-000000000003', 'delivery') $$, 'add a delivery person');
select lives_ok($$ select set_staff_role('a0000000-0000-0000-0000-000000000003', 'owner') $$, 'make them admin');
select lives_ok($$ select set_staff_role('a0000000-0000-0000-0000-000000000003', 'customer') $$, 'remove their access');
select is((select role::text from profiles where id = 'a0000000-0000-0000-0000-000000000003'), 'customer',
  'removed staff are customers again');

-- The last admin can't be removed, even by another code path.
reset role;
update profiles set role = 'owner' where id = 'a0000000-0000-0000-0000-000000000004';
set local role authenticated;
set local request.jwt.claims to '{"sub":"a0000000-0000-0000-0000-000000000004","role":"authenticated"}';
select lives_ok($$ select set_staff_role('a0000000-0000-0000-0000-000000000001', 'delivery') $$,
  'with two admins, one can be changed');
select throws_ok($$ select set_staff_role('a0000000-0000-0000-0000-000000000004', 'customer') $$,
  'P0001', 'You cannot remove your own admin access', 'still cannot remove yourself');

-- ---------------------------------------------------------------------------
-- App error reports
-- ---------------------------------------------------------------------------
set local request.jwt.claims to '{"sub":"a0000000-0000-0000-0000-000000000003","role":"authenticated"}';
select lives_ok($$ select report_app_error('customer', 'StateError: boom', 'checkout', 'android', '1.0.0') $$,
  'customers can report errors');
select lives_ok($$ select report_app_error('hacker', 'x') $$, 'unknown app is ignored without an error');
select lives_ok($$ select report_app_error('customer', '   ') $$, 'empty message is ignored');
select lives_ok($$ select report_app_error('customer', repeat('x', 5000)) $$, 'very long message is accepted');
select is((select count(*)::int from app_errors), 0, 'customers cannot read error reports');
select throws_ok($$ insert into app_errors (app, message) values ('customer', 'x') $$,
  '42501', null, 'no direct inserts');
select lives_ok($$ select report_app_error('customer', 'flood ' || g) from generate_series(1, 40) g $$,
  'flooding does not fail');

reset role;
select is((select count(*)::int from app_errors where user_id = 'a0000000-0000-0000-0000-000000000003'), 30,
  'at most 30 reports per user per 10 minutes');
select is((select max(length(message)) from app_errors), 2000, 'messages are cut to 2000 characters');
select is((select count(*)::int from app_errors where app = 'hacker' or trim(message) = ''), 0,
  'junk reports were not stored');

set local role authenticated;
set local request.jwt.claims to '{"sub":"a0000000-0000-0000-0000-000000000004","role":"authenticated"}';
select ok((select count(*) from app_errors) > 0, 'admins can read error reports');

set local role anon;
set local request.jwt.claims to '{"role":"anon"}';
select lives_ok($$ select report_app_error('customer', 'guest error') $$, 'guests can report errors too');

select * from finish();
rollback;
