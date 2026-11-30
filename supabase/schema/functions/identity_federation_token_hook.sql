-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.identity_federation_token_hook(event jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_claims jsonb := event->'claims';
  v_client text := v_claims->>'client_id';
  v_enabled boolean;
  v_scopes text[];
begin
  if jsonb_typeof(v_claims) is distinct from 'object' then
    raise sqlstate '28000' using message = 'invalid_identity_token_event';
  end if;
  if v_client is not null then
    select enabled into v_enabled from public.identity_federation_clients
      where client_id = v_client::uuid;
  end if;
  if v_client is null or v_enabled is null then
    if v_claims->>'role' = 'deskilo_identity' then
      raise sqlstate '28000' using message = 'identity_role_refused';
    end if;
    return jsonb_build_object('claims', v_claims);
  end if;
  if not v_enabled then
    raise sqlstate '28000' using message = 'identity_client_disabled';
  end if;
  if jsonb_typeof(v_claims->'scope') is distinct from 'string' then
    raise sqlstate '28000' using message = 'identity_client_scope_refused';
  end if;
  v_scopes := regexp_split_to_array(btrim(v_claims->>'scope'), '[[:space:]]+');
  if not ('openid' = any(v_scopes)) or not (v_scopes <@ array['openid', 'profile']) then
    raise sqlstate '28000' using message = 'identity_client_scope_refused';
  end if;
  return jsonb_build_object('claims', jsonb_set(v_claims, '{role}', '"deskilo_identity"'));
end;
$function$
