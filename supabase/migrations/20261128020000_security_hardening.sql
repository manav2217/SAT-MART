-- Security & performance hardening (from Supabase advisors + manual review).

-- ---------------------------------------------------------------------------
-- 1. Internal helpers out of the public API.
--    Functions in "public" are callable as /rest/v1/rpc/<name>. Moving them keeps
--    every policy and trigger working (they reference the function, not its name).
-- ---------------------------------------------------------------------------
create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to anon, authenticated, service_role;

alter function public.is_staff() set schema private;
alter function public.handle_new_user() set schema private;
alter function public.notify_order_change() set schema private;
alter function public.log_staff_notification() set schema private;

-- is_staff() is evaluated inside access rules, so API roles must be able to run it.
grant execute on function private.is_staff() to anon, authenticated, service_role;
revoke execute on function private.handle_new_user() from public, anon, authenticated;
revoke execute on function private.notify_order_change() from public, anon, authenticated;
revoke execute on function private.log_staff_notification() from public, anon, authenticated;

-- Functions that call is_staff() by name:
create or replace function public.dashboard_stats() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_today timestamptz := date_trunc('day', now() at time zone 'Asia/Kolkata') at time zone 'Asia/Kolkata';
  v jsonb;
begin
  if not private.is_staff() then raise exception 'Not allowed'; end if;

  select jsonb_build_object(
    'today_orders', (select count(*) from orders
                      where created_at >= v_today and status not in ('pending_payment', 'cancelled')),
    'today_revenue', (select coalesce(sum(total), 0) from orders
                      where created_at >= v_today and status not in ('pending_payment', 'cancelled')),
    'open_orders', (select count(*) from orders
                    where status in ('placed', 'confirmed', 'packed', 'out_for_delivery', 'ready_for_pickup')),
    'new_orders', (select count(*) from orders where status = 'placed'),
    'low_stock', (select count(*) from items where is_active and not discontinued and stock <= 5),
    'total_items', (select count(*) from items where is_active and not discontinued),
    'customers', (select count(*) from profiles where role = 'customer'),
    'last_sync', (select to_jsonb(s) from sync_runs s order by started_at desc limit 1),
    'last_7_days', (
      select coalesce(jsonb_agg(jsonb_build_object('day', d.day, 'orders', coalesce(o.cnt, 0),
                                                   'revenue', coalesce(o.rev, 0)) order by d.day), '[]')
        from generate_series((v_today - interval '6 days'), v_today, interval '1 day') as d(day)
        left join (
          select date_trunc('day', created_at at time zone 'Asia/Kolkata') at time zone 'Asia/Kolkata' as day,
                 count(*) as cnt, sum(total) as rev
            from orders
           where created_at >= v_today - interval '6 days'
             and status not in ('pending_payment', 'cancelled')
           group by 1
        ) o on o.day = d.day),
    'top_items', (
      select coalesce(jsonb_agg(t), '[]') from (
        select oi.name, sum(oi.qty) as qty, sum(oi.line_total) as revenue
          from order_items oi join orders o on o.id = oi.order_id
         where o.created_at >= now() - interval '30 days'
           and o.status not in ('pending_payment', 'cancelled')
         group by oi.name order by sum(oi.line_total) desc limit 8) t)
  ) into v;
  return v;
end $$;

