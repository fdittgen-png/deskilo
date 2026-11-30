-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.account_auth_locale(p_user uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select l from (
    select coalesce(nullif(d.preferences ->> 'ui_locale', ''), nullif(p.preferred_locale, '')) as l
      from public.profiles p
      left join public.directory_people d on d.id = p.person_id
     where p.id = p_user) x
   where l in ('en', 'fr', 'de', 'es', 'it');
$function$
