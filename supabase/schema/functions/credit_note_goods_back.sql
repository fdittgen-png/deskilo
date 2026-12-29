-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.credit_note_goods_back(p_workspace_id uuid, p_credit_id uuid)
 RETURNS TABLE(reversal_id uuid, movement_id uuid, sale_id uuid, line_id text, still numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select r.id, m.id, public.goods_first_left(p_workspace_id, m.id), m.invoice_line_id::text,
         r.quantity - coalesce((select sum(c.quantity) from public.stock_reversals c
                                 where c.workspace_id = p_workspace_id and c.source_movement_id = m.id), 0)
    from public.stock_reversals r join public.stock_movements m on m.workspace_id = r.workspace_id and m.id = r.movement_id
   where r.workspace_id = p_workspace_id and r.return_id = md5('invoice_credit_return:' || p_credit_id::text)::uuid;
$function$
