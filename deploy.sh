#!/usr/bin/env bash
# ETHER one-command deploy to the Cloudflare free plan. One Worker serves the site and the API.
# Safe to re-run: it reuses the database, skips secrets that already exist, and redeploys.
# Needs: Node 22, pnpm, a free Cloudflare account. Optional: ETHER_ORIGIN=https://your.domain to use your own domain.
set -euo pipefail
cd "$(dirname "$0")"
W="pnpm --dir apps/edge exec wrangler"
say() { printf '\n\033[1m== %s\033[0m\n' "$*"; }

say "1/6 Install"
pnpm install --frozen-lockfile

say "2/6 Cloudflare login"
$W whoami >/dev/null 2>&1 || $W login

say "3/6 Database"
DB_ID=$($W d1 list --json 2>/dev/null | node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{try{const r=JSON.parse(s).find(x=>x.name==="ether");console.log(r?r.uuid:"")}catch{console.log("")}})')
if [ -z "$DB_ID" ]; then
  $W d1 create ether >/dev/null
  DB_ID=$($W d1 list --json | node -e 'let s="";process.stdin.on("data",d=>s+=d).on("end",()=>console.log(JSON.parse(s).find(x=>x.name==="ether").uuid))')
fi
sed -i.bak "s/REPLACE_WITH_D1_ID/$DB_ID/" apps/edge/wrangler.jsonc && rm -f apps/edge/wrangler.jsonc.bak
echo "database ether = $DB_ID"

say "4/6 Build and publish"
pnpm --filter @ether/web build
$W d1 migrations apply ether --remote
ORIGIN="${ETHER_ORIGIN:-$(cat .ether-origin 2>/dev/null || true)}"
if [ -z "$ORIGIN" ]; then
  OUT=$($W deploy 2>&1 | tee /dev/stderr)
  ORIGIN=$(printf '%s' "$OUT" | grep -Eo 'https://[A-Za-z0-9.-]+\.workers\.dev' | head -1)
  [ -n "$ORIGIN" ] || { echo "Could not read the Worker URL. Re-run with ETHER_ORIGIN=https://<your-url>"; exit 1; }
fi
echo "$ORIGIN" > .ether-origin
$W deploy --var "APP_ORIGIN:$ORIGIN"

say "5/6 Google sign-in"
EXISTING=$($W secret list 2>/dev/null || echo "[]")
has() { printf '%s' "$EXISTING" | grep -q "\"$1\""; }
put() { printf '%s' "$2" | $W secret put "$1" >/dev/null && echo "saved $1"; }
if ! has GOOGLE_CLIENT_ID || ! has GOOGLE_CLIENT_SECRET; then
  cat <<MSG
In Google Cloud Console (console.cloud.google.com) > APIs & Services > Credentials > Create OAuth client ID > Web application.
Add this Authorised redirect URI exactly:

    $ORIGIN/api/auth/google/callback

(On the consent screen, add your own Google account as a test user.)
MSG
  read -rp "Client ID: " GID
  read -rsp "Client secret (hidden): " GSEC; echo
  put GOOGLE_CLIENT_ID "$GID"; put GOOGLE_CLIENT_SECRET "$GSEC"
fi

say "6/6 Encryption key and AI key"
has ENCRYPTION_KEY || put ENCRYPTION_KEY "$(openssl rand -base64 32)"
if ! has GEMINI_API_KEY; then
  read -rsp "Gemini API key from aistudio.google.com/apikey (hidden, Enter to skip): " GK; echo
  [ -z "$GK" ] || put GEMINI_API_KEY "$GK"
fi
$W deploy --var "APP_ORIGIN:$ORIGIN" >/dev/null

printf '\n\033[1mDone. Open %s and click Continue with Google.\033[0m\n' "$ORIGIN"
