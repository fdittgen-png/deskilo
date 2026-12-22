-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.feature_available_in(p_country text, p_key text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_countries jsonb := (select to_jsonb(e.countries) from public.feature_registry_entries e where e.feature_key = p_key);
  v_code text := upper(btrim(coalesce(p_country, '')));
begin
  -- No list, or no known country: nothing is restricted.
  if v_countries is null or v_code = '' then return true; end if;
  if v_countries ? v_code then return true; end if;
  if v_countries ? '@eu' then
    return exists (select 1 from public.tax_reference t
                    where t.domain = 'eu_member' and t.country = v_code
                      and coalesce(t.value ->> 'alias_of', '') = ''
                      and t.valid_from <= current_date
                      and (t.valid_to is null or t.valid_to > current_date));
  end if;
  return false;
end;
$function$
