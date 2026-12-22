-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_taken(p_workspace_id uuid, p_room_id uuid, p_span tstzrange, p_except uuid DEFAULT NULL::uuid, p_practitioner_id uuid DEFAULT NULL::uuid, p_time tstzrange DEFAULT NULL::tstzrange)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.session_room_takers(p_workspace_id, p_room_id, p_span, p_except, p_practitioner_id, p_time))
$function$
