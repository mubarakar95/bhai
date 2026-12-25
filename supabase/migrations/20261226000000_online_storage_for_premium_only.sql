-- Online storage is for owners with an active premium plan.
--
-- Free owners keep their records on the phone only. The server refuses new or changed
-- records from them, from any app version. What they saved online earlier is NOT deleted:
-- they can still read it (the app copies it to the phone once) and delete it.
--
-- Run this only after the app version that supports the free plan is in the stores:
-- older versions cannot keep records on the phone and would report every save as failed.

-- 1. Who has a plan. Mirrors SubscriptionPlanConfig.isFreeTier in the app.
create or replace function public.has_active_plan()
returns boolean
language sql
stable security definer
set search_path to 'public'
as $$
  select exists (
    select 1 from public.owners o
    where o.id = auth.uid()
      and lower(btrim(o.subscription_plan)) <> 'free'
      and (o.plan_expires_at > now()
           or (o.plan_expires_at is null
               and lower(btrim(o.subscription_plan)) not in ('trial', 'trial_60')))
  );
$$;
revoke all on function public.has_active_plan() from public, anon;
grant execute on function public.has_active_plan() to authenticated;

-- 2. No new or changed records without a plan. Restrictive policies are added on top of
--    the existing ownership policies; reading and deleting are not affected.
do $$
declare
  t text;
