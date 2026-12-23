-- The payments and bills panel (admin/): the person who runs Bhai App records plan payments
-- received on WhatsApp, which makes a bill and switches the plan on.
--
-- Everything goes through the admin_* functions below. They refuse anyone who is not in
-- panel_admins. To let someone in, run in the SQL editor:
--   insert into public.panel_admins (user_id)
--   select id from auth.users where email = '<their sign-in email>';

-- 1. Who may use the panel. No policies: nobody can read or change it from an app.
create table if not exists public.panel_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  added_at timestamptz not null default now()
);
alter table public.panel_admins enable row level security;
revoke all on public.panel_admins from public, anon, authenticated;

create or replace function public.is_panel_admin()
returns boolean
language sql
stable security definer
set search_path to 'public'
as $$
  select exists (select 1 from public.panel_admins where user_id = auth.uid());
$$;
revoke all on function public.is_panel_admin() from public, anon;
grant execute on function public.is_panel_admin() to authenticated;

-- 2. billing_orders also holds the bills. The person's details are copied onto the bill,
--    and it stays when they delete their account. The live database already has this table
--    (made on 2026-12-04, before this folder kept track of it), so it is only created here
--    when the database is built from scratch.
create table if not exists public.billing_orders (
  id text primary key,
  owner_id uuid not null references public.owners(id) on delete cascade,
  plan_id text not null,
  amount_inr numeric not null check (amount_inr > 0),
  duration_years integer not null check (duration_years > 0),
  status text not null default 'created',
  cf_payment_id text unique,
  created_at timestamptz not null default now(),
  paid_at timestamptz
);
alter table public.billing_orders enable row level security;
drop policy if exists "Owners can view their own billing orders" on public.billing_orders;
create policy "Owners can view their own billing orders" on public.billing_orders
  for select using (owner_id = auth.uid());
revoke insert, update, delete, truncate, references, trigger
  on public.billing_orders from public, anon, authenticated;

alter table public.billing_orders
  add column if not exists bill_no integer unique,
  add column if not exists billed_name text,
  add column if not exists billed_mobile text,
  add column if not exists billed_email text,
  add column if not exists payment_method text,
  add column if not exists payment_reference text,
  add column if not exists plan_from timestamptz,
  add column if not exists plan_until timestamptz,
  add column if not exists previous_plan text,
  add column if not exists previous_expires_at timestamptz,
  add column if not exists recorded_by uuid references auth.users(id) on delete set null,
  add column if not exists cancelled_at timestamptz;

alter table public.billing_orders alter column owner_id drop not null;
alter table public.billing_orders drop constraint if exists billing_orders_owner_id_fkey;
alter table public.billing_orders add constraint billing_orders_owner_id_fkey
  foreign key (owner_id) references public.owners(id) on delete set null;
alter table public.billing_orders drop constraint if exists billing_orders_status_check;
alter table public.billing_orders add constraint billing_orders_status_check
  check (status in ('created', 'paid', 'failed', 'cancelled'));
create index if not exists billing_orders_owner_id_idx on public.billing_orders (owner_id);

-- 3. Plan requests that have been dealt with.
alter table public.contact_messages add column if not exists handled_at timestamptz;

-- 4. Signed-in people still cannot change their own plan. The one new exception is a panel
--    admin going through a function below: those run as the function's owner, while a direct
--    write from any app runs as "authenticated".
create or replace function public.guard_owner_write()
returns trigger
language plpgsql
set search_path to 'public'
as $$
begin
  -- service role / SQL editor / auth hooks (no end-user JWT) are trusted
  if auth.uid() is null then
    return new;
  end if;
  if current_user not in ('authenticated', 'anon') and public.is_panel_admin() then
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

-- 5. The plans on sale. The ids are the ones the app knows; they no longer match the prices.
create or replace function public.premium_plans()
returns table(years integer, plan_id text, price integer)
language sql
immutable
set search_path to 'public'
as $$
  values (1, 'plan_699', 799), (2, 'plan_1299', 1449), (3, 'plan_1899', 1999);
