-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_get_capabilities(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ops jsonb;
  v_refused jsonb;
begin
  -- #2391 — what it may do here, and for everything else why not.
  select coalesce(jsonb_agg(o order by o), '[]'::jsonb) into v_ops
    from unnest(c.policy_operations) o
   where public.mcp_capability_refusal(c.workspace_id, o, c.policy_operations, c.scope_operations, c.ceiling) is null;
  select coalesce(jsonb_agg(jsonb_build_object('operation', k, 'reason', r) order by k), '[]'::jsonb) into v_refused
    from (select k, public.mcp_capability_refusal(c.workspace_id, k, c.policy_operations, c.scope_operations, c.ceiling) r
            from jsonb_each(public.mcp_operation_catalogue()->'operations') e(k, s)
           where (s->>'dispatch')::boolean) q
   where r is not null;
  return public.mcp_outcome('completed',
    jsonb_build_object('operations', v_ops, 'refused', v_refused, 'target_ceiling', c.ceiling,
                       'eligible_until', c.grant_expires_at)
    || public.mcp_workspace_context(c.workspace_id));
end;
$function$
