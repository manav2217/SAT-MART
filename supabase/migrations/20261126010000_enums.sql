-- Switch fixed-value text columns to Postgres enums.
-- Values are unchanged, so the apps, edge functions and sync agent keep working.
-- Enum values sort in the order declared here (useful for order status).

create type public.user_role as enum ('customer', 'staff', 'owner');
create type public.order_status as enum (
  'pending_payment', 'placed', 'confirmed', 'packed',
  'out_for_delivery', 'ready_for_pickup', 'completed', 'cancelled');
create type public.fulfillment_type as enum ('delivery', 'pickup');
create type public.payment_method_type as enum ('online', 'cod');
create type public.payment_status as enum ('pending', 'paid', 'failed', 'refunded');
create type public.payment_record_status as enum ('created', 'paid', 'failed', 'refunded');
create type public.item_source as enum ('turnover', 'manual');
create type public.sync_status as enum ('running', 'ok', 'error');

grant usage on type public.user_role, public.order_status, public.fulfillment_type,
  public.payment_method_type, public.payment_status, public.payment_record_status,
  public.item_source, public.sync_status
  to anon, authenticated, service_role;

-- profiles.role
alter table public.profiles drop constraint profiles_role_check;
alter table public.profiles alter column role drop default;
alter table public.profiles alter column role type public.user_role using role::public.user_role;
alter table public.profiles alter column role set default 'customer';

-- orders
alter table public.orders drop constraint orders_status_check;
alter table public.orders drop constraint orders_fulfillment_check;
alter table public.orders drop constraint orders_payment_method_check;
alter table public.orders drop constraint orders_payment_status_check;
alter table public.orders alter column status drop default;
alter table public.orders alter column payment_status drop default;
alter table public.orders
  alter column status type public.order_status using status::public.order_status,
  alter column fulfillment type public.fulfillment_type using fulfillment::public.fulfillment_type,
  alter column payment_method type public.payment_method_type using payment_method::public.payment_method_type,
  alter column payment_status type public.payment_status using payment_status::public.payment_status;
alter table public.orders alter column status set default 'placed';
alter table public.orders alter column payment_status set default 'pending';

-- payments.status
alter table public.payments drop constraint payments_status_check;
alter table public.payments alter column status drop default;
alter table public.payments alter column status type public.payment_record_status
  using status::public.payment_record_status;
alter table public.payments alter column status set default 'created';

-- items.source
alter table public.items drop constraint items_source_check;
alter table public.items alter column source drop default;
alter table public.items alter column source type public.item_source using source::public.item_source;
alter table public.items alter column source set default 'manual';

-- sync_runs.status
alter table public.sync_runs drop constraint sync_runs_status_check;
alter table public.sync_runs alter column status drop default;
alter table public.sync_runs alter column status type public.sync_status using status::public.sync_status;
alter table public.sync_runs alter column status set default 'running';

-- place_order inserts text parameters into enum columns, so it needs explicit casts.
-- (Inputs are validated against the allowed values before the cast.)
create or replace function public.place_order(
  p_items jsonb,
  p_fulfillment text,
  p_payment_method text,
  p_address_id uuid default null,
  p_notes text default null
) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_settings public.store_settings;
  v_profile public.profiles;
  v_addr jsonb;
  v_order_id uuid;
  v_order_no bigint;
  v_subtotal numeric(12, 2) := 0;
  v_fee numeric(12, 2) := 0;
  v_total numeric(12, 2);
  r record;
begin
  if v_uid is null then raise exception 'Please sign in to place an order'; end if;

  select * into v_settings from public.store_settings where id = 1;
  if not v_settings.is_open then raise exception 'The store is not taking orders right now'; end if;

  if p_fulfillment not in ('delivery', 'pickup') then raise exception 'Invalid delivery option'; end if;
  if p_fulfillment = 'delivery' and not v_settings.delivery_enabled then
    raise exception 'Home delivery is not available right now';
  end if;
  if p_fulfillment = 'pickup' and not v_settings.pickup_enabled then
    raise exception 'Store pickup is not available right now';
  end if;

  if p_payment_method not in ('online', 'cod') then raise exception 'Invalid payment method'; end if;
  if p_payment_method = 'online' and not v_settings.online_payment_enabled then
    raise exception 'Online payment is not available right now';
  end if;
  if p_payment_method = 'cod' and not v_settings.cod_enabled then
    raise exception 'Cash on delivery is not available right now';
  end if;

  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'Your cart is empty';
  end if;

  select * into v_profile from public.profiles where id = v_uid;

  if p_fulfillment = 'delivery' then
    select to_jsonb(a) - 'user_id' - 'created_at' into v_addr
      from public.addresses a where a.id = p_address_id and a.user_id = v_uid;
    if v_addr is null then raise exception 'Please choose a delivery address'; end if;
    if cardinality(v_settings.delivery_pincodes) > 0
       and not ((v_addr ->> 'pincode') = any (v_settings.delivery_pincodes)) then
      raise exception 'Sorry, we do not deliver to pincode % yet', v_addr ->> 'pincode';
    end if;
  end if;

  insert into public.orders (
    user_id, status, fulfillment, payment_method, payment_status,
    address, customer_name, customer_phone, notes)
  values (
    v_uid,
    (case when p_payment_method = 'online' then 'pending_payment' else 'placed' end)::public.order_status,
    p_fulfillment::public.fulfillment_type, p_payment_method::public.payment_method_type, 'pending',
    v_addr,
    coalesce(v_addr ->> 'recipient_name', v_profile.full_name),
    coalesce(v_addr ->> 'phone', v_profile.phone),
    nullif(trim(p_notes), ''))
  returning id, order_no into v_order_id, v_order_no;

  for r in
    select x.item_id, sum(x.qty) as qty, i.id, i.name, i.unit, i.price, i.mrp, i.stock,
           i.is_active, i.discontinued
      from jsonb_to_recordset(p_items) as x (item_id uuid, qty numeric)
      left join public.items i on i.id = x.item_id
     group by x.item_id, i.id
  loop
    if r.id is null or not r.is_active or r.discontinued then
      raise exception 'An item in your cart is no longer available';
    end if;
    if r.qty is null or r.qty <= 0 then raise exception 'Invalid quantity for %', r.name; end if;
    if r.stock <= 0 then raise exception '% is out of stock', r.name; end if;
    if r.qty > r.stock then
      raise exception 'Only % left of %', trim(trailing '.' from trim(trailing '0' from r.stock::text)), r.name;
    end if;

    insert into public.order_items (order_id, item_id, name, unit, price, mrp, qty, line_total)
    values (v_order_id, r.id, r.name, r.unit, r.price, r.mrp, r.qty, round(r.price * r.qty, 2));
    v_subtotal := v_subtotal + round(r.price * r.qty, 2);
  end loop;

  if v_subtotal < v_settings.min_order_amount then
    raise exception 'Minimum order amount is ₹%', v_settings.min_order_amount;
  end if;

  if p_fulfillment = 'delivery'
     and (v_settings.free_delivery_above is null or v_subtotal < v_settings.free_delivery_above) then
    v_fee := v_settings.delivery_fee;
  end if;
  v_total := v_subtotal + v_fee;

  update public.orders
     set subtotal = v_subtotal, delivery_fee = v_fee, total = v_total
   where id = v_order_id;

  return jsonb_build_object('id', v_order_id, 'order_no', v_order_no, 'total', v_total,
                            'status', case when p_payment_method = 'online' then 'pending_payment' else 'placed' end);
end $$;
