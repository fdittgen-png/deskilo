-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_document_language(p_locale text, p_country text, p_on date)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_language text;
begin
  if public.document_language_supported(p_locale) then
    return p_locale;
  end if;
  for v_language in
    select l from jsonb_array_elements_text(
      coalesce(public.document_language_facts(p_country, p_on) -> 'languages', '[]'::jsonb)) l
  loop
    if public.document_language_supported(v_language) then
      return v_language;
    end if;
  end loop;
  return 'en';
end;
$function$
