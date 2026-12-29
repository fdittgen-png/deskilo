-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_group_assign_core(p_workspace_id uuid, p_me uuid, p_request_id uuid, p_item_id uuid, p_expected integer, p_group_id uuid, p_dry boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  i public.services;
  n public.item_groups;
  q public.item_groups;
  o public.item_groups;
  oq public.item_groups;
  v_lv_before jsonb[] := array[]::jsonb[];
  v_lv_after jsonb[] := array[]::jsonb[];
  v_param text;
  v_kind text;
  v_before jsonb;
  v_after jsonb;
  v_reason text;
  v_aff int := 0;
  v_skip int := 0;
  v_skipped jsonb := '[]'::jsonb;
  v_result jsonb;
  v_pre_group uuid;
  v_rows jsonb[] := array[]::jsonb[];
begin
  select s.group_id into v_pre_group from public.services s where s.id = p_item_id and s.workspace_id = p_workspace_id;
  perform public.item_group_lock(array[v_pre_group, p_group_id], false);
  select * into i from public.services where id = p_item_id and workspace_id = p_workspace_id for update;
  if i.id is null then
    raise exception 'not an item of this business' using errcode = 'DKG04';
  end if;
  if i.stock_revision <> p_expected or i.group_id is distinct from v_pre_group then
    raise exception 'the stock configuration of this item changed since it was read' using errcode = 'DKG10';
  end if;
  if p_group_id is not null then
    select * into n from public.item_groups where id = p_group_id and workspace_id = p_workspace_id;
    if n.id is null then
      perform public.stock_config_refuse('group_id', 'group_unknown');
    end if;
    if n.parent_id is not null then select * into q from public.item_groups where id = n.parent_id; end if;
    v_lv_after := array[to_jsonb(n), to_jsonb(q)];
  end if;
  if i.group_id is not null then
    select * into o from public.item_groups where id = i.group_id;
    if o.parent_id is not null then select * into oq from public.item_groups where id = o.parent_id; end if;
    v_lv_before := array[to_jsonb(o), to_jsonb(oq)];
  end if;
  if i.group_id is not distinct from p_group_id then
    v_result := jsonb_build_object('item_id', i.id, 'revision', i.stock_revision, 'group_id', p_group_id,
      'applied', not p_dry, 'affected', 0, 'skipped', '[]'::jsonb, 'unchanged', true);
    if p_dry then
      raise exception 'preview' using errcode = 'DKGZZ', detail = v_result::text;
    end if;
    return v_result;
  end if;
  foreach v_param in array public.item_group_params() loop
    v_kind := public.item_group_param_kind(v_param);
    v_before := public.item_chain_pick(v_lv_before, v_param);
    v_after := public.item_chain_pick(v_lv_after, v_param);
    if v_kind = 'proposal' then
      -- the margin and the rounding an item is proposed a price with are finance values too
      if public.item_group_param_finance(v_param) and v_before is distinct from v_after then
        perform public.item_group_finance_guard(p_workspace_id, array[v_param]);
      end if;
      continue;
    end if;
    if v_kind = 'stored' then
      if not (v_param = any (i.group_overrides)) and v_after is not null and to_jsonb(i) -> v_param is distinct from v_after then
        -- a move that would write what an item sells for needs the finances, as setting it does
        perform public.item_group_finance_guard(p_workspace_id, array[v_param]);
        v_reason := public.item_apply_stored(i.id, v_param, v_after);
        if p_dry then
          v_rows := v_rows || public.item_group_preview_row(i, v_param, case when v_reason is null then 'changes' else 'cannot' end,
                                                            array[to_jsonb(i)], v_lv_after, v_reason);
        end if;
        if v_reason is null then
          v_aff := v_aff + 1;
        else
          v_skip := v_skip + 1;
          v_skipped := v_skipped || (jsonb_build_object('item_id', i.id, 'parameter', v_param, 'reason', v_reason)
            || case when p_dry then jsonb_build_object('item', i.name) else '{}'::jsonb end);
        end if;
      elsif p_dry and v_param = any (i.group_overrides) and v_after is not null and v_after is distinct from v_before then
        v_rows := v_rows || public.item_group_preview_row(i, v_param, 'keeps_own', array[to_jsonb(i)], v_lv_after, null);
      end if;
    elsif (to_jsonb(i) -> v_param is null or to_jsonb(i) -> v_param = 'null'::jsonb) and v_after is distinct from v_before then
      if p_dry then v_rows := v_rows || public.item_group_preview_row(i, v_param, 'changes', v_lv_before, v_lv_after, null); end if;
      v_aff := v_aff + 1;
    elsif p_dry and v_after is distinct from v_before then
      v_rows := v_rows || public.item_group_preview_row(i, v_param, 'keeps_own', array[to_jsonb(i)], v_lv_after, null);
    end if;
  end loop;
  update public.services set group_id = p_group_id, stock_revision = stock_revision + 1,
         group_overrides = case when p_group_id is null then '{}'::text[] else group_overrides end
   where id = i.id returning stock_revision into i.stock_revision;
  insert into public.item_group_history (workspace_id, group_id, item_id, parameter, old_value, new_value, affected, skipped,
                                         changed_by_member_id, request_id)
  values (p_workspace_id, p_group_id, i.id, 'group_id', to_jsonb(o.id), to_jsonb(p_group_id), v_aff, v_skip, p_me, p_request_id);
  v_result := jsonb_build_object('item_id', i.id, 'revision', i.stock_revision, 'group_id', p_group_id,
    'applied', not p_dry, 'affected', v_aff, 'skipped', v_skipped);
  if p_dry then
    v_result := v_result || public.item_group_preview_rows(p_workspace_id, v_rows);
    raise exception 'preview' using errcode = 'DKGZZ', detail = v_result::text;
  end if;
  return v_result;
end;
$function$
