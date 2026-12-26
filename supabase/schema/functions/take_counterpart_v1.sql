-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_counterpart_v1(p_workspace_id uuid, p_id uuid, p_digest text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.interworkspace_request(p_request_id);
  select public.interworkspace_writer(p_workspace_id);
  select public.interworkspace_settle_difference(p_workspace_id, p_id, true, p_digest, p_request_id);
$function$
