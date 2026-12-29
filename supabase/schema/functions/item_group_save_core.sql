-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_group_save_core(p_workspace_id uuid, p_me uuid, p_request_id uuid, p_group_id uuid, p_expected integer, p_body jsonb, p_params jsonb, p_dry boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_old public.item_groups;
  v_new public.item_groups;
  v_parent_old public.item_groups;
  v_parent_new public.item_groups;
  v_creating boolean;
  v_patch jsonb := '{}'::jsonb;
  v_tracking text;
  v_changed text[] := array[]::text[];
  v_all text[] := public.item_group_params();
  v_param text;
  v_kind text;
  i public.services;
  c public.item_groups;
  v_lv_before jsonb[];
  v_lv_after jsonb[];
  v_before jsonb;
  v_after jsonb;
  v_reason text;
  v_skipped jsonb := '[]'::jsonb;
  v_items int := 0;
  v_idx int;
  v_aff int[];
  v_keep int[];
  v_skip int[];
  v_params_out jsonb := '{}'::jsonb;
  v_result jsonb;
  v_oldj jsonb;
  v_newj jsonb;
  v_parent_changed boolean;
  v_pre_parent uuid;
  v_rows jsonb[] := array[]::jsonb[];
begin
  begin
    v_pre_parent := nullif(p_body ->> 'parent_id', '')::uuid;
  exception when others then
    perform public.stock_config_refuse('parent_id', 'malformed');
  end;
  perform public.item_group_lock(array[p_group_id, v_pre_parent], true);
  select * into v_old from public.item_groups where id = p_group_id and workspace_id = p_workspace_id for update;
  v_creating := v_old.id is null;
  if v_creating then
    if p_expected <> 0 then
      raise exception 'not a group of this business' using errcode = 'DKG04';
    end if;
    if exists (select 1 from public.item_groups g where g.id = p_group_id) then
      raise exception 'not a group of this business' using errcode = 'DKG04';
    end if;
    if not (p_body ? 'name') then
      perform public.stock_config_refuse('name', 'required');
    end if;
    v_old := jsonb_populate_record(null::public.item_groups,
      jsonb_build_object('id', p_group_id, 'workspace_id', p_workspace_id, 'name', 'new', 'revision', 0));
  elsif v_old.revision <> p_expected then
    raise exception 'the group changed since it was read' using errcode = 'DKG10';
  end if;
  if p_body ? 'name' then v_patch := v_patch || jsonb_build_object('name', p_body -> 'name'); end if;
  if p_body ? 'parent_id' then v_patch := v_patch || jsonb_build_object('parent_id', p_body -> 'parent_id'); end if;
  v_patch := v_patch || p_params;
  begin
    v_new := jsonb_populate_record(v_old, v_patch);
  exception when others then
    perform public.stock_config_refuse('body', 'malformed');
  end;
  v_new.revision := v_old.revision + 1;
  if char_length(btrim(coalesce(v_new.name, ''))) not between 1 and 80 then
    perform public.stock_config_refuse('name', 'name_length');
  end if;
  if v_new.parent_id is not null then
    select * into v_parent_new from public.item_groups where id = v_new.parent_id and workspace_id = p_workspace_id;
    if v_parent_new.id is null or v_new.parent_id = v_new.id then
      perform public.stock_config_refuse('parent_id', 'group_unknown');
    end if;
  end if;
  if v_old.parent_id is not null then
    select * into v_parent_old from public.item_groups where id = v_old.parent_id;
  end if;
  -- moving a group in use under another parent changes the finance values its items inherit
  if not v_creating and v_old.parent_id is distinct from v_new.parent_id
     and exists (select 1 from public.services s where s.workspace_id = p_workspace_id
                  and (s.group_id = p_group_id or s.group_id in (select g.id from public.item_groups g where g.parent_id = p_group_id))) then
    foreach v_param in array array['vat_rate_id', 'supply_class', 'price_rounding', 'target_margin_bps'] loop
      if public.item_chain_pick(array[to_jsonb(v_old), to_jsonb(v_parent_old)], v_param)
         is distinct from public.item_chain_pick(array[to_jsonb(v_new), to_jsonb(v_parent_new)], v_param) then
        perform public.item_group_finance_guard(p_workspace_id, array[v_param]);
      end if;
    end loop;
  end if;
  -- a per-unit tag needs tracking by piece, here or above
  v_tracking := coalesce(v_new.tracking, v_parent_new.tracking);
  if v_new.tag_mode = 'per_unit' and v_tracking is distinct from 'serial' then
    perform public.stock_config_refuse('tag_mode', 'needs_serial');
  end if;
  begin
    if v_creating then
      insert into public.item_groups (id, workspace_id, parent_id, name, revision, tracking, shelf_life_days, tag_mode,
        inventory_unit, default_purchase_unit, default_purchase_factor_num, default_purchase_factor_den, vat_rate_id,
        supply_class, price_rounding, target_margin_bps, reorder_point_default, reorder_quantity_default, home_zone_id,
        count_every_days, till_category, quick_key_colour, min_age, sold_by_weight, weight_basis,
        deposit_item_id, deposit_minor, label_template, default_sale_unit, default_sale_factor_num, default_sale_factor_den,
        default_sale_price_cents, till_shows_stock, default_purchase_vat_rate_id, default_receive_unit,
        default_receive_factor_num, default_receive_factor_den)
      values (v_new.id, v_new.workspace_id, v_new.parent_id, btrim(v_new.name), 1, v_new.tracking, v_new.shelf_life_days, v_new.tag_mode,
        v_new.inventory_unit, v_new.default_purchase_unit, v_new.default_purchase_factor_num, v_new.default_purchase_factor_den,
        v_new.vat_rate_id, v_new.supply_class, v_new.price_rounding, v_new.target_margin_bps, v_new.reorder_point_default,
        v_new.reorder_quantity_default, v_new.home_zone_id, v_new.count_every_days, v_new.till_category,
        v_new.quick_key_colour, v_new.min_age, v_new.sold_by_weight, v_new.weight_basis, v_new.deposit_item_id,
        v_new.deposit_minor, v_new.label_template, v_new.default_sale_unit, v_new.default_sale_factor_num, v_new.default_sale_factor_den,
        v_new.default_sale_price_cents, v_new.till_shows_stock, v_new.default_purchase_vat_rate_id, v_new.default_receive_unit,
        v_new.default_receive_factor_num, v_new.default_receive_factor_den);
      v_new.revision := 1;
    else
      update public.item_groups set parent_id = v_new.parent_id, name = btrim(v_new.name), revision = v_new.revision,
        tracking = v_new.tracking, shelf_life_days = v_new.shelf_life_days, tag_mode = v_new.tag_mode,
        inventory_unit = v_new.inventory_unit, default_purchase_unit = v_new.default_purchase_unit,
        default_purchase_factor_num = v_new.default_purchase_factor_num, default_purchase_factor_den = v_new.default_purchase_factor_den,
        vat_rate_id = v_new.vat_rate_id, supply_class = v_new.supply_class, price_rounding = v_new.price_rounding,
        target_margin_bps = v_new.target_margin_bps, reorder_point_default = v_new.reorder_point_default,
        reorder_quantity_default = v_new.reorder_quantity_default, home_zone_id = v_new.home_zone_id,
        count_every_days = v_new.count_every_days, till_category = v_new.till_category, quick_key_colour = v_new.quick_key_colour,
        min_age = v_new.min_age, sold_by_weight = v_new.sold_by_weight, weight_basis = v_new.weight_basis,
        deposit_item_id = v_new.deposit_item_id, deposit_minor = v_new.deposit_minor, label_template = v_new.label_template,
        default_sale_unit = v_new.default_sale_unit, default_sale_factor_num = v_new.default_sale_factor_num,
        default_sale_factor_den = v_new.default_sale_factor_den, default_sale_price_cents = v_new.default_sale_price_cents,
        till_shows_stock = v_new.till_shows_stock,
        default_purchase_vat_rate_id = v_new.default_purchase_vat_rate_id, default_receive_unit = v_new.default_receive_unit,
        default_receive_factor_num = v_new.default_receive_factor_num, default_receive_factor_den = v_new.default_receive_factor_den
       where id = v_new.id;
    end if;
  exception
    when unique_violation then perform public.stock_config_refuse('name', 'name_duplicate');
    when check_violation then perform public.stock_config_refuse('parameters', 'out_of_range');
    when foreign_key_violation then perform public.stock_config_refuse('parameters', 'unknown_reference');
  end;
  v_oldj := to_jsonb(v_old);
  v_newj := to_jsonb(v_new);
  v_parent_changed := v_old.parent_id is distinct from v_new.parent_id;
  foreach v_param in array v_all loop
    if v_parent_changed or v_oldj -> v_param is distinct from v_newj -> v_param then
      v_changed := v_changed || v_param;
    end if;
  end loop;
  v_aff := array_fill(0, array[coalesce(array_length(v_changed, 1), 1)]);
  v_keep := v_aff;
  v_skip := v_aff;
  for i in select s.* from public.services s
            where s.workspace_id = p_workspace_id
              and (s.group_id = p_group_id or s.group_id in (select g.id from public.item_groups g where g.parent_id = p_group_id))
            order by s.id for update loop
    v_items := v_items + 1;
    if i.group_id = p_group_id then
      v_lv_before := array[v_oldj, to_jsonb(v_parent_old)];
      v_lv_after := array[v_newj, to_jsonb(v_parent_new)];
    else
      select * into c from public.item_groups where id = i.group_id;
      v_lv_before := array[to_jsonb(c), v_oldj];
      v_lv_after := array[to_jsonb(c), v_newj];
    end if;
    for v_idx in 1 .. coalesce(array_length(v_changed, 1), 0) loop
      v_param := v_changed[v_idx];
      v_kind := public.item_group_param_kind(v_param);
      if v_kind = 'proposal' then continue; end if;
      v_before := public.item_chain_pick(v_lv_before, v_param);
      v_after := public.item_chain_pick(v_lv_after, v_param);
      if v_kind = 'stored' then
        if v_param = any (i.group_overrides) then
          if v_after is not null and v_after is distinct from v_before then
            v_keep[v_idx] := v_keep[v_idx] + 1;
            if p_dry then v_rows := v_rows || public.item_group_preview_row(i, v_param, 'keeps_own', array[to_jsonb(i)], v_lv_after, null); end if;
          end if;
        elsif v_after is not null and to_jsonb(i) -> v_param is distinct from v_after then
          v_reason := public.item_apply_stored(i.id, v_param, v_after);
          if p_dry then
            v_rows := v_rows || public.item_group_preview_row(i, v_param, case when v_reason is null then 'changes' else 'cannot' end,
                                                              array[to_jsonb(i)], v_lv_after, v_reason);
          end if;
          if v_reason is null then
            v_aff[v_idx] := v_aff[v_idx] + 1;
          else
            v_skip[v_idx] := v_skip[v_idx] + 1;
            v_skipped := v_skipped || (jsonb_build_object('item_id', i.id, 'parameter', v_param, 'reason', v_reason)
              || case when p_dry then jsonb_build_object('item', i.name) else '{}'::jsonb end);
          end if;
        end if;
      else
        if to_jsonb(i) -> v_param is not null and to_jsonb(i) -> v_param <> 'null'::jsonb then
          if v_after is distinct from v_before then
            v_keep[v_idx] := v_keep[v_idx] + 1;
            if p_dry then v_rows := v_rows || public.item_group_preview_row(i, v_param, 'keeps_own', array[to_jsonb(i)], v_lv_after, null); end if;
          end if;
        elsif v_after is distinct from v_before then
          if p_dry then v_rows := v_rows || public.item_group_preview_row(i, v_param, 'changes', v_lv_before, v_lv_after, null); end if;
          v_aff[v_idx] := v_aff[v_idx] + 1;
        end if;
      end if;
    end loop;
  end loop;
  for v_idx in 1 .. coalesce(array_length(v_changed, 1), 0) loop
    v_param := v_changed[v_idx];
    v_params_out := v_params_out || jsonb_build_object(v_param, jsonb_build_object(
      'affected', v_aff[v_idx], 'kept_own', v_keep[v_idx], 'skipped', v_skip[v_idx]));
    insert into public.item_group_history (workspace_id, group_id, parameter, old_value, new_value, affected, kept_own, skipped,
                                           changed_by_member_id, request_id)
    values (p_workspace_id, p_group_id, v_param, v_oldj -> v_param, v_newj -> v_param,
            v_aff[v_idx], v_keep[v_idx], v_skip[v_idx], p_me, p_request_id);
  end loop;
  foreach v_param in array array['name', 'parent_id'] loop
    if v_creating or v_oldj -> v_param is distinct from v_newj -> v_param then
      insert into public.item_group_history (workspace_id, group_id, parameter, old_value, new_value, changed_by_member_id, request_id)
      values (p_workspace_id, p_group_id, v_param, case when v_creating then null else v_oldj -> v_param end,
              v_newj -> v_param, p_me, p_request_id);
    end if;
  end loop;
  v_result := jsonb_build_object('group_id', p_group_id, 'revision', v_new.revision, 'created', v_creating,
    'applied', not p_dry, 'items', v_items, 'parameters', v_params_out, 'skipped', v_skipped);
  if p_dry then
    v_result := v_result || public.item_group_preview_rows(p_workspace_id, v_rows);
    raise exception 'preview' using errcode = 'DKGZZ', detail = v_result::text;
  end if;
  return v_result;
end;
$function$
