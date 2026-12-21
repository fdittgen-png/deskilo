-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_lines_from_quote(p_rev customer_quote_revisions)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when jsonb_typeof(p_rev.lines) <> 'array' then p_rev.lines else (
    select coalesce(jsonb_agg(case when jsonb_typeof(e) = 'object' and e ? 'line_id'
             then e || jsonb_build_object('origin', jsonb_build_object(
                    'kind', 'quote', 'id', p_rev.quote_id, 'revision', p_rev.revision, 'line_id', e ->> 'line_id'))
             else e end order by i), '[]'::jsonb)
      from jsonb_array_elements(p_rev.lines) with ordinality t(e, i)) end;
$function$
