-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reset_work_hours(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rules jsonb;
begin
  if auth.uid() is null
     or not public.has_permission(p_workspace_id, 'workspaceSettings') then
    raise exception 'only workspace settings managers may change the booking rules' using errcode = 'DKN01';
  end if;
  update public.workspaces
     set booking_rules = coalesce(booking_rules, '{}'::jsonb)
       - array['work_start_minutes', 'half_boundary_minutes', 'work_end_minutes',
               'half_day_hours', 'full_day_hours']
   where id = p_workspace_id
  returning booking_rules into v_rules;
  if v_rules is null then
    raise exception 'unknown workspace';
  end if;
  return v_rules;
end $function$
