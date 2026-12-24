-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioner_of_caller(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(
    (select p.id from public.session_practitioners p
       join public.members m on m.workspace_id = p.workspace_id and m.id = p.member_id and m.status = 'active'
      where p.workspace_id = p_workspace_id and m.user_id = auth.uid() and p.retired_at is null),
    (select p.id from public.purchase_requests r
       join public.session_practitioners p on p.workspace_id = r.workspace_id and p.id = (r.result ->> 'practitioner_made')::uuid
      where r.workspace_id = p_workspace_id and r.operation = 'first_class' and r.created_by_user = auth.uid()
        and p.member_id is null and p.retired_at is null
      order by p.created_datetime desc limit 1));
$function$
