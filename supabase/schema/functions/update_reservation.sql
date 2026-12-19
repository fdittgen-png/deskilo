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
begin
  select r.* into v_res from public.reservations r
    join public.members m on m.id = r.member_id
    where r.id = p_reservation_id and m.user_id = auth.uid();
  if v_res.id is null then raise exception 'not your reservation' using errcode = 'DKK29'; end if;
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
  update public.reservations
    set starts_at = p_starts_at, ends_at = p_ends_at
    where id = p_reservation_id;
  perform public.assert_member_quota(v_res.member_id, p_starts_at);
end;
$function$