create or replace function public.register_device_token(p_token text, p_app text, p_platform text default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  if coalesce(length(p_token), 0) < 20 then raise exception 'Invalid token'; end if;
  if p_app not in ('customer', 'dashboard') then raise exception 'Invalid app'; end if;
  if p_app = 'dashboard' and not private.is_staff() then raise exception 'Not allowed'; end if;
  insert into public.device_tokens (token, user_id, app, platform, updated_at)
  values (p_token, auth.uid(), p_app, p_platform, now())
  on conflict (token) do update
    set user_id = excluded.user_id, app = excluded.app,
        platform = excluded.platform, updated_at = now();
end $$;

-- ---------------------------------------------------------------------------
-- 2. Pin search_path on the remaining helper (advisor: function_search_path_mutable).
-- ---------------------------------------------------------------------------
alter function public.set_updated_at() set search_path = '';

-- ---------------------------------------------------------------------------
-- 3. Order abuse limits (5 orders / 10 min per customer, max 100 lines, qty <= 1000).
-- ---------------------------------------------------------------------------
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

  -- Abuse limits: stop scripted order spam and absurd carts.
  if (select count(*) from public.orders
       where user_id = v_uid and created_at > now() - interval '10 minutes') >= 5 then
    raise exception 'Too many orders in a short time. Please wait a few minutes and try again.';
  end if;
  if jsonb_typeof(p_items) = 'array' and jsonb_array_length(p_items) > 100 then
    raise exception 'Too many different items in one order (max 100)';
  end if;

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
    if r.qty > 1000 then raise exception 'Quantity too large for %', r.name; end if;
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

-- ---------------------------------------------------------------------------
-- 4. Faster access rules: evaluate auth.uid()/is_staff() once per query
--    ("(select ...)" = init plan) instead of once per row, and split FOR ALL
--    write rules so reads are checked by a single policy.
-- ---------------------------------------------------------------------------
drop policy "profiles read" on public.profiles;
drop policy "profiles update own" on public.profiles;
create policy "profiles read" on public.profiles for select
  using (id = (select auth.uid()) or (select private.is_staff()));
create policy "profiles update own" on public.profiles for update
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

drop policy "settings write" on public.store_settings;
create policy "settings write" on public.store_settings for update
  using ((select private.is_staff())) with check ((select private.is_staff()));

drop policy "categories read" on public.categories;
drop policy "categories write" on public.categories;
create policy "categories read" on public.categories for select
  using (is_active or (select private.is_staff()));
create policy "categories insert" on public.categories for insert
  with check ((select private.is_staff()));
create policy "categories update" on public.categories for update
  using ((select private.is_staff())) with check ((select private.is_staff()));
create policy "categories delete" on public.categories for delete
  using ((select private.is_staff()));

drop policy "items read" on public.items;
drop policy "items write" on public.items;
create policy "items read" on public.items for select
  using ((is_active and not discontinued) or (select private.is_staff()));
create policy "items insert" on public.items for insert
  with check ((select private.is_staff()));
create policy "items update" on public.items for update
  using ((select private.is_staff())) with check ((select private.is_staff()));
create policy "items delete" on public.items for delete
  using ((select private.is_staff()));

drop policy "banners read" on public.banners;
drop policy "banners write" on public.banners;
create policy "banners read" on public.banners for select
  using (is_active or (select private.is_staff()));
create policy "banners insert" on public.banners for insert
  with check ((select private.is_staff()));
create policy "banners update" on public.banners for update
  using ((select private.is_staff())) with check ((select private.is_staff()));
create policy "banners delete" on public.banners for delete
  using ((select private.is_staff()));

drop policy "addresses own" on public.addresses;
create policy "addresses own" on public.addresses for all
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

drop policy "orders read" on public.orders;
drop policy "orders staff update" on public.orders;
create policy "orders read" on public.orders for select
  using (user_id = (select auth.uid()) or (select private.is_staff()));
create policy "orders staff update" on public.orders for update
  using ((select private.is_staff())) with check ((select private.is_staff()));

drop policy "order_items read" on public.order_items;
create policy "order_items read" on public.order_items for select
  using (exists (
    select 1 from public.orders o
    where o.id = order_id and (o.user_id = (select auth.uid()) or (select private.is_staff()))
  ));

drop policy "payments read" on public.payments;
create policy "payments read" on public.payments for select
  using ((select private.is_staff()) or exists (
    select 1 from public.orders o where o.id = order_id and o.user_id = (select auth.uid())
  ));

drop policy "sync_runs read" on public.sync_runs;
create policy "sync_runs read" on public.sync_runs for select using ((select private.is_staff()));

drop policy "device_tokens own read" on public.device_tokens;
create policy "device_tokens own read" on public.device_tokens for select
  using (user_id = (select auth.uid()));

drop policy "staff_notifications read" on public.staff_notifications;
drop policy "staff_notifications mark read" on public.staff_notifications;
create policy "staff_notifications read" on public.staff_notifications for select
  using ((select private.is_staff()));
create policy "staff_notifications mark read" on public.staff_notifications for update
  using ((select private.is_staff())) with check ((select private.is_staff()));

-- ---------------------------------------------------------------------------
-- 5. Indexes for foreign keys (advisor: unindexed_foreign_keys).
-- ---------------------------------------------------------------------------
create index if not exists banners_category_idx on public.banners (category_id);
create index if not exists staff_notifications_order_idx on public.staff_notifications (order_id);
