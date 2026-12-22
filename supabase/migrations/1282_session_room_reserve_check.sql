-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new read, and session_room_place_clashes_v1 restated with the same arguments and the same fields: a clash with a
--  reservation carries no session and an empty class, which an app of the last release shows as a booking without a class)
--
-- Two reads of the room reservations.
--   * session_room_reserve_check_v1: for a purpose and a time, which rooms are free, and why each other one is not. It
--     asks each room the very checks a reservation or a move meets, so the page and the command never disagree, and says
--     no more than the refusal of an attempt would.
--   * session_room_place_clashes_v1 also lists the bookings of a room's place that meet a reservation of the room.
-- Refusals: DKN01 the feature is off or the right is missing; DKO17 the time, the purpose or the reservation moved is not
-- one that can be asked about. A room that is not free is an answer, never a refusal.

-- For [p_purpose] from [p_starts_at] to [p_ends_at], every room in use with whether it is free then, and either whether
-- its reservation would wait for an approval or the detail of the refusal it would meet. With [p_reservation_id] the
-- question is where that reservation can move to: its own purpose and buffers count, not its own time as taken, and its
-- room is listed even when it was retired since.
create or replace function public.session_room_reserve_check_v1(p_workspace_id uuid, p_purpose text, p_starts_at timestamptz,
                                                                p_ends_at timestamptz, p_reservation_id uuid default null)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid := public.session_caller_member(p_workspace_id);
  v_any boolean := public.has_permission(p_workspace_id, 'manageServices');
  v_moved public.session_room_reservations;
  v_purpose text := p_purpose;
  v_span tstzrange;
  v_room record;
  v_waits boolean;
  v_detail text;
  v_rooms jsonb := '[]'::jsonb;
begin
  if v_me is null or public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'sessionRoomReservations')
     or not (v_any or public.has_permission(p_workspace_id, 'reserveRooms')) then
    perform public.refuse('DKN01', null, 'not allowed to reserve a room');
  end if;
  if p_reservation_id is not null then
    v_moved := public.session_room_reservation_of(p_workspace_id, p_reservation_id, v_me, v_any);
    v_purpose := v_moved.purpose;
  elsif v_purpose is null or v_purpose not in ('business', 'own_work', 'not_bookable')
        or (v_purpose = 'not_bookable' and not v_any) then
    perform public.refuse('DKO17', '{"reason": "purpose"}'::jsonb, 'no such purpose for this person');
  elsif not v_any and not exists (select 1 from public.session_practitioners p
                                   where p.workspace_id = p_workspace_id and p.member_id = v_me and p.retired_at is null) then
    perform public.refuse('DKO17', '{"reason": "not_own"}'::jsonb, 'a practitioner reserves a room for themselves only');
  end if;
  v_span := public.session_room_reservation_span(v_purpose, p_starts_at, p_ends_at,
                                                 coalesce(v_moved.buffer_before_minutes, 0), coalesce(v_moved.buffer_after_minutes, 0));
  for v_room in
    select r.id, r.name from public.session_rooms r
     where r.workspace_id = p_workspace_id and (r.retired_at is null or r.id = v_moved.room_id)
     order by lower(r.name), r.id
  loop
    begin
      v_waits := public.session_room_reservation_check(p_workspace_id, v_room.id, v_purpose, p_starts_at, p_ends_at, v_span, v_any)
                 -- a manager who moves a request does not decide it
                 or (v_any and coalesce(v_moved.state = 'requested', false));
      perform public.session_room_reservation_free(p_workspace_id, v_room.id, v_span, v_moved.id);
      v_rooms := v_rooms || jsonb_build_object('room_id', v_room.id, 'name', v_room.name, 'free', true, 'waits', v_waits);
    -- the room's own refusal is its answer here; any other error is one, and is raised
    exception when sqlstate 'DKO17' then
      get stacked diagnostics v_detail = pg_exception_detail;
      v_rooms := v_rooms || jsonb_build_object('room_id', v_room.id, 'name', v_room.name, 'free', false, 'refusal', v_detail::jsonb);
    end;
  end loop;
  return v_rooms;
end;
$fn$;
revoke execute on function public.session_room_reserve_check_v1(uuid, text, timestamptz, timestamptz, uuid) from public, anon;
grant execute on function public.session_room_reserve_check_v1(uuid, text, timestamptz, timestamptz, uuid) to authenticated;

-- The bookings of room [p_room_id]'s place that meet its planned classes or its reservations: what the business still
-- settles once the room is given its place. A clash with a reservation names no class and no session.
-- restates 1117
CREATE OR REPLACE FUNCTION public.session_room_place_clashes_v1(p_workspace_id uuid, p_room_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
as $fn$
declare
  v_kind text;
  v_place uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'manageServices') then
    perform public.refuse('DKN01', null, 'reading the room''s clashes is not allowed');
  end if;
  select r.place_kind, r.place_id into v_kind, v_place
    from public.session_rooms r where r.workspace_id = p_workspace_id and r.id = p_room_id;
  if v_place is null then return '[]'::jsonb; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'reservation_id', r.id, 'member_id', r.member_id,
             'person', coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, ''),
             'place_kind', k.kind, 'place_id', k.id,
             'place', coalesce((select x.name from public.seats x where k.kind = 'seat' and x.id = k.id),
                               (select x.name from public.desks x where k.kind = 'desk' and x.id = k.id),
                               (select x.name from public.offices x where k.kind = 'office' and x.id = k.id),
                               (select x.name from public.levels x where k.kind = 'level' and x.id = k.id), ''),
             'starts_at', r.starts_at, 'ends_at', r.ends_at,
             'session_id', h.session_id, 'class', h.name, 'class_starts_at', h.starts_at)
           order by r.starts_at, h.starts_at, r.id, h.session_id)
      from (select s.id as session_id, coalesce(sv.name, '') as name, s.starts_at, s.occupied
              from public.sessions s
              left join public.services sv on sv.id = s.service_id
             where s.workspace_id = p_workspace_id and s.room_id = p_room_id and public.session_state_occupies(s.state)
            union all
            select null::uuid, '', x.starts_at, x.occupied
              from public.session_room_reservations x
             where x.workspace_id = p_workspace_id and x.room_id = p_room_id and x.state in ('requested', 'reserved')) h
      join public.reservations r on r.workspace_id = p_workspace_id
      cross join lateral (
        select case when r.seat_id is not null then 'seat' when r.desk_id is not null then 'desk'
                    when r.office_id is not null then 'office' else 'level' end as kind,
               coalesce(r.seat_id, r.desk_id, r.office_id, r.level_id) as id) k
      left join public.members m on m.id = r.member_id
     where r.status in ('reserved', 'checked_in') and tstzrange(r.starts_at, r.ends_at) && h.occupied
       and k.id is not null and public.places_meet(k.kind, k.id, v_kind, v_place)
       and public.reservation_place_visible(p_workspace_id, r.member_id, r.seat_id, r.desk_id, r.office_id, r.level_id,
                                            r.removed_place_hidden)), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.session_room_place_clashes_v1(uuid, uuid) from public, anon;
grant execute on function public.session_room_place_clashes_v1(uuid, uuid) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1282);
