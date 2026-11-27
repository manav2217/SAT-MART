#!/usr/bin/env bash
# Stores the Firebase service-account key as the FCM_SERVICE_ACCOUNT secret
# used by the `notify` edge function. Checks the file first and never prints it.
#
# Usage:  ./scripts/set_fcm_key.sh ~/Downloads/<your-firebase-adminsdk-key>.json
#         (tip: type the start of the path and press Tab, or drag the file into Terminal)
set -euo pipefail
cd "$(dirname "$0")/.."

KEY_FILE="${1:-}"
if [[ -z "$KEY_FILE" || ! -f "$KEY_FILE" ]]; then
  echo "Give the path to the downloaded key file, e.g.:"
  echo "  ./scripts/set_fcm_key.sh ~/Downloads/satmart-2026-firebase-adminsdk-....json"
  echo
  echo "Firebase key files found in Downloads:"
  ls -1 ~/Downloads/*adminsdk*.json 2>/dev/null || echo "  (none - generate one: Firebase > Project settings > Service accounts > Generate new private key)"
  exit 1
fi

# Validate without printing anything secret.
python3 - "$KEY_FILE" <<'PY'
import json, sys
try:
    d = json.load(open(sys.argv[1]))
except Exception as e:
    sys.exit(f"Not a valid JSON file: {e}")
if d.get("type") != "service_account":
    sys.exit("This is not a service-account key (it looks like a different Firebase file, e.g. google-services.json).")
if not d.get("private_key", "").startswith("-----BEGIN PRIVATE KEY-----"):
    sys.exit("The file has no private key.")
print(f"OK: service-account key for project '{d.get('project_id')}' ({d.get('client_email')})")
if d.get("project_id") != "satmart-2026":
    sys.exit("Warning: this key is not for the satmart-2026 project. Stopping.")
PY

supabase secrets set FCM_SERVICE_ACCOUNT="$(cat "$KEY_FILE")" --yes >/dev/null
echo "Stored as FCM_SERVICE_ACCOUNT."

read -r -p "Delete the key file now? It is no longer needed (y/N) " ans
if [[ "$ans" =~ ^[Yy]$ ]]; then
  rm -f "$KEY_FILE" && echo "Deleted $KEY_FILE"
else
  echo "Remember to delete $KEY_FILE yourself."
fi
