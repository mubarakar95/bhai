-- Checks the panel's database functions. Run against a throwaway database built from
-- supabase/migrations, never the live one:
--   psql -v ON_ERROR_STOP=1 -f supabase/tests/payments_and_bills_panel_test.sql
begin;

insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000000a', 'admin@example.com', '{"full_name":"Admin","mobile_no":"9000000001"}'),
  ('00000000-0000-0000-0000-00000000000b', 'free@example.com',  '{"full_name":"Free owner","mobile_no":"9000000002"}'),
  ('00000000-0000-0000-0000-00000000000c', 'year@example.com',  '{"full_name":"Free year owner","mobile_no":"9000000003"}');
insert into public.panel_admins (user_id) values ('00000000-0000-0000-0000-00000000000a');
update public.owners set subscription_plan = 'plan_699', plan_expires_at = now() + interval '357 days'
 where id = '00000000-0000-0000-0000-00000000000c';
insert into public.contact_messages (owner_id, name, contact, subject, message)
select '00000000-0000-0000-0000-00000000000b', 'Free owner', '9000000002', 'Premium plan request',
       'Wants Premium 1 year (Rs. 799, plan_699). Account: free@example.com' from generate_series(1, 3);

create function pg_temp.act_as(p text) returns void language sql as
  $$ select set_config('request.jwt.claim.sub', p, true) $$;
create function pg_temp.refused(p_sql text) returns boolean language plpgsql as $$
begin
  execute p_sql;
  return false;
exception when others then
  return true;
end $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- An ordinary owner gets nothing, and cannot give themselves a plan.
set local role authenticated;
select pg_temp.act_as('00000000-0000-0000-0000-00000000000b');
do $$ begin
  assert pg_temp.refused('select public.admin_panel_data()'), 'owner read the panel';
  assert pg_temp.refused($q$select public.admin_record_payment(gen_random_uuid(), auth.uid(), 3, 1, 'UPI')$q$), 'owner recorded a payment';
  assert pg_temp.refused('select public.admin_cancel_bill(gen_random_uuid())'), 'owner cancelled a bill';
  assert pg_temp.refused('select public.admin_close_request(gen_random_uuid())'), 'owner closed a request';
  assert pg_temp.refused('select * from public.panel_admins'), 'owner read the admin list';
  assert pg_temp.refused('insert into public.panel_admins (user_id) values (auth.uid())'), 'owner became admin';
  assert pg_temp.refused($q$insert into public.billing_orders (id, owner_id, plan_id, amount_inr, duration_years, status) values ('x', auth.uid(), 'plan_699', 1, 1, 'paid')$q$), 'owner wrote a bill';
  update public.owners set subscription_plan = 'plan_1899', plan_expires_at = now() + interval '9 years' where id = auth.uid();
  assert (select subscription_plan from public.owners where id = auth.uid()) = 'free', 'owner changed their plan';
end $$;

-- Signed-out people cannot call it at all.
set local role anon;
select pg_temp.act_as('');
do $$ begin
  assert pg_temp.refused('select public.admin_panel_data()'), 'anon read the panel';
end $$;

-- The admin sees one request for the three taps, and records a payment.
set local role authenticated;
select pg_temp.act_as('00000000-0000-0000-0000-00000000000a');
do $$
declare
  d jsonb := public.admin_panel_data();
  b jsonb;
  b2 jsonb;
begin
  assert jsonb_array_length(d->'people') = 3 and jsonb_array_length(d->'requests') = 1, 'panel data';

  b := public.admin_record_payment('10000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000b', 1, 799, 'UPI', ' 123 ');
  assert (b->>'bill_no')::int = 1 and b->>'payment_reference' = '123', 'first bill';
  assert (b->>'plan_until')::timestamptz = now() + interval '1 year', 'a free owner starts today';
  b2 := public.admin_record_payment('10000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000b', 1, 799, 'UPI', '123');
  assert b2 = b, 'the same payment sent twice makes one bill';
  assert jsonb_array_length(public.admin_panel_data()->'requests') = 0, 'request closed by the payment';

  -- A renewal keeps the bought time that is left.
  b := public.admin_record_payment('10000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-00000000000b', 2, 1449, 'Cash');
  assert (b->>'plan_until')::timestamptz = now() + interval '1 year' + interval '2 years', 'renewal adds on top';

  -- Time left on the free year counts for 30 days at most.
  b := public.admin_record_payment('10000000-0000-0000-0000-000000000003', '00000000-0000-0000-0000-00000000000c', 1, 799, 'Bank transfer');
  assert (b->>'plan_until')::timestamptz = now() + interval '30 days' + interval '1 year', 'free year counts 30 days';

  assert pg_temp.refused($q$select public.admin_record_payment(gen_random_uuid(), '00000000-0000-0000-0000-00000000000b', 4, 799, 'UPI')$q$), '4 years';
  assert pg_temp.refused($q$select public.admin_record_payment(gen_random_uuid(), '00000000-0000-0000-0000-00000000000b', 1, 0, 'UPI')$q$), 'zero amount';

  assert pg_temp.refused($q$select public.admin_cancel_bill('10000000-0000-0000-0000-000000000001')$q$), 'cancelled under a newer bill';
  perform public.admin_cancel_bill('10000000-0000-0000-0000-000000000002');
  perform public.admin_cancel_bill('10000000-0000-0000-0000-000000000001');

  -- An admin writing to the table directly is still held back.
  update public.owners set subscription_plan = 'plan_1899' where id = auth.uid();
  assert (select subscription_plan from public.owners where id = auth.uid()) = 'free', 'direct write by admin';
end $$;

reset role;
do $$ begin
  assert (select subscription_plan = 'free' and plan_expires_at is null from public.owners
           where id = '00000000-0000-0000-0000-00000000000b'), 'cancelling puts the old plan back';
  assert (select plan_expires_at = now() + interval '30 days' + interval '1 year' from public.owners
           where id = '00000000-0000-0000-0000-00000000000c'), 'the plan really is on';
  delete from auth.users where id = '00000000-0000-0000-0000-00000000000c';
  assert (select owner_id is null and billed_name = 'Free year owner' from public.billing_orders where bill_no = 3), 'bill outlives the account';
end $$;

rollback;
\echo 'All panel checks passed'
