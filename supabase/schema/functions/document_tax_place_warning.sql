-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_tax_place_warning(p_header jsonb, p_lines jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(p_header #>> '{addresses,delivery,country_code}' <> p_header #>> '{addresses,invoice,country_code}', false)
         and coalesce(p_lines @? '$[*] ? (@.supply == "goods")', false);
$function$
