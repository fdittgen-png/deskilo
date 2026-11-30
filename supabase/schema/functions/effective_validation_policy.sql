-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.effective_validation_policy(p_workspace_id uuid, p_type text)
 RETURNS SETOF validation_policies
 LANGUAGE sql
 STABLE
AS $function$
  select vp.* from public.validation_policies vp
   where vp.workspace_id = p_workspace_id and (vp.event_type = p_type or vp.event_type is null)
   order by vp.event_type is null, vp.id
   limit 1;
$function$
