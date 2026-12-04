-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_request_end(p_workspace_id uuid, p_request_id uuid, p_outcome jsonb)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  update public.session_requests set outcome = p_outcome
   where workspace_id = p_workspace_id and request_id = p_request_id
  returning outcome
$function$
