-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.class_guest_records(p_account uuid)
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select m.id
    from public.class_guest_keys g join public.members m on m.workspace_id = g.workspace_id and m.id = g.member_id
   where g.account_id = p_account and (m.user_id is null or m.user_id = p_account)
$function$
