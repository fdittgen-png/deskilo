-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_read_outcome(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_data jsonb;
begin
  v_data := public.mcp_read_v1(c.workspace_id, (select m from public.members m where m.id = c.member_id),
    c.operation, (p_args - '_ceiling') || jsonb_build_object('_ceiling', c.ceiling));
  if v_data ? 'refused' then
    return public.mcp_outcome(v_data->>'refused', null, v_data->>'code');
  end if;
  return public.mcp_outcome('completed', v_data);
end;
$function$
