-- In-dashboard notification list for owner/staff ("New order", "Order cancelled").
-- Written by a trigger directly in the database, so the list is complete even
-- if a push notification can't be delivered.

create table public.staff_notifications (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  kind text not null check (kind in ('new_order', 'cancelled')),
  order_id uuid references public.orders (id) on delete cascade,
  title text not null,
  body text,
  read_at timestamptz
);
create index staff_notifications_created_idx on public.staff_notifications (created_at desc);

alter table public.staff_notifications enable row level security;
create policy "staff_notifications read" on public.staff_notifications for select
  using (public.is_staff());
create policy "staff_notifications mark read" on public.staff_notifications for update
  using (public.is_staff()) with check (public.is_staff());
grant select on public.staff_notifications to authenticated;
grant update (read_at) on public.staff_notifications to authenticated;
grant all on public.staff_notifications to service_role;

alter publication supabase_realtime add table public.staff_notifications;

create or replace function public.log_staff_notification()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_old text := case when tg_op = 'UPDATE' then old.status::text end;
  v_how text;
  v_pay text;
  o public.orders;
begin
  -- Deferred trigger: read the order as it is at commit (final total and name).
  select * into o from public.orders where id = new.id;
  if not found then return new; end if;

  -- New order: became "placed" (COD at once; online once paid).
  if new.status = 'placed' and v_old is distinct from 'placed' then
    v_how := case when o.fulfillment = 'pickup' then 'Store pickup' else 'Home delivery' end;
    v_pay := case when o.payment_method = 'online' then 'Paid online'
                  when o.fulfillment = 'pickup' then 'Pay at store'
                  else 'Cash on delivery' end;
    insert into public.staff_notifications (kind, order_id, title, body)
    values ('new_order', o.id,
            format('New order #%s · ₹%s', o.order_no, rtrim(to_char(o.total, 'FM99999990.99'), '.')),
            concat_ws(' · ', o.customer_name, v_how, v_pay));

  -- Cancelled before the store started on it = the customer cancelled.
  elsif new.status = 'cancelled' and v_old in ('placed', 'pending_payment') then
    insert into public.staff_notifications (kind, order_id, title, body)
    values ('cancelled', new.id,
            format('Order #%s cancelled', o.order_no),
            concat(coalesce(o.customer_name, 'The customer'), ' cancelled the order.'));
  end if;
  return new;
exception when others then
  raise warning 'log_staff_notification failed: %', sqlerrm;
  return new;
end $$;

revoke execute on function public.log_staff_notification() from public, anon, authenticated;

-- place_order inserts the order and fills in the total later in the same
-- transaction, so this runs deferred (at commit) and reads the final row.
create constraint trigger orders_staff_notification
  after insert or update of status on public.orders
  deferrable initially deferred
  for each row execute function public.log_staff_notification();
