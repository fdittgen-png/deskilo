-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.feature_registry_countries_repair()
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_unknown jsonb;
  v_named text;
  v_rows integer;
begin
  select jsonb_object_agg(e.feature_key, to_jsonb(e.countries)),
         string_agg(e.feature_key || ' ' || e.countries::text, ', ' order by e.feature_key)
    into v_unknown, v_named
    from public.feature_registry_entries e
   where e.countries is not null and public.normalized_country_codes(e.countries) is null;
  if v_unknown is not null then
    perform public.refuse('DKX08',
      jsonb_build_object('field', 'countries', 'reason', 'country_unknown', 'features', v_unknown),
      format('feature registry countries name no known country: %s. Fix these rows by hand before this migration.',
        v_named));
  end if;
  update public.feature_registry_entries
     set countries = public.normalized_country_codes(countries)
   where countries is distinct from public.normalized_country_codes(countries);
  get diagnostics v_rows = row_count;
  return v_rows;
end;
$function$
