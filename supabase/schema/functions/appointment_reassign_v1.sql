-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.appointment_reassign_v1(p_workspace_id uuid, p_request_id uuid, p_session_id uuid, p_practitioner_id uuid, p_room_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_s public.sessions;
  v_b public.session_bookings;
  v_service public.services;
  v_room uuid;
  v_constraint text;
  v_detail text;
begin
  -- the right first, before any replay: a person who lost it learns nothing from a request they sent before
  if not public.feature_effective(p_workspace_id, 'sessionAppointments') or public.mcp_is_delegated() then
    perform public.refuse('DKN01', null, 'the appointments are off');
  end if;
  if not public.session_books_for_anyone(p_workspace_id) then
    if public.has_permission(p_workspace_id, 'bookOwnAppointments') then
      perform public.refuse('DKO08', '{"reason": "own_only"}'::jsonb, 'only one''s own appointments are booked here');
    end if;
    perform public.refuse('DKN01', null, 'reassigning an appointment is not allowed');
  end if;
  if p_request_id is null or p_session_id is null or p_practitioner_id is null then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'a reassignment names its appointment and whom');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'reassign',
    md5(concat_ws('|', auth.uid(), p_session_id, p_practitioner_id, coalesce(p_room_id::text, 'kept'))));
  if v_done is not null then
    return v_done;
  end if;
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = p_session_id for update;
  select * into v_b from public.session_bookings b
   where b.workspace_id = p_workspace_id and b.session_id = v_s.id and b.state in ('booked', 'held')
   order by b.created_datetime limit 1 for update;
  if v_s.id is null or v_s.origin <> 'appointment' or v_s.state not in ('scheduled', 'held_for_payment')
     or v_s.starts_at <= public.business_now(p_workspace_id) or v_b.id is null then
    perform public.refuse('DKO08', '{"reason": "not_movable"}'::jsonb, 'only an appointment still to come is reassigned');
  end if;
  select * into v_service from public.services s where s.workspace_id = p_workspace_id and s.id = v_s.service_id;
  if not exists (select 1 from public.session_practitioners sp
                   join public.session_practitioner_services ps on ps.practitioner_id = sp.id
                  where sp.workspace_id = p_workspace_id and sp.id = p_practitioner_id and sp.retired_at is null
                    and ps.service_id = v_s.service_id)
     or public.session_place_refusal(p_workspace_id, v_s.service_id, p_practitioner_id) is not null then
    perform public.refuse('DKO08', '{"reason": "not_delivered"}'::jsonb, 'this practitioner does not give this service');
  end if;
  -- the room named is one of the service's kind still in use; none named keeps the room the appointment has. Either is one
  -- of the service's activity
  v_room := coalesce(p_room_id, v_s.room_id);
  if (p_room_id is not null and not exists (
       select 1 from public.session_rooms r
        where r.workspace_id = p_workspace_id and r.id = p_room_id and r.retired_at is null
          and coalesce(v_service.delivery, 'on_site') <> 'online'
          and (v_service.room_kind is null or lower(btrim(r.kind)) = lower(btrim(v_service.room_kind)))))
     or public.session_place_refusal(p_workspace_id, v_s.service_id, p_practitioner_id, v_room) is not null then
    perform public.refuse('DKO08', '{"reason": "no_room"}'::jsonb, 'this room does not take this service');
  end if;
  -- the new practitioner works then and holds nothing else over the time, buffers included; the next free time is
  -- theirs alone, so the desk can offer it
  if not public.session_practitioner_works(p_workspace_id, p_practitioner_id, v_s.starts_at, v_s.ends_at, v_s.service_id)
     or public.session_practitioner_taken(p_workspace_id, p_practitioner_id, v_s.occupied, v_s.id) then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'practitioner_busy',
      'next', public.session_next_free_times(p_workspace_id, v_s.service_id, p_practitioner_id, v_s.starts_at, 1)),
      'this practitioner is not free then');
  end if;
  -- one and the same engagement of theirs allows the hour and the room
  if v_room is not null and not exists (
       select 1 from public.session_practitioner_ways(p_workspace_id, p_practitioner_id, v_s.service_id,
                (v_s.starts_at at time zone (select w.timezone from public.workspaces w where w.id = p_workspace_id))::date) x
        where x.open_hours @> tstzrange(v_s.starts_at, v_s.ends_at, '[)')
          and public.session_place_refusal(p_workspace_id, v_s.service_id, p_practitioner_id, v_room,
                case when x.engagement_id is not null then array[x.engagement_id] end) is null) then
    perform public.refuse('DKO08', '{"reason": "no_room"}'::jsonb, 'this practitioner does not work in this room then');
  end if;
  -- one statement: the old practitioner (and room) are released only as the new ones are taken. A room is written
  -- only when it changes, so the shared-room guard reads only a room the appointment did not hold already.
  begin
    if v_room is distinct from v_s.room_id then
      update public.sessions set practitioner_id = p_practitioner_id, room_id = v_room where id = v_s.id
      returning * into v_s;
    else
      update public.sessions set practitioner_id = p_practitioner_id where id = v_s.id returning * into v_s;
    end if;
  exception when exclusion_violation or sqlstate 'DKO02' or sqlstate 'DKO15' then
    -- taken meanwhile: by another booking committed first, or by a booking of the room's place
    get stacked diagnostics v_constraint = constraint_name, v_detail = pg_exception_detail;
    if v_constraint = 'sessions_practitioner_free' or v_detail = 'practitioner_taken' then
      perform public.refuse('DKO08', jsonb_build_object('reason', 'practitioner_busy',
        'next', public.session_next_free_times(p_workspace_id, v_s.service_id, p_practitioner_id, v_s.starts_at, 1)),
        'this practitioner is not free then');
    end if;
    perform public.refuse('DKO08', '{"reason": "no_room"}'::jsonb, 'no room of this kind is free then');
  end;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object(
    'session_id', v_s.id, 'booking_id', v_b.id, 'practitioner_id', v_s.practitioner_id, 'room_id', v_s.room_id,
    'starts_at', v_s.starts_at, 'ends_at', v_s.ends_at, 'replayed', false));
end;
$function$
