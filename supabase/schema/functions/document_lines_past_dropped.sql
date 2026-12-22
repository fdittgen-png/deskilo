-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_lines_past_dropped(p_lines jsonb, p_from date)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when jsonb_typeof(p_lines) <> 'array' then p_lines else (
    select coalesce(jsonb_agg(case when jsonb_typeof(e) = 'object'
                                    and (public.document_day(e ->> 'requested_on') < p_from
                                         or public.document_day(e ->> 'requested_on') > public.document_day_latest(p_from))
                                   then e - 'requested_on' else e end order by i), '[]'::jsonb)
      from jsonb_array_elements(p_lines) with ordinality t(e, i)) end;
$function$
