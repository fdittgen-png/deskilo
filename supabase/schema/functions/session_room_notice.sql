-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_notice(p_reservation_id uuid, p_kind text, p_me uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  insert into public.session_notices (workspace_id, kind, room_reservation_id, member_id, occasion, revision, due_at, facts)
  select r.workspace_id, p_kind, r.id, m.id, k.number::text, k.number, public.business_now(r.workspace_id),
         jsonb_build_object('room_id', r.room_id, 'starts_at', r.starts_at, 'ends_at', r.ends_at)
    from public.session_room_reservations r
    join public.session_practitioners p on p.workspace_id = r.workspace_id and p.id = r.practitioner_id
    join public.members m on m.workspace_id = p.workspace_id and m.id = p.member_id
   cross join lateral (select count(*)::int + 1 as number from public.session_notices n
                        where n.workspace_id = r.workspace_id and n.room_reservation_id = r.id) k
   where r.id = p_reservation_id and m.id is distinct from p_me and m.status = 'active' and m.user_id is not null
     and public.feature_effective(r.workspace_id, 'sessionNotices')
$function$
