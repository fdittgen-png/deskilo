-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_records(p_member uuid)
 RETURNS uuid[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with recursive r as (
    select p_member as id
    union select m.id from r join public.members m on m.joined_into = r.id)
  select array_agg(id order by id = p_member desc, id) from r where id is not null
$function$
