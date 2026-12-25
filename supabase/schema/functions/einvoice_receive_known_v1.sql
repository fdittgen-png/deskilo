-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_receive_known_v1(p_workspace_id uuid, p_lease_token uuid, p_flow_ids text[])
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(array_agg(d.flow_id order by d.flow_id collate "C"), '{}'::text[])
    from public.einvoice_receive_states s
    join public.einvoice_deliveries d on d.workspace_id = s.workspace_id and d.account_hash = s.account_hash
   where s.workspace_id = p_workspace_id and s.lease_token = p_lease_token
     and d.provider = 'fr_pa' and d.flow_id = any (p_flow_ids);
$function$
