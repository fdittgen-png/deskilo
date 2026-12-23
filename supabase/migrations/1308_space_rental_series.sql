-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- A place is rented out to a customer every week or every month until a day, in one request:
--   * space_rental_book_series_v1 books every free date, each as a rental with its own charge, and answers the taken ones.
--     A date is left out only because the place is held then, by a booking, a class or a practitioner's reservation of a room
--     on it; any other refusal books nothing and names its date.
--   * space_rental_series_preview_v1 answers the same dates before that, free or taken, with their amounts.
--   * what one rental and a series both need stands in functions of its own; space_rental_book_v2 calls them and answers,
--     refuses and stores its request as before.
-- The rentals carry no series_id: that link belongs to the series a member books, and the commands on it (cancel_series)
-- are the member's own.

-- The most dates one series books. The app's bound is maxRentalSeriesDates; test/lint compares the two.
create function public.space_rental_series_max_dates()
returns int language sql immutable set search_path = public as $$ select 60 $$;

-- Refuses whoever may not rent places out here, a business that has it switched off, and a unit nobody knows.
create function public.space_rental_gate(p_workspace_id uuid, p_unit text)
returns void language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageBilling') then
    raise exception 'only someone who manages billing rents a place out' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'spaceRental')
     or not public.feature_effective(p_workspace_id, 'billingCustomers') then
    raise exception 'renting out spaces is not switched on' using errcode = 'DKK40';
  end if;
  if p_unit is not null and not public.price_unit_known(p_unit) then
    raise exception 'a price unit nobody knows' using errcode = 'DKK41', detail = 'price_unit_unknown';
  end if;
end $$;

-- Where a rental of one place ends: after its length in a unit, else at the end given. Refuses a kind of place that is not
-- rented and an end that is not after the start.
create function public.space_rental_end(p_workspace_id uuid, p_kind text, p_starts_at timestamptz, p_unit text, p_units int,
                                        p_ends_at timestamptz)
returns timestamptz language plpgsql stable security definer set search_path = public as $$
declare
  v_end timestamptz := p_ends_at;
begin
  if p_unit is not null and p_units is not null then
    v_end := public.price_unit_span_end(p_unit, p_starts_at, p_units, p_workspace_id);
  end if;
  if p_kind is null or p_kind not in ('level', 'office', 'desk', 'seat') or p_starts_at is null or v_end is null
     or v_end <= p_starts_at then
    raise exception 'one place, and an end after the start' using errcode = 'DKK41';
  end if;
  return v_end;
end $$;

-- Refuses a customer who is archived or not billed here.
create function public.space_rental_customer_check(p_workspace_id uuid, p_customer_id uuid)
returns void language plpgsql stable security definer set search_path = public as $$
begin
  if not exists (select 1 from public.billing_parties b
                  where b.workspace_id = p_workspace_id and b.member_id = p_customer_id and b.archived_at is null) then
    raise exception 'the customer is archived or not a billing customer here' using errcode = 'DKK39',
      detail = 'space_rental_customer_unknown';
  end if;
end $$;

-- Refuses a place of another business.
create function public.space_rental_place_check(p_workspace_id uuid, p_kind text, p_place_id uuid)
returns void language plpgsql stable security definer set search_path = public as $$
begin
  if not public.price_rule_place_ours(p_workspace_id, p_kind, p_place_id) then
    raise exception 'the place is not of this business' using errcode = 'DKK41';
  end if;
end $$;

-- Books one rental and answers its charge. The triggers of reservations refuse a taken place and a rented floor's lease,
-- and price it by the place's lines; a length no line prices is refused here, and nothing stays booked.
create function public.space_rental_put(p_workspace_id uuid, p_customer_id uuid, p_kind text, p_place_id uuid,
                                        p_starts_at timestamptz, p_ends_at timestamptz, p_unit text)
returns public.reservation_charges language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
  v_charge public.reservation_charges;
begin
  insert into public.reservations (workspace_id, member_id, level_id, office_id, desk_id, seat_id, starts_at, ends_at,
                                   status, rented, rental_unit)
  values (p_workspace_id, p_customer_id, case when p_kind = 'level' then p_place_id end,
          case when p_kind = 'office' then p_place_id end, case when p_kind = 'desk' then p_place_id end,
          case when p_kind = 'seat' then p_place_id end, p_starts_at, p_ends_at, 'reserved', true, p_unit)
  returning id into v_id;
  select * into v_charge from public.reservation_charges c where c.reservation_id = v_id and c.reversed_at is null;
  if v_charge.id is null then
    raise exception 'the place has no rental price for this length' using errcode = 'DKK38',
      detail = 'space_rental_no_fee';
  end if;
  return v_charge;
