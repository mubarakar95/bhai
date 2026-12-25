-- Checks the panel's usage numbers. Run against a throwaway database built from
-- supabase/migrations, never the live one:
--   psql -v ON_ERROR_STOP=1 -f supabase/tests/panel_customer_usage_test.sql
begin;

insert into auth.users (id, email, raw_user_meta_data, last_sign_in_at) values
  ('00000000-0000-0000-0000-00000000000a', 'admin@example.com', '{"full_name":"Admin","mobile_no":"9000000001"}', null),
  ('00000000-0000-0000-0000-00000000000b', 'busy@example.com',  '{"full_name":"Busy owner","mobile_no":"9000000002"}', now() - interval '40 days'),
  ('00000000-0000-0000-0000-00000000000c', 'other@example.com', '{"full_name":"Other owner","mobile_no":"9000000003"}', now() - interval '50 days');
insert into public.panel_admins (user_id) values ('00000000-0000-0000-0000-00000000000a');
-- Signed in 40 days ago, and the app was still used 2 days ago.
insert into auth.sessions (id, user_id, created_at, updated_at, refreshed_at) values
  (gen_random_uuid(), '00000000-0000-0000-0000-00000000000b', now() - interval '40 days', now() - interval '2 days',
   (now() - interval '2 days') at time zone 'UTC');

insert into public.properties (id, owner_id, name, property_type, address, city, state, pincode, contact_no, created_at) values
  ('20000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000b', 'Main house', 'PG', 'a', 'Kochi', 'Kerala', '682001', '9', now() - interval '1 year'),
  ('20000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-00000000000c', 'Elsewhere', 'PG', 'a', 'Kochi', 'Kerala', '682001', '9', now() - interval '1 year');
insert into public.rooms (id, property_id, room_number, capacity, rental_type, created_at) values
  ('30000000-0000-0000-0000-000000000001', '20000000-0000-0000-0000-000000000001', '1', 4, 'monthly', now() - interval '1 year'),
  ('30000000-0000-0000-0000-000000000002', '20000000-0000-0000-0000-000000000001', '2', 3, 'monthly', now() - interval '1 year');
insert into public.persons (id, name, mobile_no, aadhaar_no, father_name,
                            police_station_circle, person_photo, dob, address, city, state, pincode,
                            created_by_owner_id, created_at)
select ('40000000-0000-0000-0000-00000000000' || n)::uuid, 'Guest ' || n, '900000001' || n, '99999999000' || n,
       'Father', 'a', 'a', '1990-01-01', 'a', 'Kochi', 'Kerala', '682001',
       '00000000-0000-0000-0000-00000000000b', now() - interval '1 year' from generate_series(1, 3) n;
-- Two people in room 1, one who left and came back, and one record dated in the future.
insert into public.stays (person_id, room_id, property_id, owner_id, rental_type_used, agreed_rate,
                          check_in_date, status, created_at)
select ('40000000-0000-0000-0000-00000000000' || v.person)::uuid, '30000000-0000-0000-0000-000000000001',
       '20000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000b', 'monthly', 0, now(), v.status, v.at
from (values (1, 'checked_out', now() - interval '1 year'), (1, 'active', now()), (2, 'active', now()),
             (3, 'checked_out', now() + interval '1 year')) v(person, status, at);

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

set local role authenticated;
select pg_temp.act_as('00000000-0000-0000-0000-00000000000b');
do $$ begin
  assert pg_temp.refused('select public.admin_usage_data()'), 'owner read the usage numbers';
end $$;
set local role anon;
select pg_temp.act_as('');
do $$ begin
  assert pg_temp.refused('select public.admin_usage_data()'), 'anon read the usage numbers';
end $$;

set local role authenticated;
select pg_temp.act_as('00000000-0000-0000-0000-00000000000a');
do $$
declare
  d jsonb := public.admin_usage_data();
  busy jsonb;
  other jsonb;
  never jsonb;
begin
  select x into busy from jsonb_array_elements(d) x where x->>'id' like '%b';
  select x into other from jsonb_array_elements(d) x where x->>'id' like '%c';
  select x into never from jsonb_array_elements(d) x where x->>'id' like '%a';

  assert (busy->>'opened')::timestamptz = now() - interval '2 days', 'last use, not the sign-in date';
  assert (busy->>'last_record')::timestamptz = now(), 'last record ignores future dates';
  assert (busy->>'guests')::int = 3, 'a guest who came back counts once';
  assert busy->'properties'->0 @> '{"rooms": 2, "beds": 7, "rooms_used": 1, "staying": 2}', 'rooms and people staying';
  assert jsonb_array_length(busy->'months') = 6, 'six months';
  assert (busy->'months'->5->>'guests')::int = 2, 'this month is last';
  assert busy->'months'->5->>'month' = to_char(now() at time zone 'Asia/Kolkata', 'YYYY-MM'), 'Indian month';

  assert (other->>'opened')::timestamptz = now() - interval '50 days', 'signed out: falls back to the sign-in date';
  assert other->'properties'->0 @> '{"rooms": 0, "beds": 0, "staying": 0}', 'an empty property, and nobody else''s guests';
  assert never->'opened' = 'null' and never->'last_record' = 'null' and never->'properties' = '[]', 'never used';
end $$;

rollback;
\echo 'All usage checks passed'
