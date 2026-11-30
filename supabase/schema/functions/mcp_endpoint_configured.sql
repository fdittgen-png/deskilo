-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_endpoint_configured()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_url text;
  v_source text;
  v_functions text;
begin
  select endpoint_url into v_url from public.mcp_installation_settings;
  if v_url is not null then
    v_source := 'configured';
  else
    select functions_url into v_functions from public.push_config where id;
    if v_functions ~ '^https://[^/?#@[:space:]]+/' then
      v_url := rtrim(v_functions, '/') || '/deskilo-mcp';
      v_source := 'derived';
    end if;
  end if;
  return jsonb_build_object('resource', v_url, 'source', v_source);
end;
$function$
