-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.name_compared(p_name text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select string_agg(w, ' ' order by w collate "C")
    from regexp_split_to_table(
           regexp_replace(replace(replace(public.template_search_fold(p_name), 'œ', 'oe'), 'ß', 'ss'), '[.''’]', '', 'g'),
           '[[:space:],;:/&()"_-]+') w
   where w <> ''
$function$
