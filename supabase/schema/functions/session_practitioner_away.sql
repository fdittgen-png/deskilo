-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioner_away(p_workspace_id uuid, p_practitioner_id uuid, p_span tstzrange)
 RETURNS tstzmultirange
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.session_practitioner_absent(p_workspace_id, p_practitioner_id, p_span)
       + public.session_practitioner_elsewhere(p_workspace_id, p_practitioner_id, p_span)
$function$
