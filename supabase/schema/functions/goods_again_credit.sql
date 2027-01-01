-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_again_credit(p_workspace_id uuid, p_invoice_id uuid, p_credit_id uuid, p_line text, p_quantity numeric, p_credited numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  g record;
  v_take numeric;
  v_rest numeric;
  r record;
begin
  select * into g from public.invoice_line_goods(p_workspace_id, p_invoice_id, p_line, p_quantity);
  v_take := round(least(g.again, greatest(least(p_credited, p_quantity) - g.back, 0)), 6);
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
  return jsonb_build_object('credited', v_take, 'again', g.again_all - v_take, 'gone', g.sent, 'due', g.gone_once);
end;
$function$
