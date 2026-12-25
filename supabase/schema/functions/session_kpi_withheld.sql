-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_kpi_withheld(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_filter_by text, p_filter_value text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_filter_by is not distinct from 'practitioner' and coalesce((
    select case when p_filter_value = 'others' then bool_and(s.teacher_keys <@ array['others', 'none'])
                else bool_or(p_filter_value = any (s.teachers::text[]) and not p_filter_value = any (s.teacher_keys)) end
      from public.session_kpi_scope(p_workspace_id, p_from, p_to, null, null) s), false)
$function$
