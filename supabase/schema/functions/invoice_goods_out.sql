-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_goods_out(p_workspace_id uuid, p_invoice_id uuid)
 RETURNS TABLE(movement_id uuid, invoice_line_id uuid, sale boolean, still_out numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with recursive went as (
    select sm.movement_id, sm.invoice_line_id, true as sale from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm
    union
    select c.movement_id, w.invoice_line_id, false
      from went w
      join public.stock_reversals r on r.workspace_id = p_workspace_id and r.source_movement_id = w.movement_id
      join public.stock_reversals c on c.workspace_id = p_workspace_id and c.source_movement_id = r.movement_id and c.kind = 'correction'
  )
  select w.movement_id, w.invoice_line_id, w.sale,
         m.quantity - coalesce((select sum(b.quantity) from public.stock_reversals b
                                 where b.workspace_id = p_workspace_id and b.source_movement_id = w.movement_id), 0)
    from went w join public.stock_movements m on m.workspace_id = p_workspace_id and m.id = w.movement_id;
$function$
