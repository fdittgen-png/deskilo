-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.require_class_figure(p_workspace_id uuid, p_kpi text)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.feature_effective(p_workspace_id, 'sessions')
     or (p_kpi = 'sessions.passes_ending' and not public.feature_effective(p_workspace_id, 'sessionPasses')) then
    perform public.refuse('DKN01', '{"reason": "feature"}'::jsonb, 'this function is off for this workspace');
  end if;
end
$function$
