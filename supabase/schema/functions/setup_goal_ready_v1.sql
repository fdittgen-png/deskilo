-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_goal_ready_v1(p_workspace_id uuid, p_goal text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'only someone who configures this workspace sees how ready it is' using errcode = 'DKN01';
  end if;
  if p_goal is null or not (public.setup_goal_table() -> 'needs' ? p_goal) then
    raise exception 'this goal does not exist' using errcode = 'DKG11', detail = '{"field": "goal", "reason": "unknown"}';
  end if;
  if not public.feature_effective(p_workspace_id, public.setup_goal_table() -> 'needs' ->> p_goal) then
    raise exception 'the function of this goal is off' using errcode = 'DKG11', detail = '{"field": "goal", "reason": "switched_off"}';
  end if;
  return public.setup_goal_ready(p_workspace_id, p_goal);
end;
$function$
