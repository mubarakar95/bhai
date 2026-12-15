-- Migration: Lock plan switching to Free for new users, ensure plan_expires_at
-- is guarded, and grant all existing users a 1-year plan from today.
-- Date: 2026-12-15

-- 1. Ensure expiration timestamp column exists on public.owners.
alter table public.owners
  add column if not exists plan_expires_at timestamp with time zone;

-- 2. Protect both subscription_plan and plan_expires_at from client-side writes.
--    Only server-side / SQL editor / service-role writes (auth.uid() is null)
--    may assign or extend a paid plan offline.
create or replace function public.guard_owner_write()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  -- service role / SQL editor / auth hooks (no end-user JWT) are trusted
  if auth.uid() is null then
    return new;
  end if;
  if tg_op = 'INSERT' then
    new.subscription_plan := 'free';
    new.plan_expires_at := null;
    new.created_at := now();
  else
    new.id := old.id;
    new.subscription_plan := old.subscription_plan;
    new.plan_expires_at := old.plan_expires_at;
    new.created_at := old.created_at;
  end if;
  return new;
end;
$$;

-- 3. Grant all existing users a 1-year plan from today.
--    New users created after this migration default to 'free' with null expiry.
update public.owners
   set subscription_plan = case
         when subscription_plan = 'free' then 'plan_699'
         else subscription_plan
       end,
       plan_expires_at = coalesce(
         plan_expires_at,
         timezone('utc'::text, now()) + interval '1 year'
       );
