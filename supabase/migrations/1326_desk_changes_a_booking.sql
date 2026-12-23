-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (no signature an app of the last release calls changes: rental_charges_invoiced_v1 gets one more argument with a
--  default. Such an app shows the refusals DKK44 and DKK45 of update_reservation in its own words for them. It goes on offering these acts for a person's own bookings only, and shows a change made by the
--  desk as a changed reservation with the name of who changed it.)
--
-- Who runs the desk moves any booking of the business and gives it new times.
--
--   * move_reservation and update_reservation read the caller's own booking as before, or any booking of a business in
--     which the caller has manageReservations. Everybody else reads DKK29, whether the booking exists or not.
--   * The place, the times and the quota are judged by the holder's rules, as when the desk books for somebody
--     (admin_create_reservation_for): the holder need not have the right to book, a place hidden from them is unknown,
--     and so is one hidden from the desk, whatever the times asked for.
--   * A rental stays as rented (DKK46), a started booking keeps its place (DKK43).
--   * For everybody: a booking that waits for a decision keeps its place and times (DKK44), and a whole space whose bookings
--     need an approval gets shorter but does not grow (DKK45): more time is a new request.
--   * The holder is told once per act: the event names who acted and, in moved_from, the place and the times before.
--   * rental_charges_invoiced_v1 answers for a list of bookings. Asked that way it also answers the person themselves and
--     the desk, who read the number of the invoice before they cancel; the desk reads no amount.
--   * The assistant's cancel_reservation says that the rent of a booking stands on an invoice before it cancels anything.

-- ── 1. who may change a booking ─────────────────────────────────────────────────────────────────────────────────────
-- Answers when the caller may change the booking and refuses with DKK29 otherwise. acting_member_id is null for the
-- caller's own booking, and the caller's member id when they act for somebody else.
create function public.booking_change_grant(p_reservation_id uuid, out acting_member_id uuid)
language plpgsql stable security definer set search_path = public as $$
declare
  v_res public.reservations;
begin
  if exists (select 1 from public.reservations r join public.members m on m.id = r.member_id
              where r.id = p_reservation_id and m.user_id = auth.uid()) then
    return;
  end if;
  select r.* into v_res from public.reservations r where r.id = p_reservation_id;
  -- the same view of the places as in cancel_reservation: a booking in a place hidden from the desk is unknown to it
  if v_res.id is not null and public.has_permission(v_res.workspace_id, 'manageReservations')
     and public.reservation_place_visible(v_res.workspace_id, v_res.member_id, v_res.seat_id, v_res.desk_id,
                                          v_res.office_id, v_res.level_id, v_res.removed_place_hidden) then
    select m.id into acting_member_id from public.members m
     where m.workspace_id = v_res.workspace_id and m.user_id = auth.uid() and m.status = 'active';
  end if;
  if acting_member_id is null then
    raise exception 'not your reservation' using errcode = 'DKK29';
  end if;
end
$$;
revoke execute on function public.booking_change_grant(uuid) from public, anon, authenticated;

-- Tells the holder of the booking p_before (as it stood) that p_actor changed it: the event this act wrote, one that is
-- not among p_known, names the actor and what the booking was. A change that changed nothing wrote none and tells nobody.
create function public.booking_change_told(p_before public.reservations, p_actor uuid, p_known uuid[])
returns void language sql security definer set search_path = public as $$
  update public.events e
     set actor_member_id = p_actor,
         payload = e.payload || jsonb_build_object(
           'desk_id', r.desk_id, 'level_id', r.level_id,
           'moved_from', jsonb_build_object(
             'seat_id', p_before.seat_id, 'desk_id', p_before.desk_id, 'office_id', p_before.office_id,
             'level_id', p_before.level_id, 'starts_at', p_before.starts_at, 'ends_at', p_before.ends_at))
    from public.reservations r
   where r.id = p_before.id and e.reservation_id = r.id and e.type = 'reservation' and e.action = 'modified'
     and e.id <> all(coalesce(p_known, '{}'));
