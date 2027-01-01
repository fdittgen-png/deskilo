-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_credit_goods_return(p_workspace_id uuid, p_actor uuid, p_invoice_id uuid, p_credit_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_credit public.invoices;
  v_invoice public.invoices;
  v_tags boolean := public.feature_effective(p_workspace_id, 'stockTags');
  v_return uuid := md5('invoice_credit_return:' || p_credit_id::text)::uuid;
  v_lines jsonb := '[]'::jsonb;
  v_sources jsonb := '[]'::jsonb;
  v_moved jsonb;
  v_no integer := 0;
  c jsonb;
  m record;
  v_line text;
  v_qty numeric;
  v_credited numeric;
  v_sold numeric;
  v_reversed numeric;
  v_left numeric;
  v_take numeric;
  v_units jsonb;
  v_goods jsonb;
  v_told boolean := false;
  k record;
begin
  select * into v_credit from public.invoices where id = p_credit_id and workspace_id = p_workspace_id;
  select * into v_invoice from public.invoices where id = p_invoice_id and workspace_id = p_workspace_id;
  if v_credit.credit_goods ->> 'to' = 'customer'
     or not exists (select 1 from jsonb_array_elements(v_credit.lines) x where x ->> 'supply' = 'goods') then
    return 0;
  end if;
  -- the items, then the sales, each in id order: the order a return by the stock door and a void take them in
  perform 1 from public.services s
   where s.workspace_id = p_workspace_id
     and s.id in (select x.item_id from public.stock_movements x
                   where x.workspace_id = p_workspace_id and x.id in (select sm.movement_id from public.invoice_goods_out(p_workspace_id, p_invoice_id) sm))
   order by s.id for update;
  perform 1 from public.stock_movements x
   where x.workspace_id = p_workspace_id and x.id in (select sm.movement_id from public.invoice_goods_out(p_workspace_id, p_invoice_id) sm)
   order by x.id for update;
  for c in select e from jsonb_array_elements(v_credit.lines) e where e ->> 'supply' = 'goods' loop
    v_line := c #>> '{commercial,credits_line_id}';
    select (l #>> '{commercial,quantity}')::numeric into v_qty
      from jsonb_array_elements(v_invoice.lines) l where l #>> '{commercial,line_id}' = v_line;
    -- what the live credit notes of the invoice credited on this line, this one included
    select coalesce(sum((cl #>> '{commercial,quantity}')::numeric), 0) into v_credited
      from public.invoices ci, jsonb_array_elements(ci.lines) cl
     where ci.workspace_id = p_workspace_id and ci.credit_of_invoice_id = p_invoice_id and ci.voided_at is null
       and ci.credit_goods ->> 'to' is distinct from 'customer'
       and cl #>> '{commercial,credits_line_id}' = v_line;
    -- goods that came back to go again: the ones still open are taken off the order first, for they are at nobody's place but ours
    v_goods := public.goods_again_credit(p_workspace_id, p_invoice_id, p_credit_id, v_line, v_qty, v_credited);
    v_told := v_told or (v_goods ->> 'credited')::numeric > 0;
    -- of the line, what is credited beyond the pieces that never left comes back, each component of it for so many: a plain
    -- item is its own only one
    for k in
      select x.item_id, x.variant_id, bool_or(x.composition_id is not null) as composed
        from public.stock_movements x
       where x.workspace_id = p_workspace_id and x.id in (select sm.movement_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm
                 where sm.invoice_line_id::text = v_line)
       group by x.item_id, x.variant_id order by x.item_id, x.variant_id nulls first
    loop
    select coalesce(sum(x.quantity), 0),
           -- what came back and was not put back with the customer since
           coalesce(sum((select sum(b.quantity) from public.goods_movement_back(p_workspace_id, x.id) b)), 0)
      into v_sold, v_reversed
      from public.stock_movements x
     where x.workspace_id = p_workspace_id and x.id in (select sm.movement_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm
                 where sm.invoice_line_id::text = v_line)
       and x.item_id = k.item_id and x.variant_id is not distinct from k.variant_id;
    if (v_goods ->> 'again')::numeric > 0 then
      -- goods that came back and were sent again count on neither side: neither as sold twice nor as brought back
      v_reversed := round(v_reversed - v_sold * (v_goods ->> 'again')::numeric / (v_goods ->> 'gone')::numeric, 6);
      v_sold := round(v_sold * (v_goods ->> 'due')::numeric / (v_goods ->> 'gone')::numeric, 6);
    end if;
    v_left := v_sold * greatest(least(v_credited, v_qty) - (v_qty - (v_goods ->> 'due')::numeric), 0) / (v_goods ->> 'due')::numeric;
    v_left := case when k.composed then round(v_left, 6) else v_left end - v_reversed;
    continue when v_left <= 0;
    for m in
      select x.*, x.quantity - coalesce((select sum(r.quantity) from public.stock_reversals r
                                          where r.workspace_id = p_workspace_id and r.source_movement_id = x.id), 0) as still_out
        from public.stock_movements x
       where x.workspace_id = p_workspace_id and x.id in (select sm.movement_id from public.invoice_goods_out(p_workspace_id, p_invoice_id) sm
                 where sm.invoice_line_id::text = v_line)
         and x.item_id = k.item_id and x.variant_id is not distinct from k.variant_id
       -- the sales first, then what a corrected return or a cancelled credit note put back with the customer
       order by x.reason <> 'sale', x.request_id, x.line_no, x.part
    loop
      exit when v_left <= 0;
      continue when m.still_out <= 0;
      v_take := least(m.still_out, v_left);
      v_units := null;
      if v_tags and exists (select 1 from public.stock_movement_units mu where mu.movement_id = m.id) then
        -- pieces come back whole: the ones of this sale still at the customer, in id order
        v_take := floor(v_take);
        continue when v_take <= 0;
        select jsonb_agg(jsonb_build_object('piece_id', u.unit_id) order by u.unit_id) into v_units
          from (select mu.unit_id from public.stock_movement_pieces_left(p_workspace_id, m.id) mu
                 order by mu.unit_id limit v_take::integer) u;
        continue when v_units is null;
        v_take := jsonb_array_length(v_units);
      end if;
      v_no := v_no + 1;
      v_lines := v_lines || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
        'item_id', m.item_id, 'variant_id', m.variant_id, 'lot_id', m.lot_id,
        'from', m.to_location_id, 'to', coalesce((v_credit.credit_goods ->> 'location_id')::uuid, m.from_location_id),
        'quantity', trim_scale(v_take)::text, 'line_no', v_no, 'expired_ack', true,
        'invoice_line_id', c #>> '{commercial,line_id}', 'units', v_units)));
      v_sources := v_sources || jsonb_build_array(jsonb_build_object(
        'line_no', v_no, 'source', m.id, 'quantity', trim_scale(v_take)::text));
      v_left := v_left - v_take;
    end loop;
    end loop;
  end loop;
  if v_told then
    perform public.interworkspace_tell_source(p_workspace_id, 'invoice', p_invoice_id);
  end if;
  if v_no = 0 then
    return 0;
  end if;
  perform set_config('deskilo.invoice_links', 'on', true);
  v_moved := public.stock_apply_lines(p_workspace_id, p_actor, v_return,
    v_lines, 'return_in', public.business_now(p_workspace_id), jsonb_build_object('invoice_id', p_credit_id), 'return');
  perform set_config('deskilo.invoice_links', 'off', true);
  -- the credit note's return is recorded as the return it is, so the one bound counts it
  insert into public.stock_returns (workspace_id, return_id, kind, digest, request_id, actor_member_id, occurred_at, result)
  values (p_workspace_id, v_return, 'customer', md5('invoice_credit:' || p_credit_id::text), v_return, p_actor, public.business_now(p_workspace_id),
          jsonb_build_object('return_id', v_return, 'kind', 'customer', 'invoice_id', p_credit_id,
                             'credit_of_invoice_id', p_invoice_id, 'lines', (
            select jsonb_agg(jsonb_build_object(
                     'return_line_id', md5('invoice_credit_return_line:' || p_credit_id::text || ':' || (s ->> 'source'))::uuid,
                     'movement_id', mv ->> 'id', 'source_movement_id', s ->> 'source', 'quantity', s ->> 'quantity')
                     order by (s ->> 'line_no')::int)
              from jsonb_array_elements(v_sources) s
              join jsonb_array_elements(v_moved) mv on (mv ->> 'line_no')::int = (s ->> 'line_no')::int)));
  insert into public.stock_reversals (workspace_id, return_id, return_line_id, kind, source_movement_id, movement_id, quantity)
  select p_workspace_id, v_return, md5('invoice_credit_return_line:' || p_credit_id::text || ':' || (s ->> 'source'))::uuid,
         'customer', (s ->> 'source')::uuid, (mv ->> 'id')::uuid, (s ->> 'quantity')::numeric
    from jsonb_array_elements(v_sources) s
    join jsonb_array_elements(v_moved) mv on (mv ->> 'line_no')::int = (s ->> 'line_no')::int;
  return v_no;
end
$function$
