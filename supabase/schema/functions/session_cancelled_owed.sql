-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_cancelled_owed(p_workspace_id uuid, p_session_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((
    select jsonb_build_object('cancelled_owed', jsonb_agg(public.session_place_payment(b.id) || jsonb_build_object(
             'booking_id', b.id, 'member_id', b.member_id, 'person', public.session_person_name(m)) order by b.id))
      from public.session_bookings b
      join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
      join public.members m on m.id = b.member_id
     where b.workspace_id = p_workspace_id and b.session_id = p_session_id and s.origin = 'appointment'
       and b.state = 'cancelled' and b.cancelled_late and b.cancelled_side = 'person'
       and (b.paid_kind is not null or public.session_place_open_minor(b.id) is not null)
    having count(*) > 0), '{}'::jsonb);
$function$