$$;
revoke all on function public.premium_plans() from public, anon, authenticated;

-- When a newly bought plan starts counting. Time left on a bought plan is kept in full. Time
-- left on the free year of 15 Dec 2026 counts for 30 days at most, the notice it ends with.
create or replace function public.next_plan_start(p_owner public.owners)
returns timestamptz
language sql
stable
set search_path to 'public'
as $$
  select case
    when p_owner.subscription_plan = 'free' or p_owner.plan_expires_at is null
         or p_owner.plan_expires_at <= now() then now()
    when exists (select 1 from public.billing_orders b
                  where b.owner_id = p_owner.id and b.status = 'paid') then p_owner.plan_expires_at
    else least(p_owner.plan_expires_at, now() + interval '30 days')
  end;
$$;
revoke all on function public.next_plan_start(public.owners) from public, anon, authenticated;

-- 6. Everything the panel shows, in one call.
create or replace function public.admin_panel_data()
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $$
begin
  if not public.is_panel_admin() then
    raise exception 'This account cannot use the panel' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'plans', (select jsonb_agg(to_jsonb(p) order by p.years) from public.premium_plans() p),
    'people', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', o.id, 'name', o.full_name, 'business', o.business_name,
        'mobile', o.mobile_no, 'email', o.email, 'joined', o.created_at,
        'plan', o.subscription_plan, 'expires', o.plan_expires_at,
        'next_start', public.next_plan_start(o),
        'properties', (select count(*) from public.properties p where p.owner_id = o.id)
      ) order by o.full_name)
      from public.owners o), '[]'::jsonb),
    -- One request for each person: their latest.
    'requests', coalesce((
      select jsonb_agg(to_jsonb(r) order by r.created_at desc) from (
        select distinct on (coalesce(m.owner_id::text, m.contact))
               m.id, m.owner_id, m.name, m.contact, m.message, m.created_at
          from public.contact_messages m
         where m.subject = 'Premium plan request' and m.handled_at is null
         order by coalesce(m.owner_id::text, m.contact), m.created_at desc
      ) r), '[]'::jsonb),
    'bills', coalesce((
      select jsonb_agg(to_jsonb(b) - 'cf_payment_id' - 'recorded_by' order by b.bill_no desc)
        from public.billing_orders b where b.bill_no is not null), '[]'::jsonb)
  );
end;
$$;

-- 7. Record a payment: makes the bill and switches the plan on. p_id is made by the panel, so
--    sending the same payment twice gives back the first bill instead of a second one.
create or replace function public.admin_record_payment(
  p_id uuid, p_owner_id uuid, p_years integer, p_amount numeric,
  p_method text, p_reference text default null, p_paid_at timestamptz default now())
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_owner public.owners%rowtype;
  v_plan  record;
  v_bill  public.billing_orders%rowtype;
  v_from  timestamptz;
