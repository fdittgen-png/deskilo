-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_number_key(p_number text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(string_agg(case when p.part[1] ~ '^[0-9]' then lpad(length(d.digits)::text, 3, '0') || d.digits else p.part[1] end, '' order by p.n), '')
    from regexp_matches(p_number, '[0-9]+|[^0-9]+', 'g') with ordinality p(part, n)
   cross join lateral (select coalesce(nullif(ltrim(p.part[1], '0'), ''), '0') as digits) d;
$function$
