-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (the two quantities of a put-away's answer are JSON text instead of JSON numbers. An app of the last release reads
--  them as text already, and failed on the numbers after the goods were booked: with this file it reads the answer.)
--
-- A put-away answers its quantities exactly.
--
--   * stock_put_away_apply answers entered_quantity and inventory_quantity of each allocation as text, as every other
--     read of the goods ledger does. put_away_receipt_v1 and record_receipt_and_put_away_v1 pass its answer on.
--   * Nothing is booked differently. An answer kept for a repeated request id before this file still holds numbers; the
--     app reads both.
--   * The four catch-alls of the function name what they answer: a unit without a factor (DKG02, DKG04, DKG05), a text
--     that is no date, and the four refusals of pieces (DKG22, DKG23, DKG25, DKG26). Any other error passes through as it came.

-- restates 0840: 8 of 320 lines change
create or replace function public.stock_put_away_apply(p_workspace_id uuid, p_actor uuid, p_command uuid, p_receipt_id uuid, p_allocations jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_receipt public.purchase_order_receipts;
  v_order public.purchase_orders;
  v_supplier text;
  v_currency text;
  e jsonb;
  i int := 0;
  v_rl public.purchase_order_receipt_lines;
  v_ol public.purchase_order_lines;
  v_item public.services;
  v_unit text;
  v_entered numeric;
  v_inv numeric;
  v_fac record;
  v_var uuid;
  v_loc uuid;
  v_lot_meta jsonb;
  v_cost jsonb;
  v_group text;
  v_key text;
  v_plan jsonb := '[]'::jsonb;
  v_ids uuid[] := array[]::uuid[];
  v_resolved uuid[] := array[]::uuid[];
  v_r1 uuid;
  v_r2 uuid;
  v_running jsonb := '{}'::jsonb;
  v_have numeric;
  v_eunit text;
  v_el numeric;
  v_lnum bigint;
  v_lden bigint;
  v_expires date;
  v_state text;
  v_total bigint;
  v_cur text;
  v_rate numeric;
  v_src text;
  v_groups jsonb := '{}'::jsonb;
  g record;
  v_lot uuid;
  p jsonb;
  v_mv uuid;
  v_out jsonb := '[]'::jsonb;
  v_aid uuid;
  v_from uuid := public.stock_place(p_workspace_id, 'supplier');
  v_wscur text;
  v_gqty numeric;
  v_gentered numeric;
  v_first jsonb;
  v_line jsonb;
  v_lines jsonb := '[]'::jsonb;
  v_seen jsonb := '{}'::jsonb;
  v_moved jsonb;
  v_m jsonb;
begin
  if coalesce(jsonb_typeof(p_allocations), '') <> 'array' or jsonb_array_length(p_allocations) not between 1 and 200 then
    perform public.stock_config_refuse('allocations', 'malformed');
  end if;
  select * into v_receipt from public.purchase_order_receipts where id = p_receipt_id and workspace_id = p_workspace_id;
  if v_receipt.id is null then perform public.stock_config_refuse('receipt', 'receipt_unknown'); end if;
  select * into v_order from public.purchase_orders where id = v_receipt.order_id;
  select coalesce(s.name, '') into v_supplier from public.suppliers s where s.id = v_order.supplier_id;
  select currency_code into v_wscur from public.workspaces where id = p_workspace_id;

  -- the receipt lines this command touches, resolved once and locked in one order
  for e in select value from jsonb_array_elements(p_allocations) loop
    i := i + 1;
    if jsonb_typeof(e) <> 'object' then
      perform public.stock_config_refuse(format('allocations[%s]', i - 1), 'malformed');
    end if;
    if (e ? 'receipt_line_id' and (e ->> 'receipt_line_id') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$')
       or (e ? 'line_no' and (e ->> 'line_no') !~ '^[0-9]{1,4}$') then
      perform public.stock_config_refuse(format('allocations[%s].line', i - 1), 'malformed');
    end if;
    v_r1 := null; v_r2 := null;
    if e ? 'receipt_line_id' then
      select rl.id into v_r1 from public.purchase_order_receipt_lines rl
       where rl.receipt_id = p_receipt_id and rl.workspace_id = p_workspace_id
         and rl.id = (e ->> 'receipt_line_id')::uuid;
    end if;
    if e ? 'line_no' then
      select rl.id into v_r2 from public.purchase_order_receipt_lines rl
        join public.purchase_order_lines ol on ol.id = rl.order_line_id
       where rl.receipt_id = p_receipt_id and rl.workspace_id = p_workspace_id
         and ol.line_no = (e ->> 'line_no')::int;
    end if;
    if e ? 'receipt_line_id' and e ? 'line_no' and v_r1 is distinct from v_r2 then
      perform public.stock_config_refuse(format('allocations[%s].line', i - 1), 'line_conflict');
    end if;
    if coalesce(v_r1, v_r2) is null then
      perform public.stock_config_refuse(format('allocations[%s].line', i - 1), 'line_unknown');
    end if;
    v_resolved := v_resolved || coalesce(v_r1, v_r2);
    v_ids := v_ids || coalesce(v_r1, v_r2);
  end loop;
  perform 1 from public.purchase_order_receipt_lines where id = any (v_ids) order by id for update;

  i := 0;
  for e in select value from jsonb_array_elements(p_allocations) loop
    i := i + 1;
    select rl.* into v_rl from public.purchase_order_receipt_lines rl where rl.id = v_resolved[i];
    select * into v_ol from public.purchase_order_lines where id = v_rl.order_line_id;
    select * into v_item from public.services
     where id = v_ol.service_id and workspace_id = p_workspace_id and stockable;
    if v_item.id is null then
      perform public.stock_config_refuse(format('allocations[%s].line', i - 1), 'item_not_stocked');
    end if;
    v_unit := coalesce(nullif(v_ol.unit, ''), v_item.inventory_unit);
    begin
      perform public.stock_to_inventory(v_item.id, v_unit, 1);
      select * into v_fac from public.stock_unit_factor(v_item.id, v_unit);
      if v_fac.num is null then raise exception 'no factor' using errcode = 'DKG05'; end if;
    exception when sqlstate 'DKG02' or sqlstate 'DKG04' or sqlstate 'DKG05' then
      perform public.stock_config_refuse(format('allocations[%s].line', i - 1), 'unit_unmapped');
    end;
    v_lnum := v_fac.num;
    v_lden := v_fac.den;
    v_eunit := coalesce(nullif(btrim(e ->> 'unit'), ''), v_unit);
    if v_eunit <> v_unit then
      begin
        perform public.stock_to_inventory(v_item.id, v_eunit, 1);
        select * into v_fac from public.stock_unit_factor(v_item.id, v_eunit);
        if v_fac.num is null then raise exception 'no factor' using errcode = 'DKG05'; end if;
      exception when sqlstate 'DKG02' or sqlstate 'DKG04' or sqlstate 'DKG05' then
        perform public.stock_config_refuse(format('allocations[%s].unit', i - 1), 'unit_unmapped');
      end;
    end if;
    if coalesce(e ->> 'quantity', '') !~ '^[0-9]{1,12}(\.[0-9]{1,6})?$' then
      perform public.stock_config_refuse(format('allocations[%s].quantity', i - 1), 'quantity_invalid');
    end if;
    v_entered := (e ->> 'quantity')::numeric;
    if v_entered <= 0 then
      perform public.stock_config_refuse(format('allocations[%s].quantity', i - 1), 'quantity_invalid');
    end if;
    v_have := coalesce((select sum(case when a.entered_unit = v_unit then a.entered_quantity else a.entered_quantity * a.factor_num / a.factor_den * v_lden / v_lnum end) from public.stock_receipt_allocations a
                         where a.receipt_line_id = v_rl.id), 0)
              + coalesce((v_running ->> v_rl.id::text)::numeric, 0);
    v_el := case when v_eunit = v_unit then v_entered else v_entered * v_fac.num / v_fac.den * v_lden / v_lnum end;
    if round(v_have + v_el, 6) > v_rl.quantity then
      perform public.stock_config_refuse(format('allocations[%s].quantity', i - 1), 'over_allocated');
    end if;
    v_running := v_running || jsonb_build_object(v_rl.id::text, coalesce((v_running ->> v_rl.id::text)::numeric, 0) + v_el);
    -- from the same factor that is frozen with the allocation
    v_inv := round(v_entered * v_fac.num / v_fac.den, 6);
    if v_inv <= 0 then
      perform public.stock_config_refuse(format('allocations[%s].quantity', i - 1), 'quantity_invalid');
    end if;

    if nullif(e ->> 'variant_id', '') is not null and (e ->> 'variant_id') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
      perform public.stock_config_refuse(format('allocations[%s].variant_id', i - 1), 'variant_unknown');
    end if;
    v_var := nullif(e ->> 'variant_id', '')::uuid;
    if v_var is not null and not exists (select 1 from public.item_variants x
         where x.id = v_var and x.item_id = v_item.id and x.workspace_id = p_workspace_id and x.active) then
      perform public.stock_config_refuse(format('allocations[%s].variant_id', i - 1), 'variant_unknown');
    end if;
    if v_var is null and exists (select 1 from public.item_variants x where x.item_id = v_item.id and x.active) then
      perform public.stock_config_refuse(format('allocations[%s].variant_id', i - 1), 'variant_required');
    end if;
    v_loc := case when (e ->> 'location_id') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then (e ->> 'location_id')::uuid end;
    if v_loc is null or not exists (select 1 from public.stock_locations l
         where l.id = v_loc and l.workspace_id = p_workspace_id and l.active and not public.stock_place_is_virtual(l.id) and l.kind <> 'in_transit') then
      perform public.stock_config_refuse(format('allocations[%s].location_id', i - 1), 'location_foreign');
    end if;

    v_group := coalesce(nullif(e ->> 'group', ''), '1');
    v_key := v_rl.id::text || '|' || coalesce(v_var::text, '') || '|' || v_group;
    v_lot_meta := coalesce(e -> 'lot', '{}'::jsonb);
    v_cost := coalesce(e -> 'cost', '{"state": "unknown"}'::jsonb);
    if jsonb_typeof(v_lot_meta) <> 'object' or jsonb_typeof(v_cost) <> 'object' then
      perform public.stock_config_refuse(format('allocations[%s].cost', i - 1), 'cost_invalid');
    end if;
    if v_groups ? v_key then
      -- later members of a group may repeat the first's lot and cost, or omit them
      v_first := v_groups -> v_key;
      if (e ? 'lot' and v_lot_meta is distinct from v_first -> 'lot')
         or (e ? 'cost' and v_cost is distinct from v_first -> 'cost') then
        perform public.stock_config_refuse(format('allocations[%s].group', i - 1), 'lot_group_conflict');
      end if;
    else
      if v_item.tracking in ('lot', 'expiry') and btrim(coalesce(v_lot_meta ->> 'code', '')) = '' then
        perform public.stock_config_refuse(format('allocations[%s].lot.code', i - 1), 'lot_code_required');
      end if;
      if char_length(coalesce(v_lot_meta ->> 'code', '')) > 64 then
        perform public.stock_config_refuse(format('allocations[%s].lot.code', i - 1), 'lot_code_required');
      end if;
      if v_item.tracking = 'expiry' and nullif(v_lot_meta ->> 'expires_on', '') is null then
        perform public.stock_config_refuse(format('allocations[%s].lot.expires_on', i - 1), 'expiry_required');
      end if;
      if nullif(v_lot_meta ->> 'expires_on', '') is not null then
        begin
          v_expires := (v_lot_meta ->> 'expires_on')::date;
        exception when invalid_datetime_format or datetime_field_overflow or invalid_parameter_value then
          perform public.stock_config_refuse(format('allocations[%s].lot.expires_on', i - 1), 'expiry_malformed');
        end;
      end if;
      v_state := coalesce(v_cost ->> 'state', 'unknown');
      if v_state not in ('unknown', 'known', 'order_price') then
        perform public.stock_config_refuse(format('allocations[%s].cost', i - 1), 'cost_invalid');
      end if;
      if v_state = 'known' then
        if coalesce(v_cost ->> 'total_cost_minor', '') !~ '^[0-9]{1,15}$' then
          perform public.stock_config_refuse(format('allocations[%s].cost', i - 1), 'cost_invalid');
        end if;
        if (nullif(v_cost ->> 'source_currency', '') is null) <> (nullif(v_cost ->> 'source_rate', '') is null)
           or (nullif(v_cost ->> 'source_currency', '') is not null and (v_cost ->> 'source_currency') !~ '^[A-Z]{3}$')
           or (nullif(v_cost ->> 'source_rate', '') is not null
               and ((v_cost ->> 'source_rate') !~ '^[0-9]{1,6}(\.[0-9]{1,10})?$' or (v_cost ->> 'source_rate')::numeric <= 0)) then
          perform public.stock_config_refuse(format('allocations[%s].cost', i - 1), 'cost_invalid');
        end if;
      end if;
      if v_state = 'order_price' then
        -- a rate is for an order in another currency: never for the business's own
        if nullif(v_cost ->> 'source_rate', '') is not null
           and (v_order.currency = v_wscur
                or (v_cost ->> 'source_rate') !~ '^[0-9]{1,6}(\.[0-9]{1,10})?$'
                or (v_cost ->> 'source_rate')::numeric <= 0) then
          perform public.stock_config_refuse(format('allocations[%s].cost', i - 1), 'cost_invalid');
        end if;
        if v_order.currency <> v_wscur and nullif(v_cost ->> 'source_rate', '') is null then
          perform public.stock_config_refuse(format('allocations[%s].cost', i - 1), 'cost_rate_missing');
        end if;
      end if;
      v_groups := v_groups || jsonb_build_object(v_key, jsonb_build_object('lot', v_lot_meta, 'cost', v_cost));
    end if;

    v_plan := v_plan || jsonb_build_array(jsonb_build_object(
      'i', i, 'key', v_key, 'receipt_line_id', v_rl.id, 'order_line_id', v_ol.id, 'item_id', v_item.id,
      'variant_id', v_var, 'unit', v_eunit, 'entered', v_entered, 'entered_line', v_el, 'inv', v_inv, 'num', v_fac.num, 'den', v_fac.den,
      'location_id', v_loc, 'line_text', coalesce(nullif(v_ol.description, ''), v_item.name),
      'unit_price_cents', v_ol.unit_price_cents, 'units', e -> 'units'));
  end loop;

  -- one new lot per group: its quantity and (for the order price) its cost
  -- follow from every member of the group
  for g in select k as key from jsonb_object_keys(v_groups) k loop
    select sum((x ->> 'inv')::numeric), sum((x ->> 'entered_line')::numeric)
      into v_gqty, v_gentered
      from jsonb_array_elements(v_plan) x where x ->> 'key' = g.key;
    v_cost := v_groups -> g.key -> 'cost';
    v_lot_meta := v_groups -> g.key -> 'lot';
    v_state := coalesce(v_cost ->> 'state', 'unknown');
    if v_state = 'known' then
      v_total := (v_cost ->> 'total_cost_minor')::bigint;
      v_cur := nullif(v_cost ->> 'source_currency', '');
      v_rate := nullif(v_cost ->> 'source_rate', '')::numeric;
      v_src := 'entered';
    elsif v_state = 'order_price' then
      v_rate := case when v_order.currency <> v_wscur then (v_cost ->> 'source_rate')::numeric end;
      -- the line price is in the order currency's minor units: the cost is in the business's,
      -- by the rate between the currencies' major units and each one's own number of minor digits
      v_total := round((select min((x ->> 'unit_price_cents')::numeric) from jsonb_array_elements(v_plan) x where x ->> 'key' = g.key)
                       * v_gentered * coalesce(v_rate, 1)
                       * power(10::numeric, public.currency_minor_digits(v_wscur) - public.currency_minor_digits(v_order.currency)));
      v_cur := case when v_order.currency <> v_wscur then v_order.currency end;
      v_src := 'order_price';
    else
      v_total := 0; v_cur := null; v_rate := null; v_src := null;
    end if;
    v_groups := v_groups || jsonb_build_object(g.key, (v_groups -> g.key) || jsonb_build_object('new_lot', jsonb_build_object(
      'code', coalesce(v_lot_meta ->> 'code', ''), 'expires_on', nullif(v_lot_meta ->> 'expires_on', ''),
      'cost_state', case when v_state = 'unknown' then 'unknown' else 'known' end, 'cost_source', v_src,
      'total_cost_minor', case when v_state = 'unknown' then null else v_total end,
      'source_currency', v_cur, 'source_rate', v_rate, 'quantity_received', v_gqty)));
  end loop;

  for p in select value from jsonb_array_elements(v_plan) loop
    v_line := jsonb_build_object('item_id', p ->> 'item_id', 'quantity', (p ->> 'entered'), 'unit', p ->> 'unit',
      'from', v_from, 'to', p ->> 'location_id', 'variant_id', p ->> 'variant_id',
      'receipt_line_id', p ->> 'receipt_line_id', 'lot_group', p ->> 'key');
    if p ? 'units' and jsonb_typeof(p -> 'units') <> 'null' then
      v_line := v_line || jsonb_build_object('units', p -> 'units');
    end if;
    if not (v_seen ? (p ->> 'key')) then
      v_line := v_line || jsonb_build_object('new_lot', v_groups -> (p ->> 'key') -> 'new_lot');
      v_seen := v_seen || jsonb_build_object(p ->> 'key', true);
    end if;
    v_lines := v_lines || jsonb_build_array(v_line);
  end loop;
  declare
    v_sqlstate text;
    v_msg text;
    v_detail text;
  begin
    v_moved := public.stock_apply_lines(p_workspace_id, p_actor, p_command, v_lines, 'receipt', now(), '{}'::jsonb, 'put_away');
  exception when sqlstate 'DKG22' or sqlstate 'DKG23' or sqlstate 'DKG25' or sqlstate 'DKG26' then
    get stacked diagnostics v_sqlstate = returned_sqlstate, v_msg = message_text, v_detail = pg_exception_detail;
    raise exception '%', v_msg using errcode = v_sqlstate,
      detail = (coalesce(nullif(v_detail, '')::jsonb, '{}'::jsonb)
                || jsonb_build_object('allocation', coalesce((nullif(v_detail, '')::jsonb ->> 'line')::int, 1) - 1))::text;
  end;

  for p in select value from jsonb_array_elements(v_plan) loop
    select m into v_m from jsonb_array_elements(v_moved) m where (m ->> 'line_no')::int = (p ->> 'i')::int limit 1;
    v_lot := (v_m ->> 'lot_id')::uuid;
    v_mv := (v_m ->> 'id')::uuid;
    insert into public.stock_receipt_allocations
      (workspace_id, receipt_id, receipt_line_id, order_line_id, item_id, variant_id, entered_unit, entered_quantity,
       factor_num, factor_den, inventory_quantity, lot_id, location_id, movement_id, command_request_id, part,
       order_reference, supplier_name, line_text)
    values (p_workspace_id, p_receipt_id, (p ->> 'receipt_line_id')::uuid, (p ->> 'order_line_id')::uuid,
            (p ->> 'item_id')::uuid, nullif(p ->> 'variant_id', '')::uuid, p ->> 'unit', (p ->> 'entered')::numeric,
            (p ->> 'num')::bigint, (p ->> 'den')::bigint, (p ->> 'inv')::numeric, v_lot,
            (p ->> 'location_id')::uuid, v_mv, p_command, (p ->> 'i')::int,
            coalesce(v_order.reference, ''), v_supplier, p ->> 'line_text')
    returning id into v_aid;
    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'id', v_aid, 'part', (p ->> 'i')::int, 'receipt_line_id', p ->> 'receipt_line_id', 'item_id', p ->> 'item_id',
      'variant_id', p ->> 'variant_id', 'lot_id', v_lot, 'location_id', p ->> 'location_id',
      'movement_id', v_mv, 'entered_quantity', p ->> 'entered', 'inventory_quantity', p ->> 'inv'));
  end loop;
  return v_out;
end;
$function$;
revoke execute on function public.stock_put_away_apply(uuid, uuid, uuid, uuid, jsonb) from public, anon, authenticated;

select public.set_deskilo_schema_version(1289);
