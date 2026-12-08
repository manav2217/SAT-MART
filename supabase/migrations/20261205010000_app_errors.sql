-- Error reports from the customer app and the dashboard, so problems on
-- customers' phones can be seen without a cable or a third-party service.
-- Written only through report_app_error() (size limits + rate limits);
-- readable only by admins. Reports older than 30 days are removed.

create table public.app_errors (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  user_id uuid default auth.uid() references auth.users (id) on delete set null,
  app text not null check (app in ('customer', 'dashboard')),
  platform text,
  app_version text,
  location text,
  message text not null
);
create index app_errors_created_idx on public.app_errors (created_at desc);
create index app_errors_user_idx on public.app_errors (user_id, created_at desc);

alter table public.app_errors enable row level security;
create policy "app_errors admin read" on public.app_errors for select
  using ((select private.is_staff()));
grant select on public.app_errors to authenticated;

create or replace function public.report_app_error(
  p_app text,
  p_message text,
  p_location text default null,
  p_platform text default null,
  p_app_version text default null
) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
begin
  if p_app not in ('customer', 'dashboard') or coalesce(trim(p_message), '') = '' then
    return; -- ignore junk quietly; reporting must never cause new errors
  end if;

  -- Rate limits: 30 reports per signed-in user, 300 from all guests, per 10 minutes.
  if (select count(*) from public.app_errors
       where created_at > now() - interval '10 minutes'
         and user_id is not distinct from v_uid) >= case when v_uid is null then 300 else 30 end then
    return;
  end if;

  insert into public.app_errors (user_id, app, platform, app_version, location, message)
  values (v_uid, p_app, left(p_platform, 40), left(p_app_version, 40),
          left(p_location, 200), left(p_message, 2000));

  -- Housekeeping: keep 30 days.
  delete from public.app_errors
   where id in (select id from public.app_errors
                 where created_at < now() - interval '30 days' limit 200);
end $$;
revoke all on function public.report_app_error(text, text, text, text, text) from public;
grant execute on function public.report_app_error(text, text, text, text, text) to anon, authenticated;
