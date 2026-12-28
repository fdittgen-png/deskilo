-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_link_code(p_link text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
-- a link kept from before the full check may hold no code: it is then compared as it stands
  select coalesce(case when public.whatsapp_link_ok(p_link) then substring(p_link from '^https://chat\.whatsapp\.com/(?:invite/)?([A-Za-z0-9_-]+)') end, p_link)
$function$
