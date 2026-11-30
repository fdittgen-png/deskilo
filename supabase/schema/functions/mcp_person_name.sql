-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_person_name(p_user uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  -- The person, never the company their profile invoices as.
  select coalesce(nullif(public.profile_person_name(p), ''), nullif(btrim(p.display_name), ''),
                  split_part(u.email, '@', 1))
    from auth.users u left join public.profiles p on p.id = u.id
   where u.id = p_user;
$function$
