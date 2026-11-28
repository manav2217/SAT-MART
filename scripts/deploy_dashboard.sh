#!/usr/bin/env bash
# Builds the owner dashboard and deploys it to Cloudflare Pages.
#
# First time: you'll be asked to log in to Cloudflare in the browser (wrangler),
# and the "satmart-dashboard" project is created for you.
# Afterwards: run this again whenever the dashboard changes.
#
# Usage:  ./scripts/deploy_dashboard.sh
set -euo pipefail
cd "$(dirname "$0")/.."

PROJECT="${CF_PAGES_PROJECT:-satmart-dashboard}"
APP=apps/owner_dashboard

command -v flutter >/dev/null || { echo "Flutter not found (brew install --cask flutter)"; exit 1; }
command -v npx >/dev/null || { echo "Node.js/npx not found (needed for Cloudflare's wrangler)"; exit 1; }
NODE_MAJOR="$(node -p 'process.versions.node.split(".")[0]')"
if (( NODE_MAJOR < 20 )); then
  echo "Cloudflare's wrangler needs Node.js 20+, you have $(node -v). Run:  nvm use 22   then run this script again."
  exit 1
fi
[[ -f config/env.json ]] || { echo "config/env.json missing (copy config/env.example.json)"; exit 1; }

echo "1/3 Generating push config from config/env.json…"
python3 "$APP/tool/gen_firebase_web_config.py"

echo "2/3 Building the dashboard (release)…"
(cd "$APP" && flutter build web --release --dart-define-from-file=../../config/env.json)

echo "3/3 Deploying to Cloudflare Pages project '$PROJECT'…"
if ! npx --yes wrangler@4 pages project list 2>/dev/null | grep -q "$PROJECT"; then
  npx --yes wrangler@4 pages project create "$PROJECT" --production-branch main
fi
npx --yes wrangler@4 pages deploy "$APP/build/web" --project-name "$PROJECT" --branch main --commit-dirty=true

echo
echo "Done. Your dashboard: https://$PROJECT.pages.dev"
