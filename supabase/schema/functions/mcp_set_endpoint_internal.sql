-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_set_endpoint_internal(p_url text, p_actor text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_url text := nullif(rtrim(btrim(coalesce(p_url, '')), '/'), '');
begin
  if v_url is not null and v_url !~ '^https://[^/?#@[:space:]]+(/[^?#[:space:]]*)?$' then
    raise exception 'the endpoint is an https URL without query or fragment';
  end if;
  update public.mcp_installation_settings set endpoint_url = v_url where singleton;
  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'endpoint_configured', p_actor,
          jsonb_build_object('endpoint_url', v_url));
  return public.mcp_endpoint_resolved();
end;
$function$
