-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.cancel_customer_order_v1(p_workspace_id uuid, p_order_id uuid, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  return public.cancel_customer_order_core(p_workspace_id, (public.customer_order_actor(p_workspace_id)).id, p_order_id, p_reason);
end;
$function$
