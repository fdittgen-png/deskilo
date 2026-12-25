-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_read_by_another(p_workspace_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER COST 1000
 SET search_path TO ''
AS $function$
  select exists (
    select 1
      from (select public.einvoice_credentials_resolved(p_workspace_id) -> 'config' as config) mine
     cross join lateral public.einvoice_same_account(
             p_workspace_id, mine.config ->> 'base_url', mine.config ->> 'client_id', mine.config ->> 'client_secret') o(id)
      join public.einvoice_receive_states other on other.workspace_id = o.id and other.receiving
      join public.einvoice_receive_states own on own.workspace_id = p_workspace_id
     where (other.receiving_since, other.workspace_id) < (own.receiving_since, own.workspace_id)
       and public.einvoice_receive_obstacle(o.id) is null);
$function$
