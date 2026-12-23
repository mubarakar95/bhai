-- Launch step for the free and premium plans. NOT a migration: run once, by hand, on the
-- day the new version is live in both stores.
--
-- Mars decided on 2026-12-23 to end the free year given on 2026-12-15 after 30 days'
-- notice. This moves the end date of the plans given that day to 30 days from now; the
-- app then shows a countdown. Owners who paid through billing_orders are left alone.
begin;

update public.owners o
   set plan_expires_at = now() + interval '30 days'
 where o.subscription_plan <> 'free'
   and o.plan_expires_at::date = date '2027-12-15'
   and not exists (
     select 1 from public.billing_orders b where b.owner_id = o.id and b.status = 'paid');

-- A bill cancelled later gives back the plan from before it. That must not be the free year.
update public.billing_orders
   set previous_expires_at = now() + interval '30 days'
 where previous_expires_at::date = date '2027-12-15';

commit;

-- Then close the old versions, which cannot keep records on the phone. Set the number
-- below to the build number of the new version (the part after "+" in pubspec.yaml).
-- update public.app_config
--    set value = value || '{"min_build_number": 41, "latest_build_number": 41}'::jsonb,
--        updated_at = now()
--  where key = 'app_version_config';
