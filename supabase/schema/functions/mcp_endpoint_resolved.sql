-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_endpoint_resolved()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_base jsonb := public.mcp_endpoint_configured();
  v_url text := v_base->>'resource';
  v_source text := v_base->>'source';
  v_published text;
begin
  select published_resource into v_published from public.mcp_endpoint_probes
   where verdict in ('deployed', 'resource_mismatch') and published_resource is not null
   order by id desc limit 1;
  if v_published is not null then
    v_url := v_published;
    v_source := 'published';
  end if;
  return jsonb_build_object(
    'resource', v_url,
    'metadata_url', case when v_url is not null
                         then v_url || '/.well-known/oauth-protected-resource' end,
    'source', v_source);
end;
$function$
