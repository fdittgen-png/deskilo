-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.look_people()
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select distinct m.user_id from public.shown_businesses s join public.members m on m.workspace_id = s.workspace_id
   where auth.uid() is not null and public.look_call() and public.look_open(s.workspace_id) and m.user_id is not null
$function$
