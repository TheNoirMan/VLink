# VLink Backend — Frontend API Contract

This document is the contract for the **Customer App**, **Mechanic App**, and **Admin Web Panel** connecting to Supabase.

> **Security Rule:** Frontend clients must ONLY receive `SUPABASE_URL` and `SUPABASE_ANON_KEY`. **Never** ship `SUPABASE_SERVICE_ROLE_KEY` or `RAZORPAY_KEY_SECRET` in client code.

---

## 1. Authentication

- **Provider:** Google Sign-In only (recommended in Flutter via native Google Sign-In + `supabase.auth.signInWithIdToken`).
- On first sign-in, a `profiles` row is automatically created with `role = 'customer'`.
- Roles: `'customer'`, `'mechanic'`, `'admin'`.
- All API calls (except public OAuth flow) require an authenticated session (`authenticated` role). Anonymous (`anon`) users have **zero** table/RPC access.

---

## 2. Direct Table Access (REST / PostgREST)

Clients may **SELECT** from tables (filtered automatically by Row-Level Security). Direct **INSERT/UPDATE/DELETE** is restricted to self-service tables and specific columns:

| Table | Allowed Client Operations | Notes / Column Limits |
|---|---|---|
| `profiles` | `SELECT`, `UPDATE` | Update own `full_name`, `phone`, `avatar_url` only. |
| `device_tokens` | `SELECT`, `INSERT`, `UPDATE`, `DELETE` | Own FCM tokens (`token`, `platform`, `last_seen_at`). |
| `vehicles` | `SELECT`, `INSERT`, `UPDATE`, `DELETE` | Own vehicles (`type`, `make`, `model`, `reg_number`). |
| `mechanics` | `SELECT`, `UPDATE` | Update own `shop_name`, `experience_years`, `bio`, `vehicle_types`, `service_radius_km`, `payout_upi_id`. |
| `mechanic_documents` | `SELECT`, `INSERT` (admin: `UPDATE` `verified`, `verified_by`) | Own documents (`doc_type`, `storage_path`). |
| `mechanic_photos` | `SELECT`, `INSERT`, `DELETE` | Own photos (`kind`: `'profile' \| 'shop' \| 'work'`, `storage_path`). |
| `mechanic_rate_card` | `SELECT`, `INSERT`, `UPDATE`, `DELETE` | Own rate card; trigger enforces `service_price_bands` (`min_price`–`max_price`) for fixed services and nulls `price` for quote services. |
| `messages` | `SELECT`, `INSERT` | Job participants only, while job is in `accepted`, `en_route`, `arrived`, `inspecting`, `quoted`, `in_service`, or `completed`. |
| `notifications` | `SELECT`, `UPDATE` | Update own `read_at` only. |
| `review_photos` | `SELECT`, `INSERT` | Customer who owns the review only. |
| `review_reports` | `SELECT` (admin), `INSERT` | Any authenticated user (`reporter_id = auth.uid()`). |
| `app_settings` | `SELECT` (admin: `INSERT`, `UPDATE`, `DELETE`) | Read-only for customers/mechanics. |
| `services` | `SELECT` (admin: `INSERT`, `UPDATE`, `DELETE`) | Active services visible to authenticated users. |
| `service_price_bands` | `SELECT` (admin: `INSERT`, `UPDATE`, `DELETE`) | Read-only for customers/mechanics. |
| `jobs`, `job_offers`, `job_items`, `job_locations`, `customer_fees_due`, `payments`, `earnings_ledger`, `payouts`, `payout_items`, `payment_flags`, `admin_actions`, `mechanic_balances` | `SELECT` only (RLS-filtered) | All mutations happen exclusively through RPC functions or Edge Functions. `webhook_events` is inaccessible to clients. |

### Direct Write Examples

**Register a vehicle (Customer)**
```json
POST /rest/v1/vehicles
{
  "owner_id": "<auth.uid()>",
  "type": "bike",
  "make": "Honda",
  "model": "Shine",
  "reg_number": "TN09AB1234"
}
```

**Set rate card entry (Mechanic)**
```json
POST /rest/v1/mechanic_rate_card
{
  "mechanic_id": "<auth.uid()>",
  "service_id": 1,
  "vehicle_type": "bike",
  "price": 250,
  "is_active": true
}
```

**Send chat message (Customer or Mechanic)**
```json
POST /rest/v1/messages
{
  "job_id": "8a9e6d2c-1111-4444-8888-1234567890ab",
  "sender_id": "<auth.uid()>",
  "body": "I am parked near the petrol bunk."
}
```

