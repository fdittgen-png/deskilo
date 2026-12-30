-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_return_v1(p_workspace_id uuid, p_request_id uuid, p_return_id uuid, p_kind text, p_lines jsonb, p_occurred_at timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.stock_ops_actor(p_workspace_id);
  v_at timestamptz := coalesce(p_occurred_at, public.business_now(p_workspace_id));
  e jsonb;
  v_no int := 0;
  v_digest text;
  v_done jsonb;
  v_first public.stock_returns;
  v_sources uuid[] := array[]::uuid[];
  v_lines uuid[] := array[]::uuid[];
  v_items uuid[];
  v_src public.stock_movements;
  v_unit text;
  v_qty numeric;
  v_prior numeric;
  v_loc public.stock_locations;
  v_line uuid;
  v_from uuid;
  v_to uuid;
  v_reason text;
  v_root text;
  v_links jsonb;
  v_mid uuid;
  v_transit uuid := public.stock_transit_place(p_workspace_id);
  v_out jsonb := '[]'::jsonb;
  v_rows jsonb := '[]'::jsonb;
  v_result jsonb;
begin
  if not public.feature_effective(p_workspace_id, 'stockReturns') then
    raise exception 'returns are off in this business' using errcode = 'DKG01';
  end if;
  perform public.stock_command_args(p_request_id, p_lines);
  if p_return_id is null or p_kind is null or p_kind not in ('customer', 'supplier', 'correction') then
    raise exception 'a return has an identity and a kind: customer, supplier or correction' using errcode = 'DKG07';
  end if;
  if v_at > public.business_now(p_workspace_id) + make_interval(mins => 5) then raise exception 'a command is not in the future' using errcode = 'DKG07'; end if;

  -- every line is well formed before anything is read or locked
  for e in select value from jsonb_array_elements(p_lines) loop
    v_no := v_no + 1;
    if coalesce(e ->> 'return_line_id', '') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
       or coalesce(e ->> 'source_movement_id', '') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
      raise exception 'line %: a line names its own id and the movement it reverses', v_no using errcode = 'DKG07';
    end if;
    if coalesce(e ->> 'quantity', '') !~ '^[0-9]{1,12}(\.[0-9]{1,6})?$' or (e ->> 'quantity')::numeric <= 0 then
      raise exception 'line %: a quantity above zero', v_no using errcode = 'DKG07';
    end if;
    if p_kind <> 'correction' and coalesce(e ->> 'location', '') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
      raise exception 'line %: a return names the place the goods go to or leave from', v_no using errcode = 'DKG05';
    end if;
    if char_length(coalesce(e ->> 'note', '')) > 300 then
      raise exception 'line %: a note is at most 300 characters', v_no using errcode = 'DKG07';
    end if;
    if (e ->> 'return_line_id')::uuid = any (v_lines) then
      raise exception 'line %: a line id is used once in a return', v_no using errcode = 'DKG07';
    end if;
    v_lines := v_lines || (e ->> 'return_line_id')::uuid;
    v_sources := v_sources || (e ->> 'source_movement_id')::uuid;
  end loop;

  -- the same transport request answers what it answered; the same logical return answers what it recorded
  v_digest := md5(jsonb_build_array(p_kind, p_return_id, extract(epoch from p_occurred_at), (
    select jsonb_agg(l order by l ->> 'return_line_id') from jsonb_array_elements(p_lines) l))::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'stock_return', v_digest);
  if v_done is not null then return v_done; end if;
  perform public.interworkspace_hold_orders(array(select public.interworkspace_orders_moved(p_workspace_id, v_sources)));
  perform public.goods_again_hold(p_workspace_id, p_kind, p_lines);
  perform pg_advisory_xact_lock(hashtextextended('stock_return:' || p_workspace_id::text || ':' || p_return_id::text, 0));
  select * into v_first from public.stock_returns where workspace_id = p_workspace_id and return_id = p_return_id;
  if v_first.id is not null then
    if v_first.digest <> v_digest then
      raise exception 'this return was already recorded with other content' using errcode = 'DKG16';
    end if;
    return public.purchase_request_end(p_workspace_id, p_request_id, 'stock_return', v_digest, v_first.result);
  end if;
  if exists (select 1 from public.stock_reversals r where r.workspace_id = p_workspace_id and r.return_line_id = any (v_lines)) then
    raise exception 'a line id belongs to one return only' using errcode = 'DKG16';
  end if;

  -- the items, then the source movements, each in id order
  select array_agg(distinct m.item_id order by m.item_id) into v_items
    from public.stock_movements m where m.workspace_id = p_workspace_id and m.id = any (v_sources);
  if v_items is null or (select count(*) from public.stock_movements m
                          where m.workspace_id = p_workspace_id and m.id = any (v_sources))
                        <> (select count(distinct x) from unnest(v_sources) x) then
    raise exception 'a line names a movement of another business or none' using errcode = 'DKG04';
  end if;
  perform 1 from public.services where id = any (v_items) and workspace_id = p_workspace_id order by id for update;
  perform 1 from public.stock_movements where workspace_id = p_workspace_id and id = any (v_sources) order by id for update;

  v_no := 0;
  for e in select value from jsonb_array_elements(p_lines) loop
    v_no := v_no + 1;
    select * into v_src from public.stock_movements
     where id = (e ->> 'source_movement_id')::uuid and workspace_id = p_workspace_id;
    v_qty := (e ->> 'quantity')::numeric;
    v_line := (e ->> 'return_line_id')::uuid;
    if v_at < v_src.occurred_at then
      raise exception 'line %: a reversal is not dated before the movement it reverses', v_no using errcode = 'DKG07';
    end if;
    select inventory_unit into v_unit from public.services where id = v_src.item_id;
    -- what was reversed on this movement before, the source row being locked
    select coalesce(sum(r.quantity), 0) into v_prior from public.stock_reversals r
     where r.workspace_id = p_workspace_id and r.source_movement_id = v_src.id;
    -- and what an earlier line of this very return takes from the same movement
    v_prior := v_prior + coalesce((select sum((x ->> 'quantity')::numeric) from jsonb_array_elements(v_rows) x
                                    where x ->> 'source' = v_src.id::text), 0);
    v_links := jsonb_strip_nulls(jsonb_build_object('invoice_id', v_src.invoice_id, 'event_id', v_src.event_id,
      'receipt_line_id', v_src.receipt_line_id, 'purchase_line_id', v_src.purchase_line_id));

    if p_kind = 'customer' then
      -- goods a corrected return put back with the customer come back as the sold ones do
      if v_src.reason not in ('sale', 'correction') or not exists (select 1 from public.stock_locations l
           where l.id = v_src.to_location_id and l.kind = 'customer') then
        raise exception 'line %: a customer return follows a sale', v_no using errcode = 'DKG18';
      end if;
      select * into v_loc from public.stock_locations
       where id = (e ->> 'location')::uuid and workspace_id = p_workspace_id and active;
      if v_loc.id is null or public.stock_place_is_virtual(v_loc.id) or v_loc.id = v_transit then
        raise exception 'line %: the goods come back to a real place of this business', v_no using errcode = 'DKG05';
      end if;
      v_from := v_src.to_location_id; v_to := v_loc.id; v_reason := 'return_in';
    elsif p_kind = 'supplier' then
      if v_src.reason <> 'receipt' then
        raise exception 'line %: a supplier return follows a receipt', v_no using errcode = 'DKG18';
      end if;
      select * into v_loc from public.stock_locations
       where id = (e ->> 'location')::uuid and workspace_id = p_workspace_id and active;
      if v_loc.id is null or public.stock_place_is_virtual(v_loc.id) or v_loc.id = v_transit then
        raise exception 'line %: the goods leave from a real place of this business', v_no using errcode = 'DKG05';
      end if;
      v_from := v_loc.id; v_to := v_src.from_location_id; v_reason := 'return_out';
    else
      if v_src.reason = 'opening'
         or v_src.from_location_id = v_transit or v_src.to_location_id = v_transit then
        raise exception 'line %: this movement is not corrected here', v_no using errcode = 'DKG18';
      end if;
      -- what the chain of corrections started from decides, not the last link: reversing a take-out is
      -- taking goods back in (the take-out's own feature stays the condition), reversing an adjustment is
      -- approving one
      v_root := public.stock_correction_root_reason(p_workspace_id, v_src.id);
      if v_root in ('consumption', 'loss') and not public.feature_effective(p_workspace_id, 'stockTakeOut') then
        raise exception 'line %: taking goods out is off in this business, and so is reversing it', v_no using errcode = 'DKG01';
      end if;
      if v_root = 'adjustment' and not public.has_permission(p_workspace_id, 'approveStockAdjustments') then
        raise exception 'line %: reversing an adjustment is approving one', v_no using errcode = 'DKN01';
      end if;
      v_from := v_src.to_location_id; v_to := v_src.from_location_id; v_reason := 'correction';
    end if;

    -- the kind and the places are right: now the bound, the source row being locked
    if v_qty > v_src.quantity - v_prior then
      raise exception 'line %: only % can still be reversed on this movement', v_no, (v_src.quantity - v_prior)::text
        using errcode = 'DKG17';
    end if;
    -- the one stock path: the movement is written by stock_apply_lines, which also holds the piece rule, so a piece named on
    -- the line comes back, or goes back, with the goods
    v_mid := (public.stock_apply_lines(p_workspace_id, v_me, p_request_id, jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
        'item_id', v_src.item_id, 'lot_id', v_src.lot_id, 'variant_id', v_src.variant_id, 'from', v_from, 'to', v_to,
        'quantity', v_qty::text, 'line_no', v_no, 'expired_ack', true, 'units', e -> 'units'))),
      v_reason, v_at, v_links, 'return') -> 0 ->> 'id')::uuid;
    v_rows := v_rows || jsonb_build_array(jsonb_build_object('line', v_line, 'source', v_src.id, 'movement', v_mid,
      'quantity', v_qty, 'note', coalesce(e ->> 'note', '')));
    v_out := v_out || jsonb_build_array(jsonb_build_object('return_line_id', v_line, 'movement_id', v_mid,
      'source_movement_id', v_src.id, 'quantity', v_qty::text, 'remaining', (v_src.quantity - v_prior - v_qty)::text));
  end loop;

  v_result := jsonb_build_object('return_id', p_return_id, 'kind', p_kind, 'lines', v_out);
  insert into public.stock_returns (workspace_id, return_id, kind, digest, request_id, actor_member_id, occurred_at, result)
  values (p_workspace_id, p_return_id, p_kind, v_digest, p_request_id, v_me, v_at, v_result);
  insert into public.stock_reversals (workspace_id, return_id, return_line_id, kind, source_movement_id, movement_id, quantity, note, goods_again)
  select p_workspace_id, p_return_id, (x ->> 'line')::uuid, p_kind, (x ->> 'source')::uuid, (x ->> 'movement')::uuid,
         (x ->> 'quantity')::numeric, x ->> 'note',
         (select (l ->> 'again')::boolean from jsonb_array_elements(p_lines) l where (l ->> 'return_line_id')::uuid = (x ->> 'line')::uuid)
    from jsonb_array_elements(v_rows) x;
  perform public.goods_again_check(p_workspace_id, p_kind, p_lines);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'stock_return', v_digest, v_result);
end;
$function$
