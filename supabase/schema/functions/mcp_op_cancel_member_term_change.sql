-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_cancel_member_term_change(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid := public.mcp_uuid_arg(p_args, 'change_id');
  v_change public.member_term_changes;
  v_n integer;
begin
  if not public.has_permission(c.workspace_id, 'manageMembers') then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  select * into v_change from public.member_term_changes where id = v_id and workspace_id = c.workspace_id;
  if v_change.id is null then
    return public.mcp_outcome('not_found', null, 'not_found');
  end if;
  begin
    v_n := public.cancel_member_term_change(v_id);
  exception when sqlstate '22023' or sqlstate '55000' then
    return public.mcp_outcome('conflict', jsonb_build_object('reason', left(sqlerrm, 200)), 'refused');
  end;
  -- how many changes it cancelled: a grouped pause cancels both its ends
  return public.mcp_member_outcome('completed',
    jsonb_build_object('cancelled', v_n, 'change_id', v_id), v_change.member_id);
end;
$function$
