-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioner_notice(p_s sessions, p_booking_id uuid, p_kind text, p_occasion text)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  insert into public.session_notices (workspace_id, kind, booking_id, session_id, member_id, occasion, revision, due_at)
  select p_s.workspace_id, p_kind, p_booking_id, p_s.id, p.member_id,
         case when l.position = 0 then p_occasion else p_occasion || ':' || p.member_id end, p_s.revision, public.business_now(p_s.workspace_id)
    from public.session_leaders l
    join public.session_practitioners p on p.id = l.practitioner_id
    join public.members m on m.workspace_id = p.workspace_id and m.id = p.member_id
   where l.session_id = p_s.id and p.retired_at is null
     and m.status = 'active' and m.user_id is distinct from auth.uid()
     and public.feature_effective(p_s.workspace_id, 'sessionNotices')
  on conflict do nothing
$function$