end $$;

-- The dates of a series: the first rental's wall times in the business's zone, every week or month until a day, that day
-- included. As in create_series, each date is counted from the first and not from the one before: a month without that day
-- has its last day instead, and the month after it has the first date's day again. A time the clocks skip is read with the
-- offset before the change, a time that happens twice is its first one. Any refusal books nothing: a date is never dropped.
create function public.space_rental_series_windows(p_workspace_id uuid, p_kind text, p_starts_at timestamptz, p_unit text,
                                                   p_units int, p_ends_at timestamptz, p_pattern text, p_until date)
returns table (on_day date, starts_at timestamptz, ends_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
declare
  v_end timestamptz := public.space_rental_end(p_workspace_id, p_kind, p_starts_at, p_unit, p_units, p_ends_at);
  v_tz text := (select w.timezone from public.workspaces w where w.id = p_workspace_id);
  v_first timestamp := p_starts_at at time zone v_tz;
  v_last timestamp := v_end at time zone v_tz;
  v_step interval;
  v_k int := 0;
  v_before timestamptz;
begin
  v_step := case p_pattern when 'weekly' then make_interval(days => 7) when 'monthly' then make_interval(months => 1) end;
  if v_step is null then
    raise exception 'a rental repeats weekly or monthly' using errcode = 'DKK41';
  end if;
  if p_until is null or p_until < v_first::date then
    raise exception 'the last day of a series is not before its first' using errcode = 'DKK41',
      detail = jsonb_build_object('reason', 'series_until_before_start')::text;
  end if;
  loop
    on_day := (v_first + v_step * v_k)::date;
    exit when on_day > p_until;
    if v_k >= public.space_rental_series_max_dates() then
      raise exception 'a series holds at most % dates', public.space_rental_series_max_dates() using errcode = 'DKK34',
        detail = jsonb_build_object('dates', public.space_rental_series_max_dates())::text;
    end if;
    if v_k = 0 then
      starts_at := p_starts_at;
      ends_at := v_end;
    else
      starts_at := (select w.instant from public.session_wall_instant(on_day, v_first::time, v_tz, 'earlier') w);
      -- a length is counted anew from each date; an end keeps its wall time and its distance in days
      ends_at := case when p_unit is not null and p_units is not null
        then public.price_unit_span_end(p_unit, starts_at, p_units, p_workspace_id)
        else (select w.instant from public.session_wall_instant(on_day + (v_last::date - v_first::date), v_last::time, v_tz,
                                                                'earlier') w) end;
    end if;
    -- a clock change can leave a date no time at all
    if ends_at is null or ends_at <= starts_at then
      raise exception 'one place, and an end after the start' using errcode = 'DKK41',
        detail = jsonb_build_object('series_date', on_day)::text;
    end if;
    -- a rental longer than the step would take its own next date
    if v_before > starts_at then
      raise exception 'a rental of a series ends before the next one starts' using errcode = 'DKK41',
        detail = jsonb_build_object('reason', 'series_dates_overlap', 'series_date', on_day)::text;
    end if;
    v_before := ends_at;
    return next;
    v_k := v_k + 1;
  end loop;
end $$;

-- Rents one place to a customer, once per request; it books and refuses as before.
-- restates 1118
create or replace function public.space_rental_book_v2(p_workspace_id uuid, p_request_id uuid, p_customer_id uuid, p_kind text, p_place_id uuid, p_starts_at timestamptz, p_unit text, p_units int, p_ends_at timestamptz)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_done jsonb;
  v_end timestamptz;
  v_charge public.reservation_charges;
begin
  perform public.space_rental_gate(p_workspace_id, p_unit);
  v_end := public.space_rental_end(p_workspace_id, p_kind, p_starts_at, p_unit, p_units, p_ends_at);
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'space_rental_book',
    md5(jsonb_build_array(p_customer_id, p_kind, p_place_id, p_starts_at, p_unit, p_units, v_end)::text));
  if v_done is not null then return v_done; end if;
  perform public.space_rental_customer_check(p_workspace_id, p_customer_id);
  perform public.space_rental_place_check(p_workspace_id, p_kind, p_place_id);
  v_charge := public.space_rental_put(p_workspace_id, p_customer_id, p_kind, p_place_id, p_starts_at, v_end, p_unit);
  return public.command_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('reservation_id', v_charge.reservation_id, 'ends_at', v_end, 'amount_cents', v_charge.amount_cents,
                       'unit', v_charge.unit, 'units', v_charge.units, 'price_line_id', v_charge.price_line_id));
