-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_lines_charged_vat(p_essentials text[], p_lines jsonb)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(array_agg('line_' || l.no || '_vat_charged:' || trim_scale((l.line ->> 'vat_percent')::numeric) order by l.no), '{}')
    from jsonb_array_elements(p_lines) with ordinality l(line, no)
   where 'vat_charged_not_registered' = any (p_essentials) and (l.line ->> 'vat_percent')::numeric > 0
$function$
