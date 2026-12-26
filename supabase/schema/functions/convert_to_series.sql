-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.convert_to_series(p_reservation_id uuid, p_pattern text, p_until timestamp with time zone, p_starts_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_ends_at timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_res public.reservations;
  v_own boolean;
  v_series jsonb;
begin
  select r.* into v_res from public.reservations r where r.id = p_reservation_id;
  if v_res.id is null then raise exception 'not your reservation'; end if;

  select exists (
    select 1 from public.members m
    where m.id = v_res.member_id and m.user_id = auth.uid()
  ) into v_own;

  if not v_own
     and not public.has_permission(v_res.workspace_id, 'manageReservations') then
    raise exception 'not your reservation';
  end if;

  -- A running or finished booking is not converted: `create_series`
  -- would book from its start, which is in the past.
  perform public.require_feature(v_res.workspace_id, 'seriesBooking');
  if v_res.rented then perform public.rental_kept_refuse(); end if; if v_res.status <> 'reserved' then
    raise exception 'only an upcoming reservation can become a repeat';
  end if;
  if v_res.seat_id is null then
    raise exception 'only a seat booking can become a repeat';
  end if;
  if v_res.series_id is not null then
    raise exception 'this booking is already part of a repeat';
  end if;

  update public.reservations set status = 'cancelled' where id = p_reservation_id;

  -- Inherits every gate create_series already applies: the member check,
  -- the pattern, max_series_days, enforce_booking_rules, the whole-space
  -- rules, and the per-date skipping — all of them now judging the
  -- window the member asked for (#1562), which defaults to the stored one.
  v_series := public.create_series(
    v_res.workspace_id, v_res.seat_id,
    coalesce(p_starts_at, v_res.starts_at),
    coalesce(p_ends_at, v_res.ends_at),
    p_pattern, p_until);

  -- THE rule this function exists for. The client pins the substring
  -- 'your booking is unchanged'.
  if jsonb_array_length(v_series->'booked') = 0 then
    raise exception
      'the repeat could not book any date — your booking is unchanged';
  end if;

  return v_series;
end;
$function$
