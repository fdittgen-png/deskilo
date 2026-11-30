-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.country_papers(p_country text, p_on date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
           'paper', coalesce(v.value ->> 'paper', 'A4'),
           'papers', coalesce(v.value -> 'papers', '["A4", "Letter"]'::jsonb))
    from (select (select t.value
                    from public.tax_reference t
                   where t.domain = 'document_paper' and t.key = 'document'
                     and t.country = upper(btrim(coalesce(p_country, '')))
                     and t.valid_from <= p_on and (t.valid_to is null or t.valid_to > p_on)
                   order by t.valid_from desc
                   limit 1) as value) v;
$function$
