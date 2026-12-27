-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_record_kept(p_member uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with recursive r as (
    select m.id, m.joined_into from public.members m where m.id = p_member
    union select m.id, m.joined_into from r join public.members m on m.id = r.joined_into)
  select id from r where joined_into is null
$function$
