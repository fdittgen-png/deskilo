-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_delivered(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
 RETURNS TABLE(line_id uuid, delivered numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select gl.line_id, sum(gl.quantity)
    from public.goods_delivery_lines gl
    join public.goods_deliveries d on d.workspace_id = gl.workspace_id and d.id = gl.delivery_id
   where gl.workspace_id = p_workspace_id
     and ((d.source_kind = p_source_kind and d.source_id = p_source_id)
          or (p_source_kind = 'invoice' and d.source_kind = 'quote'
              and d.source_id in (select c.quote_id from public.customer_quote_conversions c
                                   where c.workspace_id = p_workspace_id and c.invoice_id = p_source_id)))
   group by gl.line_id;
$function$
