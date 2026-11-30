-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_target_cancel_member_term_change(p_workspace_id uuid, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_change public.member_term_changes;
  v_member public.members;
  v_name text;
begin
  select * into v_change from public.member_term_changes
   where id = public.mcp_uuid_arg(p_args, 'change_id') and workspace_id = p_workspace_id;
  if v_change.id is null then return null; end if;
  select * into v_member from public.members where id = v_change.member_id;
  -- only a change the command would cancel is put to the person: the command is
  -- asked, inside a block that is always rolled back, so an invoiced period, a
  -- change that applies today or one no longer waiting is refused with the
  -- command's own reason before anyone confirms it
  begin
    perform public.cancel_member_term_change(v_change.id);
    raise exception 'probe' using errcode = 'DKP01';
  exception
    when sqlstate 'DKP01' then null;
    when sqlstate 'DKN01' then
      raise exception 'not allowed to change memberships' using errcode = '42501';
    when sqlstate '22023' or sqlstate '55000' or sqlstate 'P0001' then
      raise exception '%', left(sqlerrm, 200) using errcode = 'DKT01';
  end;
  -- the label the person is shown: read through the one name helper, never
  -- from a profile column here (an authorization function does not read them)
  v_name := coalesce(nullif(v_member.managed_name, ''), public.mcp_person_name(v_member.user_id), '');
  return jsonb_strip_nulls(jsonb_build_object('kind', 'member', 'id', v_member.id, 'name', v_name,
    'status', v_member.status, 'subscription_pct', v_member.subscription_pct,
    'change_kind', v_change.kind, 'to_pct', v_change.to_pct, 'to_status', v_change.to_status,
    'effective_on', v_change.due_on,
    'revision', md5(to_jsonb(v_change)::text)));
end;
$function$
