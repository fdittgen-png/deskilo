-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_clock_moment(p_clock workspace_clocks, p_real timestamp with time zone)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_gone interval := greatest(p_real - p_clock.moved_at, make_interval());
  v_zone text;
  v_slow_from timestamptz;
begin
  if p_clock.chosen_at is null then return p_real; end if;
  -- Standing still it goes on a thousand times slower, inside its minute: what is made later is younger, and "the latest" stays one.
  if not (p_clock.runs and p_clock.arrived) then
    return p_clock.stands_at + least(v_gone / 1000, make_interval(secs => 59.999));
  end if;
  v_zone := public.workspace_zone(p_clock.workspace_id);
  v_slow_from := (((p_clock.stands_at at time zone v_zone)::date + 1)::timestamp at time zone v_zone) - make_interval(mins => 1);
  if p_clock.stands_at + v_gone <= v_slow_from then return p_clock.stands_at + v_gone; end if;
  -- Midnight is passed by the run of the new day only; until then the last minute goes on slowly.
  return v_slow_from + least((p_clock.stands_at + v_gone - v_slow_from) / 1000, make_interval(secs => 59.999));
end
$function$
