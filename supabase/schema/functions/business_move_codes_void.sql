-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_codes_void(p_members uuid[])
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with recursive led(id) as (
    select unnest(p_members)
    union
    select m.id from public.members m join led on m.joined_into = led.id)
  update public.moved_people p set void_print = p.code_print, voided_at = now(), code_print = null
   where p.confirmed_at is null and p.code_print in (select q.code_print from public.moved_people q join led on led.id = q.member_id where q.confirmed_at is null)
$function$
