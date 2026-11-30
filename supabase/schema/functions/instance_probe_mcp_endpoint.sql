-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.instance_probe_mcp_endpoint()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_url text := public.mcp_endpoint_configured()->>'resource';
  v_challenge bigint;
  v_metadata bigint;
begin
  perform public.instance_operator_require(false);
  if v_url is null then
    raise exception 'no endpoint is known here: configure it first';
  end if;
  perform public.mcp_endpoint_probe_settle();
  if to_regprocedure('net.http_post(text, jsonb, jsonb, jsonb, integer)') is null then
    insert into public.mcp_endpoint_probes (requested_by, endpoint_url, verdict, reason, settled_at)
    values (auth.uid(), v_url, 'unavailable', 'no_pg_net', now());
    return public.mcp_endpoint_probe_settle();
  end if;
  -- Anonymous, as an assistant's first call: no token, no secret.
  execute 'select net.http_post(url := $1, body := ''{}''::jsonb,
             headers := ''{"Content-Type": "application/json"}''::jsonb, timeout_milliseconds := 5000)'
    into v_challenge using v_url;
  execute 'select net.http_get(url := $1, timeout_milliseconds := 5000)'
    into v_metadata using v_url || '/.well-known/oauth-protected-resource';
  insert into public.mcp_endpoint_probes (requested_by, endpoint_url, challenge_request, metadata_request)
  values (auth.uid(), v_url, v_challenge, v_metadata);
  return jsonb_build_object('state', 'pending', 'endpoint_url', v_url, 'requested_at', now());
end;
$function$
