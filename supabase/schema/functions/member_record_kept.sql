-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_record_kept(p_member uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when m.joined_into is null then m.id else (
           with recursive r as (
             select m.id as id, m.joined_into as next
             union select n.id, n.joined_into from r join public.members n on n.id = r.next)
           select r.id from r where r.next is null) end
    from public.members m where m.id = p_member
$function$