begin
  if not public.is_panel_admin() then
    raise exception 'This account cannot use the panel' using errcode = '42501';
  end if;
  -- One payment at a time: bill numbers follow each other without gaps.
  perform pg_advisory_xact_lock(hashtext('billing_orders.bill_no'));

  select * into v_bill from public.billing_orders where id = p_id::text;
  if found then
    return to_jsonb(v_bill) - 'cf_payment_id' - 'recorded_by';
  end if;

  select * into v_plan from public.premium_plans() where years = p_years;
  if not found then
    raise exception 'Choose a 1, 2 or 3 year plan';
  end if;
  if p_amount is null or p_amount <= 0 then
    raise exception 'The amount must be more than zero';
  end if;
  if p_method is null or p_method not in ('UPI', 'Cash', 'Bank transfer') then
    raise exception 'Choose how the money was paid';
  end if;
  if p_paid_at is null or p_paid_at > now() + interval '1 day' then
    raise exception 'The payment date cannot be in the future';
  end if;
  select * into v_owner from public.owners where id = p_owner_id for update;
  if not found then
    raise exception 'This person no longer has an account';
  end if;

  v_from := public.next_plan_start(v_owner);
  insert into public.billing_orders (
    id, owner_id, plan_id, amount_inr, duration_years, status, paid_at, bill_no,
    billed_name, billed_mobile, billed_email, payment_method, payment_reference,
    plan_from, plan_until, previous_plan, previous_expires_at, recorded_by)
  values (
    p_id::text, v_owner.id, v_plan.plan_id, p_amount, p_years, 'paid', p_paid_at,
    (select coalesce(max(bill_no), 0) + 1 from public.billing_orders),
    v_owner.full_name, v_owner.mobile_no, v_owner.email, p_method, nullif(btrim(p_reference), ''),
    v_from, v_from + make_interval(years => p_years),
    v_owner.subscription_plan, v_owner.plan_expires_at, auth.uid())
  returning * into v_bill;

  update public.owners
     set subscription_plan = v_bill.plan_id, plan_expires_at = v_bill.plan_until
   where id = v_owner.id;
  update public.contact_messages set handled_at = now()
   where owner_id = v_owner.id and subject = 'Premium plan request' and handled_at is null;

  return to_jsonb(v_bill) - 'cf_payment_id' - 'recorded_by';
end;
$$;

-- 8. Cancel a bill made by mistake. The bill is kept, marked cancelled, and the person goes
--    back to the plan they had before it. Newer bills must be cancelled first.
create or replace function public.admin_cancel_bill(p_id uuid)
returns void
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_bill public.billing_orders%rowtype;
begin
  if not public.is_panel_admin() then
    raise exception 'This account cannot use the panel' using errcode = '42501';
  end if;
  perform pg_advisory_xact_lock(hashtext('billing_orders.bill_no'));
  select * into v_bill from public.billing_orders where id = p_id::text and bill_no is not null;
  if not found then
    raise exception 'Bill not found';
  end if;
  if v_bill.status = 'cancelled' then
    return;
  end if;
  if exists (select 1 from public.billing_orders b
              where b.owner_id = v_bill.owner_id and b.status = 'paid'
                and b.bill_no > v_bill.bill_no) then
    raise exception 'This person has a newer bill. Cancel that one first';
  end if;

  update public.billing_orders set status = 'cancelled', cancelled_at = now() where id = v_bill.id;
  update public.owners
     set subscription_plan = v_bill.previous_plan, plan_expires_at = v_bill.previous_expires_at
   where id = v_bill.owner_id;
end;
$$;

-- 9. Take a request off the list without a payment (all repeats from the same person).
create or replace function public.admin_close_request(p_id uuid)
returns void
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if not public.is_panel_admin() then
    raise exception 'This account cannot use the panel' using errcode = '42501';
  end if;
  update public.contact_messages m set handled_at = now()
    from public.contact_messages r
   where r.id = p_id and m.subject = 'Premium plan request' and m.handled_at is null
     and coalesce(m.owner_id::text, m.contact) = coalesce(r.owner_id::text, r.contact);
end;
$$;

revoke all on function public.admin_panel_data() from public, anon;
revoke all on function public.admin_record_payment(uuid, uuid, integer, numeric, text, text, timestamptz) from public, anon;
revoke all on function public.admin_cancel_bill(uuid) from public, anon;
revoke all on function public.admin_close_request(uuid) from public, anon;
grant execute on function public.admin_panel_data() to authenticated;
grant execute on function public.admin_record_payment(uuid, uuid, integer, numeric, text, text, timestamptz) to authenticated;
grant execute on function public.admin_cancel_bill(uuid) to authenticated;
grant execute on function public.admin_close_request(uuid) to authenticated;
