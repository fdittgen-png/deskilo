-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_line_destination(p_header jsonb, p_line jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when p_header ->> 'delivery_mode' = 'delivered'
              then coalesce(p_line -> 'delivery_address', p_header #> '{addresses,delivery}') end;
$function$
