-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_language_chosen(p_country text, p_on date)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select count(*) > 1
                     from jsonb_array_elements_text(public.document_language_facts(p_country, p_on) -> 'languages') l
                    where public.document_language_supported(l)), false);
$function$
