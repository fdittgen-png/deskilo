-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_reserve_core(p_workspace_id uuid, p_request_id uuid, p_room_id uuid, p_purpose text, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_practitioner_id uuid, p_note text, p_buffer_before integer, p_buffer_after integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_me uuid := public.session_caller_member(p_workspace_id);
  v_any boolean := public.has_permission(p_workspace_id, 'manageServices');
  v_practitioner uuid := p_practitioner_id;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_span tstzrange;
  v_waits boolean;
  v_hire jsonb;
  v_r public.session_room_reservations;
begin
  if v_me is null or not public.feature_effective(p_workspace_id, 'sessionRoomReservations')
     or not (v_any or public.has_permission(p_workspace_id, 'reserveRooms')) then
    perform public.refuse('DKN01', null, 'not allowed to reserve a room');
  end if;
  if p_request_id is null or p_purpose is null or p_purpose not in ('business', 'own_work', 'not_bookable') then
    perform public.refuse('DKO17', '{"reason": "shape"}'::jsonb, 'a reservation has a request id and a known purpose');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'room_reserve',
    md5(concat_ws('|', auth.uid(), coalesce(p_room_id::text, ''), p_purpose, coalesce(extract(epoch from p_starts_at)::text, ''),
                  coalesce(extract(epoch from p_ends_at)::text, ''), coalesce(p_practitioner_id::text, ''),
                  coalesce(p_buffer_before::text, ''), coalesce(p_buffer_after::text, ''), coalesce(v_note, ''))));
  if v_done is not null then
    return v_done;
  end if;

  if not exists (select 1 from public.session_rooms r
                  where r.workspace_id = p_workspace_id and r.id = p_room_id and r.retired_at is null) then
    perform public.refuse('DKO17', '{"reason": "room_unknown"}'::jsonb, 'no such room');
  end if;
  if p_purpose = 'not_bookable' then
    if not v_any or p_practitioner_id is not null then
      perform public.refuse('DKO17', '{"reason": "purpose"}'::jsonb, 'only whoever manages the services blocks a room, for nobody');
    end if;
  else
    if v_practitioner is null then
      select p.id into v_practitioner from public.session_practitioners p
       where p.workspace_id = p_workspace_id and p.member_id = v_me and p.retired_at is null;
    end if;
    if not v_any and not exists (select 1 from public.session_practitioners p
                                  where p.workspace_id = p_workspace_id and p.id = v_practitioner and p.member_id = v_me
                                    and p.retired_at is null) then
      perform public.refuse('DKO17', '{"reason": "not_own"}'::jsonb, 'a practitioner reserves a room for themselves only');
    end if;
    if not exists (select 1 from public.session_practitioners p
                    where p.workspace_id = p_workspace_id and p.id = v_practitioner and p.retired_at is null) then
      perform public.refuse('DKO17', '{"reason": "practitioner_unknown"}'::jsonb, 'no such practitioner');
    end if;
  end if;
  if char_length(v_note) > 200 then
    perform public.refuse('DKO17', '{"reason": "note", "max": 200}'::jsonb, 'the note is longer than 200 characters');
  end if;
  v_span := public.session_room_reservation_span(p_purpose, p_starts_at, p_ends_at, p_buffer_before, p_buffer_after);
  v_waits := public.session_room_reservation_check(p_workspace_id, p_room_id, p_purpose, p_starts_at, p_ends_at, v_span, v_any);
  -- what it costs, or why it cannot be hired, before the room is taken
  v_hire := public.session_room_hire_terms_for(p_workspace_id, p_room_id, p_purpose, v_practitioner, p_starts_at, p_ends_at, v_me);

  perform public.session_room_lock(p_workspace_id, array[p_room_id]);
  perform public.session_room_reservation_free(p_workspace_id, p_room_id, v_span, null);
  insert into public.session_room_reservations (workspace_id, room_id, practitioner_id, purpose, state, starts_at, ends_at,
                                                buffer_before_minutes, buffer_after_minutes, occupied, note, reserved_by)
  values (p_workspace_id, p_room_id, v_practitioner, p_purpose, case when v_waits then 'requested' else 'reserved' end,
          p_starts_at, p_ends_at, p_buffer_before, p_buffer_after, v_span, v_note, v_me)
  returning * into v_r;
  perform public.session_room_hire_freeze(p_workspace_id, v_r.id, v_hire);
  perform public.session_room_notice(v_r.id, 'session_room_reserved', v_me);
  if v_waits then
    perform public.session_room_reservation_ask(v_r.id, p_request_id, v_me);
  end if;
  return public.session_request_end(p_workspace_id, p_request_id, public.session_room_reservation_answer(v_r.id));
end;
$function$
