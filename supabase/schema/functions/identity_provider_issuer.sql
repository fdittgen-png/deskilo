-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.identity_provider_issuer(p_provider text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare
  v_issuer text;
begin
  if p_provider is null or to_regclass('auth.custom_oauth_providers') is null then
    return null;
  end if;
  execute 'select nullif(issuer, '''') from auth.custom_oauth_providers
            where identifier in ($1, regexp_replace($1, ''^custom:'', '''')) limit 1'
    into v_issuer using p_provider;
  return v_issuer;
end;
$function$
