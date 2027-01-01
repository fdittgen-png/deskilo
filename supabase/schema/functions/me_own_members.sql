-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.me_own_members(p_me uuid)
 RETURNS TABLE(id uuid, workspace_id uuid, status text)
 LANGUAGE sql
 STABLE SECURITY DEFINER ROWS 5
 SET search_path TO 'public'
AS $function$
  select m.id, m.workspace_id, m.status from public.members m where m.user_id = p_me and not m.is_kiosk
$function$
