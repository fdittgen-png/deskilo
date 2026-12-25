-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_entry_order(p_entry einvoice_inbox)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case when count(*) = 1 then (array_agg(jsonb_build_object('id', o.id, 'number', o.number, 'state', o.state)))[1] end
    from (select p.id, p.state, coalesce(p.document_number, p.reference) as number
            from public.purchase_orders p
           where p.workspace_id = p_entry.workspace_id and p.supplier_id = p_entry.supplier_id
             and p.state not in ('draft', 'cancelled')) o
   where upper(p_entry.order_reference) ~ ('(^|[^[:alnum:]])' || regexp_replace(upper(o.number), '([^[:alnum:]])', '\\\1', 'g') || '($|[^[:alnum:]])');
$function$
