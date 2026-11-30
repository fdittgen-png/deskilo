-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.event_type_restriction_holds(p_workspace_id uuid, p_type text)
 RETURNS boolean
 LANGUAGE sql
 STABLE
AS $function$
  select public.event_type_restriction(p_type) is null
      or public.has_permission(p_workspace_id, public.event_type_restriction(p_type));
$function$
