-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_same_account(p_workspace_id uuid, p_base_url text, p_client_id text, p_client_secret text)
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with near as materialized (
    select c.workspace_id from public.einvoice_credentials c
     where c.provider = 'fr_pa' and c.workspace_id <> p_workspace_id
       and btrim(c.config ->> 'client_id') = btrim(p_client_id)
       and public.einvoice_account_address(c.config ->> 'base_url') = public.einvoice_account_address(p_base_url))
  select n.workspace_id from near n
   where btrim(public.einvoice_credentials_resolved(n.workspace_id) -> 'config' ->> 'client_secret') = nullif(btrim(p_client_secret), '');
$function$
