-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_reservation_answer(p_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('reservation_id', x.id, 'state', x.state, 'pending', x.state = 'requested', 'room_id', x.room_id,
    'practitioner_id', x.practitioner_id, 'purpose', x.purpose, 'starts_at', x.starts_at, 'ends_at', x.ends_at,
    'buffer_before_minutes', x.buffer_before_minutes, 'buffer_after_minutes', x.buffer_after_minutes, 'replayed', false)
    from public.session_room_reservations x where x.id = p_id
$function$
