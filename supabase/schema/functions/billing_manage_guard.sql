-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_manage_guard(p_workspace uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '28000'; end if;
  if public.mcp_is_delegated() then
    raise exception 'billing customers are managed in the app, not by an assistant' using errcode = 'DKU02';
  end if;
  if not public.has_permission(p_workspace, 'manageBillingCustomers') then
    raise exception 'managing billing customers needs its own right' using errcode = 'DKN01';
  end if;
end
$function$
