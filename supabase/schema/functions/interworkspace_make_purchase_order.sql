-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_make_purchase_order(p_workspace_id uuid, p_supplier uuid, p_terms jsonb, p_items jsonb, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.interworkspace_make_purchase_order_core(p_workspace_id, public.purchase_order_actor(p_workspace_id), p_supplier, p_terms, p_items, p_request_id);
$function$