---

## 3. RPC Functions

Call via `supabase.rpc('<function_name>', params: {...})` (Flutter) or `POST /rest/v1/rpc/<function_name>`.

### 3.1 Mechanic RPCs

#### `become_mechanic`
Upgrade a fresh customer account (with zero prior customer jobs) to a pending mechanic.
- **Request:**
```json
{
  "p_shop_name": "Sriperumbudur Motors",
  "p_experience_years": 5,
  "p_vehicle_types": ["bike", "car"],
  "p_phone": "9876543210"
}
```
- **Response:** `null` (204)

#### `set_online`
Toggle availability (requires `mechanics.status = 'approved'`).
- **Request:** `{ "p_online": true }`
- **Response:** `null`

#### `update_my_location`
Send GPS coordinates every **15–20 s** while online. Also appends a trail point to `job_locations` at most once per `location_save_interval_seconds` (20 s) during an active job.
- **Request:** `{ "p_lat": 12.9675, "p_lng": 79.9419 }`
- **Response:** `null`

#### `nearby_requests`
Mechanic inbox of open offers. Pickup coordinates are rounded (~1 km privacy radius) until `accept_job`.
- **Request:** `{}`
- **Response:**
```json
[
  {
    "offer_id": "2c5f...",
    "job_id": "8a9e...",
    "service_id": 1,
    "service_name": "Puncture repair",
    "vehicle_type": "bike",
    "distance_km": 1.42,
    "approx_lat": 12.97,
    "approx_lng": 79.94,
    "offered_price": 250.00,
    "requires_quote": false,
    "expires_at": "2026-12-16T08:03:00Z",
    "requested_at": "2026-12-16T08:00:00Z"
  }
]
```

#### `decline_offer`
- **Request:** `{ "p_job_id": "8a9e6d2c-1111-4444-8888-1234567890ab" }`
- **Response:** `null`

#### `accept_job`
Atomically claims an offered job (first mechanic wins). Snapshots `agreed_price`, `route_distance_km` (straight line × 1.3), and `commission_pct`.
- **Request:** `{ "p_job_id": "8a9e6d2c-1111-4444-8888-1234567890ab" }`
- **Response:** Full `jobs` row with `status: "accepted"` and exact `pickup`.

#### `start_travel`
Transitions `accepted` → `en_route` after `accept_window_seconds` (60 s) have elapsed without customer confirmation or cancel.
- **Request:** `{ "p_job_id": "8a9e6d2c-1111-4444-8888-1234567890ab" }`
- **Response:** Updated `jobs` row (`status: "en_route"`).

#### `mark_arrived`
Transitions `en_route` → `arrived`. Requires fresh location (< 90 s) within `arrival_geofence_m` (100 m) of `pickup`.
- **Request:** `{ "p_job_id": "8a9e6d2c-1111-4444-8888-1234567890ab" }`
- **Response:** Updated `jobs` row (`status: "arrived"`).

#### `start_inspection`
For quoted services (`requires_quote = true`): transitions `arrived` → `inspecting`.
- **Request:** `{ "p_job_id": "8a9e6d2c-1111-4444-8888-1234567890ab" }`
- **Response:** Updated `jobs` row (`status: "inspecting"`).

#### `begin_service`
For fixed-price services (`requires_quote = false`): transitions `arrived` → `in_service`.
- **Request:** `{ "p_job_id": "8a9e6d2c-1111-4444-8888-1234567890ab" }`
- **Response:** Updated `jobs` row (`status: "in_service"`).

#### `submit_quote`
Submits 1–30 quote line items and transitions `arrived`/`inspecting` → `quoted`. Calling again before approval replaces unapproved items.
- **Request:**
```json
{
  "p_job_id": "8a9e6d2c-1111-4444-8888-1234567890ab",
  "p_items": [
    { "kind": "labour", "description": "Chain adjustment", "qty": 1, "unit_price": 150 },
    { "kind": "part", "description": "Chain lube", "qty": 2, "unit_price": 40 }
  ]
}
```
- **Response:** Updated `jobs` row (`status: "quoted"`).

#### `add_extra_items`
Adds extra items (`kind = 'extra'`, `approved = null`) while `status = 'in_service'`. Customer must approve or decline before `complete_job`.
- **Request:**
```json
{
  "p_job_id": "8a9e6d2c-1111-4444-8888-1234567890ab",
  "p_items": [
    { "description": "Rear brake pad", "qty": 1, "unit_price": 300 }
  ]
}
```
- **Response:** `null`

