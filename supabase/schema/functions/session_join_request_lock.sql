-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_join_request_lock(p_r session_join_requests)
 RETURNS session_join_requests
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_r public.session_join_requests;
begin
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || p_r.member_id::text, 0));
  perform 1 from public.sessions s
   where s.id in (select x.id from public.session_join_request_sessions(p_r) x)
   order by s.starts_at, s.id for update;
  select * into v_r from public.session_join_requests r where r.id = p_r.id for update;
  return v_r;
end;
$function$
