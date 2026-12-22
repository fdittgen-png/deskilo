-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_notice_entry(p_n session_notices)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select jsonb_build_object('room_reservation_id', p_n.room_reservation_id, 'room', r.name,
                                             'starts_at', p_n.facts -> 'starts_at', 'ends_at', p_n.facts -> 'ends_at')
                     from public.session_rooms r
                    where p_n.room_reservation_id is not null and r.workspace_id = p_n.workspace_id
                      and r.id = (p_n.facts ->> 'room_id')::uuid), '{}'::jsonb)
$function$
