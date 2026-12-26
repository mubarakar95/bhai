-- Run on a local database built from the migrations: psql -v ON_ERROR_STOP=1 -f <this file>
begin;
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000e1', 'e1@example.com'),
  ('00000000-0000-0000-0000-0000000000e2', 'e2@example.com');
insert into public.owners (id, full_name, mobile_no, email) values
  ('00000000-0000-0000-0000-0000000000e1', 'iPhone owner', '9876500001', 'e1@example.com'),
  ('00000000-0000-0000-0000-0000000000e2', 'Reviewer', '9876500002', 'e2@example.com')
on conflict (id) do update set full_name = excluded.full_name;
update public.owners set subscription_plan = 'free', plan_expires_at = null
 where id::text like '%0000000000e_';

do $$
declare
  e1 constant uuid := '00000000-0000-0000-0000-0000000000e1';
  e2 constant uuid := '00000000-0000-0000-0000-0000000000e2';
  b public.billing_orders%rowtype;
begin
  assert public.record_apple_purchase(e1, 'plan_1299', 't1', now(), false, null, 2049) = 'on', 'first purchase';
  assert (select subscription_plan = 'plan_1299' and plan_expires_at = now() + interval '2 years'
            from public.owners where id = e1), 'the plan is on for 2 years';
  select * into b from public.billing_orders where store_transaction_id = 't1';
  assert b.amount_inr = 2049 and b.payment_method = 'App Store' and b.bill_no is not null, 'bill';

  -- The app sends the same payment again after each interruption and each restore.
  assert public.record_apple_purchase(e1, 'plan_1299', 't1', now(), false) = 'on', 'repeated';
  assert public.record_apple_purchase(e2, 'plan_1299', 't1', now(), false) = 'on', 'by someone else';
  assert (select plan_expires_at = now() + interval '2 years' from public.owners where id = e1), 'added once';
  assert (select subscription_plan = 'free' from public.owners where id = e2), 'one payment, one account';

  assert public.record_apple_purchase(e1, 'plan_699', 't2', now(), false) = 'on', 'renewal';
  assert (select amount_inr = 799 from public.billing_orders where store_transaction_id = 't2'), 'price unknown';
  assert (select plan_expires_at = now() + interval '3 years' from public.owners where id = e1), 'time left is kept';

  assert public.record_apple_purchase(e2, 'plan_699', 't3', now(), true, 'USD 9.99', 1109) = 'on', 'test purchase';
  assert (select amount_inr = 0 and payment_method = 'App Store test' and payment_reference = 't3, USD 9.99'
            from public.billing_orders where store_transaction_id = 't3'), 'test bills are for nothing';

  update public.billing_orders set status = 'cancelled' where store_transaction_id = 't3';
  assert public.record_apple_purchase(e2, 'plan_699', 't3', now(), true) = 'ended', 'cancelled stays cancelled';

  begin
    perform public.record_apple_purchase(gen_random_uuid(), 'plan_699', 't4', now(), false);
    raise exception 'recorded for nobody';
  exception when no_data_found then null;
  end;
  assert not has_function_privilege('authenticated',
    'public.record_apple_purchase(uuid,text,text,timestamptz,boolean,text,numeric)', 'execute'), 'apps can call it';
  assert not has_function_privilege('anon',
    'public.record_apple_purchase(uuid,text,text,timestamptz,boolean,text,numeric)', 'execute'), 'anyone can call it';
end $$;
rollback;
\echo 'All Apple purchase checks passed'
