-- SAT MART initial schema
-- Run with `supabase db push`, or paste into Supabase Dashboard > SQL Editor.

create extension if not exists pg_trgm with schema extensions;

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------
create or replace function public.set_updated_at() returns trigger
language plpgsql as $$
begin
  new.updated_at = now();
  return new;
end $$;

-- ---------------------------------------------------------------------------
-- Profiles (one per auth user). role: customer | staff | owner
-- ---------------------------------------------------------------------------
create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  full_name text,
  phone text,
  email text,
  role text not null default 'customer' check (role in ('customer', 'staff', 'owner')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create trigger profiles_updated_at before update on public.profiles
  for each row execute function public.set_updated_at();

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, phone, email, full_name)
  values (new.id, new.phone, new.email, new.raw_user_meta_data ->> 'full_name')
  on conflict (id) do nothing;
  return new;
end $$;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

create or replace function public.is_staff() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.profiles where id = auth.uid() and role in ('owner', 'staff')
  );
$$;

-- ---------------------------------------------------------------------------
-- Store settings (single row, id = 1)
-- ---------------------------------------------------------------------------
create table public.store_settings (
  id int primary key default 1 check (id = 1),
  store_name text not null default 'SAT MART',
  phone text,
  address text,
  is_open boolean not null default true,
  delivery_enabled boolean not null default true,
  pickup_enabled boolean not null default true,
  cod_enabled boolean not null default true,
  online_payment_enabled boolean not null default true,
  delivery_fee numeric(10, 2) not null default 20,
  free_delivery_above numeric(10, 2) default 499,
  min_order_amount numeric(10, 2) not null default 0,
  delivery_pincodes text[] not null default '{}',
  updated_at timestamptz not null default now()
);
create trigger store_settings_updated_at before update on public.store_settings
  for each row execute function public.set_updated_at();
insert into public.store_settings (id) values (1) on conflict do nothing;

