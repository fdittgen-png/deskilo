-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.canonical_walkup_start(p_workspace_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  rules jsonb; tz text; gran text;
  ws_start int; ws_bound int; ws_end int;
  local_start timestamp; local_end timestamp; d date;
  ts_start timestamp; ts_bound timestamp; ts_end timestamp;
begin
  select booking_rules, timezone into rules, tz
    from public.workspaces where id = p_workspace_id;
  gran := rules->>'granularity';
  if gran not in ('half_day', 'full_day') then return null; end if;

  ws_start := coalesce((rules->>'work_start_minutes')::int, 480);
  ws_bound := coalesce((rules->>'half_boundary_minutes')::int, 720);
  ws_end := coalesce((rules->>'work_end_minutes')::int, 1020);
  if not (ws_start >= 0 and ws_start < ws_bound
          and ws_bound < ws_end and ws_end <= 1440) then
    ws_start := 480; ws_bound := 720; ws_end := 1020;
  end if;
  local_start := p_starts_at at time zone tz;
  local_end := p_ends_at at time zone tz;
  d := local_start::date;
  ts_start := d::timestamp + make_interval(mins => ws_start);
  ts_bound := d::timestamp + make_interval(mins => ws_bound);
  ts_end := d::timestamp + make_interval(mins => ws_end);

  if gran = 'half_day' then
    if local_end = ts_bound then
      return ts_start at time zone tz;                 -- morning slot
    elsif local_end = ts_end then
      if local_start >= ts_bound then
        return ts_bound at time zone tz;               -- afternoon slot
      end if;
      return ts_start at time zone tz;                 -- full day
    end if;
  elsif local_end = ts_end then
    return ts_start at time zone tz;                   -- full day
  end if;
  return null;  -- overtime or an odd window: keep the caller's shape.
end;
$function$
