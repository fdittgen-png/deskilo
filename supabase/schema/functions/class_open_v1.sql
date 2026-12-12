-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.class_open_v1(s sessions)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select from public.class_public_workspaces w
    join public.class_teacher_opt_ins t using(workspace_id)
    join public.session_practitioners p on p.workspace_id=t.workspace_id and p.id=t.practitioner_id and p.member_id=t.member_id
    join public.members m on m.id=t.member_id and m.workspace_id=t.workspace_id and m.user_id=t.account_id
    where w.workspace_id=s.workspace_id and t.practitioner_id=s.practitioner_id and m.status='active' and p.retired_at is null)
$function$
