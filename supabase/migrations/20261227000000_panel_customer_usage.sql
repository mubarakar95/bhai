-- The Usage page of the payments panel (admin/): how much each owner uses the app, so the
-- person who runs it can see who has stopped. Counts and dates only, no guest details.
--
-- "opened" comes from the sign-in service, which hears from the app whenever it is used with
-- internet. It keeps working for free owners, whose records stay on their phone and are
-- missing from every other number here.
create or replace function public.admin_usage_data()
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $$
begin
  if not public.is_panel_admin() then
    raise exception 'This account cannot use the panel' using errcode = '42501';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', o.id,
      'opened', (
        select greatest(u.last_sign_in_at,
                        max(greatest(s.created_at, s.updated_at, s.refreshed_at at time zone 'UTC')))
          from auth.users u left join auth.sessions s on s.user_id = u.id
         where u.id = o.id group by u.last_sign_in_at),
      -- A few old records carry a date in the future; those say nothing about use.
      'last_record', (
        select max(x.created_at) from (
          select created_at from public.properties where owner_id = o.id
          union all
          select r.created_at from public.rooms r
            join public.properties p on p.id = r.property_id where p.owner_id = o.id
          union all
          select created_at from public.persons where created_by_owner_id = o.id
          union all
          select created_at from public.stays where owner_id = o.id
          union all
          select created_at from public.payments where owner_id = o.id
        ) x where x.created_at <= now()),
      'guests', (select count(distinct person_id) from public.stays where owner_id = o.id),
      'payments', (select count(*) from public.payments where owner_id = o.id),
      'properties', coalesce((
        select jsonb_agg(jsonb_build_object(
          'name', p.name, 'city', p.city, 'rooms', r.rooms, 'beds', r.beds,
          'rooms_used', s.rooms_used, 'staying', s.staying) order by s.staying desc, p.name)
        from public.properties p
        cross join lateral (
          select count(*) as rooms, coalesce(sum(capacity), 0) as beds
            from public.rooms where property_id = p.id) r
        cross join lateral (
          select count(distinct room_id) as rooms_used, count(*) as staying
            from public.stays where property_id = p.id and status = 'active') s
        where p.owner_id = o.id), '[]'::jsonb),
      -- The last 6 calendar months in India, oldest first, with zeros for quiet months.
      'months', (
        select jsonb_agg(jsonb_build_object(
          'month', to_char(m.start, 'YYYY-MM'),
          'guests', (select count(*) from public.stays s where s.owner_id = o.id and s.created_at <= now()
                       and date_trunc('month', s.created_at at time zone 'Asia/Kolkata') = m.start),
          'payments', (select count(*) from public.payments y where y.owner_id = o.id and y.created_at <= now()
                         and date_trunc('month', y.created_at at time zone 'Asia/Kolkata') = m.start)
        ) order by m.start)
        from (select date_trunc('month', now() at time zone 'Asia/Kolkata') - make_interval(months => n) as start
                from generate_series(0, 5) n) m)
    )) from public.owners o), '[]'::jsonb);
end;
$$;
revoke all on function public.admin_usage_data() from public, anon;
grant execute on function public.admin_usage_data() to authenticated;
