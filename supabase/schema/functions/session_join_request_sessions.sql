-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_join_request_sessions(p_r session_join_requests)
 RETURNS SETOF sessions
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select s.* from public.sessions s
   where s.workspace_id = p_r.workspace_id
     and (s.id = p_r.session_id
          or (p_r.course_series_id is not null and s.course_series_id = p_r.course_series_id and s.state = 'scheduled'
              and s.starts_at > public.business_now(p_r.workspace_id)))
   order by s.starts_at, s.id
$function$
