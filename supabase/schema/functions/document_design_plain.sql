-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_design_plain(p_part text, p_value jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when p_part like 'design:%' then
      (select jsonb_object_agg(k, p_value -> k)
         from unnest(array['header', 'body', 'footer', 'continuation', 'layout']) k
        where jsonb_typeof(p_value -> k) = 'string' and p_value ->> k <> '')
    when jsonb_typeof(p_value) = 'string' and p_value <> '""'::jsonb then p_value end;
$function$
