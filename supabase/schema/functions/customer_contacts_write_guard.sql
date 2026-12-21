-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_contacts_write_guard(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
begin
  perform public.billing_manage_guard(p_workspace_id);
  if public.feature_effective(p_workspace_id, 'salesOrders') is not true then
    raise exception 'sales orders are not switched on in this business' using errcode = 'DKQ10';
  end if;
end;
$function$
