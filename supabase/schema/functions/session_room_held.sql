-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_held(p_workspace_id uuid, p_room_id uuid, p_practitioner_id uuid, p_occupied tstzrange)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.session_room_reservations x
     where x.workspace_id = p_workspace_id and x.room_id = p_room_id and x.state in ('requested', 'reserved')
       and tstzrange(x.starts_at, x.ends_at, '[)') && p_occupied
       and not (x.purpose = 'for_business' and x.state = 'reserved' and x.practitioner_id = p_practitioner_id
                and tstzrange(x.starts_at, x.ends_at, '[)') @> p_occupied))
$function$
