-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_order_line_bill(p_order_id uuid, p_line_no integer)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(nullif(btrim(d.original_reference), ''), d.id::text) from public.purchase_documents d
   where d.purchase_order_id = p_order_id and d.kind = 'bill' and d.state in ('pending', 'approved')
     and p_line_no <= coalesce(d.order_lines_to, (select min(c.first_line) - 1 from public.interworkspace_changes c
           join public.interworkspace_orders o on o.id = c.order_id where o.purchase_order_id = p_order_id), 2147483647)
   order by d.id limit 1;
$function$
