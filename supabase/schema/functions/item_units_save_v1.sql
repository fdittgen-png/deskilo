-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_units_save_v1(p_workspace_id uuid, p_request_id uuid, p_item_id uuid, p_expected_revision integer, p_units jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  i public.services;
  o public.services;
  v_block text;
  e jsonb;
  v_unit text;
  v_num bigint;
  v_den bigint;
  v_price bigint;
  v_params text[] := array[]::text[];
  v_set text := '';
  v_result jsonb;
  v_p text;
begin
  if p_request_id is null or p_item_id is null or p_expected_revision is null or coalesce(jsonb_typeof(p_units), '') <> 'object' then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  -- who may: the stock's configurers for an item, the service managers for a service
  select * into i from public.services where id = p_item_id and workspace_id = p_workspace_id;
  if i.id is null then
    -- the same refusal as a caller who may not: whether an id is an item of the business is not told to a stranger
    raise exception 'not allowed to configure the units of an item' using errcode = 'DKN01';
  end if;
  if i.stockable then
    v_me := public.stock_config_actor(p_workspace_id);
  else
    v_me := public.command_actor(p_workspace_id, 'manageServices', null, 'not allowed to configure the units of an item');
  end if;
  foreach v_block in array array['sale', 'purchase', 'receive'] loop
    if p_units ? v_block then
      v_params := v_params || case v_block
        when 'sale' then array['default_sale_unit', 'default_sale_factor_num', 'default_sale_factor_den', 'default_sale_price_cents']
        when 'purchase' then array['default_purchase_unit', 'default_purchase_factor_num', 'default_purchase_factor_den']
        else array['default_receive_unit', 'default_receive_factor_num', 'default_receive_factor_den'] end;
    end if;
  end loop;
  if exists (select 1 from jsonb_object_keys(p_units) k where k not in ('sale', 'purchase', 'receive')) then
    perform public.stock_config_refuse('units', 'malformed');
  end if;
  perform public.item_group_finance_guard(p_workspace_id, v_params);
  v_digest := md5(jsonb_build_array(p_item_id, p_expected_revision, p_units)::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'item_units_save', v_digest);
  if v_done is not null then return v_done; end if;
  select * into i from public.services where id = p_item_id and workspace_id = p_workspace_id for update;
  if i.stock_revision <> p_expected_revision then
    raise exception 'the stock configuration of this item changed since it was read' using errcode = 'DKG10';
  end if;
  o := i;
  foreach v_block in array array['sale', 'purchase', 'receive'] loop
    continue when not (p_units ? v_block);
    e := p_units -> v_block;
    if e is null or e = 'null'::jsonb then
      -- back to the group's
      execute format('update public.services set default_%1$s_unit = null, default_%1$s_factor_num = null, default_%1$s_factor_den = null%2$s where id = $1',
                     v_block, case when v_block = 'sale' then ', default_sale_price_cents = null' else '' end) using i.id;
      continue;
    end if;
    if jsonb_typeof(e) <> 'object' then
      perform public.stock_config_refuse(v_block, 'malformed');
    end if;
    v_unit := btrim(coalesce(e ->> 'unit', ''));
    if v_unit = '' or not exists (select 1 from public.workspace_units u where u.workspace_id = p_workspace_id and u.code = v_unit and not u.archived) then
      perform public.stock_config_refuse(v_block || '.unit', 'unit_unknown');
    end if;
    v_num := null; v_den := null; v_price := null;
    -- a number is digits only and fits (checked before the cast: no exception is swallowed)
    if (nullif(e ->> 'factor_num', '') is not null and (e ->> 'factor_num') !~ '^[0-9]{1,10}$')
       or (nullif(e ->> 'factor_den', '') is not null and (e ->> 'factor_den') !~ '^[0-9]{1,10}$')
       or (nullif(e ->> 'price_cents', '') is not null and (e ->> 'price_cents') !~ '^[0-9]{1,10}$') then
      perform public.stock_config_refuse(v_block, 'malformed');
    end if;
    if nullif(e ->> 'factor_num', '') is not null or nullif(e ->> 'factor_den', '') is not null then
      v_num := (e ->> 'factor_num')::bigint;
      v_den := (e ->> 'factor_den')::bigint;
    end if;
    if nullif(e ->> 'price_cents', '') is not null then v_price := (e ->> 'price_cents')::bigint; end if;
    if (v_num is null) <> (v_den is null) or v_num <= 0 or v_den <= 0 or v_num > 1000000000 or v_den > 1000000000 then
      perform public.stock_config_refuse(v_block || '.factor', 'factor_invalid');
    end if;
    if v_price is not null and (v_block <> 'sale' or v_price < 0 or v_price > 2000000000) then
      perform public.stock_config_refuse(v_block || '.price', 'price_invalid');
    end if;
    execute format('update public.services set default_%1$s_unit = $2, default_%1$s_factor_num = $3, default_%1$s_factor_den = $4%2$s where id = $1',
                   v_block, case when v_block = 'sale' then ', default_sale_price_cents = $5' else '' end)
      using i.id, v_unit, v_num, v_den, v_price;
  end loop;
  -- a unit of a stocked item must convert to its inventory unit, by one of the rules the conversions use everywhere
  select * into i from public.services where id = p_item_id;
  foreach v_p in array array[i.default_sale_unit, i.default_purchase_unit, i.default_receive_unit] loop
    if v_p is not null and not public.unit_is_convertible(p_workspace_id, i.id, v_p) then
      raise exception 'this unit does not convert to the inventory unit of the item' using errcode = 'DKG02', detail = 'unit_not_convertible';
    end if;
  end loop;
  update public.services set stock_revision = stock_revision + 1 where id = i.id returning * into i;
  foreach v_p in array v_params loop
    if to_jsonb(o) -> v_p is distinct from to_jsonb(i) -> v_p then
      insert into public.item_group_history (workspace_id, item_id, parameter, old_value, new_value, affected, changed_by_member_id, request_id)
      values (p_workspace_id, i.id, v_p, to_jsonb(o) -> v_p, to_jsonb(i) -> v_p, 1, v_me, p_request_id);
    end if;
  end loop;
  v_result := jsonb_build_object('item_id', i.id, 'revision', i.stock_revision,
    'effective', jsonb_build_object(
      'sale', public.item_effective_core(i.id) -> 'parameters' -> 'default_sale_unit',
      'purchase', public.item_effective_core(i.id) -> 'parameters' -> 'default_purchase_unit',
      'receive', public.item_effective_core(i.id) -> 'parameters' -> 'default_receive_unit'));
  return public.purchase_request_end(p_workspace_id, p_request_id, 'item_units_save', v_digest, v_result);
end;
$function$
