#!/usr/bin/env bash
# Creates a new random webhook secret for order notifications and stores it in
# BOTH places that must match, without ever printing it:
#   1. Supabase Edge Function secret NOTIFY_WEBHOOK_SECRET (checked by `notify`)
#   2. Database Vault: notify_webhook_secret + notify_function_url (used by the
#      orders_notify trigger to call `notify`)
# Safe to run again: it simply replaces the secret in both places.
set -euo pipefail
cd "$(dirname "$0")/.."

REF="$(cat supabase/.temp/project-ref)"
URL="https://${REF}.supabase.co/functions/v1/notify"
SECRET="$(openssl rand -hex 24)"
TMP_SQL="$(mktemp)"
trap 'rm -f "$TMP_SQL"' EXIT

cat > "$TMP_SQL" <<SQL
do \$\$
declare v_id uuid;
begin
  select id into v_id from vault.secrets where name = 'notify_webhook_secret';
  if v_id is null then
    perform vault.create_secret('${SECRET}', 'notify_webhook_secret');
  else
    perform vault.update_secret(v_id, '${SECRET}');
  end if;

  select id into v_id from vault.secrets where name = 'notify_function_url';
  if v_id is null then
    perform vault.create_secret('${URL}', 'notify_function_url');
  else
    perform vault.update_secret(v_id, '${URL}');
  end if;
end \$\$;
SQL

echo "1/2 Setting NOTIFY_WEBHOOK_SECRET for edge functions…"
supabase secrets set NOTIFY_WEBHOOK_SECRET="${SECRET}" --yes >/dev/null

echo "2/2 Saving the same secret + notify URL in the database Vault…"
supabase db query --remote --yes --file "$TMP_SQL" >/dev/null

echo "Done. Order notifications are switched on (secret not shown)."
