-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supplier_party_link_allowed(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.mcp_is_delegated() or auth.uid() is null or not public.has_permission(p_workspace_id, 'managePurchases')
     or not public.has_permission(p_workspace_id, 'manageBillingCustomers') then
    raise exception 'linking a supplier to a member needs purchases and billing customers' using errcode = 'DKN01';
  end if;
end;
$function$
