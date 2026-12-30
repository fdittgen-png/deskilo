-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_join_notice(p_r session_join_requests)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  insert into public.session_notices (workspace_id, kind, booking_id, session_id, member_id, occasion, revision, due_at,
                                      facts)
  select p_r.workspace_id,
         case p_r.state when 'accepted' then 'session_request_accepted' else 'session_request_declined' end,
         case when p_r.state = 'accepted' then p_r.booking_id end,
         s.id, p_r.member_id, p_r.id::text, s.revision, public.business_now(p_r.workspace_id),
         jsonb_strip_nulls(jsonb_build_object('join_request_id', p_r.id, 'outcome', p_r.outcome,
                                              'reason', p_r.decline_reason, 'course_series_id', p_r.course_series_id))
    from public.sessions s
   where s.workspace_id = p_r.workspace_id
     -- the session the place was given in, else the request's (a course's first occurrence)
     and s.id = coalesce((select b.session_id from public.session_bookings b where b.id = p_r.booking_id),
                         p_r.session_id,
                         (select x.id from public.sessions x
                           where x.workspace_id = p_r.workspace_id and x.course_series_id = p_r.course_series_id
                           order by x.starts_at, x.id limit 1))
     and p_r.state in ('accepted', 'declined')
     and public.feature_effective(p_r.workspace_id, 'sessionNotices')
  on conflict do nothing
$function$
