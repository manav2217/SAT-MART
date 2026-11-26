-- Newer Supabase projects don't auto-grant table privileges to the API roles.
-- Grant exactly what the apps need; row level security still decides WHICH rows.

grant usage on schema public to anon, authenticated, service_role;

-- Public catalog (browsing works without login)
grant select on public.categories, public.items, public.banners, public.store_settings
  to anon, authenticated;

-- Staff edit the catalog and settings (RLS: is_staff())
grant insert, update, delete on public.categories, public.items, public.banners to authenticated;
grant update on public.store_settings to authenticated;

-- Profiles: read (own / staff), edit only name + phone
grant select on public.profiles to authenticated;
grant update (full_name, phone) on public.profiles to authenticated;

-- Customers manage their own addresses
grant select, insert, update, delete on public.addresses to authenticated;

-- Orders: created only via place_order(); customers read own, staff read/update
grant select on public.orders, public.order_items, public.payments, public.sync_runs to authenticated;
grant update on public.orders to authenticated;

-- Server-side code (edge functions, sync agent) uses service_role
grant all on all tables in schema public to service_role;
grant usage, select on all sequences in schema public to service_role;

-- Helper used inside RLS policies
grant execute on function public.is_staff() to anon, authenticated;

-- Users created before the profile trigger existed still need a profile row
insert into public.profiles (id, phone, email, full_name)
select id, phone, email, raw_user_meta_data ->> 'full_name' from auth.users
on conflict (id) do nothing;
