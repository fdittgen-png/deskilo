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
  v_since := coalesce(v_since, public.business_now(p_workspace_id));
  select c.covered, c.open_time into v_covered, v_open from public.kpi_capacity_open(p_workspace_id, p_from, p_to) c;
  select count(*)::int,
         coalesce(sum(public.kpi_multirange_hours(m.open_time)), 0),
         coalesce(sum(public.kpi_multirange_hours(m.offered)), 0),
         coalesce(sum(public.kpi_multirange_hours(m.reserved * m.offered)), 0),
         coalesce(sum(public.kpi_multirange_hours(m.reserved - m.offered)), 0),
         coalesce(sum(m.raw_hours - public.kpi_multirange_hours(m.reserved)), 0)
    into v_seats, v_physical, v_offered, v_reserved, v_outside, v_overlap
    from public.kpi_capacity_seats(p_workspace_id, p_from, p_to, p_level_id, v_covered, v_open) m;
  select count(*)::int, count(*) * public.kpi_multirange_hours(v_open), coalesce(sum(public.kpi_multirange_hours(rm.used)), 0)
    into v_rooms, v_room_offered, v_room_reserved
    from public.kpi_capacity_rooms(p_workspace_id, p_level_id, v_open) rm;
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
  if v_rooms > 0 and p_from < public.business_now(p_workspace_id) then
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
    'computed_at', public.business_now(p_workspace_id))
    || public.kpi_resource_counts(p_workspace_id, p_from, p_to, p_level_id);
end
$function$
