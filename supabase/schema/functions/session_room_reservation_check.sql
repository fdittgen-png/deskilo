-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_reservation_check(p_workspace_id uuid, p_room_id uuid, p_purpose text, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_occupied tstzrange, p_any boolean)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rules jsonb;
  v_zone text;
  v_from timestamp;
  v_until timestamp;
  v_day timestamp;
  v_minutes numeric;
begin
  -- a manager may still block a room that is under way
  if (case when p_any then p_ends_at else p_starts_at end) <= public.business_now(p_workspace_id) then
    perform public.refuse('DKO17', '{"reason": "past"}'::jsonb, 'this time has passed');
  end if;
  if p_any then
    return false;
  end if;
  v_rules := public.session_room_reserve_rules(p_workspace_id, p_room_id);
  if p_purpose = 'own_work' then
    if not (v_rules ->> 'own_work')::boolean then
      perform public.refuse('DKO17', '{"reason": "own_work_closed"}'::jsonb, 'this room is not open to own work');
    end if;
    -- on the business's clock, so the hours mean the same on the days the clocks change
    select w.timezone into v_zone from public.workspaces w where w.id = p_workspace_id;
    v_from := lower(p_occupied) at time zone v_zone;
    v_until := upper(p_occupied) at time zone v_zone;
    v_day := date_trunc('day', v_from);
    if v_from < v_day + make_interval(mins => (v_rules ->> 'from_minute')::int)
       or v_until > v_day + make_interval(mins => (v_rules ->> 'until_minute')::int) then
      perform public.refuse('DKO17', jsonb_build_object('reason', 'hours',
        'from', lpad(((v_rules ->> 'from_minute')::int / 60)::text, 2, '0') || ':' || lpad(((v_rules ->> 'from_minute')::int % 60)::text, 2, '0'),
        'until', lpad(((v_rules ->> 'until_minute')::int / 60)::text, 2, '0') || ':' || lpad(((v_rules ->> 'until_minute')::int % 60)::text, 2, '0')),
        'this room is reserved for own work between its times only');
    end if;
  end if;
  if p_starts_at < public.business_now(p_workspace_id) + make_interval(mins => (v_rules ->> 'notice_minutes')::int) then
    perform public.refuse('DKO17', jsonb_build_object('reason', 'too_late', 'minutes', (v_rules ->> 'notice_minutes')::int),
      'this room is reserved earlier');
  end if;
  if p_starts_at > public.business_now(p_workspace_id) + make_interval(days => (v_rules ->> 'ahead_days')::int) then
    perform public.refuse('DKO17', jsonb_build_object('reason', 'too_early', 'days', (v_rules ->> 'ahead_days')::int),
      'this room is not reserved that far ahead');
  end if;
  -- the time that passes, not the difference of two wall times
  v_minutes := extract(epoch from p_ends_at - p_starts_at) / 60;
  if v_minutes < (v_rules ->> 'min_minutes')::int then
    perform public.refuse('DKO17', jsonb_build_object('reason', 'too_short', 'minutes', (v_rules ->> 'min_minutes')::int),
      'this room is reserved for longer');
  end if;
  v_minutes := extract(epoch from upper(p_occupied) - lower(p_occupied)) / 60;
  if v_minutes > (v_rules ->> 'max_minutes')::int then
    perform public.refuse('DKO17', jsonb_build_object('reason', 'too_long', 'minutes', (v_rules ->> 'max_minutes')::int),
      'this room is reserved for a shorter time');
  end if;
  return v_rules ->> 'approval' = 'always' or (v_rules ->> 'approval' = 'own_work' and p_purpose = 'own_work');
end;
$function$
