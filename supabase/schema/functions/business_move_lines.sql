-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_lines(p_members uuid[])
 RETURNS SETOF moved_people
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with recursive led(id) as (
    select unnest(p_members)
    union
    select m.id from public.members m join led on m.joined_into = led.id)
  select p.* from public.moved_people p join led on led.id = p.member_id
$function$