-- ---------------------------------------------------------------------------
-- Catalog
-- external_id = item/group code in Turnover Center (used by the sync agent)
-- ---------------------------------------------------------------------------
create table public.categories (
  id uuid primary key default gen_random_uuid(),
  external_id text unique,
  name text not null,
  image_url text,
  sort_order int not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create trigger categories_updated_at before update on public.categories
  for each row execute function public.set_updated_at();

create table public.items (
  id uuid primary key default gen_random_uuid(),
  external_id text unique,
  barcode text,
  name text not null,
  description text,
  category_id uuid references public.categories (id) on delete set null,
  brand text,
  unit text,
  mrp numeric(10, 2) not null default 0,
  price numeric(10, 2) not null default 0 check (price >= 0),
  stock numeric(12, 3) not null default 0,
  gst_rate numeric(5, 2) not null default 0,
  image_url text,
  -- owner's switch: show/hide in the app
  is_active boolean not null default true,
  is_featured boolean not null default false,
  -- set by the sync agent when the item disappears from Turnover Center
  discontinued boolean not null default false,
  source text not null default 'manual' check (source in ('turnover', 'manual')),
  synced_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index items_category_idx on public.items (category_id);
create index items_barcode_idx on public.items (barcode);
create index items_name_trgm_idx on public.items using gin (name extensions.gin_trgm_ops);
create trigger items_updated_at before update on public.items
  for each row execute function public.set_updated_at();

create table public.banners (
  id uuid primary key default gen_random_uuid(),
  title text,
  image_url text not null,
  category_id uuid references public.categories (id) on delete set null,
  sort_order int not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Customers' addresses
-- ---------------------------------------------------------------------------
create table public.addresses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  label text not null default 'Home',
  recipient_name text not null,
  phone text not null,
  line1 text not null,
  line2 text,
  landmark text,
  city text not null,
  pincode text not null,
  is_default boolean not null default false,
  created_at timestamptz not null default now()
);
create index addresses_user_idx on public.addresses (user_id);

-- ---------------------------------------------------------------------------
-- Orders
-- ---------------------------------------------------------------------------
create table public.orders (
  id uuid primary key default gen_random_uuid(),
  order_no bigint generated always as identity (start with 1001) unique,
  user_id uuid not null references auth.users (id),
  status text not null default 'placed' check (status in (
    'pending_payment', 'placed', 'confirmed', 'packed',
    'out_for_delivery', 'ready_for_pickup', 'completed', 'cancelled')),
  fulfillment text not null check (fulfillment in ('delivery', 'pickup')),
  payment_method text not null check (payment_method in ('online', 'cod')),
  payment_status text not null default 'pending'
    check (payment_status in ('pending', 'paid', 'failed', 'refunded')),
  subtotal numeric(12, 2) not null default 0,
  delivery_fee numeric(12, 2) not null default 0,
  total numeric(12, 2) not null default 0,
  address jsonb,            -- snapshot of the delivery address
  customer_name text,
  customer_phone text,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index orders_user_idx on public.orders (user_id, created_at desc);
create index orders_status_idx on public.orders (status, created_at desc);
create trigger orders_updated_at before update on public.orders
  for each row execute function public.set_updated_at();

create table public.order_items (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders (id) on delete cascade,
  item_id uuid references public.items (id) on delete set null,
  name text not null,
  unit text,
  price numeric(10, 2) not null,
  mrp numeric(10, 2) not null default 0,
  qty numeric(12, 3) not null check (qty > 0),
  line_total numeric(12, 2) not null
);
create index order_items_order_idx on public.order_items (order_id);
create index order_items_item_idx on public.order_items (item_id);

create table public.payments (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders (id) on delete cascade,
  provider text not null default 'razorpay',
  provider_order_id text unique,
  provider_payment_id text,
  amount numeric(12, 2) not null,
  status text not null default 'created' check (status in ('created', 'paid', 'failed', 'refunded')),
  raw jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index payments_order_idx on public.payments (order_id);
create trigger payments_updated_at before update on public.payments
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- Sync log (written by the Turnover Center sync agent)
-- ---------------------------------------------------------------------------
create table public.sync_runs (
  id bigint generated always as identity primary key,
  started_at timestamptz not null default now(),
  finished_at timestamptz,
  status text not null default 'running' check (status in ('running', 'ok', 'error')),
  items_upserted int not null default 0,
  items_discontinued int not null default 0,
  message text
);

-- ---------------------------------------------------------------------------
-- Row level security
-- ---------------------------------------------------------------------------
alter table public.profiles enable row level security;
alter table public.store_settings enable row level security;
alter table public.categories enable row level security;
alter table public.items enable row level security;
alter table public.banners enable row level security;
alter table public.addresses enable row level security;
alter table public.orders enable row level security;
alter table public.order_items enable row level security;
alter table public.payments enable row level security;
alter table public.sync_runs enable row level security;

-- profiles: see/edit own; staff see all. Only name/phone are editable from apps;
-- roles are changed with SQL (see README).
create policy "profiles read" on public.profiles for select
  using (id = auth.uid() or public.is_staff());
create policy "profiles update own" on public.profiles for update
  using (id = auth.uid()) with check (id = auth.uid());
revoke update on public.profiles from authenticated, anon;
grant update (full_name, phone) on public.profiles to authenticated;

-- public catalog
create policy "settings read" on public.store_settings for select using (true);
create policy "settings write" on public.store_settings for update using (public.is_staff());

create policy "categories read" on public.categories for select
  using (is_active or public.is_staff());
create policy "categories write" on public.categories for all
  using (public.is_staff()) with check (public.is_staff());

create policy "items read" on public.items for select
  using ((is_active and not discontinued) or public.is_staff());
create policy "items write" on public.items for all
  using (public.is_staff()) with check (public.is_staff());

create policy "banners read" on public.banners for select
  using (is_active or public.is_staff());
create policy "banners write" on public.banners for all
  using (public.is_staff()) with check (public.is_staff());

-- addresses: own only
create policy "addresses own" on public.addresses for all
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- orders: customers read their own (created only through place_order),
-- staff read/update all.
create policy "orders read" on public.orders for select
  using (user_id = auth.uid() or public.is_staff());
create policy "orders staff update" on public.orders for update
  using (public.is_staff()) with check (public.is_staff());

create policy "order_items read" on public.order_items for select
  using (exists (
    select 1 from public.orders o
    where o.id = order_id and (o.user_id = auth.uid() or public.is_staff())
  ));

create policy "payments read" on public.payments for select
  using (public.is_staff() or exists (
    select 1 from public.orders o where o.id = order_id and o.user_id = auth.uid()
  ));

create policy "sync_runs read" on public.sync_runs for select using (public.is_staff());

-- ---------------------------------------------------------------------------
-- place_order: validates cart against live prices/stock and creates the order
-- in one transaction. Prices are never taken from the client.
-- p_items: [{"item_id": "...", "qty": 2}, ...]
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
    case when p_payment_method = 'online' then 'pending_payment' else 'placed' end,
    p_fulfillment, p_payment_method, 'pending',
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

revoke execute on function public.place_order(jsonb, text, text, uuid, text) from public, anon;
grant execute on function public.place_order(jsonb, text, text, uuid, text) to authenticated;

-- Customer can cancel an order that the store has not started on yet.
create or replace function public.cancel_my_order(p_order_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_order public.orders;
begin
  select * into v_order from public.orders where id = p_order_id and user_id = auth.uid() for update;
  if not found then raise exception 'Order not found'; end if;
  if v_order.status not in ('pending_payment', 'placed') then
    raise exception 'This order is already being prepared. Please call the store.';
  end if;
  if v_order.payment_status = 'paid' then
    raise exception 'This order is already paid. Please call the store to cancel and get a refund.';
  end if;
  update public.orders set status = 'cancelled' where id = p_order_id;
end $$;

revoke execute on function public.cancel_my_order(uuid) from public, anon;
grant execute on function public.cancel_my_order(uuid) to authenticated;

-- Called only by edge functions (service role) after Razorpay confirms payment.
create or replace function public.mark_order_paid(
  p_provider_order_id text,
  p_provider_payment_id text,
  p_raw jsonb default null
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_order_id uuid;
begin
  update public.payments
     set status = 'paid', provider_payment_id = p_provider_payment_id, raw = coalesce(p_raw, raw)
   where provider_order_id = p_provider_order_id
  returning order_id into v_order_id;

  if v_order_id is null then raise exception 'Unknown payment order %', p_provider_order_id; end if;

  update public.orders
     set payment_status = 'paid',
         status = case when status = 'pending_payment' then 'placed' else status end
   where id = v_order_id;
  return v_order_id;
end $$;

revoke execute on function public.mark_order_paid(text, text, jsonb) from public, anon, authenticated;
grant execute on function public.mark_order_paid(text, text, jsonb) to service_role;

-- ---------------------------------------------------------------------------
-- Dashboard numbers (staff only)
-- ---------------------------------------------------------------------------
create or replace function public.dashboard_stats() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_today timestamptz := date_trunc('day', now() at time zone 'Asia/Kolkata') at time zone 'Asia/Kolkata';
  v jsonb;
begin
  if not public.is_staff() then raise exception 'Not allowed'; end if;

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

revoke execute on function public.dashboard_stats() from public, anon;
grant execute on function public.dashboard_stats() to authenticated;

-- ---------------------------------------------------------------------------
-- Realtime: dashboard gets new orders live; customers see status changes.
-- ---------------------------------------------------------------------------
alter publication supabase_realtime add table public.orders;

-- ---------------------------------------------------------------------------
-- Storage bucket for product / category / banner images
-- ---------------------------------------------------------------------------
insert into storage.buckets (id, name, public)
values ('product-images', 'product-images', true)
on conflict (id) do nothing;

create policy "staff upload images" on storage.objects for insert to authenticated
  with check (bucket_id = 'product-images' and public.is_staff());
create policy "staff update images" on storage.objects for update to authenticated
  using (bucket_id = 'product-images' and public.is_staff());
create policy "staff delete images" on storage.objects for delete to authenticated
  using (bucket_id = 'product-images' and public.is_staff());
