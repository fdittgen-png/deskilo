-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_receive_opening_v1(p_workspace_id uuid, p_lease_token uuid, p_flow_id text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not public.einvoice_receive_leased(p_workspace_id, p_lease_token) then return false; end if;
  update public.einvoice_receive_states
     set undelivered = undelivered || jsonb_build_object(p_flow_id, coalesce((undelivered ->> p_flow_id)::integer, 0) + 1)
   where workspace_id = p_workspace_id;
  return true;
end;
$function$
