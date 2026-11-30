-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_finalize_connection(p_authorization_id text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_prep public.mcp_connection_preparations;
  v_binding uuid := public.my_active_binding();
  v_connection uuid;
  v_scope jsonb;
begin
  perform public.mcp_require_native();
  if not public.mcp_google_session() then
    raise exception 'sign in with Google to connect an assistant';
  end if;
  select * into v_prep from public.mcp_connection_preparations
   where authorization_id = p_authorization_id and local_user_id = auth.uid() for update;
  if v_prep.id is null then raise exception 'unknown authorization'; end if;
  if v_prep.status = 'finalized' then return jsonb_build_object('status', 'finalized'); end if;
  if v_prep.status <> 'prepared' or v_prep.expires_at <= now() then
    update public.mcp_connection_preparations set status = 'abandoned' where id = v_prep.id;
    return jsonb_build_object('status', 'expired');
  end if;
  if v_binding is null or public.my_database_capabilities()->>'mcp_eligibility' <> 'eligible' then
    raise exception 'this database has not approved MCP for you';
  end if;
  select id into v_connection from public.mcp_connections
   where installation_id = public.installation_id() and local_user_id = auth.uid()
     and client_id = v_prep.client_id and status = 'active';
  if v_connection is null then
    insert into public.mcp_connections (installation_id, local_user_id, binding_id, client_id)
    values (public.installation_id(), auth.uid(), v_binding, v_prep.client_id)
    returning id into v_connection;
  end if;
  for v_scope in select * from jsonb_array_elements(v_prep.scopes) loop
    -- A chosen workspace-wide operation (issue an invoice, answer a
    -- validation) is consent to act beyond the person's own records; the
    -- owner's policy ceiling still caps it in the dispatcher.
    insert into public.mcp_connection_scopes (connection_id, workspace_id, operations, target_ceiling,
                                              optional_fields, consented_at, revoked_at)
    values (v_connection, (v_scope->>'workspace_id')::uuid,
            array(select jsonb_array_elements_text(v_scope->'operations')),
            case when exists (select 1 from jsonb_array_elements_text(v_scope->'operations') o
                               where o <> 'get_capabilities'
                                 and public.mcp_operation_catalogue()->'operations'->o->>'scope' = 'workspace')
                 then 'workspace' else 'own' end,
            array(select jsonb_array_elements_text(coalesce(v_scope->'optional_fields', '[]'::jsonb))),
            now(), null)
    on conflict (connection_id, workspace_id) do update
      set operations = excluded.operations, target_ceiling = excluded.target_ceiling,
          optional_fields = excluded.optional_fields,
          consented_at = now(), revoked_at = null;
  end loop;
  update public.mcp_connection_preparations set status = 'finalized' where id = v_prep.id;
  return jsonb_build_object('status', 'finalized');
end;
$function$
