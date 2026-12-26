-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_delivery_unit_codes_asked(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
 RETURNS TABLE(line_id text, item_id uuid, line_unit text, code_unit text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select x #>> '{commercial,line_id}', c.item_id, nullif(x #>> '{commercial,unit,code}', ''), c.unit
    from (select case p_source_kind
                   when 'invoice' then (select i.member_id from public.invoices i where i.id = p_source_id and i.workspace_id = p_workspace_id)
                   when 'quote' then (select q.subject_member_id from public.customer_quotes q where q.id = p_source_id and q.workspace_id = p_workspace_id)
                   when 'order' then (select o.subject_member_id from public.customer_orders o where o.id = p_source_id and o.workspace_id = p_workspace_id)
                 end as customer_id) s
   cross join lateral jsonb_array_elements(public.goods_delivery_source_lines(p_workspace_id, p_source_kind, p_source_id)) x
   cross join lateral public.customer_item_code_for_line(p_workspace_id, s.customer_id, x #>> '{stock,item_id}', x #>> '{stock,variant_id}',
                                                         x #>> '{commercial,unit,code}') c
   where x ->> 'supply' = 'goods' and c.per_unit and public.customer_item_codes_on(p_workspace_id)
$function$
