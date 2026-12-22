-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reserve_session_room_once(p_workspace_id uuid, p_request_id uuid, p_room_id uuid, p_purpose text, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_practitioner_id uuid DEFAULT NULL::uuid, p_note text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_me uuid := public.session_caller_member(p_workspace_id);
  v_any boolean := public.has_permission(p_workspace_id, 'manageServices');
  v_room public.session_rooms;
  v_practitioner uuid := p_practitioner_id;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_rules jsonb;
  v_zone text;
  v_day timestamp;
  v_minutes numeric;
  v_hit jsonb;
  v_waits boolean := false;
  v_event uuid;
  v_r public.session_room_reservations;
  c record;
begin
  if v_me is null or public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'sessionRoomReservations')
     or not (v_any or public.has_permission(p_workspace_id, 'reserveRooms')) then
    perform public.refuse('DKN01', null, 'not allowed to reserve a room');
  end if;
  if p_request_id is null or p_purpose is null or p_purpose not in ('for_business', 'for_practitioner', 'not_bookable') then
    perform public.refuse('DKO17', '{"reason": "shape"}'::jsonb, 'a reservation has a request id and a known purpose');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'room_reserve',
    md5(concat_ws('|', auth.uid(), coalesce(p_room_id::text, ''), p_purpose, coalesce(extract(epoch from p_starts_at)::text, ''),
                  coalesce(extract(epoch from p_ends_at)::text, ''), coalesce(p_practitioner_id::text, ''), coalesce(v_note, ''))));
  if v_done is not null then
    return v_done;
  end if;

  select * into v_room from public.session_rooms r
   where r.workspace_id = p_workspace_id and r.id = p_room_id and r.retired_at is null;
  if v_room.id is null then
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
  if p_starts_at is null or p_ends_at is null or p_starts_at >= p_ends_at
     or not isfinite(p_starts_at) or not isfinite(p_ends_at)
     or p_ends_at - p_starts_at > (case when p_purpose = 'not_bookable' then interval '31 days' else interval '24 hours' end) then
    perform public.refuse('DKO17', '{"reason": "times"}'::jsonb, 'a reservation ends after it starts, within a day');
  end if;
  -- a manager may still block a room that is under way
  if (case when v_any then p_ends_at else p_starts_at end) <= now() then
    perform public.refuse('DKO17', '{"reason": "past"}'::jsonb, 'this time has passed');
  end if;

  if not v_any then
    v_rules := public.session_room_reserve_rules(p_workspace_id, p_room_id);
    if p_purpose = 'for_practitioner' then
      if not (v_rules ->> 'own_work')::boolean then
        perform public.refuse('DKO17', '{"reason": "own_work_closed"}'::jsonb, 'this room is not open to own work');
      end if;
      select w.timezone into v_zone from public.workspaces w where w.id = p_workspace_id;
      v_day := date_trunc('day', p_starts_at at time zone v_zone);
      if (p_starts_at at time zone v_zone) < v_day + make_interval(mins => (v_rules ->> 'from_minute')::int)
         or (p_ends_at at time zone v_zone) > v_day + make_interval(mins => (v_rules ->> 'until_minute')::int) then
        perform public.refuse('DKO17', jsonb_build_object('reason', 'hours',
          'from', lpad(((v_rules ->> 'from_minute')::int / 60)::text, 2, '0') || ':' || lpad(((v_rules ->> 'from_minute')::int % 60)::text, 2, '0'),
          'until', lpad(((v_rules ->> 'until_minute')::int / 60)::text, 2, '0') || ':' || lpad(((v_rules ->> 'until_minute')::int % 60)::text, 2, '0')),
          'this room is reserved for own work between its times only');
      end if;
    end if;
    if p_starts_at < now() + make_interval(mins => (v_rules ->> 'notice_minutes')::int) then
      perform public.refuse('DKO17', jsonb_build_object('reason', 'too_late', 'minutes', (v_rules ->> 'notice_minutes')::int),
        'this room is reserved earlier');
    end if;
    if p_starts_at > now() + make_interval(days => (v_rules ->> 'ahead_days')::int) then
      perform public.refuse('DKO17', jsonb_build_object('reason', 'too_early', 'days', (v_rules ->> 'ahead_days')::int),
        'this room is not reserved that far ahead');
    end if;
    v_minutes := extract(epoch from p_ends_at - p_starts_at) / 60;
    if v_minutes < (v_rules ->> 'min_minutes')::int then
      perform public.refuse('DKO17', jsonb_build_object('reason', 'too_short', 'minutes', (v_rules ->> 'min_minutes')::int),
        'this room is reserved for longer');
    end if;
    if v_minutes > (v_rules ->> 'max_minutes')::int then
      perform public.refuse('DKO17', jsonb_build_object('reason', 'too_long', 'minutes', (v_rules ->> 'max_minutes')::int),
        'this room is reserved for a shorter time');
    end if;
    v_waits := v_rules ->> 'approval' = 'always'
               or (v_rules ->> 'approval' = 'own_work' and p_purpose = 'for_practitioner');
  end if;

  -- the place's locks top-down, then the room's: whoever takes the room or its place meanwhile waits, or is seen here
  if v_room.place_id is not null then
    for c in select * from public.place_chain(v_room.place_kind, v_room.place_id) order by depth loop
      perform pg_advisory_xact_lock(hashtextextended('room-place:' || c.id, 4690));
    end loop;
  end if;
  perform pg_advisory_xact_lock(hashtextextended('session-room:' || p_room_id::text, 4353));
  v_hit := public.session_room_hit(p_workspace_id, p_room_id, tstzrange(p_starts_at, p_ends_at, '[)'));
  if v_hit is not null then
    perform public.refuse('DKO17', '{"reason": "room_taken"}'::jsonb || v_hit, 'the room is taken then');
  end if;

  if v_waits then
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (p_workspace_id, 'session_room_reservation', 'submitted', v_me, v_me,
            jsonb_strip_nulls(jsonb_build_object('room_id', v_room.id, 'room', v_room.name, 'purpose', p_purpose,
              'starts_at', p_starts_at, 'ends_at', p_ends_at, 'note', v_note, 'request_id', p_request_id)),
            'pending')
    returning id into v_event;
  end if;
  insert into public.session_room_reservations (workspace_id, room_id, practitioner_id, purpose, state, starts_at, ends_at,
                                                note, reserved_by, event_id)
  values (p_workspace_id, p_room_id, v_practitioner, p_purpose, case when v_waits then 'requested' else 'reserved' end,
          p_starts_at, p_ends_at, v_note, v_me, v_event)
  returning * into v_r;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('reservation_id', v_r.id,
    'state', v_r.state, 'pending', v_waits, 'room_id', v_r.room_id, 'practitioner_id', v_r.practitioner_id,
    'purpose', v_r.purpose, 'starts_at', v_r.starts_at, 'ends_at', v_r.ends_at, 'replayed', false));
end;
$function$
