-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_booking_rule(p_workspace_id uuid, p_key text, p_value jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_rules jsonb;
begin
  if auth.uid() is null
     or not public.has_permission(p_workspace_id, 'workspaceSettings') then
    raise exception 'only workspace settings managers may change the booking rules' using errcode = 'DKN01';
  end if;
  -- The key space is the client's, not free text: a typo must not
  -- silently add a rule nothing reads.
  if p_key in ('allow_past_bookings', 'admin_check_out', 'legend_profile', 'outside_hours_mode', 'simultaneous_reservations',
               'advance_horizon_days', 'max_series_days', 'min_duration_minutes', 'max_duration_minutes') then
    perform public.require_feature(p_workspace_id, 'bookingPolicies');
  elsif p_key in ('work_start_minutes', 'half_boundary_minutes', 'work_end_minutes', 'half_day_hours', 'full_day_hours') then
    perform public.require_feature(p_workspace_id, 'workingHours');
  end if;
  if p_key !~ '^[a-z][a-z0-9_]{0,63}$' then
    raise exception 'unknown booking rule %', p_key;
  end if;
  update public.workspaces
     set booking_rules = jsonb_set(
           coalesce(booking_rules, '{}'::jsonb), array[p_key], p_value, true)
   where id = p_workspace_id
  returning booking_rules into v_rules;
  if v_rules is null then raise exception 'unknown workspace'; end if;
  return v_rules;
end $function$
