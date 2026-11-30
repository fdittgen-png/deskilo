-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.oauth_authorization_context(p_authorization_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_auth record;
  v_client record;
  v_identity public.identity_federation_clients;
  v_scopes text[];
  v_status text;
begin
  perform public.mcp_require_native();
  if p_authorization_id is null or p_authorization_id !~ '^[A-Za-z0-9]{32}$' then
    raise exception 'oauth authorization unavailable';
  end if;
  if pg_catalog.to_regclass('auth.oauth_authorizations') is null then
    raise exception 'oauth authorization unsupported';
  end if;
  -- Dynamic lookup keeps installation on older Auth honest: unsupported at
  -- invocation, without inventing or modifying Auth-owned tables.
  execute 'select client_id, user_id, redirect_uri, scope, status::text,
      expires_at, resource, code_challenge, code_challenge_method::text
    from auth.oauth_authorizations where authorization_id = $1'
    into v_auth using p_authorization_id;
  if v_auth.client_id is null or v_auth.status <> 'pending'
    or v_auth.expires_at <= now()
    or (v_auth.user_id is not null and v_auth.user_id <> auth.uid()) then
    raise exception 'oauth authorization unavailable';
  end if;
  select * into v_identity from public.identity_federation_clients
    where client_id = v_auth.client_id;
  if found then
    v_scopes := regexp_split_to_array(btrim(v_auth.scope), '[[:space:]]+');
    if not v_identity.enabled or
      v_auth.redirect_uri <> v_identity.target_auth_url || '/callback' or
      not ('openid' = any(v_scopes)) or
      not (v_scopes <@ array['openid', 'profile']) or
      v_auth.resource is not null or
      nullif(v_auth.code_challenge, '') is null or
      v_auth.code_challenge_method is distinct from 's256' then
      raise exception 'identity authorization refused';
    end if;
    return jsonb_build_object('purpose', 'identity_federation',
      'client_id', v_identity.client_id, 'local_user_id', auth.uid(),
      'target_installation_id', v_identity.target_installation_id,
      'target_auth_url', v_identity.target_auth_url);
  end if;
  if exists (select 1 from public.mcp_clients
    where client_id = v_auth.client_id::text and status = 'active') then
    return jsonb_build_object('purpose', 'mcp',
      'client_id', v_auth.client_id, 'local_user_id', auth.uid(),
      'client_status', 'approved');
  end if;
  execute 'select registration_type::text as registration_type, client_name
    from auth.oauth_clients where id = $1 and deleted_at is null'
    into v_client using v_auth.client_id;
  if v_client.registration_type is distinct from 'dynamic' then
    raise exception 'oauth client purpose unavailable';
  end if;
  v_status := public.mcp_client_arrival(v_auth.client_id::text,
    coalesce(nullif(btrim(v_client.client_name), ''), v_auth.client_id::text),
    v_auth.redirect_uri);
  return jsonb_build_object('purpose', 'mcp',
    'client_id', v_auth.client_id, 'local_user_id', auth.uid(),
    'client_status', v_status);
end;
$function$
