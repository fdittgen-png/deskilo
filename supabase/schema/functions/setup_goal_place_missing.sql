-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_goal_place_missing(p_workspace_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rules jsonb;
  v_zone text;
  v_today date;
  v_day date;
  v_open boolean := false;
  v_free boolean := false;
  v_start int;
  v_half int;
  v_end int;
  v_from timestamptz;
  v_to timestamptz;
  t record;
begin
  if not exists (select 1 from public.seats s where s.workspace_id = p_workspace_id
                    and public.resource_kind_enabled(p_workspace_id, s.resource_kind))
     and not (public.level_booking_enabled(p_workspace_id)
              and (exists (select 1 from public.desks d where d.workspace_id = p_workspace_id and d.bookable_as_whole)
                   or exists (select 1 from public.offices o where o.workspace_id = p_workspace_id and o.bookable_as_whole)
                   or exists (select 1 from public.levels l where l.workspace_id = p_workspace_id and l.bookable_as_whole))) then
    return 'no_place';
  end if;
  select w.booking_rules, coalesce(nullif(w.timezone, ''), 'UTC') into v_rules, v_zone
    from public.workspaces w where w.id = p_workspace_id;
  v_start := coalesce((v_rules ->> 'work_start_minutes')::int, 480);
  v_half := coalesce((v_rules ->> 'half_boundary_minutes')::int, 720);
  v_end := coalesce((v_rules ->> 'work_end_minutes')::int, 1020);
  if not (v_start >= 0 and v_start < v_half and v_half < v_end and v_end <= 1440) then
    v_start := 480; v_half := 720; v_end := 1020;
  end if;
  v_today := (public.business_now(p_workspace_id) at time zone v_zone)::date;
  v_day := v_today;
  while not v_free and v_day <= v_today + coalesce((v_rules ->> 'advance_horizon_days')::int, 90) loop
    for t in
      with slots as (
        -- one seat stands for all with its slot: the rules read nothing else of it
        select null::int as slot, null::uuid as seat
        union all
        (select distinct on (s.slot_minutes) s.slot_minutes, s.id from public.seats s
          where s.workspace_id = p_workspace_id and s.slot_minutes is not null order by s.slot_minutes, s.id)
      ), sizes as (
        select x.slot, x.seat, g.grid,
               greatest(1, ceil(greatest(coalesce((v_rules ->> 'min_duration_minutes')::int, 30),
                 least(60, coalesce((v_rules ->> 'max_duration_minutes')::int, 1440)))::numeric / g.grid))::int * g.grid as size
          from slots x
         cross join lateral (select coalesce(x.slot, nullif(regexp_replace(coalesce(v_rules ->> 'granularity', ''), '\D+', '', 'g'), '')::int, 60) as grid) g
      )
      select z.slot, z.seat, m.from_minute, m.to_minute from sizes z
       cross join lateral (
         select v_start, v_end, 0 union all select v_start, v_half, 1 union all select v_half, v_end, 1
         union all select a, a + z.size, 2
           from generate_series(ceil(v_start::numeric / z.grid)::int * z.grid, v_end - z.size, z.size) a) m(from_minute, to_minute, rank)
       order by m.rank, z.slot nulls first, m.from_minute
    loop
      v_from := (v_day + make_interval(mins => t.from_minute)) at time zone v_zone;
      v_to := (v_day + make_interval(mins => t.to_minute)) at time zone v_zone;
      continue when v_to <= public.business_now(p_workspace_id);
      begin
        perform public.enforce_booking_rules(p_workspace_id, v_from, v_to, false, t.seat);
        v_open := true;
        v_free := public.setup_goal_place_free(p_workspace_id, t.slot, v_from, v_to);
      exception
        when sqlstate 'DKK02' or sqlstate 'DKK03' or sqlstate 'DKK04' or sqlstate 'DKK05' or sqlstate 'DKK06' or sqlstate 'DKK08'
          or sqlstate 'DKK09' or sqlstate 'DKK10' or sqlstate 'DKK11' or sqlstate 'DKK13' then null; -- not a time to book
        when sqlstate 'DKK01' then exit; -- closed that day, whatever the hour
      end;
      exit when v_free;
    end loop;
    v_day := v_day + 1;
  end loop;
  return case when not v_open then 'no_open_day' when not v_free then 'no_place'
              when public.feature_effective(p_workspace_id, 'moneyTab') and not public.setup_price_stored(p_workspace_id) then 'no_price' end;
end;
$function$
