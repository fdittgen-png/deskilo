-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_codes_problem(p_rooms uuid[])
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select 'the copy brings a code that is already that of somebody else'
   where exists (select 1 from public.moved_people a join public.moved_people b on b.code_print = a.code_print
                  where a.workspace_id = any (p_rooms)
                    and (b.workspace_id <> all (p_rooms) or (b.move_id, b.old_user_id) <> (a.move_id, a.old_user_id)))
$function$
