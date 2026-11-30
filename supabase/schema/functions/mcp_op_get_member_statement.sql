-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_get_member_statement(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
begin
  -- #2391 — viewFinances (the gate) reads a member of THIS workspace.
  select m.id into v_id from public.members m
   where m.id = public.mcp_uuid_arg(p_args, 'member_id') and m.workspace_id = c.workspace_id;
  if v_id is null then
    return public.mcp_outcome('not_found', null, 'not_found');
  end if;
  return public.mcp_statement_outcome(c, v_id, p_args);
end;
$function$
