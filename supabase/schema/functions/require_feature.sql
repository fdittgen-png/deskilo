-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.require_feature(p_workspace_id uuid, p_feature text)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not exists (select 1 from public.feature_registry_entries e where e.feature_key = p_feature) then
    raise exception 'require_feature: % is not a function of the app', p_feature using errcode = 'XX000';
  end if;
  if public.feature_effective(p_workspace_id, p_feature) then return; end if;
  perform public.refuse('DKG01', jsonb_build_object('feature', p_feature), 'this function is off in this business');
end
$function$
