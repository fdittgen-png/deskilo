-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_client_arrival(p_client_id text, p_name text, p_redirect_uri text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_status text := public.mcp_client_status(p_client_id);
  v_uris text;
  v_family text;
  v_name text := left(coalesce(nullif(btrim(p_name), ''), p_client_id), 120);
begin
  if v_status <> 'waiting' then return v_status; end if;
  -- Only someone an assistant could ever serve here raises the flag.
  if not exists (select 1 from public.members m
                  where m.user_id = auth.uid() and m.status = 'active'
                    and public.feature_effective(m.workspace_id, 'mcpAccess')) then
    return v_status;
  end if;
  perform pg_advisory_xact_lock(hashtextextended('mcp_client_arrival|' || p_client_id, 2145));
  v_status := public.mcp_client_status(p_client_id);
  if v_status <> 'waiting' then return v_status; end if;
  v_uris := public.mcp_registered_redirects(p_client_id);
  v_family := public.mcp_client_family(v_uris);
  if v_family in ('claude', 'chatgpt')
     or (v_family = 'loopback'
         and coalesce((select allow_loopback_clients from public.mcp_installation_settings), false)) then
    insert into public.mcp_clients (client_id, name, status) values (p_client_id, v_name, 'active')
    on conflict (client_id) do nothing;
    insert into public.database_authority_audit (installation_id, action, actor, target_user_id, detail)
    values (public.installation_id(), 'client_auto_approved', 'family:' || v_family, auth.uid(),
            jsonb_build_object('client_id', p_client_id, 'name', v_name, 'family', v_family,
                               'redirect_uris', v_uris));
    return public.mcp_client_status(p_client_id);
  end if;
  if not exists (select 1 from public.database_authority_audit
                  where action = 'client_waiting' and detail->>'client_id' = p_client_id) then
    insert into public.database_authority_audit (installation_id, action, actor, target_user_id, detail)
    values (public.installation_id(), 'client_waiting', 'member:' || auth.uid(), auth.uid(),
            jsonb_build_object('client_id', p_client_id, 'name', v_name, 'family', v_family,
                               'redirect_host', public.mcp_redirect_host(p_redirect_uri)));
    perform public.instance_notify_operators('mcp_client_waiting', p_client_id,
      jsonb_build_object('client_id', p_client_id, 'client_name', v_name, 'family', v_family,
                         'redirect_host', public.mcp_redirect_host(p_redirect_uri),
                         'requested_by', public.mcp_person_name(auth.uid())),
      null);
  end if;
  return v_status;
end;
$function$
