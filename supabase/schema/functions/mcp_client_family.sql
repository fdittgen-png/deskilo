-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_client_family(p_redirect_uris text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_uri text;
  v_family text;
  v_one text;
  v_seen integer := 0;
begin
  foreach v_uri in array regexp_split_to_array(coalesce(p_redirect_uris, ''), '\s*,\s*') loop
    v_uri := btrim(v_uri);
    if v_uri = '' then continue; end if;
    v_one := case
      when v_uri in ('https://claude.ai/api/mcp/auth_callback',
                     'https://claude.com/api/mcp/auth_callback') then 'claude'
      when v_uri = 'https://chatgpt.com/connector_platform_oauth_redirect'
        or v_uri ~ '^https://chatgpt\.com/connector/oauth/[A-Za-z0-9_-]{1,128}$' then 'chatgpt'
      when v_uri ~ '^http://(127\.0\.0\.1|localhost)(:[0-9]{1,5})?(/[^?#[:space:]]*)?$' then 'loopback'
    end;
    if v_one is null or (v_family is not null and v_one <> v_family) then
      return null;
    end if;
    v_family := v_one;
    v_seen := v_seen + 1;
  end loop;
  return case when v_seen > 0 then v_family end;
end;
$function$
