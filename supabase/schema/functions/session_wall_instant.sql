-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_wall_instant(p_day date, p_time time without time zone, p_zone text, p_policy text, OUT instant timestamp with time zone, OUT note text)
 RETURNS record
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare
  v_local timestamp := p_day + p_time;
  v_guess timestamptz := v_local at time zone 'UTC';
  v_before interval := ((v_guess - make_interval(days => 1)) at time zone p_zone) - ((v_guess - make_interval(days => 1)) at time zone 'UTC');
  v_after interval := ((v_guess + make_interval(days => 1)) at time zone p_zone) - ((v_guess + make_interval(days => 1)) at time zone 'UTC');
  v_a timestamptz := (v_local - v_before) at time zone 'UTC';
  v_b timestamptz := (v_local - v_after) at time zone 'UTC';
  v_a_holds boolean := (v_a at time zone p_zone) = v_local;
  v_b_holds boolean := (v_b at time zone p_zone) = v_local;
begin
  if v_before = v_after or (v_a_holds and not v_b_holds) then
    instant := v_a;
  elsif v_b_holds and not v_a_holds then
    instant := v_b;
  elsif v_a_holds and v_b_holds then
    -- the wall time happens twice
    note := 'fold';
    instant := case when p_policy = 'earlier' then v_a else v_b end;
  else
    -- the wall time does not happen
    note := 'gap';
    instant := case when p_policy = 'earlier' then v_a else v_b end;
  end if;
  if note is null and not ((instant at time zone p_zone) = v_local) then
    instant := v_local at time zone p_zone;
  end if;
end;
$function$
