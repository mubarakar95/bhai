# Bhai: room rental and PG management

Bhai helps owners of PGs, hostels and guest houses in India run their property: properties and rooms,
guest registration, rent and deposits, PDF reports, and a shared blacklist check. It is used by real owners today.

The repository has two parts:

| Part | Stack | What it does |
|---|---|---|
| Mobile app (`lib/`) | Flutter, Riverpod, Supabase, offline-first | The owner's daily tool |
| Billing API (`api/`) | NestJS, TypeScript, Redis (BullMQ), Docker | Sells Pro plans: payments, webhooks, plan activation, renewals |

## How Pro plan purchases work

```mermaid
sequenceDiagram
    participant App as Flutter app
    participant Web as Billing page (planned)
    participant API as NestJS API
    participant CF as Cashfree
    participant DB as Supabase (Postgres)

    App->>Web: Owner taps Upgrade
    Web->>API: POST /billing/orders (owner JWT, planId)
    API->>DB: insert billing_orders (price from server catalogue)
    API->>CF: create order
    CF-->>API: payment_session_id
    API-->>Web: session id, redirect to Cashfree checkout
    CF->>API: signed webhook (PAYMENT_SUCCESS)
    API->>API: verify HMAC on the raw body
    API->>CF: fetch order, confirm PAID and amount
    API->>DB: billing_activate_order() in one transaction
    App->>DB: reads the new plan and expiry
```

Design decisions worth knowing:

- **The price never comes from the client.** The API looks the plan up in its own catalogue.
- **Webhooks are authenticated by signature, then double-checked.** The raw request body is verified with
  HMAC-SHA256, then the API asks Cashfree for the order and compares status and amount with what it stored.
- **Activation is atomic and idempotent.** A Postgres function marks the order paid and extends the plan
  in one transaction, so a duplicate webhook changes nothing. Renewing early stacks on the remaining time.
- **Clients cannot grant themselves a plan.** Database triggers and row-level security block client writes
  to `subscription_plan` and `plan_expires_at`; only the service role (the API) can set them.
- **Renewals run in a queue.** A daily BullMQ job downgrades lapsed plans and sends reminders 7 and 1 days
  before expiry. Owners on a paid plan with no expiry date (from before expiry tracking) are never downgraded.

## Run the API

```bash
cd api
cp .env.example .env      # fill in Supabase and Cashfree sandbox values
npm ci
npm test                  # unit and HTTP tests, no network needed
docker compose up         # API on :3000 with Redis, Swagger UI at /docs
```

Apply `supabase/migrations/20261204000000_billing.sql` to your Supabase project first.
Use Cashfree **sandbox** keys while developing. Keys go in `.env` only and are gitignored.

## Status

- Done and tested: order creation, signature verification, duplicate and tampered webhooks, amount checks,
  plan stacking, renewal and downgrade logic (20 automated tests, run in CI).
- The migration was run on a local Postgres 17 against the existing migrations (with Supabase's auth schema
  stubbed): 13 checks covering activation, duplicate payments, amount mismatch, renewal stacking and that
  owners cannot grant themselves a plan or write orders. It has not been applied to a hosted Supabase project.
- Not yet exercised end to end: the Cashfree calls have not been run against the sandbox.
- Planned next: a small billing web page (Next.js), the Upgrade button in the app, invoices.

## Mobile app

```bash
flutter pub get
flutter test
flutter run
```

Supabase schema and policies are in `supabase/migrations/`. Design tokens are in `DESIGN.md`.
