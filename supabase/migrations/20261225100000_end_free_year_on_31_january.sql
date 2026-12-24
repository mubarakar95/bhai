-- The free year given to every owner on 2026-12-15 ends on 31 January 2027 instead of
-- 15 December 2027. The app shows its reminder at every start from 1 January, 30 days before.
-- Owners who paid (billing_orders) keep their own end date.
--
-- The end is the start of that day in India, so a premium plan is needed from 31 January on.
update public.owners o
   set plan_expires_at = timestamptz '2027-01-31 00:00:00+05:30'
 where o.subscription_plan <> 'free'
   and o.plan_expires_at::date = date '2027-12-15'
   and not exists (
     select 1 from public.billing_orders b where b.owner_id = o.id and b.status = 'paid');

-- A bill cancelled later gives back the plan from before it. That must not be the long year.
update public.billing_orders
   set previous_expires_at = timestamptz '2027-01-31 00:00:00+05:30'
 where previous_expires_at::date = date '2027-12-15';

-- When a newly bought plan starts counting: after the time that is left. Free time used to
-- count for 30 days at most, because it could still run for a year. Now it has a fixed end,
-- and somebody who buys early must not lose days of it.
create or replace function public.next_plan_start(p_owner public.owners)
returns timestamptz
language sql
stable
set search_path to 'public'
as $$
  select case
    when p_owner.subscription_plan = 'free' or p_owner.plan_expires_at is null
         or p_owner.plan_expires_at <= now() then now()
    else p_owner.plan_expires_at
  end;
$$;
