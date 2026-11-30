-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.resource_kind_enabled(p_workspace_id uuid, p_kind text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_kind = 'seat'
      or (p_kind = 'room' and public.feature_effective(p_workspace_id, 'meetingRooms'))
      or (p_kind = 'parking' and public.feature_effective(p_workspace_id, 'parking'));
$function$
