-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_catalogue_drop_holdings(p_workspace_id uuid, p_table text, p_ids text[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  delete from public.session_entitlement_uses u
   using public.session_entitlements e
   where u.entitlement_id = e.id and e.workspace_id = p_workspace_id
     and e.legacy ->> 'table' = p_table and e.legacy ->> 'id' = any(p_ids);
  delete from public.session_entitlements e
   where e.workspace_id = p_workspace_id and e.legacy ->> 'table' = p_table and e.legacy ->> 'id' = any(p_ids);
end
$function$
