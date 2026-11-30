-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_get_my_statement(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- #2145 — always the caller's own: another member's id does not exist.
  if p_args ? 'member_id' and public.mcp_uuid_arg(p_args, 'member_id') <> c.member_id then
    return public.mcp_outcome('not_found', null, 'not_found');
  end if;
  return public.mcp_statement_outcome(c, c.member_id, p_args);
end;
$function$
