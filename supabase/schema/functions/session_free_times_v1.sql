-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_free_times_v1(p_workspace_id uuid, p_service_id uuid, p_practitioner_id uuid, p_day date)
 RETURNS TABLE(practitioner_id uuid, starts_at timestamp with time zone, ends_at timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select distinct on (f.starts_at) f.practitioner_id, f.starts_at, f.ends_at
    from public.session_free_times_core(p_workspace_id, p_service_id, p_practitioner_id, p_day) f
   where public.feature_effective(p_workspace_id, 'sessionAppointments')
     and not public.mcp_is_delegated()
     and exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
                                                   and m.status = 'active')
   order by f.starts_at, f.rank
$function$
