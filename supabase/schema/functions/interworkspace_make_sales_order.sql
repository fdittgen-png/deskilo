-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_make_sales_order(p_workspace_id uuid, p_customer uuid, p_terms jsonb, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.interworkspace_make_sales_order_core(p_workspace_id, (public.customer_order_actor(p_workspace_id)).id, p_customer, p_terms, p_request_id);
$function$
