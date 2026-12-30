-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.move_reservation(p_reservation_id uuid, p_request_id uuid, p_seat_id uuid DEFAULT NULL::uuid, p_desk_id uuid DEFAULT NULL::uuid, p_office_id uuid DEFAULT NULL::uuid, p_level_id uuid DEFAULT NULL::uuid, p_starts_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_ends_at timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_desk uuid;
  v_actor public.members;
  v_known uuid[];
  v_res public.reservations;
  v_starts timestamptz;
  v_ends timestamptz;
  v_seat public.seats;
  v_overlaps int;
  v_done jsonb;
begin
  -- the caller's own booking, or one of the business they run the desk of; v_desk is who acts for somebody else
  select g.acting_member_id into v_desk from public.booking_change_grant(p_reservation_id) g;
  select m.* into v_member
    from public.reservations r
    join public.members m on m.id = r.member_id
   where r.id = p_reservation_id;
  select m.* into v_actor from public.members m where m.id = v_desk;
  -- the same request sent again (a retry after a lost answer) is answered by the first move, never made twice
  v_done := public.command_request_begin(v_member.workspace_id, p_request_id, 'move_reservation',
    md5(jsonb_build_array(auth.uid(), p_reservation_id, p_seat_id, p_desk_id, p_office_id, p_level_id,
                          p_starts_at, p_ends_at)::text));
  if v_done is not null then return; end if;
  -- locked, so a check-in, a cancel or a second move of the same booking waits for this one
  select * into v_res from public.reservations where id = p_reservation_id for update;

  if v_member.status <> 'active' then raise exception 'not an active member' using errcode = 'DKK27'; end if;
  if not public.feature_effective(v_res.workspace_id, 'placeBooking') then
    raise exception 'place booking is off in this workspace' using errcode = '55000';
  end if;
  -- the desk books for people who may not book themselves, so it moves their bookings too
  if v_desk is null and not public.member_has_permission(v_member.id, 'makeReservations') then
    raise exception 'not allowed to make reservations' using errcode = 'DKN01';
  end if;

  -- a started booking is being used where it is: its place is not changed under it
  if v_res.status = 'checked_in' or (v_res.status = 'reserved' and v_res.starts_at <= public.business_now(v_res.workspace_id)) then
    raise exception 'a booking that has started keeps its place' using errcode = 'DKK43';
  end if;
  if v_res.status <> 'reserved' then
    raise exception 'only upcoming reservations can be edited' using errcode = 'DKK33';
  end if;
  -- a validator decides about this booking as it stands; a move would change what they decide on
  if exists (select 1 from public.events e where e.reservation_id = v_res.id and e.status = 'pending') then
    raise exception 'a booking awaiting a decision keeps its place' using errcode = 'DKK44';
  end if;
  -- a rented space is priced by the fees of the place it holds; moved, the rent of one place would stay on another,
  -- so a rental is changed by the business that rents it out, never moved by its holder
  if v_res.rented then
    raise exception 'a rented booking keeps its place' using errcode = 'DKK46';
  end if;

  if ((case when p_seat_id is null then 0 else 1 end)
      + (case when p_desk_id is null then 0 else 1 end)
      + (case when p_office_id is null then 0 else 1 end)
      + (case when p_level_id is null then 0 else 1 end)) <> 1 then
    raise exception 'exactly one of seat, desk, office or level required' using errcode = 'DKK41';
  end if;
  -- a place the desk itself may not see reads as one that does not exist, before any rule of time or occupancy
  if v_desk is not null and (public.booking_place_hidden(v_desk, p_seat_id, p_desk_id, p_office_id, p_level_id)
       or not exists (select 1 from public.seats s where s.id = p_seat_id and s.workspace_id = v_res.workspace_id
                      union all select 1 from public.desks d where d.id = p_desk_id and d.workspace_id = v_res.workspace_id
                      union all select 1 from public.offices o where o.id = p_office_id and o.workspace_id = v_res.workspace_id
                      union all select 1 from public.levels l where l.id = p_level_id and l.workspace_id = v_res.workspace_id)) then
    if p_seat_id is not null then raise exception 'unknown seat' using errcode = 'DKK41'; end if;
    raise exception 'place not bookable as a whole' using errcode = 'DKK22';
  end if;

  -- no new time asked: the booking keeps its own
  v_starts := coalesce(p_starts_at, v_res.starts_at);
  v_ends := coalesce(p_ends_at, v_res.ends_at);

  -- the seat's own rules are read only for a seat the member may see, as create_reservation reads them
  perform public.enforce_booking_rules(v_res.workspace_id, v_starts, v_ends, false,
    case when p_seat_id is null or public.booking_place_hidden(v_member.id, p_seat_id, null, null, null)
         then null else p_seat_id end);

  if p_seat_id is not null then
    select * into v_seat from public.seats where id = p_seat_id and workspace_id = v_res.workspace_id;
    -- a seat the member may not see is an unknown seat, as for a new booking
    if v_seat.id is null or public.booking_place_hidden(v_member.id, v_seat.id, null, null, null) then
      raise exception 'unknown seat' using errcode = 'DKK41';
    end if;
  else
    -- a whole desk, office or level: the gates a new whole-space booking meets
    if not public.level_booking_enabled(v_res.workspace_id) then
      raise exception 'level booking is not enabled' using errcode = 'DKK23';
    end if;
    if p_level_id is not null and v_desk is not null and not (v_actor.is_owner or v_actor.co_owner = 'active')
       and not public.feature_effective(v_res.workspace_id, 'adminLevelAssign') then
      raise exception 'admins may not assign level reservations here' using errcode = 'DKK35';
    end if;
    if v_desk is null and not (v_member.can_reserve_level or v_member.is_owner or v_member.is_admin
            or public.member_has_permission(v_member.id, 'manageReservations')) then
      raise exception 'not allowed to reserve a level' using errcode = 'DKK21';
    end if;
    if p_desk_id is not null and not exists (
      select 1 from public.desks d
       where d.id = p_desk_id and d.workspace_id = v_res.workspace_id and d.bookable_as_whole
         and not public.booking_place_hidden(v_member.id, null, d.id, null, null)) then
      raise exception 'desk not bookable as a whole' using errcode = 'DKK22';
    end if;
    if p_office_id is not null and not exists (
      select 1 from public.offices o
       where o.id = p_office_id and o.workspace_id = v_res.workspace_id and o.bookable_as_whole
         and not public.booking_place_hidden(v_member.id, null, null, o.id, null)) then
      raise exception 'office not bookable as a whole' using errcode = 'DKK22';
    end if;
    if p_level_id is not null and not exists (
      select 1 from public.levels l
       where l.id = p_level_id and l.workspace_id = v_res.workspace_id and l.bookable_as_whole
         and not public.booking_place_hidden(v_member.id, null, null, null, l.id)) then
      raise exception 'level not bookable as a whole' using errcode = 'DKK22';
    end if;
    -- a new whole-space booking waits for its validators; moving onto one would skip them
    if exists (select 1 from public.validation_policies vp
                where vp.workspace_id = v_res.workspace_id and vp.event_type = 'space_reservation') then
      raise exception 'a whole space that needs an approval is booked, not moved onto' using errcode = 'DKK45';
    end if;
  end if;

  -- the place itself taken in the window by another booking (the exclusion constraints' case, with a code)
  if exists (
    select 1 from public.reservations r
     where r.id <> v_res.id and r.status in ('reserved', 'checked_in')
       and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_starts, v_ends)
       and ((p_seat_id is not null and r.seat_id = p_seat_id)
            or (p_desk_id is not null and r.desk_id = p_desk_id)
            or (p_office_id is not null and r.office_id = p_office_id)
            or (p_level_id is not null and r.level_id = p_level_id))
  ) then
    raise exception 'the place is already reserved in that period' using errcode = 'DKK26',
      detail = '{"taken": "place"}';
  end if;
  -- a blocked seat, a place above or below taken: the one helper every booking path calls
  perform public.assert_place_free(p_seat_id, p_desk_id, p_office_id, v_starts, v_ends, v_res.id);
  -- a whole level: any booking inside it in the window takes it (level_has_conflict, the booking itself left out)
  if p_level_id is not null and exists (
    select 1 from public.reservations r
      left join public.seats s on s.id = r.seat_id
      left join public.desks d on d.id = coalesce(s.desk_id, r.desk_id)
      left join public.offices o on o.id = coalesce(r.office_id, d.office_id)
     where r.id <> v_res.id and r.status in ('reserved', 'checked_in')
       and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_starts, v_ends)
       and o.level_id = p_level_id
  ) then
    raise exception 'the level has reservations in that period' using errcode = 'DKK26',
      detail = '{"taken": "child"}';
  end if;

  -- a new time may overlap the member's other bookings: the allowance a new booking meets (enforce_one_place runs on
  -- insert only)
  if not v_res.rented and not public.seat_is_resource(p_seat_id) then
    select count(*) into v_overlaps from public.reservations r
     where r.member_id = v_res.member_id and r.id <> v_res.id and not r.rented
       and not public.seat_is_resource(r.seat_id)
       and r.status in ('reserved', 'checked_in')
       and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_starts, v_ends);
    if v_overlaps >= public.member_simultaneous_allowance(v_res.member_id) then
      raise exception 'you already have a reservation in that period (at most % at a time)',
        public.member_simultaneous_allowance(v_res.member_id) using errcode = 'DKK19';
    end if;
  end if;

  select array_agg(e.id) into v_known from public.events e where e.reservation_id = v_res.id;
  declare
    v_missing int := public.member_units_missing(v_res.member_id, v_starts);
  begin
    update public.reservations
       set seat_id = p_seat_id, desk_id = p_desk_id, office_id = p_office_id, level_id = p_level_id,
           starts_at = v_starts, ends_at = v_ends
     where id = v_res.id;
    -- a month already over its plan does not hold a change that uses no more than before
    if public.member_units_missing(v_res.member_id, v_starts) > v_missing then
      perform public.assert_member_quota(v_res.member_id, v_starts);
    end if;
  end;

  -- the history trigger records a change of the times; a change of the place alone is recorded here, so every move
  -- leaves one line
  if v_starts = v_res.starts_at and v_ends = v_res.ends_at then
    insert into public.events
      (workspace_id, type, action, actor_member_id, subject_member_id, reservation_id, payload, status)
    values
      (v_res.workspace_id, 'reservation', 'modified', v_res.member_id, v_res.member_id, v_res.id,
       jsonb_build_object('starts_at', v_starts, 'ends_at', v_ends, 'status', v_res.status,
                          'seat_id', p_seat_id, 'office_id', p_office_id,
                          'moved_from', jsonb_build_object('seat_id', v_res.seat_id, 'desk_id', v_res.desk_id,
                                                           'office_id', v_res.office_id, 'level_id', v_res.level_id)),
       'applied');
  end if;
  if v_desk is not null then perform public.booking_change_told(v_res, v_desk, v_known); end if;
  perform public.command_request_end(v_res.workspace_id, p_request_id, jsonb_build_object('id', v_res.id));
end;
$function$
