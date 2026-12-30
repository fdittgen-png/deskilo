-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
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
  if v_res.rented then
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
    if p_ends_at <= public.business_now(v_res.workspace_id) then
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
  declare
    v_missing int := public.member_units_missing(v_res.member_id, p_starts_at);
  begin
    update public.reservations
      set starts_at = p_starts_at, ends_at = p_ends_at
      where id = p_reservation_id;
    -- a month already over its plan does not hold a change that uses no more than before
    if public.member_units_missing(v_res.member_id, p_starts_at) > v_missing then
      perform public.assert_member_quota(v_res.member_id, p_starts_at);
    end if;
  end;
  if v_desk is not null then perform public.booking_change_told(v_res, v_desk, v_known); end if;
end;
$function$
