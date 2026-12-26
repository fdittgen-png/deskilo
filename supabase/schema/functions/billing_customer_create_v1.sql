-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_customer_create_v1(p_workspace uuid, p_party jsonb, p_capacity text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.billing_manage_guard(p_workspace);
  perform public.require_feature(p_workspace, 'billingCustomers');
  return public.billing_customer_make(p_workspace, p_party, p_capacity);
end
$function$
