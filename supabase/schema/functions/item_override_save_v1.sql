-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_override_save_v1(p_workspace_id uuid, p_request_id uuid, p_item_id uuid, p_expected_revision integer, p_parameter text, p_mode text, p_value jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_kind text;
  v_digest text;
  v_done jsonb;
  i public.services;
  n public.item_groups;
  q public.item_groups;
  v_old jsonb;
  v_new jsonb;
  v_pick jsonb;
  v_reason text;
  v_type text;
  v_result jsonb;
  v_pre_group uuid;
begin
  v_me := public.item_group_actor(p_workspace_id);
  v_kind := public.item_group_param_kind(p_parameter);
  if p_request_id is null or p_item_id is null or p_expected_revision is null or v_kind is null
     or p_mode is null or p_mode not in ('set', 'inherit') then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  if v_kind = 'proposal' then
    perform public.stock_config_refuse(p_parameter, 'not_overridable');
  end if;
  perform public.item_group_finance_guard(p_workspace_id, array[p_parameter]);
  -- the tag mode of an item with tags in force stays until they are retired
  if p_parameter = 'tag_mode' and exists (select 1 from public.stock_tags t
        where t.workspace_id = p_workspace_id and t.item_id = p_item_id and t.state = 'active')
     and (p_mode = 'inherit' or p_value #>> '{}' is distinct from (select s.tag_mode from public.services s where s.id = p_item_id)) then
    perform public.stock_config_refuse(p_parameter, 'has_tags');
  end if;
  if p_mode = 'set' then
    if p_value is null or p_value = 'null'::jsonb then
      perform public.stock_config_refuse(p_parameter, 'value_required');
    end if;
    perform public.item_group_check_value(p_workspace_id, p_parameter, p_value);
  end if;
  v_digest := md5(jsonb_build_array(p_item_id, p_expected_revision, p_parameter, p_mode, p_value)::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'item_override_save', v_digest);
  if v_done is not null then return v_done; end if;
  select s.group_id into v_pre_group from public.services s where s.id = p_item_id and s.workspace_id = p_workspace_id;
  perform public.item_group_lock(array[v_pre_group], false);
  select * into i from public.services where id = p_item_id and workspace_id = p_workspace_id for update;
  if i.id is null then
    raise exception 'not an item of this business' using errcode = 'DKG04';
  end if;
  if i.stock_revision <> p_expected_revision or i.group_id is distinct from v_pre_group then
    raise exception 'the stock configuration of this item changed since it was read' using errcode = 'DKG10';
  end if;
  v_old := to_jsonb(i) -> p_parameter;
  if v_kind = 'stored' then
    if p_mode = 'set' then
      v_reason := public.item_apply_stored(i.id, p_parameter, p_value);
      if v_reason is not null then
        perform public.stock_config_refuse(p_parameter, v_reason);
      end if;
      if i.group_id is not null then
        update public.services set group_overrides = (select array_agg(distinct x) from unnest(group_overrides || p_parameter) x)
         where id = i.id;
      end if;
    else
      update public.services set group_overrides = array_remove(group_overrides, p_parameter) where id = i.id;
      if i.group_id is not null then
        select * into n from public.item_groups where id = i.group_id;
        if n.parent_id is not null then select * into q from public.item_groups where id = n.parent_id; end if;
        v_pick := public.item_chain_pick(array[to_jsonb(n), to_jsonb(q)], p_parameter);
        if v_pick is not null then
          v_reason := public.item_apply_stored(i.id, p_parameter, v_pick);
          if v_reason is not null then
            perform public.stock_config_refuse(p_parameter, v_reason);
          end if;
        end if;
      end if;
    end if;
  else
    if p_mode = 'set' and p_parameter = 'tag_mode' and p_value #>> '{}' = 'per_unit' and i.tracking <> 'serial' then
      perform public.stock_config_refuse(p_parameter, 'needs_serial');
    end if;
    select format_type(a.atttypid, a.atttypmod) into v_type from pg_attribute a
     where a.attrelid = 'public.services'::regclass and a.attname = p_parameter;
    begin
      if p_mode = 'set' then
        execute format('update public.services set %I = (%L::jsonb #>> ''{}'')::%s where id = $1', p_parameter, p_value::text, v_type)
          using i.id;
      else
        execute format('update public.services set %I = null where id = $1', p_parameter) using i.id;
      end if;
    exception
      when check_violation or invalid_text_representation or numeric_value_out_of_range then
        perform public.stock_config_refuse(p_parameter, 'out_of_range');
      when foreign_key_violation then
        perform public.stock_config_refuse(p_parameter, 'unknown_reference');
    end;
  end if;
  update public.services set stock_revision = stock_revision + 1 where id = i.id returning * into i;
  v_new := to_jsonb(i) -> p_parameter;
  insert into public.item_group_history (workspace_id, item_id, parameter, old_value, new_value, affected, changed_by_member_id, request_id)
  values (p_workspace_id, i.id, p_parameter, v_old, v_new, 1, v_me, p_request_id);
  v_result := jsonb_build_object('item_id', i.id, 'revision', i.stock_revision, 'parameter', p_parameter,
    'effective', public.item_effective_core(i.id) -> 'parameters' -> p_parameter);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'item_override_save', v_digest, v_result);
end;
$function$
