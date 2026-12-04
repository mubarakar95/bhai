-- Billing: plan expiry, payment orders and an atomic "activate plan" function.
-- Written for the Bhai API (api/). Plans are only ever granted by the server
-- (service role) after a verified Cashfree payment; clients cannot write any of this.

--------------------------------------------------------------------------------
-- 1. Plan expiry on owners
--------------------------------------------------------------------------------
alter table public.owners add column if not exists plan_expires_at timestamptz;

-- Keep clients from changing plan_expires_at, exactly like subscription_plan.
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

--------------------------------------------------------------------------------
-- 2. Payment orders (one row per Cashfree order)
--------------------------------------------------------------------------------
create table if not exists public.billing_orders (
  id              text primary key,                       -- Cashfree order_id
  owner_id        uuid not null references public.owners(id) on delete cascade,
  plan_id         text not null,
  amount_inr      numeric(10, 2) not null check (amount_inr > 0),
  duration_years  integer not null check (duration_years > 0),
  status          text not null default 'created' check (status in ('created', 'paid', 'failed')),
  cf_payment_id   text unique,                            -- a payment can activate only one order
  created_at      timestamptz not null default now(),
  paid_at         timestamptz
);

create index if not exists idx_billing_orders_owner_id on public.billing_orders(owner_id, created_at desc);

alter table public.billing_orders enable row level security;

create policy "Owners can view their own billing orders"
  on public.billing_orders for select
  using (owner_id = auth.uid());

-- No insert/update/delete policies: only the service role writes orders.
revoke all on public.billing_orders from anon;
revoke insert, update, delete, truncate, references, trigger on public.billing_orders from authenticated;

--------------------------------------------------------------------------------
-- 3. Atomic, idempotent activation
--------------------------------------------------------------------------------
-- Marks the order paid and extends the owner's plan in ONE transaction.
-- Calling it twice for the same order (duplicate webhook) changes nothing the second time.
create or replace function public.billing_activate_order(
  p_order_id       text,
  p_cf_payment_id  text,
  p_paid_amount    numeric
)
returns table (activated boolean, plan_expires_at timestamptz)
language plpgsql
security definer
set search_path = public
as $$
#variable_conflict use_column
declare
  v_order  public.billing_orders%rowtype;
  v_expiry timestamptz;
begin
  select * into v_order from public.billing_orders where id = p_order_id for update;
  if not found then
    raise exception 'Unknown order %', p_order_id;
  end if;

  if v_order.status = 'paid' then
    select o.plan_expires_at into v_expiry from public.owners o where o.id = v_order.owner_id;
    return query select false, v_expiry;
    return;
  end if;

  if v_order.status <> 'created' then
    raise exception 'Order % is %, cannot activate', p_order_id, v_order.status;
  end if;

  if v_order.amount_inr <> p_paid_amount then
    raise exception 'Amount mismatch for order %: expected %, got %', p_order_id, v_order.amount_inr, p_paid_amount;
  end if;

  update public.billing_orders
     set status = 'paid', cf_payment_id = p_cf_payment_id, paid_at = now()
   where id = p_order_id;

  -- Renewing before expiry stacks on top of the remaining time instead of wasting it.
  update public.owners o
     set subscription_plan = v_order.plan_id,
         plan_expires_at = greatest(coalesce(o.plan_expires_at, now()), now())
                           + make_interval(years => v_order.duration_years),
         updated_at = now()
   where o.id = v_order.owner_id
   returning o.plan_expires_at into v_expiry;

  return query select true, v_expiry;
end;
$$;

-- Only the server may call it.
revoke all on function public.billing_activate_order(text, text, numeric) from public, anon, authenticated;
grant execute on function public.billing_activate_order(text, text, numeric) to service_role;
