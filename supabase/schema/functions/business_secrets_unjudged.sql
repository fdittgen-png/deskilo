-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_secrets_unjudged()
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(array_agg(p.proname::text order by p.proname), '{}') from pg_catalog.pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.prosrc ~* '(vault\s*\.\s*create_secret\s*\(|insert\s+into\s+vault\s*\.\s*secrets)'
     and p.proname not in (select j.function_name from public.business_secrets_judged() j)
$function$
