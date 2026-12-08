-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.price_units_in(p_unit text, p_from timestamp with time zone, p_to timestamp with time zone, p_tz text, p_rules jsonb)
 RETURNS integer
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_bound int := coalesce((p_rules->>'half_boundary_minutes')::int, 720);
  v_half numeric := greatest(1, coalesce((p_rules->>'half_day_hours')::int, 4)) * 60.0;
  v_s timestamp;
  v_e timestamp;
  v_m int;
begin
  if not public.price_unit_known(p_unit) or p_from is null or p_to is null then return null; end if;
  if p_to <= p_from then return 0; end if;
  if p_to - p_from > make_interval(days => 3660) then return null; end if;
  if v_bound <= 0 or v_bound >= 1440 then v_bound := 720; end if;
  if p_unit in ('hour', 'half_day', 'day') then
    return public.room_use_units(p_unit, p_from, p_to, p_tz, v_bound, p_rules->>'granularity', v_half);
  elsif p_unit = 'week' then
    return ceil(public.room_use_units('day', p_from, p_to, p_tz, v_bound, null, v_half) / 7.0)::int;
  elsif p_unit in ('month', 'year') then
    v_s := p_from at time zone p_tz;
    v_e := p_to at time zone p_tz;
    v_m := (extract(year from v_e)::int - extract(year from v_s)::int) * 12
           + extract(month from v_e)::int - extract(month from v_s)::int;
    if v_s + make_interval(months => v_m) < v_e then v_m := v_m + 1; end if;
    v_m := greatest(1, v_m);
    return case p_unit when 'month' then v_m else ceil(v_m / 12.0)::int end;
  end if;
  return 1; -- flat, session
end;
$function$

CREATE OR REPLACE FUNCTION public.price_units_in(p_unit text, p_from timestamp with time zone, p_to timestamp with time zone, p_workspace_id uuid)
 RETURNS integer
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select public.price_units_in(p_unit, p_from, p_to, w.timezone, coalesce(w.booking_rules, '{}'::jsonb))
    from public.workspaces w where w.id = p_workspace_id
$function$
