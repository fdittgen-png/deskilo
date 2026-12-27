-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_is_somebody(p_member members)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select not p_member.is_kiosk and p_member.joined_into is null
         and not (p_member.status in ('exited', 'pending') and public.member_erased(p_member.id))
$function$
