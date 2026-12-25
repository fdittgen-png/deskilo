-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two columns and seven functions; deliver_goods_v1 takes a day and a place more, each with a default, and picks on its
--  lines. An app of the last release delivers as before, from the sale place and on today's date; only an item kept piece
--  by piece, whose pieces it cannot name, is refused with another code than until now.)
--
-- A delivery names what leaves, from where and on which day.
--   * An order says how each goods line is tracked, frozen when it is confirmed.
--   * A delivered line may name its lots, pieces or tags; an item kept piece by piece names every piece.
--   * The day and the place of a delivery can be said; the movement keeps the moment it was entered.
--   * What left is read from the movements, per line and delivery.

-- audience: all row readers
alter table public.goods_deliveries
  add column delivered_on date,
  add column request_digest text;
comment on column public.goods_deliveries.delivered_on is
  'The day the goods left, as the delivery says it; empty on a delivery from before, whose day is that of delivered_at.';
comment on column public.goods_deliveries.request_digest is
  'What the request asked for: the same request id with other contents is refused. Empty on a delivery from before.';

-- the documents whose deliveries count for one document: itself, the quote and the order it came from, its invoice
create function public.goods_delivery_chain(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
returns table (kind text, id uuid) language sql stable security definer set search_path = public as $fn$
  select p_source_kind, p_source_id
  union select 'quote', c.quote_id from public.customer_quote_conversions c
   where p_source_kind = 'invoice' and c.workspace_id = p_workspace_id and c.invoice_id = p_source_id
  union select 'order', i.order_id from public.customer_order_invoicings i
   where p_source_kind = 'invoice' and i.workspace_id = p_workspace_id and i.invoice_id = p_source_id
  union select 'quote', o.origin_quote_id from public.customer_orders o
   where p_source_kind = 'order' and o.workspace_id = p_workspace_id and o.id = p_source_id and o.origin_quote_id is not null
  union select 'invoice', i.invoice_id from public.customer_order_invoicings i
   where p_source_kind = 'order' and i.workspace_id = p_workspace_id and i.order_id = p_source_id
$fn$;
revoke execute on function public.goods_delivery_chain(uuid, text, uuid) from public, anon, authenticated;

-- what the deliveries of a document's chain took of each line
-- restates 1125
create or replace function public.goods_delivered(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
returns table (line_id uuid, delivered numeric) language sql stable security definer set search_path = public as $fn$
  select gl.line_id, sum(gl.quantity)
    from public.goods_delivery_chain(p_workspace_id, p_source_kind, p_source_id) c
    join public.goods_deliveries d on d.workspace_id = p_workspace_id and d.source_kind = c.kind and d.source_id = c.id
    join public.goods_delivery_lines gl on gl.workspace_id = d.workspace_id and gl.delivery_id = d.id
   group by gl.line_id
$fn$;
revoke execute on function public.goods_delivered(uuid, text, uuid) from public, anon, authenticated;

-- the goods lines a document can deliver, in the shape an invoice keeps its lines in; null when it delivers nothing
create function public.goods_delivery_source_lines(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_lines jsonb;
begin
  if p_source_kind = 'invoice' then
    return (select i.lines from public.invoices i
             where i.id = p_source_id and i.workspace_id = p_workspace_id and i.issued_at is not null and i.voided_at is null);
  elsif p_source_kind = 'quote' then
    -- an accepted quote, until an order that still stands took its place
    select rv.lines into v_lines
      from public.customer_quotes q
      join public.customer_quote_decisions d on d.quote_id = q.id
      join public.customer_quote_revisions rv on rv.id = d.revision_id
     where q.id = p_source_id and q.workspace_id = p_workspace_id and q.status = 'accepted'
       and not exists (select 1 from public.customer_orders o where o.origin_quote_id = q.id and o.status <> 'cancelled');
  elsif p_source_kind = 'order' then
    -- a confirmed or invoiced order delivers the lines of its revision in force
    select rv.lines into v_lines
      from public.customer_orders o
      join public.customer_order_revisions rv on rv.order_id = o.id and rv.status = 'confirmed' and rv.superseded_at is null
     where o.id = p_source_id and o.workspace_id = p_workspace_id and o.status in ('confirmed', 'invoiced')
       and o.order_type <> 'return';
  end if;
  -- a quote's and an order's lines are stored flat and name no lot and no pieces
  return (select jsonb_agg(jsonb_build_object(
            'supply', e ->> 'supply',
            'commercial', jsonb_build_object('line_id', e ->> 'line_id', 'quantity', e ->> 'quantity', 'unit', e -> 'unit'),
            'stock', jsonb_strip_nulls(jsonb_build_object('item_id', e ->> 'item_id', 'variant_id', e ->> 'variant_id'))))
            from jsonb_array_elements(v_lines) e);
end
$fn$;
revoke execute on function public.goods_delivery_source_lines(uuid, text, uuid) from public, anon, authenticated;

-- the day from which a document binds: the order's first confirmation, the quote's acceptance, the invoice's issue
create function public.goods_delivery_since(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
returns date language sql stable security definer set search_path = public as $fn$
  select case p_source_kind
           when 'quote' then (select d.decided_on from public.customer_quote_decisions d
                               where d.workspace_id = w.id and d.quote_id = p_source_id)
           else (case p_source_kind
                   when 'order' then (select min(r.confirmed_at) from public.customer_order_revisions r
                                       where r.workspace_id = w.id and r.order_id = p_source_id)
                   when 'invoice' then (select i.issued_at from public.invoices i
                                         where i.workspace_id = w.id and i.id = p_source_id)
                 end at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date end
    from public.workspaces w where w.id = p_workspace_id
$fn$;
revoke execute on function public.goods_delivery_since(uuid, text, uuid) from public, anon, authenticated;

-- the day a delivery says, today without one; refused in the future and before the document was binding
create function public.goods_delivery_day(p_workspace_id uuid, p_source_kind text, p_source_id uuid, p_day date)
returns date language plpgsql stable security definer set search_path = public as $fn$
declare
  v_today date := public.workspace_today(p_workspace_id);
  v_since date;
begin
  if p_day is null then
    return v_today;
  end if;
  v_since := public.goods_delivery_since(p_workspace_id, p_source_kind, p_source_id);
  if p_day > v_today or p_day < v_since then
    perform public.refuse('DKJ12', jsonb_build_object('day', p_day, 'reason', case when p_day > v_today then 'future' else 'before' end,
      'since', v_since), 'goods cannot have left on this day');
  end if;
  return p_day;
end
$fn$;
revoke execute on function public.goods_delivery_day(uuid, text, uuid, date) from public, anon, authenticated;

-- whether every piece of [p_item] is named when it moves. With tags switched off nothing can name a piece: such an item
-- leaves as it did.
create function public.goods_delivery_by_piece(p_workspace_id uuid, p_item public.services)
returns boolean language sql stable security definer set search_path = public as $fn$
  select coalesce(p_item.tracking = 'serial' and public.feature_effective(p_workspace_id, 'stockTags')
                  and public.item_effective_core(p_item.id) #>> '{parameters,tag_mode,value}' = 'per_unit', false)
$fn$;
revoke execute on function public.goods_delivery_by_piece(uuid, public.services) from public, anon, authenticated;

-- What the picks of one delivered line take out: a part per lot, with its pieces when the item is kept piece by piece, in
-- an order that does not depend on the order they were named in. A lot's quantity is in the line's own unit, a piece is
-- one of the item's stock unit. A pick that cannot leave is refused with its line and its number; one that belongs to
-- another business is unknown here, and nothing more is said about it.
create function public.goods_delivery_pick_parts(p_workspace_id uuid, p_item public.services, p_variant uuid, p_from uuid,
  p_unit text, p_quantity numeric, p_picks jsonb, p_line_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  c_uuid constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  v_by_piece boolean := public.goods_delivery_by_piece(p_workspace_id, p_item);
  v_needed numeric;
  v_named numeric := 0;
  v_lots uuid[] := '{}';
  v_quantities numeric[] := '{}';
  v_pieces uuid[] := '{}';
  v_no int := 0;
  v_reason text;
  v_place text;
  v_lot_id uuid;
  v_piece_id uuid;
  e jsonb;
  t public.stock_tags;
  l public.stock_lots;
  u public.stock_tagged_units;
begin
  if coalesce(p_item.tracking, 'none') = 'none' then
    v_reason := 'untracked';
    v_no := 1;
  elsif jsonb_typeof(p_picks) <> 'array' then
    v_reason := 'malformed';
    v_no := 1;
  else
    for e in select value from jsonb_array_elements(p_picks) loop
      v_no := v_no + 1;
      v_lot_id := null; v_piece_id := null; t := null; l := null; u := null;
      if jsonb_typeof(e) <> 'object'
         or (e ? 'lot_id')::int + (e ? 'piece_id')::int + (e ? 'tag')::int <> 1
         or exists (select 1 from jsonb_object_keys(e) k where k not in ('lot_id', 'piece_id', 'tag', 'quantity'))
         or coalesce(e ->> 'lot_id', e ->> 'piece_id', p_line_id::text) !~ c_uuid
         or (e ? 'quantity' and coalesce(e ->> 'quantity', '') !~ '^[0-9]{1,12}(\.[0-9]{1,6})?$') then
        v_reason := 'malformed';
        exit;
      end if;
      if e ? 'tag' then
        -- the tag in force under this code, else the last one that was
        select g.* into t from public.stock_tags g
         where g.workspace_id = p_workspace_id and g.code = public.stock_tag_normalize(e ->> 'tag')
           and public.feature_effective(p_workspace_id, 'stockTags')
         order by (g.state = 'active') desc, g.retired_at desc nulls last limit 1;
        v_reason := case when t.id is null then 'unknown' when t.state <> 'active' then 'retired'
                         when t.owner_kind not in ('lot', 'piece') then 'not_a_piece' end;
        exit when v_reason is not null;
        v_lot_id := t.lot_id;
        v_piece_id := t.piece_id;
      else
        v_lot_id := (e ->> 'lot_id')::uuid;
        v_piece_id := (e ->> 'piece_id')::uuid;
      end if;
      if v_piece_id is not null then
        select * into u from public.stock_tagged_units x where x.id = v_piece_id and x.workspace_id = p_workspace_id;
        select sl.code into v_place from public.stock_locations sl where sl.id = u.location_id and u.state = 'in_stock';
        v_reason := case when u.id is null then 'unknown'
                         when u.item_id <> p_item.id or u.variant_id is distinct from p_variant then 'other_item'
                         -- a piece only leaves an item that is kept piece by piece; else its lot is named
                         when not v_by_piece then 'no_pieces'
                         when u.state = 'retired' then 'retired'
                         when u.state <> 'in_stock' then 'gone'
                         when u.location_id <> p_from then 'elsewhere'
                         when u.id = any (v_pieces) then 'twice'
                         when public.stock_lot_expired(u.lot_id, public.workspace_today(p_workspace_id)) then 'expired'
                         when coalesce((e ->> 'quantity')::numeric, 1) <> 1 then 'malformed' end;
        exit when v_reason is not null;
        v_lot_id := u.lot_id;
        v_pieces := v_pieces || u.id;
        v_named := v_named + 1;
      else
        select * into l from public.stock_lots x where x.id = v_lot_id and x.workspace_id = p_workspace_id;
        v_reason := case when l.id is null then 'unknown'
                         when l.item_id <> p_item.id or l.variant_id is distinct from p_variant then 'other_item'
                         when v_by_piece then 'needs_piece'
                         when l.id = any (v_lots) then 'twice'
                         when coalesce((e ->> 'quantity')::numeric, 0) <= 0 then 'malformed'
                         when public.stock_lot_expired(l.id, public.workspace_today(p_workspace_id)) then 'expired' end;
        exit when v_reason is not null;
        v_lots := v_lots || l.id;
        v_quantities := v_quantities || (e ->> 'quantity')::numeric;
        v_named := v_named + (e ->> 'quantity')::numeric;
      end if;
    end loop;
  end if;
  if v_reason is not null then
    perform public.refuse('DKJ10', jsonb_strip_nulls(jsonb_build_object('line_id', p_line_id, 'pick', v_no, 'reason', v_reason,
      'place', case when v_reason = 'elsewhere' then v_place end)), 'this pick cannot leave on this line');
  end if;
  v_needed := case when v_by_piece then public.stock_to_inventory(p_item.id, p_unit, p_quantity) else p_quantity end;
  if v_named <> v_needed then
    perform public.refuse('DKJ11', jsonb_build_object('line_id', p_line_id, 'named', trim_scale(v_named)::text,
      'needed', trim_scale(v_needed)::text), 'the picks name another quantity than the line delivers');
  end if;
  if v_by_piece then
    return (select jsonb_agg(jsonb_build_object('lot_id', g.lot_id, 'quantity', g.n::text, 'unit', p_item.inventory_unit,
                                                'units', g.units) order by g.lot_id)
              from (select x.lot_id, count(*) n, jsonb_agg(jsonb_build_object('piece_id', x.id) order by x.id) units
                      from public.stock_tagged_units x where x.id = any (v_pieces) group by x.lot_id) g);
  end if;
  return (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('lot_id', x.lot, 'quantity', trim_scale(x.quantity)::text,
                                                                'unit', p_unit)) order by x.lot)
            from unnest(v_lots, v_quantities) x (lot, quantity));
end
$fn$;
revoke execute on function public.goods_delivery_pick_parts(uuid, public.services, uuid, uuid, text, numeric, jsonb, uuid)
  from public, anon, authenticated;

-- the command, with a day and a place more: the older form goes, or a call without them would fit both
drop function public.deliver_goods_v1(uuid, text, uuid, jsonb, uuid);
create function public.deliver_goods_v1(p_workspace_id uuid, p_source_kind text, p_source_id uuid, p_lines jsonb, p_request_id uuid,
  p_day date default null, p_place_id uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_actor public.members;
  v_done public.goods_deliveries;
  v_src jsonb;
  v_invoice uuid;
  v_from uuid;
  v_to uuid;
  v_code text;
  r jsonb;
  l jsonb;
  v_line_id uuid;
  v_qty numeric;
  v_left numeric;
  v_item public.services;
  v_var uuid;
  v_lot uuid;
  v_units jsonb;
  v_unit text;
  v_inv_qty numeric;
  v_base jsonb;
  v_parts jsonb;
  v_moved jsonb;
  v_fact text;
  v_short jsonb;
  v_detail text;
  v_taken numeric;
  t record;
  v_delivery uuid := gen_random_uuid();
  v_dl uuid;
  v_out jsonb := '[]'::jsonb;
  v_went jsonb;
  v_day date;
  v_digest text;
  v_picked jsonb;
  v_named boolean;
  v_lots uuid[];
begin
  v_actor := public.issuing_member(p_workspace_id);
  if public.feature_effective(p_workspace_id, 'goodsDelivery') is not true then
    raise exception 'goods deliveries are not switched on in this business' using errcode = 'DKJ01';
  end if;
  -- the pieces, the day and the place are part of what a request is recognised by
  v_digest := encode(sha256(convert_to(jsonb_build_object('kind', p_source_kind, 'source', p_source_id, 'day', p_day,
    'place', p_place_id, 'lines', case when jsonb_typeof(p_lines) = 'array' then
      (select jsonb_agg(e order by e ->> 'line_id') from jsonb_array_elements(p_lines) e) end)::text, 'UTF8')), 'hex');
  select * into v_done from public.goods_deliveries where workspace_id = p_workspace_id and request_id = p_request_id;
  if v_done.id is not null then
    -- a delivery from before the digest was kept is answered as it always was
    if v_done.request_digest <> v_digest then
      perform public.refuse('DKG30', null, 'this request id already holds another request');
    end if;
    return jsonb_build_object('delivery_id', v_done.id, 'replayed', true);
  end if;
  -- the source, locked: two deliveries of one source take turns
  if p_source_kind = 'invoice' then
    perform 1 from public.invoices i where i.id = p_source_id and i.workspace_id = p_workspace_id for update;
    v_invoice := p_source_id;
    perform 1 from public.customer_orders o
     where o.workspace_id = p_workspace_id
       and o.id in (select i.order_id from public.customer_order_invoicings i
                     where i.workspace_id = p_workspace_id and i.invoice_id = p_source_id)
       for update;
  elsif p_source_kind = 'quote' then
    perform 1 from public.customer_quotes q where q.id = p_source_id and q.workspace_id = p_workspace_id for update;
  elsif p_source_kind = 'order' then
    -- a return order is a document only: no goods leave on it
    if exists (select 1 from public.customer_orders o
                where o.id = p_source_id and o.workspace_id = p_workspace_id and o.order_type = 'return') then
      raise exception 'a return order delivers no goods' using errcode = 'DKQ11';
    end if;
    perform 1 from public.customer_orders o where o.id = p_source_id and o.workspace_id = p_workspace_id for update;
  end if;
  v_src := public.goods_delivery_source_lines(p_workspace_id, p_source_kind, p_source_id);
  if v_src is null or jsonb_typeof(p_lines) <> 'array' or jsonb_array_length(p_lines) = 0
     or (select count(distinct e ->> 'line_id') from jsonb_array_elements(p_lines) e) <> jsonb_array_length(p_lines) then
    raise exception 'nothing to deliver from this source' using errcode = 'DKJ02';
  end if;
  v_day := public.goods_delivery_day(p_workspace_id, p_source_kind, p_source_id, p_day);
  if p_place_id is null then
    select p.place_id, p.problem into v_from, v_code from public.invoice_sale_place(p_workspace_id) p;
  elsif public.invoice_sale_place_eligible(p_workspace_id, p_place_id) then
    v_from := p_place_id;
  else
    raise exception 'goods are not sold from this place' using errcode = 'DKJ13',
      detail = coalesce((select sl.code from public.stock_locations sl
                          where sl.id = p_place_id and sl.workspace_id = p_workspace_id), '');
  end if;
  v_to := public.stock_place(p_workspace_id, 'customer');
  if v_from is null or v_to is null then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'stock_sale_place';
  end if;
  -- the items locked in id order, as the stock path does
  perform 1 from public.services s
   where s.workspace_id = p_workspace_id
     and s.id in (select (x #>> '{stock,item_id}')::uuid from jsonb_array_elements(v_src) x where x ->> 'supply' = 'goods')
   order by s.id for update;
  -- a stopped line leaves whole, and a stopped order in one delivery
  if p_source_kind = 'order' then
    perform public.order_delivery_policy_check(p_source_id, p_lines);
  end if;
  -- one delivery goes to one address, which it keeps as the document confirmed it
  v_went := public.goods_delivery_destination(p_workspace_id, p_source_kind, p_source_id, p_lines);
  insert into public.goods_deliveries (id, workspace_id, source_kind, source_id, request_id, delivered_by_member_id,
                                       delivery_mode, ship_to, delivered_on, request_digest)
  values (v_delivery, p_workspace_id, p_source_kind, p_source_id, p_request_id, v_actor.id,
          v_went ->> 'delivery_mode', v_went -> 'ship_to', v_day, v_digest);
  for r in select e from jsonb_array_elements(p_lines) e order by e ->> 'line_id' loop
    v_line_id := nullif(r ->> 'line_id', '')::uuid;
    v_qty := nullif(r ->> 'quantity', '')::numeric;
    select e into l from jsonb_array_elements(v_src) e
     where e ->> 'supply' = 'goods' and e #>> '{commercial,line_id}' = v_line_id::text;
    if l is null or v_qty is null or v_qty <= 0 then
      raise exception 'this line cannot be delivered' using errcode = 'DKJ02', detail = coalesce(r ->> 'line_id', '');
    end if;
    v_left := (l #>> '{commercial,quantity}')::numeric
      - coalesce((select g.delivered from public.goods_delivered(p_workspace_id, p_source_kind, p_source_id) g
                   where g.line_id = v_line_id), 0);
    -- an invoice issued before deliveries were on took its goods out at issue: nothing is left on it
    if exists (
         select 1 from public.stock_movements x
          where x.workspace_id = p_workspace_id and x.invoice_line_id = v_line_id
            and x.invoice_id = coalesce(v_invoice, (select i.invoice_id from public.customer_order_invoicings i
                                                     where p_source_kind = 'order' and i.workspace_id = p_workspace_id
                                                       and i.order_id = p_source_id))
            and x.reason = 'sale'
            and not exists (select 1 from public.goods_delivery_movements gm where gm.movement_id = x.id)) then
      v_left := 0;
    end if;
    if v_qty > v_left then
      raise exception 'more than is left to deliver' using errcode = 'DKJ03',
        detail = v_line_id::text || ':' || trim_scale(greatest(v_left, 0))::text;
    end if;
    select * into v_item from public.services where id = (l #>> '{stock,item_id}')::uuid and workspace_id = p_workspace_id;
    v_var := nullif(l #>> '{stock,variant_id}', '')::uuid;
    v_lot := nullif(l #>> '{stock,lot_id}', '')::uuid;
    v_units := l #> '{stock,units}';
    v_unit := nullif(l #>> '{commercial,unit,code}', '');
    if jsonb_typeof(v_units) = 'array' and v_qty <> (l #>> '{commercial,quantity}')::numeric then
      raise exception 'a line whose pieces are named is delivered whole' using errcode = 'DKJ04', detail = v_line_id::text;
    end if;
    v_named := v_lot is not null or coalesce(jsonb_typeof(v_units), '') = 'array';
    v_picked := null;
    if coalesce(jsonb_typeof(r -> 'picks'), 'null') <> 'null' and r -> 'picks' <> '[]'::jsonb then
      v_picked := public.goods_delivery_pick_parts(p_workspace_id, v_item, v_var, v_from, v_unit, v_qty, r -> 'picks', v_line_id);
      -- what was named never turns into the choice by expiry
      if coalesce(jsonb_array_length(v_picked), 0) = 0 then
        perform public.refuse('DKJ10', jsonb_build_object('line_id', v_line_id, 'pick', 1, 'reason', 'malformed'),
          'these picks name nothing that can leave');
      end if;
      -- what the document itself names stays: a pick may only say the same
      if v_named and v_picked is distinct from public.goods_delivery_pick_parts(p_workspace_id, v_item, v_var, v_from, v_unit, v_qty,
           case when jsonb_typeof(v_units) = 'array' then
             (select jsonb_agg(case when coalesce(u ->> 'piece_id', '') <> '' then jsonb_build_object('piece_id', u ->> 'piece_id')
                                    else jsonb_build_object('tag', u ->> 'tag') end) from jsonb_array_elements(v_units) u)
           else jsonb_build_array(jsonb_build_object('lot_id', v_lot, 'quantity', trim_scale(v_qty)::text)) end, v_line_id) then
        perform public.refuse('DKJ10', jsonb_build_object('line_id', v_line_id, 'pick', 1, 'reason', 'names_its_own'),
          'the document names what leaves on this line');
      end if;
    elsif coalesce(jsonb_typeof(v_units), '') <> 'array' and public.goods_delivery_by_piece(p_workspace_id, v_item) then
      perform public.refuse('DKJ11', jsonb_build_object('line_id', v_line_id, 'named', '0',
        'needed', trim_scale(public.stock_to_inventory(v_item.id, v_unit, v_qty))::text), 'name each piece that leaves');
    end if;
    v_lots := case when v_lot is not null then array[v_lot]
                   when v_picked is not null then array(select (x ->> 'lot_id')::uuid from jsonb_array_elements(v_picked) x) end;
    v_base := jsonb_strip_nulls(jsonb_build_object('item_id', v_item.id, 'variant_id', v_var, 'from', v_from, 'to', v_to,
                'invoice_line_id', case when v_invoice is not null then v_line_id end));
    v_parts := '[]'::jsonb;
    begin -- the stock part of the line: a shortage is told for all this delivery asks of the item (handler below)
    if v_picked is not null and not v_named then
      select jsonb_agg(v_base || x order by o) into v_parts from jsonb_array_elements(v_picked) with ordinality p (x, o);
    elsif v_item.tracking = 'none' or v_lot is not null then
      v_parts := jsonb_build_array(v_base || jsonb_strip_nulls(jsonb_build_object(
        'lot_id', v_lot, 'quantity', trim_scale(v_qty)::text, 'unit', v_unit, 'units', v_units)));
    else
      v_inv_qty := public.stock_to_inventory(v_item.id, v_unit, v_qty);
      if jsonb_typeof(v_units) = 'array' then
        -- the pieces named: each part is the lot its pieces carry
        select coalesce(jsonb_agg(v_base || jsonb_build_object('lot_id', g.lot_id, 'quantity', g.n::text,
                                  'unit', v_item.inventory_unit, 'units', g.units) order by g.first), '[]'::jsonb),
               bool_or(g.lot_id is null)
          into v_parts, v_fact
          from (select p.lot_id, count(*) n, jsonb_agg(u.value order by u.o) units, min(u.o) first
                  from jsonb_array_elements(v_units) with ordinality u (value, o)
                  left join lateral (
                    select tu.lot_id from public.stock_tagged_units tu
                     where tu.workspace_id = p_workspace_id and tu.item_id = v_item.id
                       and tu.id = coalesce(
                             case when coalesce(u.value ->> 'piece_id', '') <> '' then (u.value ->> 'piece_id')::uuid end,
                             (select tg.piece_id from public.stock_tags tg
                               where tg.workspace_id = p_workspace_id and tg.state = 'active' and tg.owner_kind = 'piece'
                                 and tg.code = public.stock_tag_normalize(u.value ->> 'tag')))) p on true
                 group by p.lot_id) g;
        if v_fact::boolean then
          raise exception 'a named piece is not in stock' using errcode = 'DKG22', detail = v_line_id::text;
        end if;
      else
        -- the stock path's own choice: the earliest expiry first, a part per lot
        for t in select * from public.stock_take(p_workspace_id, v_item.id, v_from, v_inv_qty, v_var) loop
          if t.lot_id is null then
            perform public.refuse('DKG03', public.stock_short_facts(v_item.id, v_from, v_inv_qty - t.quantity, v_inv_qty),
              'not enough in stock');
          end if;
          v_parts := v_parts || jsonb_build_array(v_base || jsonb_build_object(
            'lot_id', t.lot_id, 'quantity', trim_scale(t.quantity)::text, 'unit', v_item.inventory_unit));
        end loop;
      end if;
    end if;
    insert into public.goods_delivery_lines (workspace_id, delivery_id, line_id, quantity)
    values (p_workspace_id, v_delivery, v_line_id, v_qty) returning id into v_dl;
    perform set_config('deskilo.invoice_links', case when v_invoice is not null then 'on' else 'off' end, true);
    -- the one place a delivery is named as a sale's document (stock_apply_lines refuses it from anyone else)
    perform set_config('deskilo.delivery_links', case when v_invoice is null then 'on' else 'off' end, true);
    v_moved := public.stock_apply_lines(p_workspace_id, v_actor.id,
      md5('delivery_sale:' || v_delivery::text || ':' || v_line_id::text)::uuid, v_parts, 'sale', now(),
      case when v_invoice is not null then jsonb_build_object('invoice_id', v_invoice)
           else jsonb_build_object('goods_delivery_id', v_delivery) end, 'generic');
    exception when sqlstate 'DKG03' then
      get stacked diagnostics v_detail = pg_exception_detail;
      -- a shortage of another kind (goods packed in a unit) names no place: it passes as it is
      if coalesce(v_detail, '') not like '{%"place"%' then
        raise;
      end if;
      v_short := v_detail::jsonb;
      -- nothing of this delivery stays moved, so what its earlier lines took of the item is there, and is asked for too
      select coalesce(sum(m.quantity), 0) into v_taken
        from public.goods_delivery_lines dl
        join public.goods_delivery_movements gm on gm.delivery_line_id = dl.id
        join public.stock_movements m on m.id = gm.movement_id
       where dl.delivery_id = v_delivery and m.item_id = v_item.id and m.variant_id is not distinct from v_var
         and m.from_location_id = v_from and (v_lots is null or m.lot_id = any (v_lots));
      perform public.refuse('DKG03', v_short || jsonb_build_object(
        'have', trim_scale((v_short ->> 'have')::numeric + v_taken)::text,
        'asked', trim_scale((v_short ->> 'asked')::numeric + v_taken)::text), 'not enough in stock');
    end;
    perform set_config('deskilo.invoice_links', 'off', true);
    perform set_config('deskilo.delivery_links', 'off', true);
    insert into public.goods_delivery_movements (workspace_id, delivery_line_id, movement_id)
    select p_workspace_id, v_dl, (mv ->> 'id')::uuid from jsonb_array_elements(v_moved) mv;
    -- What moved is what the line says, however its parts were made; else nothing of the delivery stays. Six decimals, the
    -- finest a quantity is written in: a unit of three pieces does not divide exactly.
    select coalesce(sum((mv ->> 'quantity')::numeric), 0) into v_taken from jsonb_array_elements(v_moved) mv;
    if round(v_taken, 6) <> round(public.stock_to_inventory(v_item.id, v_unit, v_qty), 6) then
      perform public.refuse('DKJ11', jsonb_build_object('line_id', v_line_id, 'named', trim_scale(round(v_taken, 6))::text,
        'needed', trim_scale(round(public.stock_to_inventory(v_item.id, v_unit, v_qty), 6))::text),
        'another quantity would leave than the line delivers');
    end if;
    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'line_id', v_line_id, 'quantity', trim_scale(v_qty)::text, 'left', trim_scale(v_left - v_qty)::text));
  end loop;
  return jsonb_build_object('delivery_id', v_delivery, 'replayed', false, 'delivered_on', v_day, 'lines', v_out);
end
$fn$;
revoke execute on function public.deliver_goods_v1(uuid, text, uuid, jsonb, uuid, date, uuid) from public, anon;
grant execute on function public.deliver_goods_v1(uuid, text, uuid, jsonb, uuid, date, uuid) to authenticated, service_role;

-- What left of each line of a document, read from the movements of its deliveries: an entry per piece, else per lot, with
-- the delivery and its day. Goods without a lot or a piece have no entry.
create function public.goods_delivery_tracking(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce(jsonb_object_agg(z.line_id, z.entries), '{}'::jsonb)
    from (select gl.line_id, jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                   'delivery_id', d.id,
                   'delivered_on', coalesce(d.delivered_on,
                      (d.delivered_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date),
                   'lot', nullif(l.lot_code, ''), 'expires_on', l.expires_on, 'piece_id', mu.unit_id,
                   'tag', (select g.code from public.stock_tags g where g.piece_id = mu.unit_id
                            order by (g.state = 'active') desc, g.retired_at desc nulls last limit 1),
                   'quantity', case when mu.unit_id is not null then '1' else trim_scale(m.quantity)::text end,
                   'unit', s.inventory_unit))
                 order by d.delivered_on, d.delivered_at, d.id, l.expires_on nulls last, l.lot_code, m.id, mu.unit_id) as entries
            from public.goods_delivery_chain(p_workspace_id, p_source_kind, p_source_id) c
            join public.goods_deliveries d on d.workspace_id = p_workspace_id and d.source_kind = c.kind and d.source_id = c.id
            join public.workspaces w on w.id = d.workspace_id
            join public.goods_delivery_lines gl on gl.workspace_id = d.workspace_id and gl.delivery_id = d.id
            join public.goods_delivery_movements gm on gm.delivery_line_id = gl.id
            join public.stock_movements m on m.id = gm.movement_id
            join public.services s on s.id = m.item_id
            left join public.stock_lots l on l.id = m.lot_id
            left join public.stock_movement_units mu on mu.movement_id = m.id
           where m.lot_id is not null or mu.unit_id is not null
           group by gl.line_id) z
$fn$;
revoke execute on function public.goods_delivery_tracking(uuid, text, uuid) from public, anon, authenticated;

-- how the goods lines of a quote or an order are tracked today, by line: the mode, the tag mode, which level says the mode
-- (with the group's name) and which item it is
create function public.document_lines_tracking(p_workspace_id uuid, p_lines jsonb)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce(jsonb_object_agg(e ->> 'line_id', jsonb_strip_nulls(jsonb_build_object(
           'mode', x.p #>> '{tracking,value}', 'tag_mode', x.p #>> '{tag_mode,value}',
           'source', x.p #>> '{tracking,source}', 'group', x.p #>> '{tracking,group}'))), '{}'::jsonb)
    from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end) e
    join public.services s on s.workspace_id = p_workspace_id and s.id::text = e ->> 'item_id' and s.stockable
   cross join lateral (select public.item_effective_core(s.id) -> 'parameters' as p) x
   where e ->> 'supply' = 'goods' and coalesce(e ->> 'line_id', '') <> ''
$fn$;
revoke execute on function public.document_lines_tracking(uuid, jsonb) from public, anon, authenticated;

-- The key line_tracking of a revision: what its confirmation froze, else what the items say today, and which of the two.
-- With deliveries switched off there is no such key; a superseded revision that froze nothing has none either.
create function public.customer_order_line_tracking(o public.customer_orders, r public.customer_order_revisions)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select case when public.feature_effective(o.workspace_id, 'goodsDelivery') is not true or o.order_type = 'return' then '{}'::jsonb
              when r.frozen ? 'line_tracking' then
                jsonb_build_object('line_tracking', r.frozen -> 'line_tracking', 'line_tracking_frozen', true)
              when r.superseded_at is not null then '{}'::jsonb
              else jsonb_build_object('line_tracking', public.document_lines_tracking(o.workspace_id, r.lines),
                                      'line_tracking_frozen', false) end
$fn$;
revoke execute on function public.customer_order_line_tracking(public.customer_orders, public.customer_order_revisions)
  from public, anon, authenticated;

-- What the delivery sheet, the record and the note of a document need beside its lines: today and the first day that may
-- be said, the place goods leave from without a choice, the places that hold goods still to deliver (with the lines each
-- could serve), how each line is tracked today, and what left. Read by whoever reads the deliveries themselves.
create function public.goods_delivery_facts_v1(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_lines jsonb;
begin
  -- one of the two rights is enough, as for the deliveries' own tables
  perform public.command_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'issueInvoices') then 'issueInvoices' else 'viewFinances' end,
    'goodsDelivery', 'not allowed to read the deliveries', 'goods deliveries are not switched on in this business', 'DKJ01');
  v_lines := coalesce((select jsonb_agg(x) from jsonb_array_elements(
                         public.goods_delivery_source_lines(p_workspace_id, p_source_kind, p_source_id)) x
                        where x ->> 'supply' = 'goods'), '[]'::jsonb);
  return jsonb_build_object(
    'today', public.workspace_today(p_workspace_id),
    'since', public.goods_delivery_since(p_workspace_id, p_source_kind, p_source_id),
    'sale_place', (select jsonb_build_object('id', sl.id, 'code', sl.code, 'name', sl.name)
                     from public.invoice_sale_place(p_workspace_id) p join public.stock_locations sl on sl.id = p.place_id),
    'places', coalesce((select jsonb_agg(jsonb_build_object('id', y.id, 'code', y.code, 'name', y.name, 'lines', y.lines) order by y.code, y.id)
      from (select sl.id, sl.code, sl.name, jsonb_agg(distinct x #>> '{commercial,line_id}') as lines
              from jsonb_array_elements(v_lines) x
              join public.stock_balances b on b.workspace_id = p_workspace_id and b.item_id::text = x #>> '{stock,item_id}'
               and b.variant_id::text is not distinct from x #>> '{stock,variant_id}' and b.quantity > 0
              join public.stock_locations sl on sl.id = b.location_id
             where public.invoice_sale_place_eligible(p_workspace_id, sl.id)
             group by sl.id, sl.code, sl.name) y), '[]'::jsonb),
    'lines', coalesce((select jsonb_object_agg(x #>> '{commercial,line_id}', jsonb_strip_nulls(jsonb_build_object(
        'item_id', s.id, 'variant_id', x #>> '{stock,variant_id}', 'mode', s.tracking,
        'by_piece', public.goods_delivery_by_piece(p_workspace_id, s),
        -- how many pieces one of the line's unit is
        'pieces_per_unit', trim_scale(public.stock_to_inventory(s.id, nullif(x #>> '{commercial,unit,code}', ''), 1))::text,
        'named', case when x #>> '{stock,lot_id}' is not null or jsonb_typeof(x #> '{stock,units}') = 'array' then true end)))
      from jsonb_array_elements(v_lines) x
      join public.services s on s.workspace_id = p_workspace_id and s.id::text = x #>> '{stock,item_id}'
     where s.tracking <> 'none'), '{}'::jsonb),
    'delivered', public.goods_delivery_tracking(p_workspace_id, p_source_kind, p_source_id));
end
$fn$;
revoke execute on function public.goods_delivery_facts_v1(uuid, text, uuid) from public, anon;
grant execute on function public.goods_delivery_facts_v1(uuid, text, uuid) to authenticated, service_role;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

-- customer_order_json: how each line is tracked, on its revision; what left of each line, on the order
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.customer_order_json(public.customer_orders)'::regprocedure),
    $o$'superseded', r.superseded_at is not null)
        order by r.revision)$o$,
    $n$'superseded', r.superseded_at is not null)
        -- how each goods line is tracked, frozen at confirmation
        || public.customer_order_line_tracking(o, r)
        order by r.revision)$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$      select 1 from public.order_goods_left(o.id) g where g.quantity_left > 0));$o$,
    $n$      select 1 from public.order_goods_left(o.id) g where g.quantity_left > 0))
    -- the lots and pieces that left, by line, read from the movements
    || case when public.feature_effective(o.workspace_id, 'goodsDelivery') is true and o.order_type <> 'return'
            then jsonb_build_object('delivered_tracking', public.goods_delivery_tracking(o.workspace_id, 'order', o.id))
            else '{}'::jsonb end;$n$);
  if v_def is null then
    raise exception '1397: a customer_order_json anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- confirm_customer_order_v1: how the lines are tracked becomes part of what is frozen. Stated whole from its live
-- definition, which carries what was patched into it since.
-- restates 1271: 4 of 97 lines change
CREATE OR REPLACE FUNCTION public.confirm_customer_order_v1(p_workspace_id uuid, p_order_id uuid, p_revision integer, p_expected_version integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_o public.customer_orders;
  v_rev public.customer_order_revisions;
  v_dry jsonb;
  v_frozen jsonb;
  v_currency text;
begin
  v_actor := public.customer_order_actor(p_workspace_id);
  select * into v_o from public.customer_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  select * into v_rev from public.customer_order_revisions r
   where r.order_id = v_o.id and r.revision = p_revision for update;
  if v_rev.id is null then raise exception 'unknown revision' using errcode = 'DKQ01'; end if;
  if v_rev.status = 'confirmed' then
    return jsonb_build_object('order_id', v_o.id, 'reference', v_o.reference,
                              'revision', v_rev.revision, 'replayed', true);
  end if;
  if v_o.status not in ('draft', 'confirmed') then
    raise exception 'this order can no longer be confirmed' using errcode = 'DKQ03';
  end if;
  if v_rev.draft_version is distinct from p_expected_version then
    raise exception 'the draft changed since it was read' using errcode = 'DKQ02';
  end if;
  perform public.document_lines_complete(p_workspace_id, v_rev.lines);
  if v_o.order_type = 'return' then
    perform public.customer_order_return_check(p_workspace_id, v_o, v_rev.lines);
  end if;
  perform public.customer_order_discount_check(p_workspace_id, v_o.id, v_rev.header);
  perform public.document_prices_current(p_workspace_id, v_o.subject_member_id, v_rev.lines, v_rev.ordered_on,
                                         v_rev.header ->> 'currency', v_o.returns_order_id::text, v_o.id,
                                         (v_rev.header ->> 'discount_percent')::numeric);
  v_dry := public.customer_quote_dry_run(p_workspace_id, v_actor, v_o.subject_member_id,
                                         v_rev.lines, v_rev.ordered_on);
  if jsonb_array_length(v_dry -> 'missing') > 0 then
    raise exception 'the order is not complete' using errcode = 'DKQ06',
      detail = array_to_string(array(select jsonb_array_elements_text(v_dry -> 'missing')), ',');
  end if;
  if v_o.order_type <> 'return' and public.document_delivery_address_missing(v_rev.header, v_rev.lines)
     and public.feature_effective(p_workspace_id, 'goodsDelivery') is true then
    raise exception 'the goods are delivered and the order says no address' using errcode = 'DKQ15',
      detail = 'delivery_address';
  end if;
  if v_o.reference is null then
    update public.customer_orders
       set reference = public.next_document_number(p_workspace_id, 'order')
     where id = v_o.id returning * into v_o;
  end if;
  -- the totals are priced in the business's currency: an order stated in another one is not confirmed, so the
  -- frozen totals are always in the order's currency. A draft saved before the currency was stated is in the one the
  -- order was confirmed in, else the business's.
  v_currency := coalesce(v_rev.header ->> 'currency',
    (select public.customer_order_revision_currency(r) from public.customer_order_revisions r
      where r.order_id = v_o.id and r.status = 'confirmed' order by r.revision desc limit 1),
    (select w.currency_code from public.workspaces w where w.id = p_workspace_id));
  if v_currency is distinct from (v_dry #>> '{result,currency}') then
    raise exception 'the order is in another currency than the business prices in' using errcode = 'DKQ06',
      detail = 'currency';
  end if;
  v_rev.header := v_rev.header || jsonb_build_object('currency', v_currency);
  v_frozen := jsonb_build_object(
    'reference', v_o.reference, 'revision', v_rev.revision, 'subject_id', v_o.subject_member_id,
    'ordered_on', v_rev.ordered_on, 'requested_on', v_rev.requested_on,
    'buyer_reference', v_rev.buyer_reference, 'notes', v_rev.notes,
    'lines_input', v_rev.lines,
    'header', v_rev.header,
    'lines', v_dry #> '{result,lines}',
    'totals', jsonb_build_object('total_cents', v_dry #> '{result,total_cents}',
                                 'currency', v_dry #> '{result,currency}',
                                 'vat_totals', v_dry #> '{result,vat_totals}'))
    || case when public.feature_effective(p_workspace_id, 'goodsDelivery') is true and v_o.order_type <> 'return'
            then jsonb_build_object('line_tracking', public.document_lines_tracking(p_workspace_id, v_rev.lines))
            else '{}'::jsonb end;
  update public.customer_order_revisions r
     set superseded_at = now()
   where r.order_id = v_o.id and r.status = 'confirmed' and r.superseded_at is null;
  update public.customer_order_revisions set
    status = 'confirmed', frozen = v_frozen, header = v_rev.header,
    confirmed_at = now(), confirmed_by_member_id = v_actor.id,
    content_digest = encode(sha256(convert_to(v_frozen::text, 'UTF8')), 'hex')
   where id = v_rev.id returning * into v_rev;
  update public.customer_orders set status = 'confirmed' where id = v_o.id;
  -- the ship days of lines the confirmed revision no longer has are gone; the order's own day stays
  delete from public.customer_order_ship_dates s
   where s.order_id = v_o.id and s.line_id <> ''
     and not exists (select 1 from jsonb_array_elements(v_rev.lines) e where e ->> 'line_id' = s.line_id);
  return jsonb_build_object('order_id', v_o.id, 'reference', v_o.reference,
                            'revision', v_rev.revision, 'digest', v_rev.content_digest, 'replayed', false);
end;
$function$;
revoke execute on function public.confirm_customer_order_v1(uuid, uuid, integer, integer) from public, anon;

select public.set_deskilo_schema_version(1397);
