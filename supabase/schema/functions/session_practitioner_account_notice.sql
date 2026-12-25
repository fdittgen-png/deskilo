-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioner_account_notice(p_workspace_id uuid, p_practitioner_id uuid, p_member_id uuid, p_linked boolean)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  insert into public.session_notices (workspace_id, kind, member_id, occasion, revision, due_at, facts)
  select p.workspace_id, 'session_teacher_account', m.id, k.number::text, k.number, now(),
         jsonb_build_object('practitioner_id', p.id, 'practitioner', p.display_name, 'linked', p_linked)
    from public.session_practitioners p
    join public.members m on m.workspace_id = p.workspace_id and m.id = p_member_id
   cross join lateral (select count(*)::int + 1 as number from public.session_notices n
                        where n.workspace_id = p.workspace_id and n.kind = 'session_teacher_account'
                          and n.member_id = m.id and n.facts ->> 'practitioner_id' = p.id::text) k
   where p.workspace_id = p_workspace_id and p.id = p_practitioner_id
     and m.status = 'active' and m.user_id is not null and m.user_id is distinct from auth.uid()
     and public.feature_effective(p.workspace_id, 'sessionNotices')
$function$