end $$;

-- Rents a place to a customer every week or month until a day: every free date at that date's price, all or nothing apart
-- from the taken dates. Answers the rentals with their day and amount, their total, and the days left out as taken.
create function public.space_rental_book_series_v1(p_workspace_id uuid, p_request_id uuid, p_customer_id uuid, p_kind text,
                                                   p_place_id uuid, p_starts_at timestamptz, p_unit text, p_units int,
                                                   p_ends_at timestamptz, p_pattern text, p_until date)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_done jsonb;
  v_dates jsonb;
  v_date record;
  v_charge public.reservation_charges;
  v_booked jsonb := '[]'::jsonb;
  v_taken jsonb := '[]'::jsonb;
  v_total bigint := 0;
  v_state text;
  v_words text;
  v_detail text;
  v_hint text;
begin
  perform public.space_rental_gate(p_workspace_id, p_unit);
  select jsonb_agg(to_jsonb(w) order by w.starts_at) into v_dates
    from public.space_rental_series_windows(p_workspace_id, p_kind, p_starts_at, p_unit, p_units, p_ends_at, p_pattern,
                                            p_until) w;
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'space_rental_book',
    md5(jsonb_build_array('series', p_customer_id, p_kind, p_place_id, p_starts_at, p_unit, p_units, p_ends_at, p_pattern,
                          p_until)::text));
  if v_done is not null then return v_done; end if;
  perform public.space_rental_customer_check(p_workspace_id, p_customer_id);
  perform public.space_rental_place_check(p_workspace_id, p_kind, p_place_id);
  for v_date in select w.* from jsonb_to_recordset(v_dates) as w(on_day date, starts_at timestamptz, ends_at timestamptz)
                 order by w.starts_at loop
    begin
      v_charge := public.space_rental_put(p_workspace_id, p_customer_id, p_kind, p_place_id, v_date.starts_at,
                                          v_date.ends_at, p_unit);
      v_booked := v_booked || jsonb_build_object('reservation_id', v_charge.reservation_id, 'day', v_date.on_day,
        'starts_at', v_date.starts_at, 'ends_at', v_date.ends_at, 'amount_cents', v_charge.amount_cents);
      v_total := v_total + v_charge.amount_cents;
    exception
      -- a booking holds the place then, or a class or a practitioner's reservation does (reservation_shared_room_guard)
      when exclusion_violation or sqlstate 'DKK37' then
        v_taken := v_taken || to_jsonb(v_date.on_day);
      when others then
        -- the refusal keeps its code and its words, and says which date it is about
        get stacked diagnostics v_state = returned_sqlstate, v_words = message_text, v_detail = pg_exception_detail,
                                v_hint = pg_exception_hint;
        raise exception '%', v_words using errcode = v_state, hint = coalesce(v_hint, ''),
          detail = (case when v_detail like '{%' then v_detail::jsonb
                         else jsonb_strip_nulls(jsonb_build_object('reason', nullif(v_detail, ''))) end
                    || jsonb_build_object('series_date', v_date.on_day))::text;
    end;
  end loop;
  if v_booked = '[]'::jsonb then
    raise exception 'the place is taken on every date of the series' using errcode = '23P01',
      detail = jsonb_build_object('reason', 'series_all_taken')::text;
  end if;
  return public.command_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('reservations', v_booked, 'taken', v_taken, 'amount_cents', v_total));
end $$;