#### `complete_job`
Transitions `in_service` → `completed`, sets `final_amount` to sum of `approved = true` items. Fails with `pending_items` if any items have `approved IS NULL`.
- **Request:** `{ "p_job_id": "8a9e6d2c-1111-4444-8888-1234567890ab" }`
- **Response:** Updated `jobs` row (`status: "completed"`, `final_amount: 230.00`, `payment_status: "pending"`).

#### `mechanic_confirm_cash`
Records cash collection (`status = 'paid'`), debits VLink's commission on `final_amount` in `earnings_ledger` (`cash_job_commission`), and raises a `payment_flags` row if `p_amount_received` differs from `final_amount`.
- **Request:** `{ "p_job_id": "8a9e6d2c-1111-4444-8888-1234567890ab", "p_amount_received": 230 }`
- **Response:** Updated `jobs` row (`status: "paid"`, `payment_method: "cash"`).

#### `reply_to_review`
- **Request:** `{ "p_review_id": "c1d2...", "p_reply": "Thank you for visiting!" }`
- **Response:** `null`

---

### 3.2 Customer RPCs

#### `request_job`
Creates a job and broadcasts `job_offers` to nearby online mechanics.
- **Request:**
```json
{
  "p_vehicle_id": "4f5b...",
  "p_service_id": 1,
  "p_lat": 12.9675,
  "p_lng": 79.9419,
  "p_address": "NH48 near Sriperumbudur toll",
  "p_note": "Flat rear tyre",
  "p_photo_path": "<auth.uid()>/flat-tyre.jpg"
}
```
- **Response:** `"8a9e6d2c-1111-4444-8888-1234567890ab"` (job UUID)

#### `customer_confirm_job`
Confirms the accepted mechanic immediately during the 60 s window (`accepted` → `en_route`).
- **Request:** `{ "p_job_id": "8a9e6d2c-1111-4444-8888-1234567890ab" }`
- **Response:** Updated `jobs` row (`status: "en_route"`).

#### `respond_quote`
Approve (`true`) → `in_service`; reject (`false`) → cancels job (charges distance convenience fee unless `waive_fee_on_quote_reject = 1`).
- **Request:** `{ "p_job_id": "8a9e6d2c-1111-4444-8888-1234567890ab", "p_approve": true }`
- **Response:** Updated `jobs` row.

#### `respond_extra_items`
- **Request:** `{ "p_job_id": "8a9e6d2c-1111-4444-8888-1234567890ab", "p_approve": false }`
- **Response:** `null`

#### `customer_declare_cash`
Customer confirms the cash amount paid within `cash_declaration_window_hours` (24 h). Creates a `payment_flags` row if it differs from `final_amount`.
- **Request:** `{ "p_job_id": "8a9e6d2c-1111-4444-8888-1234567890ab", "p_amount": 230 }`
- **Response:** `null`

#### `submit_review`
Allowed once per job when `status = 'paid'`. Automatically updates `mechanics.rating_avg` and `rating_count`.
- **Request:** `{ "p_job_id": "8a9e6d2c-1111-4444-8888-1234567890ab", "p_rating": 5, "p_comment": "Quick and transparent." }`
- **Response:** `"review-uuid"`

---

### 3.3 Shared RPCs (Customer & Mechanic)

#### `cancel_job`
- **Customer:** Free in `requested`, `accepted`, `en_route`. Distance convenience fee in `arrived`, `inspecting`, `quoted`. Blocked (`cannot_cancel_now`) from `in_service` onward.
- **Mechanic:** Allowed in `accepted`–`quoted`. Returns job to `requested` pool with mechanic added to `rejected_mechanic_ids`.
- **Request:** `{ "p_job_id": "8a9e6d2c-1111-4444-8888-1234567890ab", "p_reason": "Wait time too long" }`
- **Response:** Updated `jobs` row.

#### `mark_messages_read`
Marks unread messages from the counterpart in a job as read.
- **Request:** `{ "p_job_id": "8a9e6d2c-1111-4444-8888-1234567890ab" }`
- **Response:** `null`

---

### 3.4 Admin RPCs

All Admin RPCs verify `public.is_admin()` and record an audit row in `admin_actions`.

