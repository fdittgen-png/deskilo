-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_by_name(p_member_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select coalesce(nullif(m.managed_name, ''), (select public.profile_full_name(p) from public.profiles p where p.id = m.user_id))
                     from public.members m where m.id = p_member_id), '');
$function$
