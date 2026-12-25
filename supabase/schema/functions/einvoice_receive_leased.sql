-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_receive_leased(p_workspace_id uuid, p_lease_token uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform 1 from public.einvoice_receive_states s
   where s.workspace_id = p_workspace_id and s.lease_token = p_lease_token and s.lease_until > now()
   for update;
  return found;
end;
$function$
