-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_places_v1(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS TABLE(session_id uuid, taken integer, waiting integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select s.id,
         (select count(*)::int from public.session_bookings b where b.session_id = s.id and b.state in ('booked', 'held', 'offered')),
         (select count(*)::int from public.session_bookings b where b.session_id = s.id and b.state = 'waiting')
    from public.sessions s
   where s.workspace_id = p_workspace_id and s.state = 'scheduled'
     and s.starts_at >= p_from and s.starts_at < p_to and p_to - p_from <= make_interval(days => 62)
     and public.feature_effective(p_workspace_id, 'sessions')
     and not public.mcp_is_delegated()
     and exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
                                                   and m.status = 'active')
$function$
