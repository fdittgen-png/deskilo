-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_capability_refusal(p_workspace_id uuid, p_operation text, p_policy_operations text[], p_scope_operations text[], p_ceiling text)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select case
    when not (p_operation = any (p_policy_operations)) then 'not_exposed'
    when not (p_operation = any (p_scope_operations)) then 'no_consent'
    when s->>'authority' = 'permission' and not public.has_permission(p_workspace_id, s->>'permission')
      then 'forbidden'
    when s->>'scope' = 'workspace' and p_operation <> 'get_capabilities' and p_ceiling <> 'workspace'
      then 'target_ceiling'
  end
  from (select public.mcp_operation_catalogue()->'operations'->p_operation as s) q;
$function$
