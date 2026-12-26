-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.class_guest_of(p_workspace uuid, p_account uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select m.id
    from public.class_guest_records(p_account) r(id) join public.members m on m.id = r.id
   where m.workspace_id = p_workspace and m.user_id is null
     and ((m.status = 'exited' and m.managed_by is null) or public.customer_record_kept(m))
$function$
