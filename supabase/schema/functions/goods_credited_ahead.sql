-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_credited_ahead(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
 RETURNS TABLE(line_id text, quantity numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select x.line_id, x.quantity from (
    select l #>> '{commercial,line_id}' as line_id,
           least(c.credited - g.back, (l #>> '{commercial,quantity}')::numeric - g.gone_once) as quantity
      from public.invoices i
     cross join lateral jsonb_array_elements(i.lines) l
     cross join lateral (select public.invoice_line_credited(p_workspace_id, i.id, l #>> '{commercial,line_id}') as credited) c
     cross join lateral public.invoice_line_goods(p_workspace_id, i.id, l #>> '{commercial,line_id}', (l #>> '{commercial,quantity}')::numeric) g
     where i.workspace_id = p_workspace_id and i.voided_at is null and l ->> 'supply' = 'goods' and c.credited > 0
       and i.id in (select c.id from public.goods_delivery_chain(p_workspace_id, p_source_kind, p_source_id) c where c.kind = 'invoice')) x
   where x.quantity > 0;
$function$
