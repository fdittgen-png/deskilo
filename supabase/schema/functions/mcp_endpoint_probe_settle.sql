-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_endpoint_probe_settle()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_probe public.mcp_endpoint_probes;
  v_challenge record;
  v_metadata record;
  v_resource text;
  v_verdict text;
  v_reason text;
begin
  select * into v_probe from public.mcp_endpoint_probes order by id desc limit 1 for update;
  if v_probe.id is null then
    return jsonb_build_object('state', 'missing');
  end if;
  if v_probe.verdict is null then
    if to_regclass('net._http_response') is null then
      v_verdict := 'unavailable';
      v_reason := 'no_pg_net';
    else
      execute 'select status_code, headers, content, timed_out from net._http_response where id = $1'
        into v_challenge using v_probe.challenge_request;
      execute 'select status_code, headers, content, timed_out from net._http_response where id = $1'
        into v_metadata using v_probe.metadata_request;
      if v_challenge.status_code is null and coalesce(v_challenge.timed_out, false) = false
         or v_metadata.status_code is null and coalesce(v_metadata.timed_out, false) = false then
        if v_probe.requested_at > now() - interval '30 seconds' then
          return jsonb_build_object('state', 'pending', 'endpoint_url', v_probe.endpoint_url,
                                    'requested_at', v_probe.requested_at);
        end if;
        v_verdict := 'endpoint_not_deployed';
        v_reason := 'no_answer';
      elsif v_challenge.status_code is distinct from 401
         or coalesce(v_challenge.headers->>'www-authenticate', '') not like '%resource_metadata="%' then
        v_verdict := 'endpoint_not_deployed';
        v_reason := 'challenge_' || coalesce(v_challenge.status_code::text, 'timeout');
      else
        begin
          v_resource := case when v_metadata.status_code = 200
                             then (v_metadata.content::jsonb)->>'resource' end;
        exception when others then
          v_resource := null;
        end;
        if v_resource is null or v_resource !~ '^https://' then
          v_verdict := 'endpoint_not_deployed';
          v_reason := 'metadata_' || coalesce(v_metadata.status_code::text, 'timeout');
        elsif v_resource <> v_probe.endpoint_url then
          v_verdict := 'resource_mismatch';
          v_reason := 'metadata_names_another_resource';
        else
          v_verdict := 'deployed';
        end if;
      end if;
    end if;
    update public.mcp_endpoint_probes
       set verdict = v_verdict, reason = v_reason, settled_at = now(),
           published_resource = case when v_verdict in ('deployed', 'resource_mismatch') then v_resource end
     where id = v_probe.id
    returning * into v_probe;
  end if;
  return jsonb_build_object('state', v_probe.verdict, 'reason', v_probe.reason,
                            'endpoint_url', v_probe.endpoint_url,
                            'published_resource', v_probe.published_resource,
                            'requested_at', v_probe.requested_at);
end;
$function$
