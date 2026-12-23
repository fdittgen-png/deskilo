-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_course_owed(p_workspace_id uuid, p_session_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((
    select jsonb_build_object('course_owed', jsonb_agg(o.owed order by o.person, o.id))
      from (select b.id, p.person, public.session_enrolment_payment(e.id)
                   || jsonb_build_object('booking_id', b.id, 'member_id', b.member_id, 'person', p.person) as owed
              from public.session_bookings b
              join public.session_enrolments e on e.workspace_id = b.workspace_id and e.id = b.enrolment_id
              join public.members m on m.id = b.member_id,
                   lateral (select coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, '') as person) p
             where b.workspace_id = p_workspace_id and b.session_id = p_session_id and b.state = 'cancelled'
               and e.state = 'cancelled' and public.session_enrolment_open_minor(e.id) is not null
               and public.session_enrolment_session(e.id) = b.session_id) o
     having count(*) > 0), '{}'::jsonb);
$function$
