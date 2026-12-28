-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_again_credit(p_workspace_id uuid, p_invoice_id uuid, p_credit_id uuid, p_line text, p_quantity numeric, p_credited numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_gone numeric;
  v_again numeric;
  v_due numeric;
  v_take numeric := 0;
  v_rest numeric;
  r record;
begin
  select sum(gl.quantity), coalesce(sum(public.goods_delivery_line_again(gl)), 0) into v_gone, v_again
    from public.goods_delivery_lines gl
   where gl.workspace_id = p_workspace_id and gl.id in (
     select gm.delivery_line_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm
       join public.goods_delivery_movements gm on gm.workspace_id = p_workspace_id and gm.movement_id = sm.movement_id
      where sm.invoice_line_id::text = p_line);
  if v_again = 0 then return '{"credited": 0, "again": 0}'; end if;
  -- open: as much of it as the line still misses at the customer
  v_rest := least(v_again, greatest(p_quantity - (v_gone - v_again), 0));
  v_due := v_gone - v_again + v_rest;
  if v_rest > 0 then
    -- what the credit notes reach, less what came back for good; of an item made of others, the part of which most came back decides
    select round(least(v_rest, greatest(min(least(p_credited / p_quantity, 1) * v_due - (c.back * v_gone / c.sold - v_again)), 0)), 6) into v_take
      from (select sum(m.quantity) as sold, sum((select coalesce(sum(b.quantity), 0) from public.stock_reversals b
                     where b.workspace_id = p_workspace_id and b.source_movement_id = m.id)) as back
              from public.stock_movements m
             where m.workspace_id = p_workspace_id and m.id in (
               select sm.movement_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm where sm.invoice_line_id::text = p_line)
             group by m.item_id, m.variant_id) c;
    v_rest := v_take;
    for r in select gl.id, public.goods_delivery_line_again(gl) as again
               from public.goods_delivery_lines gl join public.goods_deliveries d on d.workspace_id = gl.workspace_id and d.id = gl.delivery_id
              where gl.workspace_id = p_workspace_id and gl.id in (
                select gm.delivery_line_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm
                  join public.goods_delivery_movements gm on gm.workspace_id = p_workspace_id and gm.movement_id = sm.movement_id
                 where sm.invoice_line_id::text = p_line)
              order by d.delivered_at desc, gl.id loop
      exit when v_rest <= 0;
      continue when r.again <= 0;
      insert into public.goods_again_credited (workspace_id, credit_invoice_id, delivery_line_id, quantity)
      values (p_workspace_id, p_credit_id, r.id, least(r.again, v_rest));
      v_rest := v_rest - least(r.again, v_rest);
    end loop;
  end if;
  return jsonb_build_object('credited', v_take, 'again', v_again - v_take, 'gone', v_gone, 'due', v_due);
end;
$function$