-- Whether a place is held during a time, and nothing about by whom or what for. It asks what the guards of a booking ask: a
-- live booking of the place, of one it is in, or of one in it (its own constraints and reservation_hierarchy_guard); and a
-- class that occupies a room on such a place, or a practitioner's reservation or a block of that room, requested ones
-- included, each with its time kept free (reservation_shared_room_guard).
create function public.space_rental_place_held(p_workspace_id uuid, p_kind text, p_place_id uuid, p_span tstzrange)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.reservations r
     where r.workspace_id = p_workspace_id and r.status in ('reserved', 'checked_in')
       and tstzrange(r.starts_at, r.ends_at) && p_span
       and public.places_meet(p_kind, p_place_id,
             case when r.seat_id is not null then 'seat' when r.desk_id is not null then 'desk'
                  when r.office_id is not null then 'office' else 'level' end,
             coalesce(r.seat_id, r.desk_id, r.office_id, r.level_id)))
  or exists (
    select 1 from public.sessions s join public.session_rooms rm on rm.id = s.room_id
     where s.workspace_id = p_workspace_id and public.session_state_occupies(s.state) and rm.place_id is not null
       and s.occupied && p_span and public.places_meet(p_kind, p_place_id, rm.place_kind, rm.place_id))
  or exists (
    select 1 from public.session_room_reservations x
      join public.session_rooms rm on rm.workspace_id = x.workspace_id and rm.id = x.room_id
     where x.workspace_id = p_workspace_id and x.state in ('requested', 'reserved') and rm.place_id is not null
       and x.occupied && p_span and public.places_meet(p_kind, p_place_id, rm.place_kind, rm.place_id))
$$;

-- The dates space_rental_book_series_v1 would book, for whoever may book them: of each its day, its time, whether the place
-- is taken then, and for a free one the amount with the VAT inside it. No price for the length is no amount. A taken date
-- says nothing else: neither who holds the place nor what for.
create function public.space_rental_series_preview_v1(p_workspace_id uuid, p_kind text, p_place_id uuid, p_starts_at timestamptz,
                                                      p_unit text, p_units int, p_ends_at timestamptz, p_pattern text,
                                                      p_until date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_vat boolean;
  v_dates jsonb;
begin
  perform public.space_rental_gate(p_workspace_id, p_unit);
  perform public.space_rental_place_check(p_workspace_id, p_kind, p_place_id);
  v_vat := public.workspace_charges_vat(p_workspace_id);
  select jsonb_agg(jsonb_build_object('day', w.on_day, 'starts_at', w.starts_at, 'ends_at', w.ends_at, 'taken', t.taken,
           'amount_minor', case when not t.taken then
             (public.price_rule_quote(p_workspace_id, p_kind, p_place_id, w.starts_at, w.ends_at, p_unit) ->> 'amount_minor')::bigint end,
           'vat_percent', case when v_vat then coalesce(public.workspace_default_vat_percent(p_workspace_id, w.on_day), 0)
                               else 0 end) order by w.starts_at)
    into v_dates
    from public.space_rental_series_windows(p_workspace_id, p_kind, p_starts_at, p_unit, p_units, p_ends_at, p_pattern,
                                            p_until) w
    cross join lateral (select public.space_rental_place_held(p_workspace_id, p_kind, p_place_id,
                                                              tstzrange(w.starts_at, w.ends_at)) as taken) t;
  return jsonb_build_object('dates', v_dates);
end $$;

revoke execute on function public.space_rental_series_max_dates() from public, anon, authenticated;
revoke execute on function public.space_rental_gate(uuid, text) from public, anon, authenticated;
revoke execute on function public.space_rental_end(uuid, text, timestamptz, text, int, timestamptz) from public, anon, authenticated;
revoke execute on function public.space_rental_customer_check(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.space_rental_place_check(uuid, text, uuid) from public, anon, authenticated;
revoke execute on function public.space_rental_put(uuid, uuid, text, uuid, timestamptz, timestamptz, text)
  from public, anon, authenticated;
revoke execute on function public.space_rental_series_windows(uuid, text, timestamptz, text, int, timestamptz, text, date)
  from public, anon, authenticated;
revoke execute on function public.space_rental_place_held(uuid, text, uuid, tstzrange) from public, anon, authenticated;
revoke execute on function public.space_rental_book_v2(uuid, uuid, uuid, text, uuid, timestamptz, text, int, timestamptz)
  from public, anon;
revoke execute on function public.space_rental_book_series_v1(uuid, uuid, uuid, text, uuid, timestamptz, text, int, timestamptz, text, date)
  from public, anon;
grant execute on function public.space_rental_book_series_v1(uuid, uuid, uuid, text, uuid, timestamptz, text, int, timestamptz, text, date)
  to authenticated;
revoke execute on function public.space_rental_series_preview_v1(uuid, text, uuid, timestamptz, text, int, timestamptz, text, date)
  from public, anon;
grant execute on function public.space_rental_series_preview_v1(uuid, text, uuid, timestamptz, text, int, timestamptz, text, date)
  to authenticated;

select public.set_deskilo_schema_version(1308);