| RPC | Arguments | Returns |
|---|---|---|
| `admin_set_mechanic_status` | `{ "p_mechanic_id": "uuid", "p_status": "approved\|suspended\|rejected\|pending", "p_note": "Verified docs" }` | `null` |
| `admin_block_user` | `{ "p_user_id": "uuid", "p_blocked": true }` | `null` |
| `admin_waive_fee` | `{ "p_fee_id": "uuid", "p_note": "Goodwill waiver" }` | `null` |
| `admin_resolve_flag` | `{ "p_flag_id": "uuid", "p_note": "Confirmed with customer" }` | `null` |
| `admin_hide_review` | `{ "p_review_id": "uuid", "p_hidden": true }` | `null` |
| `admin_add_ledger_adjustment` | `{ "p_mechanic_id": "uuid", "p_net_amount": -50, "p_note": "Adjustment reason" }` | `bigint` (ledger id) |
| `admin_create_payout` | `{ "p_mechanic_id": "uuid", "p_scheduled_for": "2026-12-17" }` | `uuid` (payout id) |
| `admin_approve_payout` | `{ "p_payout_id": "uuid" }` | `null` |
| `admin_mark_payout_paid` | `{ "p_payout_id": "uuid", "p_reference": "UPI-4321987654" }` | `null` |
| `admin_fail_payout` | `{ "p_payout_id": "uuid", "p_reason": "Invalid UPI ID" }` | `null` |

---

## 4. Edge Function: `create-payment-order`

Creates (or reuses an existing pending) Razorpay Order for a completed job or an open cancellation fee.

**Endpoint:** `POST <SUPABASE_URL>/functions/v1/create-payment-order`  
**Headers:**
- `Authorization: Bearer <USER_JWT>`
- `apikey: <SUPABASE_ANON_KEY>`
- `Content-Type: application/json`

**Request (Job payment):**
```json
{ "job_id": "8a9e6d2c-1111-4444-8888-1234567890ab" }
```

**Request (Cancellation fee payment):**
```json
{ "fee_due_id": "7d1a2b3c-1111-4444-8888-1234567890ab" }
```

**Response (`200 OK`):**
```json
{
  "order_id": "order_Pxyz1234567890",
  "amount": 25000,
  "amount_paise": 25000,
  "currency": "INR",
  "key_id": "rzp_test_xxxxxxxxxxxxxx",
  "job_id": "8a9e6d2c-1111-4444-8888-1234567890ab"
}
```

Pass `order_id`, `amount_paise` (or `amount`), `currency`, and `key_id` into Razorpay Standard Checkout, then verify the returned payment signature via `verify-payment` (and subscribe to `jobs` / `customer_fees_due` changes for webhook-backed reconciliation).

---

## 4.1 Edge Function: `verify-payment`

Verifies a Razorpay Standard Checkout payment signature (`HMAC-SHA256(order_id + "|" + payment_id, RAZORPAY_KEY_SECRET)`) and records the payment idempotently via `record_online_payment`.

**Endpoint:** `POST <SUPABASE_URL>/functions/v1/verify-payment`  
**Headers:**
- `Authorization: Bearer <USER_JWT>`
- `apikey: <SUPABASE_ANON_KEY>`
- `Content-Type: application/json`

**Request:**
```json
{
  "razorpay_order_id": "order_Pxyz1234567890",
  "razorpay_payment_id": "pay_Abcd1234567890",
  "razorpay_signature": "9f86d081884c7d659a2feaa0c55ad015..."
}
```

**Response (`200 OK`):**
```json
{
  "verified": true,
  "status": "paid",
  "order_id": "order_Pxyz1234567890",
  "payment_id": "pay_Abcd1234567890",
  "result": "ok"
}
```

---

## 5. Realtime Subscriptions & Live Location

### Database Changes (`postgres_changes`)
- **Mechanic:**
  - `job_offers` filtered by `mechanic_id=eq.<uid>`
  - `jobs` filtered by `mechanic_id=eq.<uid>`
  - `notifications` filtered by `user_id=eq.<uid>`
  - `messages` filtered by `job_id=eq.<job_id>`
  - `job_items` filtered by `job_id=eq.<job_id>`
- **Customer:**
  - `jobs` filtered by `customer_id=eq.<uid>`
  - `job_items` filtered by `job_id=eq.<job_id>`
  - `messages` filtered by `job_id=eq.<job_id>`
  - `notifications` filtered by `user_id=eq.<uid>`

