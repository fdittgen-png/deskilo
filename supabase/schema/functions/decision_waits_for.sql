-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.decision_waits_for(p_workspace_id uuid, p_permission text, p_except uuid, p_also text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.decision_people_json(array(
    select h.member_id from public.decision_holders(p_workspace_id, p_permission, p_except, p_also) h));
$function$
