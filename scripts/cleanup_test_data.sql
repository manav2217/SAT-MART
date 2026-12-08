-- Removes test data before launch. Run in the Supabase SQL editor, in two steps.
--
-- STEP 1 (safe): run only the PREVIEW block and check the numbers.
-- STEP 2: run the DELETE block. It cannot be undone (take a backup first:
--         Supabase > Database > Backups, or `supabase db dump`).
--
-- What counts as test data:
--   * every order placed before launch (set :launch below if real orders already exist)
--   * customers with no orders left, created before launch (staff accounts are kept)
--   * the sample catalog from seed.sql (external_id 'TC-1001' ... ; real TOC codes are numbers)
--   * sync runs from before launch (history only)

-- ===================== PREVIEW =====================
with cfg as (select now() as launch)          -- change to e.g. '2026-12-10 00:00+05:30'::timestamptz
select 'orders to delete'        as what, count(*) from orders, cfg where created_at < cfg.launch
union all
select 'sample items to delete',  count(*) from items where external_id like 'TC-%'
union all
select 'sample categories',       count(*) from categories where external_id like 'GRP-%'
        and not exists (select 1 from items i where i.category_id = categories.id and i.external_id not like 'TC-%')
union all
select 'test customers (no orders after cleanup)', count(*) from profiles p, cfg
 where p.role::text = 'customer' and p.created_at < cfg.launch
   and not exists (select 1 from orders o where o.user_id = p.id and o.created_at >= cfg.launch)
union all
select 'old sync runs',           count(*) from sync_runs, cfg where started_at < cfg.launch;

-- ===================== DELETE (step 2) =====================
-- begin;
-- -- order_items, payments and staff notifications go with their orders (on delete cascade)
-- delete from orders where created_at < now();
-- delete from items where external_id like 'TC-%'
--   and not exists (select 1 from order_items oi where oi.item_id = items.id);
-- delete from categories c where external_id like 'GRP-%'
--   and not exists (select 1 from items i where i.category_id = c.id);
-- delete from auth.users u using profiles p
--  where p.id = u.id and p.role::text = 'customer'
--    and not exists (select 1 from orders o where o.user_id = u.id);
-- delete from sync_runs where started_at < now() - interval '1 day';
-- commit;
