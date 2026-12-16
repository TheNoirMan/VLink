# VLink Backend

Roadside assistance and vehicle service platform backend built on **Supabase** (PostgreSQL 17 + PostGIS, Auth, Realtime, Storage, Edge Functions).

## Repository Layout

- `supabase/migrations/` — 11 ordered SQL migrations (`001`–`011`)
- `supabase/functions/` — Deno/TypeScript Edge Functions:
  - `create-payment-order` (JWT required)
  - `razorpay-webhook` (HMAC-SHA256 verified, idempotent)
  - `send-push` (Database Webhook → FCM HTTP v1)
- `tests/` — Automated Node integration tests (`e2e.test.mjs`, `edge-functions.test.mjs`)
- `API.md` — Frontend contract for Customer, Mechanic, and Admin apps
- `.github/workflows/` — CI deploy on push to `main` and daily `pg_dump` backup

## Local Development & Tests

1. Ensure Docker Desktop is running, then start Supabase locally:
   ```bash
   supabase start
   ```
2. Install test dependencies:
   ```bash
   npm install
   ```
3. Run the Appendix A end-to-end test suite against local Supabase (using `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY` from `supabase status -o env`):
   ```bash
   npm test
   ```
4. Serve Edge Functions locally and run Edge Function tests:
   ```bash
   supabase functions serve --env-file .env.local
   npm run test:functions
   ```

## Required Secrets

### Supabase Edge Functions (`supabase secrets set`)
- `RAZORPAY_KEY_ID`
- `RAZORPAY_KEY_SECRET`
- `RAZORPAY_WEBHOOK_SECRET`
- `FCM_SERVICE_ACCOUNT_JSON` (base64-encoded Google service account JSON)
- `PUSH_WEBHOOK_SECRET`

### GitHub Actions Repository Secrets
- `SUPABASE_ACCESS_TOKEN`
- `SUPABASE_PROJECT_ID`
- `SUPABASE_DB_PASSWORD`
- `SUPABASE_DB_URL` (PostgreSQL connection string for daily `pg_dump` backups)

## Supabase Dashboard Checklist

1. **Auth → Providers → Google:** Configure Client ID & Secret, add mobile redirect URL, disable email/password sign-up.
2. **Realtime:** Disable public channel access if shown so only private channels (`job:<job_id>`) work.
3. **Database → Webhooks:** On `public.notifications` `INSERT`, call Edge Function `send-push` with header `x-webhook-secret: <PUSH_WEBHOOK_SECRET>`.
4. **Razorpay Dashboard (Test Mode):** Add webhook URL `<SUPABASE_URL>/functions/v1/razorpay-webhook` for events `payment.captured`, `order.paid`, `payment.failed`.
5. **First Admin:** Sign in once with the owner's Google account, then run:
   ```sql
   update public.profiles set role = 'admin' where email = '<owner-email>';
   ```
6. **Review Placeholders:** Confirm `app_settings` values and `service_price_bands` before launch.