begin
  foreach t in array array['properties', 'rooms', 'persons', 'stays', 'payments'] loop
    execute format('drop policy if exists premium_insert on public.%I', t);
    execute format('drop policy if exists premium_update on public.%I', t);
    execute format(
      'create policy premium_insert on public.%I as restrictive for insert to authenticated
         with check ((select public.has_active_plan()))', t);
    execute format(
      'create policy premium_update on public.%I as restrictive for update to authenticated
         using (true) with check ((select public.has_active_plan()))', t);
  end loop;
end;
$$;

drop policy if exists premium_photo_insert on storage.objects;
create policy premium_photo_insert on storage.objects as restrictive for insert to authenticated
  with check (bucket_id not in ('aadhaar-photos', 'person-photos', 'avatars')
              or (select public.has_active_plan()));
drop policy if exists premium_photo_update on storage.objects;
create policy premium_photo_update on storage.objects as restrictive for update to authenticated
  using (true)
  with check (bucket_id not in ('aadhaar-photos', 'person-photos', 'avatars')
              or (select public.has_active_plan()));

-- 3. The records shared between owners (fraud warnings, a guest's stays elsewhere) are
--    premium. Owners without a plan only get their own guests and stays, and can still
--    take back a report they made (unblacklist_guest is unchanged).
--
--    A reported guest is only shown to an owner who types that guest's Aadhaar or mobile
--    number. Spaces and +91 make no difference. Even then the owner gets the warning (name, photo, reason,
--    who reported), not numbers, family or address that they did not already have.
create or replace function public.check_blacklist(p_aadhaar text default null::text, p_mobile text default null::text)
returns setof persons
language sql
stable security definer
set search_path to 'public'
as $function$
  select p.id, p.name,
         case when k.known or k.same_mobile then p.mobile_no else '' end,
         case when k.known or k.same_aadhaar then p.aadhaar_no else '' end,
         case when k.known then p.father_name else '' end,
         case when k.known then p.mother_name end,
         case when k.known then p.wife_name end,
         case when k.known then p.wife_mobile_no end,
         p.police_station_circle,
         case when p.created_by_owner_id = auth.uid() then p.aadhaar_card_photo end,
         p.person_photo,
         case when k.known then p.address else '' end,
         case when k.known then p.city else '' end,
         case when k.known then p.state else '' end,
         case when k.known then p.pincode else '' end,
         p.dob,
         p.is_blacklisted, p.blacklist_reason, p.blacklisted_by, p.blacklisted_at,
         p.created_by_owner_id, p.created_at
  from public.persons p
  cross join lateral (
    select p.created_by_owner_id = auth.uid()
           or exists (select 1 from public.stays s
                      where s.person_id = p.id and s.owner_id = auth.uid()) as known,
           coalesce(length(n.aadhaar) = 12
                    and regexp_replace(p.aadhaar_no, '\D', '', 'g') = n.aadhaar, false) as same_aadhaar,
           coalesce(length(n.mobile) = 10
                    and right(regexp_replace(p.mobile_no, '\D', '', 'g'), 10) = n.mobile, false) as same_mobile
    from (select regexp_replace(p_aadhaar, '\D', '', 'g') as aadhaar,
                 right(regexp_replace(p_mobile, '\D', '', 'g'), 10) as mobile) n
  ) k
  where auth.uid() is not null
    and (select public.has_active_plan())
    and p.is_blacklisted
    and (k.same_aadhaar or k.same_mobile)
  -- A mobile number can be shared or given to someone else, so the Aadhaar counts first.
  order by k.same_aadhaar desc, p.blacklisted_at desc nulls last
  limit 1;
$function$;

-- Used to give every owner the full list of reported guests. Current versions no longer
-- call it; for older ones it now holds only the owner's own guests.
create or replace function public.list_blacklisted()
returns setof persons
language sql
stable security definer
set search_path to 'public'
as $function$
  select p.id, p.name, p.mobile_no, p.aadhaar_no, p.father_name, p.mother_name, p.wife_name,
         p.wife_mobile_no, p.police_station_circle,
         null::text,
         p.person_photo, p.address, p.city, p.state, p.pincode, p.dob,
         p.is_blacklisted, p.blacklist_reason, p.blacklisted_by, p.blacklisted_at,
         p.created_by_owner_id, p.created_at
  from public.persons p
  where auth.uid() is not null
    and p.is_blacklisted
    and (p.created_by_owner_id = auth.uid()
         or exists (select 1 from public.stays s
                    where s.person_id = p.id and s.owner_id = auth.uid()))
  order by p.blacklisted_at desc nulls last
  limit 1000;
$function$;

create or replace function public.lookup_person(p_aadhaar text)
returns setof persons
language sql
stable security definer
set search_path to 'public'
as $function$
  select p.id, p.name, p.mobile_no, p.aadhaar_no, p.father_name, p.mother_name, p.wife_name,
         p.wife_mobile_no, p.police_station_circle,
         case when p.created_by_owner_id = auth.uid() then p.aadhaar_card_photo end,
         p.person_photo, p.address, p.city, p.state, p.pincode, p.dob,
         p.is_blacklisted, p.blacklist_reason, p.blacklisted_by, p.blacklisted_at,
         p.created_by_owner_id, p.created_at
  from public.persons p
  where auth.uid() is not null
    and (p.created_by_owner_id = auth.uid() or (select public.has_active_plan()))
    and nullif(btrim(p_aadhaar), '') is not null
    and p.aadhaar_no = btrim(p_aadhaar)
  order by (p.created_by_owner_id = auth.uid()) desc nulls last,
           p.is_blacklisted desc, p.created_at desc
  limit 1;
$function$;

create or replace function public.get_active_stay_for_person(p_person_id uuid)
returns table(stay_id uuid, person_id uuid, check_in_date timestamp with time zone, check_out_date timestamp with time zone, status text, property_type text, property_name text, property_city text, room_number text)
language sql
stable security definer
set search_path to 'public'
as $function$
  select s.id, s.person_id, s.check_in_date, s.check_out_date, s.status,
         coalesce(p.property_type, 'PG'), coalesce(p.name, 'Property'),
         coalesce(p.city, 'City'), coalesce(r.room_number, 'N/A')
  from public.stays s
  left join public.properties p on p.id = s.property_id
  left join public.rooms r on r.id = s.room_id
  where auth.uid() is not null
    and (s.owner_id = auth.uid() or (select public.has_active_plan()))
    and s.person_id = p_person_id and s.status = 'active'
  order by s.check_in_date desc
  limit 1;
$function$;

create or replace function public.get_guest_stay_history(p_person_id uuid)
returns table(stay_id uuid, person_id uuid, check_in_date timestamp with time zone, check_out_date timestamp with time zone, status text, property_type text, property_name text, property_city text, room_number text)
language sql
stable security definer
set search_path to 'public'
as $function$
  select s.id, s.person_id, s.check_in_date, s.check_out_date, s.status,
         coalesce(p.property_type, 'PG'), coalesce(p.name, 'Property'),
         coalesce(p.city, 'City'), coalesce(r.room_number, 'N/A')
  from public.stays s
  left join public.properties p on p.id = s.property_id
  left join public.rooms r on r.id = s.room_id
  where auth.uid() is not null
    and (s.owner_id = auth.uid() or (select public.has_active_plan()))
    and s.person_id = p_person_id
  order by s.check_in_date desc;
$function$;

-- Reporting a guest: same rules as before, plus an active plan. reports_log has no insert
-- policy, so blacklist_guest is the only way in.
create or replace function public.require_plan_for_report()
returns trigger
language plpgsql
set search_path to 'public'
as $$
begin
  if auth.uid() is not null and not public.has_active_plan() then
    raise exception 'Reporting a guest needs a premium plan';
  end if;
  return new;
end;
$$;
drop trigger if exists require_plan_for_report on public.reports_log;
create trigger require_plan_for_report before insert on public.reports_log
  for each row execute function public.require_plan_for_report();
