-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_reservation_ask(p_id uuid, p_request_id uuid, p_asker_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_r public.session_room_reservations;
  v_for uuid;
  v_event uuid;
begin
  select * into v_r from public.session_room_reservations x where x.id = p_id;
  select p.member_id into v_for from public.session_practitioners p
   where p.workspace_id = v_r.workspace_id and p.id = v_r.practitioner_id;
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (v_r.workspace_id, 'session_room_reservation', 'submitted', p_asker_id, coalesce(v_for, p_asker_id),
          jsonb_strip_nulls(jsonb_build_object('room_id', v_r.room_id,
            'room', (select r.name from public.session_rooms r where r.id = v_r.room_id), 'purpose', v_r.purpose,
            'starts_at', v_r.starts_at, 'ends_at', v_r.ends_at, 'note', v_r.note, 'request_id', p_request_id)),
          'pending')
  returning id into v_event;
  update public.session_room_reservations set event_id = v_event where id = p_id;
end;
$function$