$$;
revoke execute on function public.booking_change_told(public.reservations, uuid, uuid[]) from public, anon, authenticated;

-- ── 2. another place, other times ───────────────────────────────────────────────────────────────────────────────────
-- restates 1247: 25 of 195 lines change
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
  if v_desk is not null then perform public.booking_change_told(v_res, v_desk, v_known); end if;
  perform public.command_request_end(v_res.workspace_id, p_request_id, jsonb_build_object('id', v_res.id));
end;
$function$;

-- restates 1204
CREATE OR REPLACE FUNCTION public.update_reservation(p_reservation_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_res public.reservations;
  v_desk uuid;
  v_known uuid[];
begin
  -- the caller's own booking, or one of the business they run the desk of; v_desk is who acts for somebody else
  select g.acting_member_id into v_desk from public.booking_change_grant(p_reservation_id) g;
  -- locked, so two changes of the same booking follow one another and each tells its own old times
  select r.* into v_res from public.reservations r where r.id = p_reservation_id for update;
  -- a rental keeps the times its rent was agreed for: the desk cancels it and rents again
  if v_desk is not null and v_res.rented then
    raise exception 'a rented booking keeps its place' using errcode = 'DKK46';
  end if;
  -- a validator decides about the booking as it stands: other times would change what they decide on
  if exists (select 1 from public.events e where e.reservation_id = v_res.id and e.status = 'pending') then
    raise exception 'a booking awaiting a decision keeps its place and times' using errcode = 'DKK44';
  end if;
  -- a new whole-space booking waits for its validators; growing one would skip them, so more time is a new request
  if v_res.seat_id is null and num_nonnulls(v_res.desk_id, v_res.office_id, v_res.level_id) > 0
     and (p_starts_at < v_res.starts_at or p_ends_at > v_res.ends_at)
     and exists (select 1 from public.validation_policies vp
                  where vp.workspace_id = v_res.workspace_id and vp.event_type = 'space_reservation') then
    raise exception 'a whole space that needs an approval does not grow' using errcode = 'DKK45';
  end if;
  -- a whole level is assigned by an owner, or by the desk where the business lets it: the gate of move_reservation
  if v_desk is not null and v_res.level_id is not null
     and not exists (select 1 from public.members m where m.id = v_desk and (m.is_owner or m.co_owner = 'active'))
     and not public.feature_effective(v_res.workspace_id, 'adminLevelAssign') then
    raise exception 'admins may not assign level reservations here' using errcode = 'DKK35';
  end if;
  -- more time for somebody who is no longer active is a new booking the desk could not make either
  if v_desk is not null and (p_starts_at < v_res.starts_at or p_ends_at > v_res.ends_at)
     and not exists (select 1 from public.members m where m.id = v_res.member_id and m.status = 'active') then
    raise exception 'not an active member' using errcode = 'DKK27';
  end if;
  if (p_starts_at < v_res.starts_at or p_ends_at > v_res.ends_at)
     and not public.feature_effective(v_res.workspace_id, 'placeBooking') then
    raise exception 'place booking is off in this workspace' using errcode = '55000';
  end if;

  if v_res.status = 'checked_in' then
    if p_starts_at <> v_res.starts_at then
      raise exception 'a running booking keeps its start' using errcode = 'DKK31';
    end if;
    if p_ends_at <= now() then
      raise exception 'the new end must lie ahead' using errcode = 'DKK32';
    end if;
    -- Walk-up shape checks: the END must land on a canonical edge /
    -- the grid, the (immovable) start may sit anywhere — a running
    -- booking's start is often the anchored arrival instant.
    perform public.enforce_booking_rules(
      v_res.workspace_id, p_starts_at, p_ends_at, true, v_res.seat_id);
  elsif v_res.status = 'reserved' then
    perform public.enforce_booking_rules(
      v_res.workspace_id, p_starts_at, p_ends_at, false, v_res.seat_id);
  else
    raise exception 'only upcoming reservations can be edited' using errcode = 'DKK33';
  end if;

  -- #5158: a blocked seat, a taken parent or child place at the new times, the booking itself left out: one helper,
  -- one code (DKK07, DKK26); a level's booking is left to the hierarchy guard
  perform public.assert_place_free(v_res.seat_id, v_res.desk_id, v_res.office_id, p_starts_at, p_ends_at, v_res.id);
  select array_agg(e.id) into v_known from public.events e where e.reservation_id = v_res.id;
  update public.reservations
    set starts_at = p_starts_at, ends_at = p_ends_at
    where id = p_reservation_id;
  perform public.assert_member_quota(v_res.member_id, p_starts_at);
  if v_desk is not null then perform public.booking_change_told(v_res, v_desk, v_known); end if;
end;
$function$;

-- ── 3. the push for it ──────────────────────────────────────────────────────────────────────────────────────────────
-- restates 0631
CREATE OR REPLACE FUNCTION public.notify_pending_event()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_kind text;
  v_cfg public.push_config;
begin
  if new.status = 'pending'
     and (tg_op = 'INSERT' or old.status <> 'pending') then
    v_kind := 'pending_request';
  elsif new.type = 'reservation' and new.action = 'cancelled'
     and new.actor_member_id <> new.subject_member_id
     and (tg_op = 'INSERT'
          or old.actor_member_id = old.subject_member_id) then
    v_kind := 'reservation_cancelled';
  -- the desk changed the booking: only such a change carries where and when it stood before under this actor
  elsif new.type = 'reservation' and new.action = 'modified' and new.payload ? 'moved_from'
     and new.actor_member_id <> new.subject_member_id
     and (tg_op = 'INSERT' or old.actor_member_id = old.subject_member_id) then
    v_kind := 'reservation_changed';
  end if;
  if v_kind is not null then
    select * into v_cfg from public.push_config where id;
    if v_cfg.functions_url is not null then
      begin
        perform net.http_post(
          url := v_cfg.functions_url || '/send-push',
          headers := public.push_delivery_headers(v_cfg.anon_key),
          body := jsonb_build_object('event_id', new.id),
          timeout_milliseconds := 5000
        );
      exception when undefined_function or invalid_schema_name or raise_exception or invalid_parameter_value then
        null;  -- best-effort: push must never fail the event
      end;
    end if;
  end if;
  return new;
end;
$function$;

-- ── 4. what is on an invoice, for the bookings asked about ──────────────────────────────────────────────────────────
drop function if exists public.rental_charges_invoiced_v1(uuid, uuid);
-- restates 1315
CREATE OR REPLACE FUNCTION public.rental_charges_invoiced_v1(p_workspace_id uuid, p_reservation_id uuid DEFAULT NULL::uuid, p_reservation_ids uuid[] DEFAULT NULL::uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_billing boolean := auth.uid() is not null and public.has_permission(p_workspace_id, 'manageBilling');
  v_desk boolean := auth.uid() is not null and public.has_permission(p_workspace_id, 'manageReservations');
begin
  -- named bookings are answered to whoever may cancel them: their own, and every one of the business for its desk
  if auth.uid() is null or (not v_billing and p_reservation_ids is null) then
    raise exception 'only someone who manages billing reads what is on an invoice' using errcode = 'DKN01';
  end if;
  return jsonb_build_object('charges', coalesce((
    select jsonb_agg(jsonb_build_object(
             'charge_id', c.id, 'reservation_id', c.reservation_id, 'member_id', c.member_id,
             'place', public.reservation_charge_place_day(c) ->> 'place',
             'starts_at', r.starts_at, 'ends_at', r.ends_at, 'amount_cents', case when v_billing or m.user_id = auth.uid() then c.amount_cents end,
             'cancelled', not public.reservation_charge_counts(c),
             'invoice_id', i.id, 'invoice_number', i.number, 'line_id', l.line #>> '{commercial,line_id}',
             'credited', (l.line #>> '{commercial,amounts,gross_minor}')::bigint + coalesce((
                select sum((cl #>> '{commercial,amounts,gross_minor}')::bigint)
                  from public.invoices ci, jsonb_array_elements(ci.lines) cl
                 where ci.workspace_id = p_workspace_id and ci.credit_of_invoice_id = i.id and ci.voided_at is null
                   and cl #>> '{commercial,credits_line_id}' = l.line #>> '{commercial,line_id}'), 0) <= 0)
             order by r.starts_at nulls first, c.id)
      from public.reservation_charges c
      join public.invoices i on i.id = c.invoice_id
      cross join lateral (select x as line from jsonb_array_elements(i.lines) x
                           where x #>> '{commercial,reservation_charge_id}' = c.id::text limit 1) l
      left join public.reservations r on r.id = c.reservation_id
      left join public.members m on m.id = c.member_id
     where c.workspace_id = p_workspace_id and (p_reservation_id is null or c.reservation_id = p_reservation_id)
       and (p_reservation_ids is null or c.reservation_id = any(p_reservation_ids))
       and (v_billing or m.user_id = auth.uid()
            or (v_desk and public.reservation_place_visible(r.workspace_id, r.member_id, r.seat_id, r.desk_id, r.office_id,
                                                            r.level_id, r.removed_place_hidden)))), '[]'::jsonb));
end
$function$;
revoke execute on function public.rental_charges_invoiced_v1(uuid, uuid, uuid[]) from public, anon;
grant execute on function public.rental_charges_invoiced_v1(uuid, uuid, uuid[]) to authenticated;

-- ── 5. the assistant says it before it cancels ──────────────────────────────────────────────────────────────────────
-- restates 0412
CREATE OR REPLACE FUNCTION public.mcp_op_cancel_reservation(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v uuid;
  v_refusal jsonb;
  v_args jsonb := p_args;
  v_invoice text;
  v_told text;
begin
  -- the invoice this booking's rent stands on, read for the person's own booking alone
  select i.number into v_invoice
    from public.reservations r
    join public.reservation_charges ch on ch.reservation_id = r.id
    join public.invoices i on i.id = ch.invoice_id
   where r.id = public.mcp_uuid_arg(p_args, 'reservation_id') and r.workspace_id = c.workspace_id
     and r.member_id = c.member_id and r.status in ('reserved', 'checked_in')
   order by ch.id limit 1;
  if v_invoice is not null then
    -- the state this answer names holds the invoice too, so only an assistant that read the answer can send it back
    v_told := md5(public.mcp_reservation_digest(public.mcp_uuid_arg(p_args, 'reservation_id')) || '|' || v_invoice);
    if p_args->>'expected_state' is distinct from v_told then
      return public.mcp_outcome('conflict',
        public.mcp_reservation_view(public.mcp_uuid_arg(p_args, 'reservation_id')) || jsonb_build_object(
          'state_digest', v_told,
          'reason', 'Nothing is cancelled yet: the rent of this booking stands on invoice ' || v_invoice
            || ', and cancelling leaves that invoice as it is. Tell the person. If they still want it, send the same '
            || 'with a new request_id and expected_state set to the state_digest of this answer.'),
        'refused');
    end if;
    v_args := p_args - 'expected_state';
  end if;
  select o.reservation_id, o.refusal into v, v_refusal from public.mcp_own_reservation(c, v_args) o;
  if v_refusal is not null then return v_refusal; end if;
  perform public.cancel_reservation(v);
  return public.mcp_reservation_outcome('completed', v);
end;
$function$;

-- ── what is restated keeps who may run it ───────────────────────────────────────────────────────────────────────────
revoke execute on function public.move_reservation(uuid, uuid, uuid, uuid, uuid, uuid, timestamp with time zone, timestamp with time zone) from public, anon;
revoke execute on function public.update_reservation(uuid, timestamp with time zone, timestamp with time zone) from public, anon;
revoke execute on function public.notify_pending_event() from public, anon, authenticated;
revoke execute on function public.mcp_op_cancel_reservation(public.mcp_call_context, jsonb) from public, anon, authenticated;

select public.set_deskilo_schema_version(1326);
