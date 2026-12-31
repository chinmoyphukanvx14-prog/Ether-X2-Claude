# Deploy ETHER (free, one command)

One Cloudflare Worker serves the website and the API at one URL (`https://ether-edge.<you>.workers.dev`). No domain, no Pages, no GitHub needed.

## Do this
1. Make a free Cloudflare account. Install Node 22 and pnpm.
2. In the project folder run `./deploy.sh`.
3. When asked, create a Google OAuth client (the script prints the exact redirect URI to paste), then paste the Client ID and secret.
4. Optional: paste a free Gemini key from aistudio.google.com/apikey. Without it AI only works for orgs that add their own key.

The script logs in, creates the database, builds the site, applies migrations, deploys, and stores secrets in Cloudflare. It generates the `ENCRYPTION_KEY` itself. Re-run it any time to update; it skips what already exists.

Own domain: `ETHER_ORIGIN=https://your.domain ./deploy.sh` (add the domain to the Worker in the Cloudflare dashboard first, and use its URL in the Google redirect URI).

## Smoke test
Sign in with Google -> create org -> mint a key -> join from a second browser -> edit together -> name a version -> restore -> AI generate -> remove the member (their tab closes).

## Rollback
- Worker: `pnpm --dir apps/edge exec wrangler rollback`. Durable Object data is untouched.
- Database: migrations only go forward; add a new one to undo. Backup: `wrangler d1 export ether --remote --output backup.sql`. D1 Time Travel restores up to 30 days.

## Rotating secrets
- `ENCRYPTION_KEY`: `openssl rand -base64 32 | pnpm --dir apps/edge exec wrangler secret put ENCRYPTION_KEY`. Saved org AI keys stop decrypting, so org admins re-enter them (Org settings). Rotate at once if leaked.
- `GOOGLE_CLIENT_SECRET` / `GEMINI_API_KEY`: `wrangler secret put <NAME>`.
- Sign everyone out: `wrangler d1 execute ether --remote --command "DELETE FROM sessions"`.

## Optional GitHub auto-deploy
`.github/workflows/deploy.yml` does the same on a manual run. It needs secrets `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`, `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET`, `ENCRYPTION_KEY`, optional `GEMINI_API_KEY`, and variables `D1_DATABASE_ID`, `APP_ORIGIN`. Skip it if you deploy by script.

## Free-tier budget
Workers Free 100k requests/day; D1 100k rows written/day. Typing, cursors and presence never write to D1 (Durable Object storage, buffered). Per action: sign in 1-2 rows, create org 3, join 3, named version/restore 2-4, auto snapshot at most one batch per 5 min of active editing, AI request 0 (usage flushed in batches every 10 min).
