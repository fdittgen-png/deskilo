-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.retention_rule_of(p_country text, p_class text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('years', (t.value ->> 'years')::int, 'from', t.value ->> 'from',
                            'country', t.country, 'source', t.source, 'confirmed', t.confirmed)
    from public.tax_reference t
   where t.domain = 'retention' and t.key = p_class
     and t.country in (upper(btrim(coalesce(p_country, ''))), '*')
     and t.valid_from <= current_date
     and (t.valid_to is null or t.valid_to > current_date)
   order by (t.country = '*'), t.valid_from desc
   limit 1;
$function$
