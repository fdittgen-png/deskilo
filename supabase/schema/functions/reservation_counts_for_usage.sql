-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reservation_counts_for_usage(r reservations, rules jsonb, tz text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_mode text;
  ws_start int; ws_bound int; ws_end int;
  local_start timestamp; local_end timestamp;
  d date;
begin
  if r.rented then return false; end if;
  v_mode := coalesce(rules->>'outside_hours_mode', 'charged');
  ws_start := coalesce((rules->>'work_start_minutes')::int, 480);
  ws_bound := coalesce((rules->>'half_boundary_minutes')::int, 720);
  ws_end := coalesce((rules->>'work_end_minutes')::int, 1020);
  if not (ws_start >= 0 and ws_start < ws_bound
          and ws_bound < ws_end and ws_end <= 1440) then
    ws_start := 480; ws_bound := 720; ws_end := 1020;
  end if;
  local_start := r.starts_at at time zone tz;
  local_end := r.ends_at at time zone tz;
  if not public.window_outside_working_hours(
           local_start, local_end, ws_start, ws_end) then
    return true; -- regular booking: always counts
  end if;
  if v_mode = 'free' then
    return false; -- pure presence info, never counted
  end if;
  -- 'charged' (and any unknown value, like the absent default): the
  -- outside-only booking rides free only next to a regular reservation
  -- of the same member on the same workspace-local day.
  d := local_start::date;
  return not exists (
    select 1 from public.reservations r2
    where r2.member_id = r.member_id
      and r2.id is distinct from r.id
      and not r2.rented
      and r2.status in ('reserved','checked_in','completed')
      and (r2.starts_at at time zone tz)
            < d::timestamp + make_interval(mins => ws_end)
      and (r2.ends_at at time zone tz)
            > d::timestamp + make_interval(mins => ws_start)
  );
end;
$function$
