-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_setup_refusal(p_workspace_id uuid, p_args jsonb, p_allowed text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.feature_effective(p_workspace_id, 'setupGuide') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  perform public.mcp_setup_arguments(p_args, p_allowed);
  return null;
exception when sqlstate 'DKS01' then
  return public.mcp_outcome('denied', null, 'secret_in_app_only');
end;
$function$
