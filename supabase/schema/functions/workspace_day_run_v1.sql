-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_day_run_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.workspace_clock_may(p_workspace_id) then
    perform public.refuse('DKN01', null, 'only the owner of this business and the platform owner run its days');
  end if;
  perform public.workspace_day_run(p_workspace_id);
  return public.workspace_clock_v1(p_workspace_id);
end
$function$
