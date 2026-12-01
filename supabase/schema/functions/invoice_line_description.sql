-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_line_description(p_line jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  -- the plain description of an issued line: commercial.description since 1050, else its label as it always was
  select coalesce(nullif(p_line #>> '{commercial,description}', ''), p_line ->> 'label', '')
$function$
