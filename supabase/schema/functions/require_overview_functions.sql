-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.require_overview_functions(p_workspace_id uuid, p_functions text[])
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if exists (select 1 from unnest(p_functions) f where public.feature_effective(p_workspace_id, f) is not true) then
    perform public.refuse('DKN01', '{"reason": "feature"}'::jsonb, 'this function is off for this workspace');
  end if;
end
$function$
