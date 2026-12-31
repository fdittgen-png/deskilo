-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_design_part(p_part text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
    when p_part = 'address_window' then jsonb_build_object('sort', 'address_window', 'lang', '')
    when m is null or m[2] !~ '^([a-z]{2,3}(-[A-Za-z0-9]+)*)?$' then null
    when m[1] = 'text' then jsonb_build_object('sort', 'text', 'lang', m[2], 'name', m[3])
    when public.document_design_place(m[3]) is not null then
      jsonb_build_object('sort', 'design', 'lang', m[2], 'name', m[3], 'place', public.document_design_place(m[3]))
  end
  from (select regexp_match(p_part, '^(design|text):([^:]*):(.+)$') as m) x;
$function$
