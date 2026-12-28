-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_deposit_applies(p_order customer_orders)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_order.order_type <> 'return' and p_order.status = 'confirmed'
     and not exists (select 1 from public.customer_order_invoicings i where i.order_id = p_order.id)
     and public.received_deposit_supported(p_order.workspace_id)
     and public.feature_effective(p_order.workspace_id, 'standaloneInvoicing')
$function$
