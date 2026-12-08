-- Staff roles for the dashboard: Admin and Delivery.
--
--   owner / staff -> "Admin": full dashboard (unchanged; private.is_staff()).
--   delivery      -> "Delivery": sees home-delivery orders that are packed or
--                    out for delivery, marks them out for delivery / delivered,
--                    and records cash received. Nothing else.
--
-- Role changes go through set_staff_role() (admins only). Users can still only
-- update their own name and phone (column grants), never their role.

alter type public.user_role add value if not exists 'delivery';

-- The new enum value can't be used as a literal in this transaction, so the
-- functions below compare role::text.

create or replace function private.is_delivery() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.profiles where id = auth.uid() and role::text = 'delivery'
  );
$$;
revoke all on function private.is_delivery() from public;
grant execute on function private.is_delivery() to anon, authenticated, service_role;

-- Orders a delivery person may see: home delivery, packed or on the way, plus
-- what they completed in the last 24 hours (for "today's deliveries").
create or replace function private.delivery_can_see(o public.orders) returns boolean
language sql stable set search_path = '' as $$
  select o.fulfillment::text = 'delivery'
     and (o.status::text in ('packed', 'out_for_delivery')
          or (o.status::text = 'completed' and o.updated_at > now() - interval '24 hours'));
$$;
revoke all on function private.delivery_can_see(public.orders) from public;
grant execute on function private.delivery_can_see(public.orders) to authenticated, service_role;

create policy "orders delivery read" on public.orders for select
  using ((select private.is_delivery()) and private.delivery_can_see(orders));

create policy "order_items delivery read" on public.order_items for select
  using ((select private.is_delivery()) and exists (
    select 1 from public.orders o where o.id = order_id and private.delivery_can_see(o)
  ));

-- ---------------------------------------------------------------------------
-- Delivery actions. No direct UPDATE rights: this function checks every step.
-- ---------------------------------------------------------------------------
create or replace function public.delivery_update_order(p_order_id uuid, p_action text)
returns void language plpgsql security definer set search_path = public as $$
declare
  o public.orders;
begin
  if not (private.is_delivery() or private.is_staff()) then
    raise exception 'Not allowed';
  end if;

  select * into o from public.orders where id = p_order_id for update;
  if o.id is null or o.fulfillment::text <> 'delivery' then
    raise exception 'Order not found';
  end if;

  if p_action = 'out_for_delivery' then
    if o.status::text <> 'packed' then
      raise exception 'This order is not packed yet';
    end if;
    update public.orders set status = 'out_for_delivery' where id = o.id;

  elsif p_action = 'delivered' then
    if o.status::text <> 'out_for_delivery' then
      raise exception 'Mark the order "Out for delivery" first';
    end if;
    update public.orders set status = 'completed' where id = o.id;

  elsif p_action = 'cash_received' then
    if o.payment_method::text <> 'cod' then
      raise exception 'This order was paid online';
    end if;
    if o.payment_status::text = 'paid' then
      raise exception 'Payment is already marked as received';
    end if;
    if o.status::text not in ('out_for_delivery', 'completed') then
      raise exception 'Collect cash only when delivering the order';
    end if;
    update public.orders set payment_status = 'paid' where id = o.id;

  else
    raise exception 'Unknown action';
  end if;
end $$;
revoke all on function public.delivery_update_order(uuid, text) from public, anon;
grant execute on function public.delivery_update_order(uuid, text) to authenticated;

-- ---------------------------------------------------------------------------
-- Staff management (admins only).
-- ---------------------------------------------------------------------------
create or replace function public.staff_list()
returns table (id uuid, full_name text, email text, phone text, role text, created_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not private.is_staff() then raise exception 'Not allowed'; end if;
  return query
    select p.id, p.full_name, p.email, p.phone, p.role::text, p.created_at
      from public.profiles p
     where p.role::text in ('owner', 'staff', 'delivery')
     order by case when p.role::text = 'delivery' then 1 else 0 end, p.full_name nulls last, p.email;
end $$;
revoke all on function public.staff_list() from public, anon;
grant execute on function public.staff_list() to authenticated;

-- p_role: 'owner' (Admin), 'delivery', or 'customer' (removes dashboard access).
create or replace function public.set_staff_role(p_user_id uuid, p_role text)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_current text;
begin
  if not private.is_staff() then raise exception 'Not allowed'; end if;
  if p_role not in ('owner', 'delivery', 'customer') then
    raise exception 'Choose Admin or Delivery';
  end if;
  select role::text into v_current from public.profiles where id = p_user_id for update;
  if v_current is null then raise exception 'This person was not found'; end if;
  if p_user_id = auth.uid() and p_role <> 'owner' then
    raise exception 'You cannot remove your own admin access';
  end if;
  if v_current in ('owner', 'staff') and p_role <> 'owner' and (
       select count(*) from public.profiles where role::text in ('owner', 'staff')) <= 1 then
    raise exception 'There must be at least one admin';
  end if;
  update public.profiles set role = p_role::public.user_role where id = p_user_id;
end $$;
revoke all on function public.set_staff_role(uuid, text) from public, anon;
grant execute on function public.set_staff_role(uuid, text) to authenticated;

-- ---------------------------------------------------------------------------
-- Delivery staff may turn on dashboard notifications (new "ready for delivery").
-- ---------------------------------------------------------------------------
create or replace function public.register_device_token(p_token text, p_app text, p_platform text default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  if coalesce(length(p_token), 0) < 20 then raise exception 'Invalid token'; end if;
  if p_app not in ('customer', 'dashboard') then raise exception 'Invalid app'; end if;
  if p_app = 'dashboard' and not (private.is_staff() or private.is_delivery()) then
    raise exception 'Not allowed';
  end if;
  insert into public.device_tokens (token, user_id, app, platform, updated_at)
  values (p_token, auth.uid(), p_app, p_platform, now())
  on conflict (token) do update
    set user_id = excluded.user_id, app = excluded.app,
        platform = excluded.platform, updated_at = now();
end $$;
