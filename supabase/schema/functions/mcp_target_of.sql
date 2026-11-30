-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_target_of(p_workspace_id uuid, p_operation text, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v jsonb;
begin
  if to_regprocedure(format('public.%I(uuid, jsonb)', 'mcp_target_' || p_operation)) is null then
    return public.mcp_target(p_workspace_id, p_operation, p_args);
  end if;
  execute format('select public.%I($1, $2)', 'mcp_target_' || p_operation) into v using p_workspace_id, p_args;
  return v;
end;
$function$
