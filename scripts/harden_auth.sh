#!/usr/bin/env bash
# Tightens Supabase sign-in settings for launch. Changes ONLY the settings
# listed below (other settings, like the SMS provider, are left alone).
#
#   ./scripts/harden_auth.sh            show current vs. wanted values (changes nothing)
#   ./scripts/harden_auth.sh --apply    apply them
#
# Needs SUPABASE_ACCESS_TOKEN (Supabase > Account > Access Tokens) in the
# environment. The token is never printed.
set -euo pipefail
cd "$(dirname "$0")/.."

REF="${SUPABASE_PROJECT_REF:-$(cat supabase/.temp/project-ref 2>/dev/null || true)}"
[[ -n "$REF" ]] || { echo "Project ref unknown: run 'supabase link' or set SUPABASE_PROJECT_REF"; exit 1; }
[[ -n "${SUPABASE_ACCESS_TOKEN:-}" ]] || { echo "Set SUPABASE_ACCESS_TOKEN first"; exit 1; }

# Why each value:
#   mailer_autoconfirm=false   email sign-ups must confirm their address (customers use phone OTP;
#                              staff accounts are created confirmed by admins on the Staff page)
#   password_min_length=8      same rule as the Staff page
#   password_hibp_enabled=true refuse passwords found in data leaks (needs the Pro plan; skipped if refused)
#   rate_limit_sms_sent=30     OTP SMS per hour for the whole project (protects the SMS bill)
#   rate_limit_otp=30          OTP requests per 5 minutes per IP
#   rate_limit_verify=30       OTP / login checks per 5 minutes per IP (stops guessing)
WANTED='{
  "mailer_autoconfirm": false,
  "password_min_length": 8,
  "password_hibp_enabled": true,
  "rate_limit_sms_sent": 30,
  "rate_limit_otp": 30,
  "rate_limit_verify": 30
}'

API="https://api.supabase.com/v1/projects/$REF/config/auth"
current="$(curl -fsS -H "Authorization: Bearer $SUPABASE_ACCESS_TOKEN" "$API")"

python3 - "$current" "$WANTED" <<'PY'
import json, sys
cur, want = json.loads(sys.argv[1]), json.loads(sys.argv[2])
print(f"{'setting':28} {'now':>10}  {'wanted':>10}")
for k, v in want.items():
    mark = "" if cur.get(k) == v else "  <- will change"
    print(f"{k:28} {str(cur.get(k)):>10}  {str(v):>10}{mark}")
PY

if [[ "${1:-}" != "--apply" ]]; then
  echo; echo "Nothing changed. Run again with --apply to apply."
  exit 0
fi

apply() {
  curl -fsS -X PATCH -H "Authorization: Bearer $SUPABASE_ACCESS_TOKEN" \
    -H "Content-Type: application/json" -d "$1" "$API" >/dev/null
}
if ! apply "$WANTED"; then
  echo "Supabase refused one setting (leaked-password check needs the Pro plan). Applying the rest..."
  apply "$(python3 -c 'import json,sys; d=json.loads(sys.argv[1]); d.pop("password_hibp_enabled"); print(json.dumps(d))' "$WANTED")"
fi
echo "Applied."
