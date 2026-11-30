-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_group_delete_v1(p_workspace_id uuid, p_request_id uuid, p_group_id uuid, p_expected_revision integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  g public.item_groups;
  v_n int;
  v_result jsonb;
begin
  v_me := public.item_group_actor(p_workspace_id);
  if p_request_id is null or p_group_id is null or p_expected_revision is null then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  v_digest := md5(jsonb_build_array(p_group_id, p_expected_revision)::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'item_group_delete', v_digest);
  if v_done is not null then return v_done; end if;
  select * into g from public.item_groups where id = p_group_id and workspace_id = p_workspace_id for update;
  if g.id is null then
    raise exception 'not a group of this business' using errcode = 'DKG04';
  end if;
  if g.revision <> p_expected_revision then
    raise exception 'the group changed since it was read' using errcode = 'DKG10';
  end if;
  if exists (select 1 from public.item_groups c where c.parent_id = g.id) then
    perform public.stock_config_refuse('group_id', 'has_subgroups');
  end if;
  select count(*) into v_n from public.services s where s.group_id = g.id;
  if v_n > 0 then
    raise exception 'this group is used by % items: move them first', v_n using errcode = 'DKG11',
      detail = jsonb_build_object('field', 'group_id', 'reason', 'in_use', 'items', v_n)::text;
  end if;
  delete from public.item_groups where id = g.id;
  insert into public.item_group_history (workspace_id, group_id, parameter, old_value, changed_by_member_id, request_id)
  values (p_workspace_id, g.id, 'deleted', to_jsonb(g.name), v_me, p_request_id);
  v_result := jsonb_build_object('group_id', g.id, 'deleted', true);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'item_group_delete', v_digest, v_result);
end;
$function$
