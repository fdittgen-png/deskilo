-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (new keys in what two functions take, and one more in a refusal; an app of the last release sends and reads what it did)
--
-- The variants of an item are saved in one call with their prices and their codes, so that forty of them are there or none.
-- A code that names a variant goes on naming it when the settings of the item are saved, also by an app that does not send it.

-- Refuses a code that is not readable or that another item has, at the place p_field; answers the code as it is stored.
create or replace function public.item_code_check(p_workspace_id uuid, p_item_id uuid, p_field text, p_code jsonb)
 returns text language plpgsql stable security definer set search_path to 'public'
as $function$
declare
  v_code text := btrim(coalesce(p_code ->> 'code', ''));
  v_kind text := coalesce(p_code ->> 'kind', '');
begin
  if v_kind not in ('gtin', 'own') then
    perform public.stock_config_refuse(p_field || '.kind', 'kind_unknown');
  end if;
  if v_code !~ '^[0-9A-Za-z._/-]{1,64}$' then
    perform public.stock_config_refuse(p_field || '.code', 'code_malformed');
  end if;
  if v_kind = 'gtin' then
    if v_code !~ '^[0-9]+$' or char_length(v_code) not in (8, 12, 13, 14) then
      perform public.stock_config_refuse(p_field || '.code', 'gtin_length');
    end if;
    if not public.stock_gtin_valid(v_code) then
      perform public.stock_config_refuse(p_field || '.code', 'gtin_check');
    end if;
  end if;
  perform public.refuse('DKG11', jsonb_build_object('field', p_field || '.code', 'reason', 'code_duplicate',
                                                    'item_id', s.id, 'item_name', s.name), 'another item has this code')
     from public.item_codes c join public.services s on s.id = c.item_id
    where c.workspace_id = p_workspace_id and c.code = v_code and c.item_id <> p_item_id;
  return v_code;
end;
$function$;

