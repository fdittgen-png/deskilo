-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_consent_options(p_authorization_id text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row record;
  v_ops text[];
  v_out jsonb := '[]'::jsonb;
  v_auth record;
  v_client record;
  v_status text;
  v_client_json jsonb;
  v_eligibility text;
  v_admin uuid;
  v_decider jsonb;
begin
  perform public.mcp_require_native();
  for v_row in
    select w.id, w.name, p.operations, p.optional_fields
      from public.members m
      join public.workspaces w on w.id = m.workspace_id
      join public.workspace_mcp_policies p on p.workspace_id = w.id and p.enabled
     where m.user_id = auth.uid() and m.status = 'active'
       and public.feature_effective(w.id, 'mcpAccess')
     order by w.name, w.id
  loop
    select coalesce(array_agg(o order by o), '{}') into v_ops
      from unnest(v_row.operations) o
     where public.mcp_operation_catalogue()->'operations'->o->>'authority' <> 'permission'
        or public.has_permission(v_row.id, public.mcp_operation_catalogue()->'operations'->o->>'permission');
    if cardinality(v_ops) > 0 then
      v_out := v_out || jsonb_build_object('workspace_id', v_row.id, 'name', v_row.name, 'operations', to_jsonb(v_ops),
        'optional_fields', (select coalesce(jsonb_agg(f order by f), '[]'::jsonb) from unnest(v_row.optional_fields) f
                             where f = any (public.mcp_disclosure_ceiling())));
    end if;
  end loop;
  v_eligibility := public.my_database_capabilities()->>'mcp_eligibility';

  if p_authorization_id is not null then
    if p_authorization_id !~ '^[A-Za-z0-9]{32}$'
       or to_regclass('auth.oauth_authorizations') is null then
      raise exception 'oauth authorization unavailable';
    end if;
    execute 'select client_id, user_id, redirect_uri, status::text as status, expires_at
      from auth.oauth_authorizations where authorization_id = $1'
      into v_auth using p_authorization_id;
    if v_auth.client_id is null or v_auth.status <> 'pending' or v_auth.expires_at <= now()
       or (v_auth.user_id is not null and v_auth.user_id <> auth.uid()) then
      raise exception 'oauth authorization unavailable';
    end if;
    execute 'select client_name, redirect_uris::text as redirect_uris from auth.oauth_clients where id = $1'
      into v_client using v_auth.client_id;
    v_status := public.mcp_client_status(v_auth.client_id::text);
    v_client_json := jsonb_build_object(
      'client_id', v_auth.client_id::text,
      'name', coalesce((select name from public.mcp_clients where client_id = v_auth.client_id::text),
                       nullif(btrim(v_client.client_name), ''), v_auth.client_id::text),
      'status', v_status,
      'redirect_host', public.mcp_redirect_host(v_auth.redirect_uri),
      'family', public.mcp_client_family(v_client.redirect_uris));
  end if;

  -- The first open step that someone else decides.
  if v_status in ('waiting', 'blocked') then
    v_decider := public.mcp_operator_decider();
  elsif v_eligibility in ('not_requested', 'requested', 'expired') then
    select a.local_user_id into v_admin from public.database_administrators a
     where a.installation_id = public.installation_id() and a.status = 'active'
       and a.local_user_id <> auth.uid()
     order by a.granted_at, a.id limit 1;
    v_decider := case when v_admin is null then public.mcp_operator_decider()
                      else jsonb_build_object('kind', 'admin',
                             'display_name', public.mcp_person_name(v_admin), 'me', false) end;
  end if;

  return jsonb_build_object('eligibility', v_eligibility,
                            'workspaces', v_out,
                            'client', v_client_json,
                            'decider', v_decider);
end;
$function$
