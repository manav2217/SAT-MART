-- Push notifications (Firebase Cloud Messaging).
--  * device_tokens: one row per phone/browser that wants notifications.
--  * When an order is placed or its status changes, a trigger asks the
--    `notify` edge function (via pg_net) to send the push. The function reads
--    the committed order itself, so it always sees final totals and items.

create extension if not exists pg_net;

-- ---------------------------------------------------------------------------
-- Device tokens
-- ---------------------------------------------------------------------------
create table public.device_tokens (
  token text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  app text not null check (app in ('customer', 'dashboard')),
  platform text,
  updated_at timestamptz not null default now()
);
create index device_tokens_user_idx on public.device_tokens (user_id);

alter table public.device_tokens enable row level security;
create policy "device_tokens own read" on public.device_tokens for select
  using (user_id = auth.uid());
grant select on public.device_tokens to authenticated;
grant all on public.device_tokens to service_role;

-- A token belongs to whoever is signed in on that device now (phones change hands,
-- users sign out/in), so registration goes through this function instead of RLS writes.
create or replace function public.register_device_token(p_token text, p_app text, p_platform text default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  if coalesce(length(p_token), 0) < 20 then raise exception 'Invalid token'; end if;
  if p_app not in ('customer', 'dashboard') then raise exception 'Invalid app'; end if;
  if p_app = 'dashboard' and not public.is_staff() then raise exception 'Not allowed'; end if;
  insert into public.device_tokens (token, user_id, app, platform, updated_at)
  values (p_token, auth.uid(), p_app, p_platform, now())
  on conflict (token) do update
    set user_id = excluded.user_id, app = excluded.app,
        platform = excluded.platform, updated_at = now();
end $$;

create or replace function public.unregister_device_token(p_token text)
returns void language sql security definer set search_path = public as $$
  delete from public.device_tokens where token = p_token and user_id = auth.uid();
$$;

revoke execute on function public.register_device_token(text, text, text) from public, anon;
revoke execute on function public.unregister_device_token(text) from public, anon;
grant execute on function public.register_device_token(text, text, text) to authenticated;
grant execute on function public.unregister_device_token(text) to authenticated;

-- ---------------------------------------------------------------------------
-- Order change -> notify edge function
-- The function URL and a shared secret are stored in Vault (see README):
--   select vault.create_secret('https://<ref>.supabase.co/functions/v1/notify', 'notify_function_url');
--   select vault.create_secret('<long random string>', 'notify_webhook_secret');
-- Until both exist the trigger does nothing, so orders are never blocked.
-- ---------------------------------------------------------------------------
create or replace function public.notify_order_change()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_url text;
  v_secret text;
begin
  if tg_op = 'UPDATE' and new.status is not distinct from old.status then
    return new;
  end if;
  -- An unpaid online order is not news yet; it is announced when it becomes "placed".
  if new.status = 'pending_payment' then
    return new;
  end if;

  select decrypted_secret into v_url from vault.decrypted_secrets where name = 'notify_function_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'notify_webhook_secret';
  if v_url is null or v_secret is null then
    return new;
  end if;

  perform net.http_post(
    url := v_url,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-webhook-secret', v_secret),
    body := jsonb_build_object(
      'order_id', new.id,
      'status', new.status,
      'old_status', case when tg_op = 'UPDATE' then old.status::text end
    )
  );
  return new;
exception when others then
  -- Notifications must never break placing or updating an order.
  raise warning 'notify_order_change failed: %', sqlerrm;
  return new;
end $$;

revoke execute on function public.notify_order_change() from public, anon, authenticated;

create trigger orders_notify
  after insert or update of status on public.orders
  for each row execute function public.notify_order_change();
