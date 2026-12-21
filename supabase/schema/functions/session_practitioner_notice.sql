-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioner_notice(p_s sessions, p_booking_id uuid, p_kind text, p_occasion text)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  insert into public.session_notices (workspace_id, kind, booking_id, session_id, member_id, occasion, revision, due_at)
  select p_s.workspace_id, p_kind, p_booking_id, p_s.id, p.member_id, p_occasion, p_s.revision, now()
    from public.session_practitioners p
    join public.members m on m.workspace_id = p.workspace_id and m.id = p.member_id
   where p.workspace_id = p_s.workspace_id and p.id = p_s.practitioner_id and p.retired_at is null
     and m.status = 'active' and m.user_id is distinct from auth.uid()
     and public.feature_effective(p_s.workspace_id, 'sessionNotices')
  on conflict do nothing
$function$
