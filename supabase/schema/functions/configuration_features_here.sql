-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_features_here(p_workspace_id uuid, p_flags jsonb, p_mode text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_theirs jsonb := public.imported_feature_flags(p_flags);
begin
  if public.configuration_features_exact(p_workspace_id, p_mode) then return v_theirs; end if;
  return (select public.resolved_feature_flags(w.feature_flags) from public.workspaces w where w.id = p_workspace_id)
    || coalesce((select jsonb_object_agg(f.key, true) from jsonb_each(p_flags) f
                  where f.value = 'true'::jsonb and public.feature_effective_in(v_theirs, f.key)), '{}'::jsonb);
end;
$function$
