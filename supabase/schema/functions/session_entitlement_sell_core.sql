-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entitlement_sell_core(p_workspace_id uuid, p_request_id uuid, p_holder uuid, p_product_id uuid, p_credit_reason text, p_actor members)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.session_entitlement_sell_from(p_workspace_id, p_request_id, p_holder, p_product_id, p_credit_reason, p_actor, null, false)
$function$
