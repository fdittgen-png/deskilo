-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_apply_lines(p_workspace_id uuid, p_actor uuid, p_request_id uuid, p_lines jsonb, p_reason text, p_at timestamp with time zone, p_links jsonb, p_mode text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  e jsonb;
  v_no int := 0;
  v_ids uuid[] := array[]::uuid[];
  v_item public.services;
  v_from public.stock_locations;
  v_to public.stock_locations;
  v_entered numeric;
  v_unit text;
  v_qty numeric;
  v_lot uuid;
  v_var uuid;
  v_part int;
  v_out jsonb := '[]'::jsonb;
  v_id uuid;
  t record;
  v_transit uuid := public.stock_transit_place(p_workspace_id);
  v_today date := (public.business_now(p_workspace_id) at time zone coalesce(
    (select nullif(w.timezone, '') from public.workspaces w where w.id = p_workspace_id), 'UTC'))::date;
  v_ack boolean;
  v_ok boolean;
  v_fv boolean;
  v_tv boolean;
  v_groups jsonb := '{}'::jsonb;
  v_links jsonb;
begin
  -- taking goods out for use or as a loss is its own feature, by whichever door it comes
  if p_reason in ('consumption', 'loss') and not public.feature_effective(p_workspace_id, 'stockTakeOut') then
    raise exception 'taking goods out is off in this business' using errcode = 'DKG01';
  end if;
  -- every item locked first, in id order: opposing requests cannot deadlock
  for e in select value from jsonb_array_elements(p_lines) loop
    v_no := v_no + 1;
    if coalesce(e ->> 'item_id', '') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
      raise exception 'line %: not a stock item of this business', v_no using errcode = 'DKG04';
    end if;
    v_ids := v_ids || (e ->> 'item_id')::uuid;
  end loop;
  perform 1 from public.services where id = any (v_ids) and workspace_id = p_workspace_id order by id for update;
  declare
    v_tag text;
  begin
    for v_tag in
      select distinct public.stock_tag_normalize(u ->> 'tag') c
        from jsonb_array_elements(p_lines) l,
             jsonb_array_elements(case when jsonb_typeof(l -> 'units') = 'array' then l -> 'units' else '[]'::jsonb end) u
       where public.stock_tag_normalize(u ->> 'tag') is not null order by 1
    loop
      perform pg_advisory_xact_lock(hashtextextended('stock_tag:' || p_workspace_id::text || ':' || v_tag, 0));
    end loop;
  end;

  v_no := 0;
  for e in select value from jsonb_array_elements(p_lines) loop
    v_no := v_no + 1;
    -- a return keeps the number its line has in the return
    if p_mode = 'return' and coalesce(e ->> 'line_no', '') ~ '^[0-9]{1,6}$' then
      v_no := (e ->> 'line_no')::int;
    end if;
    select * into v_item from public.services
     where id = (e ->> 'item_id')::uuid and workspace_id = p_workspace_id and (stockable or p_mode in ('bridge', 'open', 'return', 'legacy', 'count'));
    if v_item.id is null then
      raise exception 'line %: not a stock item of this business', v_no using errcode = 'DKG04';
    end if;
    if coalesce(e ->> 'from', '') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
       or coalesce(e ->> 'to', '') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
      raise exception 'line %: a move goes from one place of this business to another', v_no using errcode = 'DKG05';
    end if;
    select * into v_from from public.stock_locations
     where id = (e ->> 'from')::uuid and workspace_id = p_workspace_id and (active or p_mode in ('bridge', 'open', 'return', 'legacy', 'count'));
    select * into v_to from public.stock_locations
     where id = (e ->> 'to')::uuid and workspace_id = p_workspace_id and (active or p_mode in ('bridge', 'open', 'return', 'legacy', 'count'));
    if v_from.id is null or v_to.id is null or v_from.id = v_to.id then
      raise exception 'line %: a move goes from one place of this business to another', v_no
        using errcode = 'DKG05';
    end if;
    v_fv := public.stock_place_is_virtual(v_from.id);
    v_tv := public.stock_place_is_virtual(v_to.id);
    -- what only put-away says about a line (its receipt line, its lot group, a lot's cost state and
    -- whole quantity) is never taken from a client's line: the generic door refuses it, and in
    -- put-away's own mode a receipt line must be one of this business's
    if p_mode <> 'put_away'
       and (e ? 'receipt_line_id' or e ? 'lot_group'
            or (jsonb_typeof(e -> 'new_lot') = 'object' and (e -> 'new_lot') ?| array['cost_state', 'cost_source', 'quantity_received']
                -- goods already on the shelves may cost what nobody knows any more: that word, and nothing beside it
                and not coalesce(p_reason = 'opening' and e -> 'new_lot' ->> 'cost_state' = 'unknown'
                                 and not (e -> 'new_lot') ?| array['cost_source', 'quantity_received', 'total_cost_minor',
                                                                   'source_currency', 'source_rate'], false))) then
      perform public.stock_config_refuse(format('lines[%s]', v_no - 1), 'malformed');
    end if;
    if p_mode = 'put_away' and nullif(e ->> 'receipt_line_id', '') is not null
       and not exists (select 1 from public.purchase_order_receipt_lines rl
                        where rl.id = (e ->> 'receipt_line_id')::uuid and rl.workspace_id = p_workspace_id) then
      perform public.stock_config_refuse(format('lines[%s]', v_no - 1), 'malformed');
    end if;
    v_links := p_links || case when nullif(e ->> 'receipt_line_id', '') is not null
                               then jsonb_build_object('receipt_line_id', e ->> 'receipt_line_id') else '{}'::jsonb end
      || case when nullif(e ->> 'counter_line_id', '') is not null then jsonb_build_object('counter_line_id', e ->> 'counter_line_id') else '{}'::jsonb end
      || case when nullif(e ->> 'invoice_line_id', '') is not null then jsonb_build_object('invoice_line_id', e ->> 'invoice_line_id') else '{}'::jsonb end;
    -- #4433: an invoice line is named by the invoicing commands only, and beside its invoice
    if v_links ? 'invoice_line_id'
       and (coalesce(current_setting('deskilo.invoice_links', true), '') <> 'on' or not (v_links ? 'invoice_id')) then
      perform public.stock_config_refuse(format('lines[%s]', v_no - 1), 'malformed');
    end if;
    -- a composition is named by the sales commands only: each switches its own link on, a charge comes over the bridge
    if nullif(e ->> 'composition_id', '') is not null then
      v_links := v_links || jsonb_build_object('composition_id', e ->> 'composition_id');
    end if;
    if v_links ? 'composition_id'
       and not (p_reason = 'sale'
                and ('on' in (coalesce(current_setting('deskilo.invoice_links', true), ''), coalesce(current_setting('deskilo.counter_links', true), ''),
                              coalesce(current_setting('deskilo.delivery_links', true), ''))
                     or (p_mode = 'bridge' and p_links ? 'event_id'))) then
      perform public.stock_config_refuse(format('lines[%s]', v_no - 1), 'malformed');
    end if;
    -- an item made of others is never stocked, by whichever door; a return brings back what was sold as itself, and a sale
    -- made offline before the item was composed sold the item itself: the day of that sale is asked, else today
    if p_mode <> 'return' and exists (select 1 from public.item_composition_in_use(v_item.id,
         case when e ->> 'variant_id' ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then (e ->> 'variant_id')::uuid end,
         public.counter_sale_day(p_workspace_id))) then
      perform public.stock_config_refuse('item_id', 'composition_not_stocked');
    end if;
    -- a counter link is the counter commands' own: the generic door never names one
    if (v_links ? 'counter_receipt_id' or v_links ? 'counter_line_id') and coalesce(current_setting('deskilo.counter_links', true), '') <> 'on' then
      perform public.stock_config_refuse(format('lines[%s]', v_no - 1), 'malformed');
    end if;

    -- the in-transit place belongs to the two-step transfer, and to nothing else
    if (v_from.id = v_transit or v_to.id = v_transit) and p_mode not in ('transfer_load', 'transfer_receive') then
      perform public.stock_config_refuse(format('lines[%s]', v_no - 1), 'transit_is_system');
    end if;
    v_ok := case p_reason
      when 'receipt' then v_from.kind = 'supplier' and not v_tv
      when 'transfer' then not v_fv and not v_tv
      when 'consumption' then not v_fv and v_to.kind = 'loss'
      when 'loss' then not v_fv and v_to.kind = 'loss'
      when 'adjustment' then (v_from.kind = 'loss' and not v_tv) or (v_to.kind = 'loss' and not v_fv)
      when 'opening' then (v_from.kind = 'opening' and not v_tv) or (v_to.kind = 'opening' and not v_fv)
      when 'sale' then not v_fv and v_to.kind = 'customer' and (p_links ? 'event_id' or p_links ? 'invoice_id' or p_links ? 'counter_receipt_id'
                                                               -- a delivery: only the delivery command names one, and it exists here
                                                               or (p_links ? 'goods_delivery_id'
                                                                   and coalesce(current_setting('deskilo.delivery_links', true), '') = 'on'
                                                                   and exists (select 1 from public.goods_deliveries g
                                                                                where g.workspace_id = p_workspace_id
                                                                                  and g.id = nullif(p_links ->> 'goods_delivery_id', '')::uuid)))
      when 'return_in' then v_from.kind = 'customer' and not v_tv and (p_links ? 'invoice_id' or p_links ? 'counter_receipt_id')
      when 'return_out' then not v_fv and v_to.kind = 'supplier' and (p_links ? 'receipt_line_id' or p_links ? 'purchase_line_id')
      else false end;
    -- a return was checked against its source movement by stock_return_v1, whose places follow the movement it reverses
    if not v_ok and p_mode <> 'return' then
      perform public.stock_config_refuse(format('lines[%s]', v_no - 1), 'reason_places');
    end if;
    -- one step only within one site; between sites the goods go through transit
    if p_reason = 'transfer' and p_mode in ('generic', 'transfer_one')
       and public.stock_site_of(v_from.id) is distinct from public.stock_site_of(v_to.id) then
      perform public.stock_config_refuse(format('lines[%s]', v_no - 1), 'transfer_needs_transit');
    end if;

    if coalesce(e ->> 'quantity', '') !~ '^[0-9]{1,12}(\.[0-9]{1,6})?$' or (e ->> 'quantity')::numeric <= 0 then
      raise exception 'line %: a quantity above zero', v_no using errcode = 'DKG07';
    end if;
    v_entered := (e ->> 'quantity')::numeric;
    v_unit := coalesce(nullif(e ->> 'unit', ''), v_item.inventory_unit);
    v_qty := public.stock_to_inventory(v_item.id, v_unit, v_entered);

    if nullif(e ->> 'variant_id', '') is not null
       and (e ->> 'variant_id') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
      raise exception 'line %: not a variant of this item', v_no using errcode = 'DKG04';
    end if;
    v_var := nullif(e ->> 'variant_id', '')::uuid;
    if v_var is not null and not exists (select 1 from public.item_variants x
         where x.id = v_var and x.workspace_id = p_workspace_id and x.item_id = v_item.id and (x.active or p_mode in ('bridge', 'open', 'return', 'legacy', 'count'))) then
      raise exception 'line %: not a variant of this item', v_no using errcode = 'DKG04';
    end if;
    if v_var is null and not (p_mode in ('bridge', 'open', 'return', 'legacy', 'count')) and exists (select 1 from public.item_variants x where x.item_id = v_item.id and x.active) then
      raise exception 'line %: this item has variants: name which one', v_no using errcode = 'DKG12';
    end if;
    if nullif(e ->> 'lot_id', '') is not null
       and (e ->> 'lot_id') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
      raise exception 'line %: the lot is not of this item', v_no using errcode = 'DKG06';
    end if;
    v_lot := nullif(e ->> 'lot_id', '')::uuid;
    if v_lot is null and nullif(e ->> 'lot_group', '') is not null and v_groups ? (e ->> 'lot_group') then
      v_lot := (v_groups ->> (e ->> 'lot_group'))::uuid;
    end if;
    if v_lot is not null and not exists (select 1 from public.stock_lots
         where id = v_lot and workspace_id = p_workspace_id and item_id = v_item.id
         and variant_id is not distinct from v_var) then
      raise exception 'line %: the lot is not of this item', v_no using errcode = 'DKG06';
    end if;
    if e ? 'new_lot' then
      if p_mode not in ('generic', 'put_away') or p_reason not in ('receipt', 'opening') or v_lot is not null or not v_fv
         or jsonb_typeof(e -> 'new_lot') <> 'object'
         or (nullif(e -> 'new_lot' ->> 'total_cost_minor', '') is null
             and coalesce(e -> 'new_lot' ->> 'cost_state', 'known') <> 'unknown') then
        raise exception 'line %: a new lot arrives from outside, with its cost', v_no using errcode = 'DKG06';
      end if;
      insert into public.stock_lots (workspace_id, item_id, variant_id, lot_code, expires_on, total_cost_minor,
                                     quantity_received, source_currency, source_rate, receipt_line_id,
                                     cost_state, cost_source)
      values (p_workspace_id, v_item.id, v_var, coalesce(e -> 'new_lot' ->> 'code', ''),
              nullif(e -> 'new_lot' ->> 'expires_on', '')::date,
              coalesce((e -> 'new_lot' ->> 'total_cost_minor')::bigint, 0),
              coalesce((e -> 'new_lot' ->> 'quantity_received')::numeric, v_qty),
              nullif(e -> 'new_lot' ->> 'source_currency', ''),
              nullif(e -> 'new_lot' ->> 'source_rate', '')::numeric,
              coalesce(nullif(e ->> 'receipt_line_id', '')::uuid, nullif(p_links ->> 'receipt_line_id', '')::uuid),
              coalesce(e -> 'new_lot' ->> 'cost_state', 'known'),
              nullif(e -> 'new_lot' ->> 'cost_source', ''))
      returning id into v_lot;
      if nullif(e ->> 'lot_group', '') is not null then
        v_groups := v_groups || jsonb_build_object(e ->> 'lot_group', v_lot::text);
      end if;
    end if;

    if v_item.tracking <> 'none' and v_lot is null and not (p_mode in ('bridge', 'open', 'return', 'legacy', 'count')) then
      raise exception 'line %: this item is tracked by lot', v_no using errcode = 'DKG06';
    end if;
    v_ack := coalesce((e ->> 'expired_ack')::boolean, false);
    -- receiving what was loaded never asks again: it left the source with its own acknowledgement
    if v_lot is not null and not v_fv and p_reason <> 'loss' and not v_ack and p_mode <> 'transfer_receive'
       and public.stock_lot_expired(v_lot, v_today) then
      perform public.stock_config_refuse(format('lines[%s].lot_id', v_no - 1), 'lot_expired');
    end if;

    begin -- #4364: the quantity part of the line; a DKG03 here asks the pieces first (handler below)
    v_part := 0;
    if v_lot is null and not v_fv and p_mode not in ('bridge', 'open', 'return') then
      for t in select * from public.stock_take(p_workspace_id, v_item.id, v_from.id, v_qty, v_var) loop
        v_part := v_part + 1;
        if t.lot_id is not null and p_reason <> 'loss' and not v_ack and p_mode <> 'transfer_receive'
           and public.stock_lot_expired(t.lot_id, v_today) then
          perform public.stock_config_refuse(format('lines[%s].lot_id', v_no - 1), 'lot_expired');
        end if;
        v_id := public.stock_record(p_workspace_id, v_item.id, t.lot_id, v_from.id, v_to.id, t.quantity,
          v_unit, v_entered, p_at, p_reason, p_actor, p_request_id, v_no, v_part, v_links, v_var);
        v_out := v_out || jsonb_build_array(jsonb_build_object('id', v_id, 'line_no', v_no,
          'part', v_part, 'item_id', v_item.id, 'variant_id', v_var, 'lot_id', t.lot_id, 'quantity', t.quantity));
      end loop;
    else
      v_id := public.stock_record(p_workspace_id, v_item.id, v_lot, v_from.id, v_to.id, v_qty,
        v_unit, v_entered, p_at, p_reason, p_actor, p_request_id, v_no, 1, v_links, v_var);
      v_out := v_out || jsonb_build_array(jsonb_build_object('id', v_id, 'line_no', v_no,
        'part', 1, 'item_id', v_item.id, 'variant_id', v_var, 'lot_id', v_lot, 'quantity', v_qty));
    end if;
    exception when sqlstate 'DKG03' then
      -- not that much on hand: a piece that is no longer there is answered first, with its place
      if jsonb_typeof(e -> 'units') = 'array' then
        declare
          v_s text;
          v_m text;
          v_d text;
        begin
          perform public.stock_pieces_move(p_workspace_id, v_item.id, v_var, v_lot, e, v_from.id, v_to.id, p_reason, v_qty);
        exception when sqlstate 'DKG22' or sqlstate 'DKG23' or sqlstate 'DKG25' or sqlstate 'DKG26' then
          -- the piece refusals name their line; anything else passes as it is
          get stacked diagnostics v_s = returned_sqlstate, v_m = message_text, v_d = pg_exception_detail;
          raise exception '%', v_m using errcode = v_s,
            detail = (coalesce(nullif(v_d, '')::jsonb, '{}'::jsonb) || jsonb_build_object('line', v_no))::text;
        end;
      end if;
      -- a component that is short is named beside the facts
      if v_links ? 'composition_id' then
        declare
          v_facts text;
        begin
          get stacked diagnostics v_facts = pg_exception_detail;
          raise exception '%', sqlerrm using errcode = 'DKG03', detail = v_facts, hint = public.item_part_name(v_item.id, v_var);
        end;
      end if;
      raise;
    end;
    declare
      v_sqlstate text;
      v_msg text;
      v_detail text;
    begin
      -- #4432: the pieces moved, then (a second statement, which sees the pieces made) each linked to the
      -- movement of its line that carries its lot, else the first
      declare
        v_moved uuid[];
      begin
        v_moved := public.stock_pieces_move(p_workspace_id, v_item.id, v_var, v_lot, e, v_from.id, v_to.id, p_reason, v_qty);
        insert into public.stock_movement_units (workspace_id, movement_id, unit_id)
        select p_workspace_id, m.id, u.id
          from unnest(v_moved) x (unit_id)
          join public.stock_tagged_units u on u.id = x.unit_id
          cross join lateral (
            select (o ->> 'id')::uuid id from jsonb_array_elements(v_out) o
             where (o ->> 'line_no')::int = v_no
             order by ((o ->> 'lot_id') is not distinct from u.lot_id::text) desc, (o ->> 'part')::int
             limit 1) m;
      end;
    exception when sqlstate 'DKG22' or sqlstate 'DKG23' or sqlstate 'DKG25' or sqlstate 'DKG26' then
      -- the piece refusals name their line; anything else passes as it is
      get stacked diagnostics v_sqlstate = returned_sqlstate, v_msg = message_text, v_detail = pg_exception_detail;
      -- a component whose pieces nobody named, or that are not there, is named itself
      if v_links ? 'composition_id' then
        raise exception '%', v_msg using errcode = v_sqlstate, hint = public.item_part_name(v_item.id, v_var),
          detail = (coalesce(nullif(v_detail, '')::jsonb, '{}'::jsonb) || jsonb_build_object('line', v_no))::text;
      end if;
      raise exception '%', v_msg using errcode = v_sqlstate,
        detail = (coalesce(nullif(v_detail, '')::jsonb, '{}'::jsonb) || jsonb_build_object('line', v_no))::text;
    end;
  end loop;
  return v_out;
end;
$function$
