-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_registered_redirects(p_client_id text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_uris text;
begin
  if to_regclass('auth.oauth_clients') is null or p_client_id !~ '^[0-9a-fA-F-]{36}$' then
    return null;
  end if;
  execute 'select redirect_uris::text from auth.oauth_clients
            where id = $1::uuid and deleted_at is null and registration_type::text = ''dynamic'''
    into v_uris using p_client_id;
  return v_uris;
end;
$function$
