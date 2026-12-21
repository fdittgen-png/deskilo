-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new function, move_reservation, and its name added to the commands command_request keeps; nothing else
--  changes. An app of the last release never calls it and books, edits and cancels as before.)
--
-- A booking still to come moves to another place, and optionally to another time, in one step.
--
-- Until now a member who wanted another place had to book it and cancel the first booking: two transactions, so the
-- new place could be taken between them, or the first booking was cancelled and nothing replaced it, and the
-- cancellation stood in the history as if the member had given the place up. move_reservation changes the place (and,
-- when asked, the times) of the caller's own booking in one transaction. The booking keeps its id, so its history,
-- reminders and charges follow it; the triggers on reservations (the hierarchy guard, the shared room guard, the
-- room charge, the credits) see one update.
--
-- The new place passes the checks a new booking of it passes in create_reservation: place booking on, the right to
-- book, the booking rules for the window, a seat that exists and that the member may see, a whole desk, office or
-- level bookable as a whole and the right to book whole spaces, a blocked seat (DKK07), the same place or a place
-- above or below it taken in that window (DKK26; the booking itself left out), the member's simultaneous bookings
-- (DKK19) and the quota of the month (DKK02).
--
-- What a move refuses that a booking does not:
--   DKK29  not the caller's booking
--   DKK33  a booking that is no longer active (cancelled, completed, not shown)
--   DKK43  a booking that has started (checked in, or its start has passed): it keeps its place
--   DKK44  a booking a decision is pending on (an approval or a removal request): it keeps its place until then
--   DKK45  a whole space whose bookings need an approval: it is booked, never moved onto, so the approval is asked
--   DKK46  a rented booking (a space rented out): its rent is priced for its place, so it is never moved
--   DKG11  no request id; DKG30 a request id already used for another request (a retry of the same move is
--          answered by the first one and changes nothing)
--   DKK41  not exactly one place, or a seat that is not one of this business's (an ask the app never sends)

-- the move answers a retry with its first outcome, so its request ids are kept like the other commands'
alter table public.command_request drop constraint command_request_command_check,
  add constraint command_request_command_check
    check (command in ('sell_credit', 'buy_package', 'submit_expense', 'distribute_expense', 'billing_customer_create',
                       'space_rental_book', 'service_charge', 'move_reservation'));

create or replace function public.move_reservation(
  p_reservation_id uuid,
  p_request_id uuid,
  p_seat_id uuid default null,
  p_desk_id uuid default null,
  p_office_id uuid default null,
  p_level_id uuid default null,
  p_starts_at timestamptz default null,
  p_ends_at timestamptz default null
) returns void
language plpgsql
security definer
set search_path = public
as $fn$
declare
  v_member public.members;
  v_res public.reservations;
  v_starts timestamptz;
  v_ends timestamptz;
  v_seat public.seats;
  v_overlaps int;
  v_done jsonb;
begin
  -- the caller's own booking: read by their login, so no one else's is ever reached
  select m.* into v_member
    from public.reservations r
    join public.members m on m.id = r.member_id
   where r.id = p_reservation_id and m.user_id = auth.uid();
  if v_member.id is null then raise exception 'not your reservation' using errcode = 'DKK29'; end if;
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
  if not public.member_has_permission(v_member.id, 'makeReservations') then
    raise exception 'not allowed to make reservations' using errcode = 'DKN01';
  end if;

  -- a started booking is being used where it is: its place is not changed under it
  if v_res.status = 'checked_in' or (v_res.status = 'reserved' and v_res.starts_at <= now()) then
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
    if not (v_member.can_reserve_level or v_member.is_owner or v_member.is_admin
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

  update public.reservations
     set seat_id = p_seat_id, desk_id = p_desk_id, office_id = p_office_id, level_id = p_level_id,
         starts_at = v_starts, ends_at = v_ends
   where id = v_res.id;
  perform public.assert_member_quota(v_res.member_id, v_starts);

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
  perform public.command_request_end(v_res.workspace_id, p_request_id, jsonb_build_object('id', v_res.id));
end;
$fn$;

revoke execute on function public.move_reservation(uuid, uuid, uuid, uuid, uuid, uuid, timestamptz, timestamptz)
  from public, anon;
grant execute on function public.move_reservation(uuid, uuid, uuid, uuid, uuid, uuid, timestamptz, timestamptz)
  to authenticated;

select public.set_deskilo_schema_version(1247);
