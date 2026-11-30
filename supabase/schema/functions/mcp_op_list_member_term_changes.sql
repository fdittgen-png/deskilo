-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_list_member_term_changes(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member uuid := coalesce(public.mcp_uuid_arg(p_args, 'member_id', false), c.member_id);
begin
  if v_member is null then
    return public.mcp_outcome('not_found', null, 'not_found');
  end if;
  -- the app's own right: managing members, or the member's own changes
  if v_member is distinct from c.member_id and not public.has_permission(c.workspace_id, 'manageMembers') then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  if not exists (select 1 from public.members m where m.id = v_member and m.workspace_id = c.workspace_id) then
    return public.mcp_outcome('not_found', null, 'not_found');
  end if;
  return public.mcp_outcome('completed', jsonb_build_object('member_id', v_member, 'items', (
    select coalesce(jsonb_agg(jsonb_build_object(
             'change_id', x.id, 'kind', x.kind, 'state', x.state, 'effective_on', x.due_on,
             'applied_on', x.applied_on, 'to_pct', x.to_pct, 'to_status', x.to_status,
             'reason', x.reason, 'group_id', x.group_id) order by x.due_on desc, x.seq desc), '[]'::jsonb)
      from (select * from public.member_term_changes t
             where t.member_id = v_member and t.workspace_id = c.workspace_id
             order by t.due_on desc, t.seq desc limit 100) x)));
end;
$function$