-- restates 0837: 38 of 168 lines change
CREATE OR REPLACE FUNCTION public.save_item_variants_v1(p_workspace_id uuid, p_item_id uuid, p_expected_revision integer, p_request_id uuid, p_variants jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done jsonb;
  v_item public.services;
  e jsonb;
  i int := 0;
  v_vid uuid;
  v_values jsonb;
  v_canonical text;
  v_seen text[] := array[]::text[];
  v_pairs record;
  v_old text;
  v_used boolean;
  v_ids uuid[] := array[]::uuid[];
  v_new uuid;
  v_price int;
  v_result jsonb;
  c jsonb;
  n int;
  v_code text;
  v_codes_seen text[] := array[]::text[];
  -- the stored variants whose codes this request states anew
  v_recoded uuid[] := array[]::uuid[];
begin
  perform public.stock_config_actor(p_workspace_id);
  if p_request_id is null or p_expected_revision is null
     or coalesce(jsonb_typeof(p_variants), '') <> 'array' or jsonb_array_length(p_variants) > 500 then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  v_digest := md5('item_variants_save|' || p_item_id::text || '|' || p_expected_revision::text || '|' || p_variants::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'item_variants_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_item from public.services where id = p_item_id and workspace_id = p_workspace_id for update;
  if v_item.id is null then raise exception 'not an item of this business' using errcode = 'DKG04'; end if;
  if v_item.stock_revision <> p_expected_revision then
    raise exception 'the stock configuration of this item changed since it was read' using errcode = 'DKG10';
  end if;

  select coalesce(array_agg(nullif(y ->> 'id', '')::uuid), array[]::uuid[]) into v_recoded
    from jsonb_array_elements(p_variants) y where y ? 'codes' and nullif(y ->> 'id', '') is not null;
  for e in select value from jsonb_array_elements(p_variants) loop
    i := i + 1;
    v_values := e -> 'values';
    if coalesce(jsonb_typeof(v_values), '') <> 'object' or v_values = '{}'::jsonb then
      perform public.stock_config_refuse(format('variants[%s].values', i - 1), 'variant_values_missing');
    end if;
    v_price := nullif(e ->> 'price_cents', '')::int;
    if v_price is not null and v_price < 0 then
      perform public.stock_config_refuse(format('variants[%s].price_cents', i - 1), 'price_invalid');
    end if;
    -- every pair names a dimension and one of its values, of this business
    for v_pairs in select k as dimension_id, val as value_id from jsonb_each_text(v_values) as t(k, val) loop
      if not exists (select 1 from public.item_dimension_values x
           where x.id = v_pairs.value_id::uuid and x.dimension_id = v_pairs.dimension_id::uuid
             and x.workspace_id = p_workspace_id) then
        perform public.stock_config_refuse(format('variants[%s].values', i - 1), 'value_foreign');
      end if;
    end loop;
    select string_agg(k || ':' || val, ',' order by k) into v_canonical from jsonb_each_text(v_values) as t(k, val);
    if v_canonical = any (v_seen) then
      perform public.stock_config_refuse(format('variants[%s].values', i - 1), 'variant_combination_duplicate');
    end if;
    v_seen := v_seen || v_canonical;
    v_vid := nullif(e ->> 'id', '')::uuid;
    if v_vid is not null then
      select canonical into v_old from public.item_variants
       where id = v_vid and item_id = p_item_id and workspace_id = p_workspace_id;
      if v_old is null then
        perform public.stock_config_refuse(format('variants[%s].id', i - 1), 'variant_unknown');
      end if;
      if v_old <> v_canonical then
        select exists (select 1 from public.stock_movements where variant_id = v_vid)
            or exists (select 1 from public.stock_balances where variant_id = v_vid)
            or exists (select 1 from public.stock_lots where variant_id = v_vid)
            or exists (select 1 from public.item_codes where variant_id = v_vid)
          into v_used;
        if v_used then
          perform public.stock_config_refuse(format('variants[%s].values', i - 1), 'variant_in_use');
        end if;
      end if;
    end if;
    if exists (select 1 from public.item_variants x where x.item_id = p_item_id and x.canonical = v_canonical
                and x.id is distinct from v_vid) then
      perform public.stock_config_refuse(format('variants[%s].values', i - 1), 'variant_combination_duplicate');
    end if;
    -- the codes of a variant are its complete list; a caller that does not send them leaves them as they are
    if e ? 'codes' then
      if jsonb_typeof(e -> 'codes') <> 'array' then perform public.stock_config_refuse('request', 'malformed'); end if;
      n := 0;
      for c in select value from jsonb_array_elements(e -> 'codes') loop
        v_code := public.item_code_check(p_workspace_id, p_item_id, format('variants[%s].codes[%s]', i - 1, n), c);
        if nullif(c ->> 'unit', '') is not null
           and not exists (select 1 from public.item_units u where u.item_id = p_item_id and u.unit = c ->> 'unit') then
          perform public.stock_config_refuse(format('variants[%s].codes[%s].unit', i - 1, n), 'unit_unknown');
        end if;
        if v_code = any (v_codes_seen)
           or exists (select 1 from public.item_codes x where x.item_id = p_item_id and x.code = v_code
                       and (x.variant_id is null or not (x.variant_id = any (v_recoded)))) then
          perform public.stock_config_refuse(format('variants[%s].codes[%s].code', i - 1, n), 'code_duplicate');
        end if;
        v_codes_seen := v_codes_seen || v_code;
        n := n + 1;
      end loop;
    end if;
  end loop;

  -- a variant with stock stays active: deactivating one strands its stock
  if exists (select 1 from public.item_variants x
               join public.stock_balances b on b.variant_id = x.id and b.quantity <> 0
              where x.item_id = p_item_id and x.active
                and x.id not in (select nullif(y ->> 'id', '')::uuid from jsonb_array_elements(p_variants) y
                                  where nullif(y ->> 'id', '') is not null
                                    and coalesce((y ->> 'active')::boolean, true))) then
    -- "at" names the first such line that was sent; an app that does not know it goes on reading "field"
    perform public.refuse('DKG11', jsonb_strip_nulls(jsonb_build_object('field', 'variants', 'reason', 'variant_has_stock', 'at',
      (select format('variants[%s].active', min(t.nr) - 1) from jsonb_array_elements(p_variants) with ordinality t(y, nr)
        where not coalesce((t.y ->> 'active')::boolean, true)
          and exists (select 1 from public.stock_balances b where b.variant_id = nullif(t.y ->> 'id', '')::uuid and b.quantity <> 0)
       having min(t.nr) is not null))), 'a variant with stock stays in use');
  end if;
  -- an item with active variants is never moved without one: stock that has
  -- none is counted out first and received per variant
  if exists (select 1 from jsonb_array_elements(p_variants) y where coalesce((y ->> 'active')::boolean, true))
     and exists (select 1 from public.stock_balances b where b.item_id = p_item_id and b.variant_id is null and b.quantity <> 0) then
    perform public.stock_config_refuse('variants', 'stock_without_variant');
  end if;

  -- all of them go before the first is written: two variants may have changed codes with each other
  delete from public.item_codes where item_id = p_item_id and variant_id = any (v_recoded);
  i := 0;
  for e in select value from jsonb_array_elements(p_variants) loop
    i := i + 1;
    v_values := e -> 'values';
    select string_agg(k || ':' || val, ',' order by k) into v_canonical from jsonb_each_text(v_values) as t(k, val);
    v_vid := nullif(e ->> 'id', '')::uuid;
    if v_vid is null then
      insert into public.item_variants (workspace_id, item_id, canonical, price_cents, active)
      values (p_workspace_id, p_item_id, v_canonical, nullif(e ->> 'price_cents', '')::int, coalesce((e ->> 'active')::boolean, true))
      returning id into v_new;
    else
      update public.item_variants set canonical = v_canonical, price_cents = nullif(e ->> 'price_cents', '')::int,
             active = coalesce((e ->> 'active')::boolean, true)
       where id = v_vid returning id into v_new;
      delete from public.item_variant_values where variant_id = v_new;
    end if;
    insert into public.item_variant_values (workspace_id, variant_id, dimension_id, value_id)
    select p_workspace_id, v_new, k::uuid, val::uuid from jsonb_each_text(v_values) as t(k, val);
    insert into public.item_codes (workspace_id, item_id, unit, code, kind, variant_id)
    select p_workspace_id, p_item_id, nullif(x ->> 'unit', ''), btrim(x ->> 'code'), x ->> 'kind', v_new
      from jsonb_array_elements(case when e ? 'codes' then e -> 'codes' else '[]'::jsonb end) x;
    v_ids := v_ids || v_new;
  end loop;
  update public.item_variants set active = false
   where item_id = p_item_id and not (id = any (v_ids));
  update public.services set stock_revision = stock_revision + 1 where id = p_item_id;
  v_result := jsonb_build_object('item_id', p_item_id, 'revision', p_expected_revision + 1, 'replayed', false);
  perform public.request_finish(p_workspace_id, p_request_id, 'item_variants_save', v_digest, v_result);
  return v_result;
end;
$function$;

-- restates 1194: 22 of 249 lines change
CREATE OR REPLACE FUNCTION public.save_stock_item_v1(p_workspace_id uuid, p_item_id uuid, p_expected_revision integer, p_request_id uuid, p_item jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_item public.services;
  v_inventory text;
  v_tracking text;
  v_shelf int;
  v_stockable boolean;
  v_units jsonb := coalesce(p_item -> 'units', '[]'::jsonb);
  v_codes jsonb := coalesce(p_item -> 'codes', '[]'::jsonb);
  v_units_given boolean := p_item ? 'units';
  v_codes_given boolean := p_item ? 'codes';
  e jsonb;
  i int := 0;
  v_unit text;
  v_num bigint;
  v_den bigint;
  v_code text;
  v_seen text[] := array[]::text[];
  v_resulting text[];
  v_codes_seen text[] := array[]::text[];
  v_buys int := 0;
  v_sells int := 0;
  v_dim_old text;
  v_dim_new text;
  v_result jsonb;
  v_kept_codes jsonb;
  -- the caller sends the codes of the item itself; those of its variants are saved with the variants
  v_variants_kept boolean := coalesce(p_item ->> 'variant_codes', '') = 'kept';
begin
  v_me := public.stock_config_actor(p_workspace_id);
  if p_request_id is null or p_expected_revision is null
     or coalesce(jsonb_typeof(p_item), '') <> 'object'
     or jsonb_typeof(v_units) <> 'array' or jsonb_typeof(v_codes) <> 'array'
     or jsonb_array_length(v_units) > 50 or jsonb_array_length(v_codes) > 1000 then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  v_digest := md5('stock_item_save|' || p_item_id::text || '|' || p_expected_revision::text || '|' || p_item::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'stock_item_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;

  select * into v_item from public.services
   where id = p_item_id and workspace_id = p_workspace_id for update;
  if v_item.id is null then
    raise exception 'not an item of this business' using errcode = 'DKG04';
  end if;
  if v_item.stock_revision <> p_expected_revision then
    raise exception 'the stock configuration of this item changed since it was read' using errcode = 'DKG10';
  end if;

  v_stockable := public.stock_config_bool(p_item, 'stockable', 'stockable', v_item.stockable);
  v_inventory := coalesce(nullif(p_item ->> 'inventory_unit', ''), v_item.inventory_unit);
  v_tracking := coalesce(nullif(p_item ->> 'tracking', ''), v_item.tracking);
  v_shelf := case when p_item ? 'shelf_life_days' then public.stock_config_int(p_item, 'shelf_life_days', 'shelf_life_days')
                  else v_item.shelf_life_days end;
  if (v_inventory is distinct from v_item.inventory_unit or v_tracking is distinct from v_item.tracking)
     and exists (select 1 from public.stock_movements m where m.item_id = v_item.id) then
    raise exception 'this item has stock movements: its unit and tracking stay as they were written'
      using errcode = 'DKG08';
  end if;
  if not exists (select 1 from public.workspace_units where workspace_id = p_workspace_id and code = v_inventory and not archived) then
    perform public.stock_config_refuse('inventory_unit', 'unit_unknown');
  end if;
  if v_tracking not in ('none', 'lot', 'expiry', 'serial') then
    perform public.stock_config_refuse('tracking', 'tracking_unsupported');
  end if;
  if v_tracking = 'serial' and not public.feature_effective(p_workspace_id, 'stockTags') then
    perform public.stock_config_refuse('tracking', 'tags_off');
  end if;
  if v_shelf is not null and v_shelf not between 1 and 36500 then
    perform public.stock_config_refuse('shelf_life_days', 'out_of_range');
  end if;
  if not v_stockable and v_item.stockable
     and exists (select 1 from public.stock_balances b where b.item_id = v_item.id and b.quantity <> 0) then
    perform public.stock_config_refuse('stockable', 'stock_on_hand');
  end if;
  if v_inventory <> v_item.inventory_unit
     and (case when v_units_given then jsonb_array_length(v_units) > 0
               else exists (select 1 from public.item_units u where u.item_id = p_item_id) end) then
    select dimension into v_dim_old from public.workspace_units where workspace_id = p_workspace_id and code = v_item.inventory_unit;
    select dimension into v_dim_new from public.workspace_units where workspace_id = p_workspace_id and code = v_inventory;
    if v_dim_old is distinct from v_dim_new then
      perform public.stock_config_refuse('inventory_unit', 'dimension_mismatch');
    end if;
  end if;

  for e in select value from jsonb_array_elements(v_units) loop
    i := i + 1;
    v_unit := btrim(coalesce(e ->> 'unit', ''));
    if char_length(v_unit) not between 1 and 30 then
      perform public.stock_config_refuse(format('units[%s].unit', i - 1), 'unit_unknown');
    end if;
    if not exists (select 1 from public.workspace_units where workspace_id = p_workspace_id and code = v_unit) then
      perform public.stock_config_refuse(format('units[%s].unit', i - 1), 'unit_unknown');
    end if;
    if v_unit = v_inventory then
      perform public.stock_config_refuse(format('units[%s].unit', i - 1), 'registry_unit');
    end if;
    if v_unit = any (v_seen) then
      perform public.stock_config_refuse(format('units[%s].unit', i - 1), 'unit_duplicate');
    end if;
    v_seen := v_seen || v_unit;
    begin
      v_num := (e ->> 'factor_num')::bigint;
    exception when invalid_text_representation or numeric_value_out_of_range then
      perform public.stock_config_refuse(format('units[%s].factor_num', i - 1), 'factor_invalid');
    end;
    begin
      v_den := (e ->> 'factor_den')::bigint;
    exception when invalid_text_representation or numeric_value_out_of_range then
      perform public.stock_config_refuse(format('units[%s].factor_den', i - 1), 'factor_invalid');
    end;
    if v_num is null or v_num <= 0 or v_num > 1000000000 then
      perform public.stock_config_refuse(format('units[%s].factor_num', i - 1), 'factor_invalid');
    end if;
    if v_den is null or v_den <= 0 or v_den > 1000000000 then
      perform public.stock_config_refuse(format('units[%s].factor_den', i - 1), 'factor_invalid');
    end if;
    if nullif(e ->> 'price_cents', '') is not null
       and ((e ->> 'price_cents') !~ '^[0-9]{1,10}$' or (e ->> 'price_cents')::bigint > 2000000000) then
      perform public.stock_config_refuse(format('units[%s].price_cents', i - 1), 'price_invalid');
    end if;
    if public.stock_config_bool(e, 'default_purchase', format('units[%s].default_purchase', i - 1), false) then v_buys := v_buys + 1; end if;
    if public.stock_config_bool(e, 'default_sale', format('units[%s].default_sale', i - 1), false) then v_sells := v_sells + 1; end if;
  end loop;
  if v_buys > 1 then perform public.stock_config_refuse('units', 'default_purchase_twice'); end if;
  if v_sells > 1 then perform public.stock_config_refuse('units', 'default_sale_twice'); end if;

  -- the units the item will have: the request's, or what it has now
  v_resulting := case when v_units_given then v_seen
                      else coalesce((select array_agg(u.unit) from public.item_units u where u.item_id = p_item_id), array[]::text[]) end;

  if v_codes_given then
    if v_variants_kept then
      for e in select jsonb_build_object('n', t.nr - 1) from jsonb_array_elements(v_codes) with ordinality t(y, nr)
                 join public.item_codes c on c.item_id = p_item_id and c.variant_id is not null and c.code = btrim(t.y ->> 'code') order by t.nr loop
        perform public.stock_config_refuse(format('codes[%s].code', e ->> 'n'), 'code_duplicate');
      end loop;
      -- behind the caller's own, so that its codes keep their numbers in a refusal
      select v_codes || coalesce(jsonb_agg(jsonb_build_object('code', c.code, 'kind', c.kind, 'unit', c.unit, 'variant_id', c.variant_id)), '[]'::jsonb)
        into v_codes from public.item_codes c where c.item_id = p_item_id and c.variant_id is not null;
    else
      -- a caller that does not say which variant a code names does not know it: the code goes on naming it
      select coalesce(jsonb_agg(case when c.variant_id is null or t.y ? 'variant_id' then t.y
                                     else t.y || jsonb_build_object('variant_id', c.variant_id) end order by t.nr), '[]'::jsonb)
        into v_codes from jsonb_array_elements(v_codes) with ordinality t(y, nr)
        left join public.item_codes c on c.item_id = p_item_id and c.code = btrim(t.y ->> 'code');
    end if;
  end if;

  i := 0;
  for e in select value from jsonb_array_elements(v_codes) loop
    i := i + 1;
    v_code := btrim(coalesce(e ->> 'code', ''));
    v_unit := nullif(btrim(coalesce(e ->> 'unit', '')), '');
    if nullif(e ->> 'variant_id', '') is not null and not exists (select 1 from public.item_variants x
         where x.id = nullif(e ->> 'variant_id', '')::uuid and x.workspace_id = p_workspace_id and x.item_id = p_item_id) then
      perform public.stock_config_refuse(format('codes[%s].variant_id', i - 1), 'variant_unknown');
    end if;
    perform public.item_code_check(p_workspace_id, p_item_id, format('codes[%s]', i - 1), e);
    if v_unit is not null and not (v_unit = any (v_resulting)) then
      perform public.stock_config_refuse(format('codes[%s].unit', i - 1), 'unit_unknown');
    end if;
    if v_code = any (v_codes_seen) then
      perform public.stock_config_refuse(format('codes[%s].code', i - 1), 'code_duplicate');
    end if;
    v_codes_seen := v_codes_seen || v_code;
  end loop;

  -- a code the request does not mention keeps its unit: that unit stays
  if v_units_given and not v_codes_given and exists (select 1 from public.item_codes c
       where c.item_id = p_item_id and c.unit is not null and not (c.unit = any (v_seen))) then
    perform public.stock_config_refuse('units', 'code_unit_removed');
  end if;

  -- Everything is valid: the first movement's unit and tracking guard (DKG08)
  -- still decides the inventory unit and the tracking of an item in use.
  if v_units_given and exists (select 1 from public.supplier_item_mappings mp
        where mp.item_id = p_item_id and mp.purchase_unit is not null and not (mp.purchase_unit = any (v_seen))) then
    perform public.stock_config_refuse('units', 'unit_in_use');
  end if;
  if v_units_given and exists (select 1 from public.customer_item_codes cc
        where cc.item_id = p_item_id and cc.unit is not null and not (cc.unit = any (v_seen))) then
    perform public.stock_config_refuse('units', 'unit_in_use');
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('code', c.code, 'kind', c.kind, 'unit', c.unit, 'variant_id', c.variant_id)), '[]'::jsonb)
    into v_kept_codes from public.item_codes c where c.item_id = p_item_id;
  update public.services
     set stockable = v_stockable,
         purchasable = public.stock_config_bool(p_item, 'purchasable', 'purchasable', purchasable),
         sellable = public.stock_config_bool(p_item, 'sellable', 'sellable', sellable),
         inventory_unit = v_inventory, tracking = v_tracking, shelf_life_days = v_shelf,
         tag_mode = case when v_tracking = 'serial' then 'per_unit' else tag_mode end,
         group_overrides = case when group_id is null then group_overrides else
           (select coalesce(array_agg(distinct x), '{}'::text[]) from unnest(group_overrides || array_remove(array[
              case when v_tracking is distinct from v_item.tracking then 'tracking' end,
              case when v_inventory is distinct from v_item.inventory_unit then 'inventory_unit' end,
              case when v_shelf is distinct from v_item.shelf_life_days then 'shelf_life_days' end], null)) x) end,
         stock_revision = stock_revision + 1
   where id = p_item_id;
  if v_units_given or v_codes_given then
    delete from public.item_codes where item_id = p_item_id and (v_codes_given or v_units_given);
  end if;
  if v_units_given then
    delete from public.item_units where item_id = p_item_id and not (unit = any (v_seen));
    update public.item_units set default_purchase = false, default_sale = false where item_id = p_item_id;
  end if;
  for e in select value from jsonb_array_elements(case when v_units_given then v_units else '[]'::jsonb end) loop
    insert into public.item_units (workspace_id, item_id, unit, factor_num, factor_den, default_purchase, default_sale, price_cents)
    values (p_workspace_id, p_item_id, btrim(e ->> 'unit'), (e ->> 'factor_num')::bigint, (e ->> 'factor_den')::bigint,
            coalesce((e ->> 'default_purchase')::boolean, false), coalesce((e ->> 'default_sale')::boolean, false),
            nullif(e ->> 'price_cents', '')::bigint)
    on conflict (item_id, unit) do update
      set factor_num = excluded.factor_num, factor_den = excluded.factor_den,
          default_purchase = excluded.default_purchase, default_sale = excluded.default_sale, price_cents = excluded.price_cents;
  end loop;
  -- an item's codes are rewritten with its units (a code may name a unit): when
  -- only the units are sent, the codes already kept are put back
  for e in select value from jsonb_array_elements(case when v_codes_given then v_codes else v_kept_codes end) loop
    insert into public.item_codes (workspace_id, item_id, unit, code, kind, variant_id)
    values (p_workspace_id, p_item_id, nullif(btrim(coalesce(e ->> 'unit', '')), ''), btrim(e ->> 'code'), e ->> 'kind',
            nullif(e ->> 'variant_id', '')::uuid);
  end loop;

  -- COMPATIBILITY (dropped with the next major version): the unit an older editor flags as the default sale or purchase unit becomes the
  -- item's own value, where the caller may see the finances (what an item sells for is theirs); it is the same value item_units_save_v1 keeps
  if v_units_given and public.has_permission(p_workspace_id, 'manageServices') and public.has_permission(p_workspace_id, 'viewFinances') then
    update public.services s
       set default_sale_unit = u.unit, default_sale_factor_num = u.factor_num, default_sale_factor_den = u.factor_den,
           default_sale_price_cents = u.price_cents
      from public.item_units u where u.item_id = s.id and u.default_sale and s.id = p_item_id;
    update public.services s
       set default_purchase_unit = u.unit, default_purchase_factor_num = u.factor_num, default_purchase_factor_den = u.factor_den
      from public.item_units u where u.item_id = s.id and u.default_purchase and s.id = p_item_id;
  end if;
  v_result := jsonb_build_object('item_id', p_item_id, 'revision', p_expected_revision + 1, 'replayed', false);
  perform public.request_finish(p_workspace_id, p_request_id, 'stock_item_save', v_digest, v_result);
  return v_result;
end;
$function$;

revoke execute on function public.item_code_check(uuid, uuid, text, jsonb) from public, anon, authenticated;
revoke execute on function public.save_item_variants_v1(uuid, uuid, integer, uuid, jsonb) from public, anon;
revoke execute on function public.save_stock_item_v1(uuid, uuid, integer, uuid, jsonb) from public, anon;
grant execute on function public.save_item_variants_v1(uuid, uuid, integer, uuid, jsonb) to authenticated;
grant execute on function public.save_stock_item_v1(uuid, uuid, integer, uuid, jsonb) to authenticated;

select public.set_deskilo_schema_version(1528);
