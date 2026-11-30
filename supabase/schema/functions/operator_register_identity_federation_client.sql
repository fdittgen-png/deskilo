-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.operator_register_identity_federation_client(p_client_id uuid, p_target_installation_id uuid, p_target_auth_url text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_existing public.identity_federation_clients;
begin
  insert into public.identity_federation_clients
    (client_id, target_installation_id, target_auth_url)
  values (p_client_id, p_target_installation_id, p_target_auth_url)
  on conflict (client_id) do nothing;
  select * into strict v_existing from public.identity_federation_clients
    where client_id = p_client_id;
  if v_existing.target_installation_id <> p_target_installation_id or
     v_existing.target_auth_url <> p_target_auth_url then
    raise exception 'identity client target is immutable';
  end if;
end;
$function$
