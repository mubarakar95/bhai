# Payments and bills panel

A private web page for the person who runs Bhai App: see who asked for a plan, record the
payment received on WhatsApp (this switches Premium on and makes the bill), send or print the
bill, and keep the list of all bills. The Usage page shows how much each customer uses the app,
to find the ones who have stopped.

It is plain HTML, CSS and JavaScript with no build step. `api.js` is the only file that talks
to Supabase. `vendor/` holds supabase-js 2.121.0 and the Nunito font.

## Turn it on

1. Apply `supabase/migrations/20261225000000_payments_and_bills_panel.sql` and
   `20261227000000_panel_customer_usage.sql`.
2. Let the administrator in, in the Supabase SQL editor:
   `insert into public.panel_admins (user_id) select id from auth.users where email = '...';`
3. Deploy the function that makes accounts for new customers:
   `supabase functions deploy admin-add-customer`. It needs no secrets set by hand.
4. Put this folder on a static web host with https, on its own address. They sign in with
   their Bhai App email and password.

Adding a customer makes their sign-in account on the free plan, also while sign-ups are closed
in the app. No email is sent: the panel shows the email and password once, to send on WhatsApp.

Nobody else can use it: every function checks `panel_admins` in the database, so opening the
page or knowing its address gives nothing.

## Rules the database follows

- Prices and plan ids are in `premium_plans()`; keep them the same as
  `lib/core/models/subscription_plan.dart`.
- Bought time that is left is added to a new plan. Time left on the free year given on
  15 Dec 2026 counts for 30 days at most.
- Bills are never deleted. Cancelling the latest one puts the person's earlier plan back.

## What "last used" means

"Last opened" comes from the sign-in service, not from saved records, so it is right for free
owners too. Their records stay on the phone, so their room and bhai counts stop changing here.
If someone signs out, it falls back to the day they last signed in.

## Check it

- Database: `supabase/tests/payments_and_bills_panel_test.sql`, on a throwaway database.
- Usage numbers: `supabase/tests/panel_customer_usage_test.sql`, the same way.
- Adding customers: `deno test -A supabase/functions/admin-add-customer`. Uses a pretend server.
- Page: `python3 -m http.server -d admin 8000`, then open http://localhost:8000.
  This uses the live database.
