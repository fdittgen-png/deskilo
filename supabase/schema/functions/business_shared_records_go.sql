-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_shared_records_go()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  delete from public.interworkspace_orders where workspace_id = old.id or buyer_workspace_id = old.id;
  delete from public.party_links where target_workspace_id = old.id;
  delete from public.billing_party_links where target_workspace_id = old.id;
  return null;
end
$function$