### Live Location Broadcast (Private Channel)
- Channel topic: `job:<job_id>`
- Must be created with `{ config: { private: true } }` (RLS enforces participant membership while job is in `accepted`–`in_service`).
- Event name: `loc`, sent every **3–5 s** by the mechanic:
```json
{
  "lat": 12.9681,
  "lng": 79.9425,
  "heading": 145.0,
  "speed": 9.4,
  "ts": 1797409800000
}
```

---

## 6. Storage Buckets & Path Convention

Every upload **must** follow `<bucket>/<auth.uid()>/<filename>.<ext>` and be compressed on-device beforehand:

| Bucket | Visibility | Max Size | Allowed MIME Types | Who Can Read |
|---|---|---|---|---|
| `mechanic-photos` | Public | 512 KB | `image/jpeg`, `image/png`, `image/webp` | Public |
| `review-photos` | Public | 512 KB | `image/jpeg`, `image/png`, `image/webp` | Public |
| `issue-photos` | Private | 512 KB | `image/jpeg`, `image/png`, `image/webp` | Owner, Admin, Assigned Mechanic (`accepted`–`completed`) |
| `mechanic-documents` | Private | 1 MB | `image/jpeg`, `image/png`, `image/webp`, `application/pdf` | Owner, Admin |

---

## 7. Error Codes

PostgreSQL RPC exceptions surface in `error.message` (e.g. `PostgrestException.message`). Map them to user-friendly UI messages:

| Code | Meaning |
|---|---|
| `not_authenticated` | Missing or invalid user session |
| `customers_only_or_blocked` | Account is blocked or not a customer |
| `bad_location` | Latitude/longitude out of valid range |
| `vehicle_not_found` | Vehicle doesn't exist or belong to caller |
| `service_unavailable` | Service is inactive or missing |
| `unpaid_cancellation_fee` | Customer has an open cancellation fee due |
| `too_many_cancellations` | Customer exceeded `free_cancel_limit_per_day` in last 24 h |
| `active_job_exists` | Customer already has an open or unpaid completed job |
| `not_approved_mechanic` | Mechanic account not approved |
| `mechanic_offline` | Mechanic must go online first |
| `location_stale` | Mechanic GPS update older than `location_fresh_seconds` (90 s for arrival) |
| `dues_limit_reached` | Mechanic balance is at or below `-mechanic_dues_block_limit` |
| `no_valid_offer` | Offer expired, declined, or not offered to this mechanic |
| `job_already_taken` | Another mechanic accepted first |
| `already_on_job` | Mechanic already has an active job |
| `rate_card_missing` | Mechanic has no active rate card entry for this fixed service/vehicle |
| `cannot_confirm` | Job is no longer in `accepted` state |
| `confirm_window_active_or_invalid` | 60 s customer confirm window has not elapsed yet |
| `invalid_state` | Action not valid for current job status |
| `not_at_pickup` | Mechanic is outside `arrival_geofence_m` (100 m) |
| `invalid_items` | Quote/extra items array invalid (1–30 items, non-empty description, non-negative price, qty > 0) |
| `pending_items` | Unapproved quote/extra items still awaiting customer decision |
| `nothing_to_bill` | Sum of approved items is `<= 0` |
| `cannot_cancel_now` | Job cannot be cancelled in its current status |
| `not_your_job` | Caller is neither the job's customer nor mechanic |
| `job_not_found` | Job UUID not found |
| `not_awaiting_payment` | Job is not in `completed` + `pending` payment state |
| `already_declared` | Customer already declared cash amount for this job |
| `declaration_window_closed` | Cash declaration window (`cash_declaration_window_hours`) expired |
| `job_not_reviewable` | Job is not `paid` or doesn't belong to caller |
| `already_reviewed` | Review already submitted for this job |
| `already_has_role` | Account is already a mechanic or admin |
| `account_has_customer_jobs` | Customer accounts with job history cannot convert to mechanic |
| `price_required` | Fixed-price service requires a non-null price on rate card |
| `price_band_not_configured` | Admin hasn't set min/max band for service + vehicle type |
| `price_out_of_band` | Rate-card price outside admin `[min_price, max_price]` |
| `admin_only` | Caller is not an unblocked admin |
| `mechanic_not_found` | Mechanic UUID not found |
| `nothing_to_pay` | Unsettled balance is `<= 0` |
| `reference_required` | Payout payment reference cannot be blank |
| `note_required` | Ledger adjustment note cannot be blank |
