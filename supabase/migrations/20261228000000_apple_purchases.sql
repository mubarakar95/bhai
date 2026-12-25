-- Premium bought in the iPhone app. Apple takes the payment; the edge function apple-purchase
-- checks Apple's proof and then calls record_apple_purchase, which makes the bill and switches
-- the plan on, as admin_record_payment does for payments recorded in the panel.

-- Apple's own number for the payment, so that one payment can never be used twice. The bill
-- outlives the account, so deleting the account and starting again does not help either.
alter table public.billing_orders add column if not exists store_transaction_id text unique;

-- Test purchases, by Apple's reviewers and in TestFlight, cost nothing.
alter table public.billing_orders drop constraint if exists billing_orders_amount_inr_check;
alter table public.billing_orders add constraint billing_orders_amount_inr_check
  check (amount_inr >= 0);

-- Returns 'on', or 'ended' when the plan from this payment is over or was cancelled.
create or replace function public.record_apple_purchase(
  p_owner_id uuid, p_plan_id text, p_transaction_id text, p_paid_at timestamptz,
  p_test boolean, p_note text default null)
returns text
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
  -- One payment at a time: bill numbers follow each other without gaps.
  perform pg_advisory_xact_lock(hashtext('billing_orders.bill_no'));

  select * into v_bill from public.billing_orders where store_transaction_id = p_transaction_id;
  if not found then
    select * into v_plan from public.premium_plans() where plan_id = p_plan_id;
    if not found then
      raise exception 'Unknown plan';
    end if;
    select * into v_owner from public.owners where id = p_owner_id for update;
    if not found then
      raise exception 'This person no longer has an account' using errcode = 'P0002';
    end if;

    v_from := public.next_plan_start(v_owner);
    insert into public.billing_orders (
      id, owner_id, plan_id, amount_inr, duration_years, status, paid_at, bill_no,
      billed_name, billed_mobile, billed_email, payment_method, payment_reference,
      plan_from, plan_until, previous_plan, previous_expires_at, store_transaction_id)
    values (
      gen_random_uuid()::text, v_owner.id, v_plan.plan_id,
      case when p_test then 0 else v_plan.price end, v_plan.years, 'paid', p_paid_at,
      (select coalesce(max(bill_no), 0) + 1 from public.billing_orders),
      v_owner.full_name, v_owner.mobile_no, v_owner.email,
      case when p_test then 'App Store test' else 'App Store' end,
      concat_ws(', ', p_transaction_id, nullif(btrim(p_note), '')),
      v_from, v_from + make_interval(years => v_plan.years),
      v_owner.subscription_plan, v_owner.plan_expires_at, p_transaction_id)
    returning * into v_bill;

    update public.owners
       set subscription_plan = v_bill.plan_id, plan_expires_at = v_bill.plan_until
     where id = v_owner.id;
    update public.contact_messages set handled_at = now()
     where owner_id = v_owner.id and subject = 'Premium plan request' and handled_at is null;
  end if;

  return case when v_bill.status = 'paid' and v_bill.plan_until > now() then 'on' else 'ended' end;
end;
$$;
revoke all on function public.record_apple_purchase(uuid, text, text, timestamptz, boolean, text)
  from public, anon, authenticated;
grant execute on function public.record_apple_purchase(uuid, text, text, timestamptz, boolean, text)
  to service_role;
