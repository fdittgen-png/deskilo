-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_seat_capacity(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_level_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tz text; v_since timestamptz; v_covered tstzmultirange; v_open tstzmultirange;
  v_seats int; v_physical numeric; v_offered numeric; v_reserved numeric;
  v_outside numeric; v_overlap numeric; v_unattributed int;
  v_rooms int; v_room_offered numeric; v_room_reserved numeric;
  v_quality text[] := '{}'; v_reasons text[] := '{}';
begin
  if p_from is null or p_to is null or p_to <= p_from
     or p_to - p_from > make_interval(days => (public.setting_value(null, 'kpi.capacity_range_days') #>> '{}')::int) then
    raise exception 'the KPI period must be [from, to) with from < to, at most % days', (public.setting_value(null, 'kpi.capacity_range_days') #>> '{}')::int
      using errcode = '22023';
  end if;
  if not public.kpi_readable(p_workspace_id, 'capacity.seat_utilisation') then
    raise exception 'not allowed to read the capacity figures of this workspace'
      using errcode = '42501';
  end if;
  if not public.feature_effective(p_workspace_id, 'capacityKpi') then
    raise exception 'the capacity KPI is not enabled for this workspace'
      using errcode = '42501';
  end if;
  if p_level_id is not null and ((not exists (
       select 1 from public.levels l
        where l.id = p_level_id and l.workspace_id = p_workspace_id)
     and not exists (
       select 1 from public.seat_history h
        where h.level_id = p_level_id and h.workspace_id = p_workspace_id))
     -- #4144 -- a level the caller may not see is an unknown level
     or (exists (select 1 from public.levels l
                    where l.id = p_level_id and l.workspace_id = p_workspace_id)
         and not public.level_visible(p_level_id))) then
    raise exception 'unknown level for this workspace' using errcode = '22023';
  end if;
  select w.timezone into v_tz from public.workspaces w where w.id = p_workspace_id;
  select a.since into v_since from public.analytics_history a
   where a.workspace_id = p_workspace_id;
  v_since := coalesce(v_since, now());
  v_covered := case when greatest(p_from, v_since) < p_to
                    then tstzmultirange(tstzrange(greatest(p_from, v_since), p_to, '[)'))
                    else '{}'::tstzmultirange end;
  select coalesce(range_agg(tstzrange(
           (g.d + make_interval(mins => h.work_start_minutes)) at time zone v_tz,
           (g.d + make_interval(mins => h.work_end_minutes)) at time zone v_tz, '[)')
           * h.valid), '{}'::tstzmultirange) * v_covered
    into v_open
    from generate_series((p_from at time zone v_tz)::date::timestamp,
                         (p_to at time zone v_tz)::date::timestamp,
                         interval '1 day') g(d)
    join public.opening_hours_history h
      on h.workspace_id = p_workspace_id
     and h.valid && tstzrange(p_from, p_to, '[)')
   where h.work_end_minutes > h.work_start_minutes
     and extract(isodow from g.d)::int = any (h.open_weekdays)
     and not exists (select 1 from public.closure_days c
                      where c.workspace_id = p_workspace_id
                        and c.day = g.d::date);
  with scope as (
    select h.seat_id, h.desk_id, h.office_id, h.level_id,
           tstzmultirange(h.valid) * v_covered as held,
           case when h.blocked_from is null then '{}'::tstzmultirange
                else tstzmultirange(tstzrange(h.blocked_from, h.blocked_to, '[)'))
           end as blocked
      from public.seat_history h
     where h.workspace_id = p_workspace_id
       and h.valid && tstzrange(p_from, p_to, '[)')
       and (p_level_id is null or h.level_id = p_level_id)
  ), targets as (
    select r.starts_at, r.ends_at,
           case when t.reservation_id is null then r.seat_id else t.seat_id end as seat_id,
           case when t.reservation_id is null then r.desk_id else t.desk_id end as desk_id,
           case when t.reservation_id is null then r.office_id else t.office_id end as office_id,
           case when t.reservation_id is null then r.level_id else t.level_id end as level_id
      from public.reservations r
      left join lateral (
        select x.reservation_id, x.seat_id, x.desk_id, x.office_id, x.level_id
          from public.reservation_target_history x
         where x.reservation_id = r.id
         order by x.recorded_at desc, x.id desc limit 1) t on true
     where r.workspace_id = p_workspace_id
       and r.status in ('reserved', 'checked_in', 'completed')
       and r.starts_at < p_to and r.ends_at > p_from
  ), bound as (
    select sc.seat_id,
           tstzmultirange(tstzrange(tg.starts_at, tg.ends_at, '[)')) * sc.held as rng
      from targets tg
      join scope sc on tg.seat_id = sc.seat_id
    union all
    select sc.seat_id,
           tstzmultirange(tstzrange(tg.starts_at, tg.ends_at, '[)')) * sc.held
      from targets tg
      join scope sc on tg.desk_id = sc.desk_id
     where not coalesce(tg.seat_id = sc.seat_id, false)
    union all
    select sc.seat_id,
           tstzmultirange(tstzrange(tg.starts_at, tg.ends_at, '[)')) * sc.held
      from targets tg
      join scope sc on tg.office_id = sc.office_id
     where not coalesce(tg.seat_id = sc.seat_id, false)
       and not coalesce(tg.desk_id = sc.desk_id, false)
    union all
    select sc.seat_id,
           tstzmultirange(tstzrange(tg.starts_at, tg.ends_at, '[)')) * sc.held
      from targets tg
      join scope sc on tg.level_id = sc.level_id
     where not coalesce(tg.seat_id = sc.seat_id, false)
       and not coalesce(tg.desk_id = sc.desk_id, false)
       and not coalesce(tg.office_id = sc.office_id, false)
  ), per_seat as (
    select sc.seat_id,
           range_agg(v_open * sc.held) as open_time,
           range_agg((v_open * sc.held) - sc.blocked) as offered
      from scope sc
     group by sc.seat_id
  ), bound_seat as (
    select b.seat_id, range_agg(b.rng) as reserved,
           sum(public.kpi_multirange_hours(b.rng)) as raw_hours
      from bound b
     group by b.seat_id
  ), measured as (
    select p.seat_id, p.open_time, p.offered,
           coalesce(bs.reserved, '{}'::tstzmultirange) as reserved,
           coalesce(bs.raw_hours, 0) as raw_hours
      from per_seat p
      left join bound_seat bs on bs.seat_id = p.seat_id
  )
  select count(*)::int,
         coalesce(sum(public.kpi_multirange_hours(m.open_time)), 0),
         coalesce(sum(public.kpi_multirange_hours(m.offered)), 0),
         coalesce(sum(public.kpi_multirange_hours(m.reserved * m.offered)), 0),
         coalesce(sum(public.kpi_multirange_hours(m.reserved - m.offered)), 0),
         coalesce(sum(m.raw_hours - public.kpi_multirange_hours(m.reserved)), 0)
    into v_seats, v_physical, v_offered, v_reserved, v_outside, v_overlap
    from measured m;
  with rooms as (
    select o.id, o.level_id
      from public.offices o
     where o.workspace_id = p_workspace_id
       and (p_level_id is null or o.level_id = p_level_id)
       and not exists (select 1 from public.desks d
                         join public.seats s on s.desk_id = d.id
                        where d.office_id = o.id)
  )
  select count(*)::int,
         count(*) * public.kpi_multirange_hours(v_open),
         coalesce(sum(public.kpi_multirange_hours(
           coalesce((select range_agg(tstzrange(r.starts_at, r.ends_at, '[)'))
                       from public.reservations r
                      where r.workspace_id = p_workspace_id
                        and (r.office_id = rm.id or r.level_id = rm.level_id)
                        and r.status in ('reserved', 'checked_in', 'completed')),
                    '{}'::tstzmultirange) * v_open)), 0)
    into v_rooms, v_room_offered, v_room_reserved
    from rooms rm;
  select count(*)::int into v_unattributed
    from public.reservations r
   where r.workspace_id = p_workspace_id and p_level_id is null
     and r.status in ('reserved', 'checked_in', 'completed')
     and r.starts_at < p_to and r.ends_at > p_from
     and num_nonnulls(r.seat_id, r.desk_id, r.office_id, r.level_id) = 0
     and not exists (select 1 from public.reservation_target_history x
                      where x.reservation_id = r.id);
  if v_covered = '{}'::tstzmultirange then
    v_quality := v_quality || 'not_recorded'::text;
    v_reasons := v_reasons || 'history_not_recorded_before'::text;
  elsif v_offered = 0 then
    v_quality := v_quality || 'not_applicable'::text;
    v_reasons := v_reasons || 'no_offered_capacity'::text;
  elsif v_reserved = 0 then
    v_quality := v_quality || 'known_zero'::text;
  end if;
  if p_from < v_since and v_covered <> '{}'::tstzmultirange then
    v_quality := v_quality || 'partial'::text;
    v_reasons := v_reasons || 'history_not_recorded_before'::text;
  end if;
  if v_unattributed > 0 then
    if not ('partial' = any (v_quality)) then
      v_quality := v_quality || 'partial'::text;
    end if;
    v_reasons := v_reasons || 'unattributed_reservations'::text;
  end if;
  if v_outside > 0 then
    v_reasons := v_reasons || 'reserved_outside_offered_hours'::text;
  end if;
  if v_overlap > 0 then
    v_reasons := v_reasons || 'overlapping_reservations'::text;
  end if;
  if v_rooms > 0 and p_from < now() then
    v_reasons := v_reasons || 'rooms_current_structure'::text;
  end if;
  return jsonb_build_object(
    'kpi', 'capacity.seat_utilisation', 'version', 1,
    'from', p_from, 'to', p_to, 'timezone', v_tz, 'level_id', p_level_id,
    'history_since', v_since,
    'seats', v_seats,
    'physical_seat_hours', round(v_physical, 2),
    'offered_seat_hours', round(v_offered, 2),
    'reserved_seat_hours', round(v_reserved, 2),
    'reserved_outside_offered_seat_hours', round(v_outside, 2),
    'overlapping_seat_hours', round(v_overlap, 2),
    'rooms_without_seats', v_rooms,
    'offered_room_hours', round(v_room_offered, 2),
    'reserved_room_hours', round(v_room_reserved, 2),
    'unattributed_reservations', v_unattributed,
    'quality', to_jsonb(v_quality),
    'reasons', to_jsonb(v_reasons),
    'computed_at', now())
    || public.kpi_resource_counts(p_workspace_id, p_from, p_to, p_level_id);
end
$function$
