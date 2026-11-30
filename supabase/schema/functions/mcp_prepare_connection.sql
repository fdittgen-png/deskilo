-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_prepare_connection(p_client_id text, p_authorization_id text, p_scopes jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_options jsonb;
  v_scope jsonb;
  v_allowed jsonb;
  v_offered jsonb;
  v_op text;
  v_field text;
  v_fields text[];
  v_clean jsonb := '[]'::jsonb;
begin
  perform public.mcp_require_native();
  if not public.mcp_google_session() then
    raise exception 'sign in with Google to connect an assistant';
  end if;
  if public.my_database_capabilities()->>'mcp_eligibility' <> 'eligible' then
    raise exception 'this database has not approved MCP for you yet';
  end if;
  if not exists (select 1 from public.mcp_clients where client_id = p_client_id and status = 'active') then
    raise exception 'this assistant is not approved on this instance';
  end if;
  if jsonb_typeof(p_scopes) <> 'array' or jsonb_array_length(p_scopes) = 0 then
    raise exception 'choose at least one workspace';
  end if;
  v_options := public.mcp_consent_options()->'workspaces';
  for v_scope in select * from jsonb_array_elements(p_scopes) loop
    v_allowed := null;
    select o->'operations', o->'optional_fields' into v_allowed, v_offered from jsonb_array_elements(v_options) o
     where o->>'workspace_id' = v_scope->>'workspace_id';
    if v_allowed is null then
      raise exception 'workspace % cannot be offered', v_scope->>'workspace_id';
    end if;
    for v_op in select * from jsonb_array_elements_text(coalesce(v_scope->'operations', '[]'::jsonb)) loop
      if not v_allowed ? v_op then raise exception 'operation % is not available there', v_op; end if;
    end loop;
    if jsonb_typeof(coalesce(v_scope->'optional_fields', '[]'::jsonb)) <> 'array' then
      raise exception 'optional fields are a list of names';
    end if;
    v_fields := public.mcp_clean_optional_fields(array(
      select jsonb_array_elements_text(coalesce(v_scope->'optional_fields', '[]'::jsonb))));
    foreach v_field in array v_fields loop
      if not coalesce(v_offered, '[]'::jsonb) ? v_field then
        raise exception 'field % is not offered there', v_field;
      end if;
    end loop;
    v_clean := v_clean || jsonb_build_object('workspace_id', v_scope->>'workspace_id',
      'operations', (select coalesce(jsonb_agg(distinct x order by x), '[]'::jsonb)
                       from jsonb_array_elements_text(coalesce(v_scope->'operations', '[]'::jsonb)) x),
      'optional_fields', to_jsonb(v_fields));
  end loop;
  insert into public.mcp_connection_preparations (installation_id, local_user_id, client_id, authorization_id, scopes)
  values (public.installation_id(), auth.uid(), p_client_id, p_authorization_id, v_clean)
  on conflict (authorization_id) do nothing;
  if not exists (select 1 from public.mcp_connection_preparations
                  where authorization_id = p_authorization_id and local_user_id = auth.uid()
                    and client_id = p_client_id and status = 'prepared' and scopes = v_clean) then
    raise exception 'this authorization was prepared differently';
  end if;
  return jsonb_build_object('status', 'prepared', 'scopes', v_clean);
end;
$function$
