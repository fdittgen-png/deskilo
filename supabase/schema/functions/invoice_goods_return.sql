-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_goods_return(p_workspace_id uuid, p_actor uuid, p_invoice_id uuid, p_lines text[] DEFAULT NULL::text[], p_return uuid DEFAULT NULL::uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_lines jsonb;
  v_sources jsonb;
  v_moved jsonb;
  v_tags boolean := public.feature_effective(p_workspace_id, 'stockTags');
  v_return uuid := coalesce(p_return, md5('invoice_return:' || p_invoice_id::text)::uuid);
begin
  -- the items, then the sales, each in id order: the order a return by the stock door takes them in
  perform 1 from public.services s
   where s.workspace_id = p_workspace_id
     and s.id in (select x.item_id from public.stock_movements x
                   where x.workspace_id = p_workspace_id and x.id in (select sm.movement_id from public.invoice_goods_out(p_workspace_id, p_invoice_id) sm
     where p_lines is null and sm.sale or sm.invoice_line_id::text = any (p_lines)))
   order by s.id for update;
  perform 1 from public.stock_movements x
   where x.workspace_id = p_workspace_id and x.id in (select sm.movement_id from public.invoice_goods_out(p_workspace_id, p_invoice_id) sm
     where p_lines is null and sm.sale or sm.invoice_line_id::text = any (p_lines))
   order by x.id for update;
  -- what is still out on each sale: its quantity less what was reversed on it
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
           'item_id', m.item_id, 'variant_id', m.variant_id, 'lot_id', m.lot_id,
           'from', m.to_location_id, 'to', m.from_location_id,
           'quantity', trim_scale(m.still_out)::text, 'line_no', m.rn, 'expired_ack', true,
           'invoice_line_id', (select sm.invoice_line_id from public.invoice_goods_out(p_workspace_id, p_invoice_id) sm
                                where sm.movement_id = m.id),
           'units', case when v_tags then (select jsonb_agg(jsonb_build_object('piece_id', mu.unit_id) order by mu.unit_id)
                                              from public.stock_movement_units mu
                                              join public.stock_tagged_units tu on tu.workspace_id = p_workspace_id and tu.id = mu.unit_id
                                             where mu.movement_id = m.id and tu.location_id = m.to_location_id) end))
           order by m.rn), '[]'::jsonb),
         coalesce(jsonb_agg(jsonb_build_object('line_no', m.rn, 'source', m.id, 'quantity', trim_scale(m.still_out)::text)
           order by m.rn), '[]'::jsonb)
    into v_lines, v_sources
    from (select y.*, row_number() over (order by y.request_id, y.line_no, y.part) rn
            from (select x.*, x.quantity - coalesce((select sum(r.quantity) from public.stock_reversals r
                                                       where r.workspace_id = p_workspace_id and r.source_movement_id = x.id), 0) as still_out
                    from public.stock_movements x
                   where x.workspace_id = p_workspace_id and x.id in (select sm.movement_id from public.invoice_goods_out(p_workspace_id, p_invoice_id) sm
     where p_lines is null and sm.sale or sm.invoice_line_id::text = any (p_lines))) y
           where y.still_out > 0) m;
  if jsonb_array_length(v_lines) = 0 then
    return 0;
  end if;
  perform set_config('deskilo.invoice_links', 'on', true);
  v_moved := public.stock_apply_lines(p_workspace_id, p_actor, v_return,
    v_lines, 'return_in', now(), jsonb_build_object('invoice_id', p_invoice_id), 'return');
  perform set_config('deskilo.invoice_links', 'off', true);
  -- the void is recorded as the return it is: one return, one reversal per sale, each naming the movement that brought it back
  insert into public.stock_returns (workspace_id, return_id, kind, digest, request_id, actor_member_id, occurred_at, result)
  values (p_workspace_id, v_return, 'customer', md5('invoice_void:' || v_return::text), v_return, p_actor, now(),
          jsonb_build_object('return_id', v_return, 'kind', 'customer', 'invoice_id', p_invoice_id, 'lines', (
            select jsonb_agg(jsonb_build_object(
                     'return_line_id', md5('invoice_return_line:' || (s ->> 'source'))::uuid, 'movement_id', mv ->> 'id',
                     'source_movement_id', s ->> 'source', 'quantity', s ->> 'quantity', 'remaining', '0')
                     order by (s ->> 'line_no')::int)
              from jsonb_array_elements(v_sources) s
              join jsonb_array_elements(v_moved) mv on (mv ->> 'line_no')::int = (s ->> 'line_no')::int)));
  insert into public.stock_reversals (workspace_id, return_id, return_line_id, kind, source_movement_id, movement_id, quantity)
  select p_workspace_id, v_return, md5('invoice_return_line:' || (s ->> 'source'))::uuid, 'customer',
         (s ->> 'source')::uuid, (mv ->> 'id')::uuid, (s ->> 'quantity')::numeric
    from jsonb_array_elements(v_sources) s
    join jsonb_array_elements(v_moved) mv on (mv ->> 'line_no')::int = (s ->> 'line_no')::int;
  return jsonb_array_length(v_lines);
end
$function$
