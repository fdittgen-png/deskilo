-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_writer(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if (public.has_permission(p_workspace_id, 'issueInvoices') or public.has_permission(p_workspace_id, 'managePurchases')) is not true then
    raise exception 'linked orders are written by whoever writes the orders of the business' using errcode = 'DKN01';
  end if;
end;
$function$
