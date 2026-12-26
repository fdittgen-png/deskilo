-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (no signature an app calls changes. An app of the last release goes on offering the billing customers alone, and books a
--  member the same way when it is given one.)
--
-- A place is rented out to whomever the business has on record, with that one record.
--
--   * space_rental_customer_check takes whom an invoice takes: a member, a paused one, a client made at the desk, a billing
--     customer. An archived customer, a kiosk and a record of another business are refused as before (DKK39). Every way to
--     rent asks it: one place, a series, a whole site, and the call of an app of the last release.
--   * Renting out no longer needs customers for invoices to be switched on. Without it a billing customer is refused, as
--     before, and a member is not.
--   * The rent of a rental may be on an invoice of its own whoever rents. What is on none is on the member's month, as every
--     charge is; 1315 keeps the two apart.
--   * A rental is no use of a member's plan: it takes no half day, no pass and no open booking, for it is paid by itself.
--   * The person who rents does not change its times, cancel it or make it a repeat: what was agreed is changed and ended by
--     the business (DKK46). They may ask for it to be deleted, and the business decides.
--   * Coming before the rent begins changes no rent. A rental is not where the person sits: it keeps nobody from checking in
--     to a seat of their own, nor the seat from the rental.
--   * What is still to be invoiced names a member as it names a customer.
--   * The list of the person's own bookings says which of them is rented (one key more in a row).

-- The definition p_def with the one place that matches p_pattern written as p_new; null unless there is exactly one.
create or replace function pg_temp.place_replace(p_def text, p_pattern text, p_new text)
returns text language plpgsql as $f$
begin
  if (select count(*) from regexp_matches(p_def, p_pattern, 'gi')) is distinct from 1 then return null; end if;
  return regexp_replace(p_def, p_pattern, p_new, 'i');
end;
$f$;
revoke execute on function pg_temp.place_replace(text, text, text) from public, anon;

-- ── who may rent ────────────────────────────────────────────────────────────────────────────────────────────────────

-- Refuses whoever may not rent places out here, a business that has it switched off, and a unit nobody knows.
-- restates 1309
create or replace function public.space_rental_gate(p_workspace_id uuid, p_unit text)
returns void language plpgsql stable security definer set search_path = public as $fn$
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageBilling') then
    raise exception 'only someone who manages billing rents a place out' using errcode = 'DKN01';
  end if;
  -- a rent is money: with the pages of money switched off nobody would see it or invoice it
  if not public.feature_effective(p_workspace_id, 'spaceRental') or not public.feature_effective(p_workspace_id, 'moneyTab') then
    raise exception 'renting out spaces is not switched on' using errcode = 'DKK40';
  end if;
  if p_unit is not null and not public.price_unit_known(p_unit) then
    raise exception 'a price unit nobody knows' using errcode = 'DKK41', detail = 'price_unit_unknown';
  end if;
end $fn$;
revoke execute on function public.space_rental_gate(uuid, text) from public, anon, authenticated;

-- Refuses a customer no invoice is written to: archived, a kiosk, of another business. It asks the question the hire of a
-- class room asks, so that the two cannot differ. A billing customer also needs the function that keeps them.
-- restates 1309
create or replace function public.space_rental_customer_check(p_workspace_id uuid, p_customer_id uuid)
returns void language plpgsql stable security definer set search_path = public as $fn$
begin
  if public.session_room_hire_customer_ok(p_workspace_id, p_customer_id) is not true then
    raise exception 'the customer is archived or not on record here' using errcode = 'DKK39',
      detail = 'space_rental_customer_unknown';
  end if;
  if not public.feature_effective(p_workspace_id, 'billingCustomers')
     and exists (select 1 from public.members m where m.id = p_customer_id and m.status = 'customer') then
    raise exception 'customers for invoices are not switched on' using errcode = 'DKK40';
  end if;
end $fn$;
revoke execute on function public.space_rental_customer_check(uuid, uuid) from public, anon, authenticated;

-- the call of an app of the last release asks the same two, and no longer with lines of its own
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.space_rental_book_v1(uuid, uuid, uuid, uuid, uuid, timestamptz, timestamptz)'::regprocedure),
    $p$if\s+auth\.uid\(\)\s+is\s+null[^;]*;\s*end\s+if\s*;\s*if\s+not\s+public\.feature_effective\([^;]*;\s*end\s+if\s*;$p$,
    $n$perform public.space_rental_gate(p_workspace_id, null);$n$);
  v_def := pg_temp.place_replace(v_def,
    $p$if\s+not\s+exists\s*\(\s*select\s+1\s+from\s+public\.billing_parties[^;]*;\s*end\s+if\s*;$p$,
    $n$perform public.space_rental_customer_check(p_workspace_id, p_customer_id);$n$);
  if v_def is null then
    raise exception '1408: a space_rental_book_v1 place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- a whole site: the floors ask who the customer is
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.site_rental_book_v1(uuid, uuid, uuid, uuid, timestamptz, timestamptz, jsonb)'::regprocedure),
    $p$if\s+not\s+public\.feature_effective\(p_workspace_id,\s*'billingCustomers'\)\s+or\s+not$p$, $n$if not$n$);
  if v_def is null then
    raise exception '1408: the site_rental_book_v1 place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- ── the rent on an invoice ──────────────────────────────────────────────────────────────────────────────────────────

-- Whether the charge [p_charge] is invoiced by itself: that of a place rented out is, whoever rents, and that of a customer;
-- and that of a member whose month was invoiced without it, while it was on an invoice voided since. No month would take
-- that one any more.
-- restates 1315
create or replace function public.reservation_charge_by_itself(p_charge public.reservation_charges)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.reservations r where r.id = p_charge.reservation_id and r.rented)
      or exists (select 1 from public.members m where m.id = p_charge.member_id and m.status = 'customer')
      or exists (select 1 from public.invoices i
                  where i.workspace_id = p_charge.workspace_id and i.member_id = p_charge.member_id and i.period = p_charge.period
                    and i.kind in ('full', 'usage') and i.credit_of_invoice_id is null and i.voided_at is null
                    and not i.lines @> jsonb_build_array(jsonb_build_object('reservation_charge_id', p_charge.id))
                    and public.reservation_charge_had_own_invoice(p_charge));
$fn$;
revoke execute on function public.reservation_charge_by_itself(public.reservation_charges) from public, anon, authenticated;

-- a member has no billing record: their name is the one they are booked under
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.rental_charges_open_v1(uuid, uuid)'::regprocedure),
    $p$public\.billing_party_display_name\(c\.member_id\)$p$,
    $n$coalesce(nullif(public.billing_party_display_name(c.member_id), ''),
                                  (select public.session_person_name(m) from public.members m where m.id = c.member_id))$n$);
  if v_def is null then
    raise exception '1408: the rental_charges_open_v1 place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- ── a rental is no use of the plan ──────────────────────────────────────────────────────────────────────────────────

-- Whether a booking counts as use of the member's plan. A place rented out never does, and gives no free evening beside it:
-- its rent is a charge of its own, and counted here the same hours would be paid twice.
-- restates 0118
create or replace function public.reservation_counts_for_usage(r public.reservations, rules jsonb, tz text)
returns boolean language plpgsql stable security definer set search_path = public as $fn$
declare
  v_mode text;
  ws_start int; ws_bound int; ws_end int;
  local_start timestamp; local_end timestamp;
  d date;
begin
  if r.rented then return false; end if;
  v_mode := coalesce(rules->>'outside_hours_mode', 'charged');
  ws_start := coalesce((rules->>'work_start_minutes')::int, 480);
  ws_bound := coalesce((rules->>'half_boundary_minutes')::int, 720);
  ws_end := coalesce((rules->>'work_end_minutes')::int, 1020);
  if not (ws_start >= 0 and ws_start < ws_bound
          and ws_bound < ws_end and ws_end <= 1440) then
    ws_start := 480; ws_bound := 720; ws_end := 1020;
  end if;
  local_start := r.starts_at at time zone tz;
  local_end := r.ends_at at time zone tz;
  if not public.window_outside_working_hours(
           local_start, local_end, ws_start, ws_end) then
    return true; -- regular booking: always counts
  end if;
  if v_mode = 'free' then
    return false; -- pure presence info, never counted
  end if;
  -- 'charged' (and any unknown value, like the absent default): the
  -- outside-only booking rides free only next to a regular reservation
  -- of the same member on the same workspace-local day.
  d := local_start::date;
  return not exists (
    select 1 from public.reservations r2
    where r2.member_id = r.member_id
      and r2.id is distinct from r.id
      and not r2.rented
      and r2.status in ('reserved','checked_in','completed')
      and (r2.starts_at at time zone tz)
            < d::timestamp + make_interval(mins => ws_end)
      and (r2.ends_at at time zone tz)
            > d::timestamp + make_interval(mins => ws_start)
  );
end;
$fn$;
revoke execute on function public.reservation_counts_for_usage(public.reservations, jsonb, text) from public, anon;

-- The most open bookings a member may have at a time. A place rented out to them is none of their bookings.
-- restates 0044, with the code of 0739
create or replace function public.enforce_reservation_limit()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_limit int;
  v_active int;
begin
  if new.rented then return new; end if;
  select max_active_reservations into v_limit
    from public.members where id = new.member_id;
  if v_limit is null then return new; end if;
  select count(*) into v_active from public.reservations r
    where r.member_id = new.member_id and not r.rented
      and r.status in ('reserved', 'checked_in')
      and r.ends_at > now();
  if v_active > v_limit then
    -- the client pins the substring 'reservation limit'
    raise exception 'reservation limit reached — at most % open reservations',
      v_limit using errcode = 'DKK03';
  end if;
  return new;
end;
$fn$;
revoke execute on function public.enforce_reservation_limit() from public, anon;

-- a rental keeps its times for the person who rents too, not only for the desk
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.update_reservation(uuid, timestamptz, timestamptz)'::regprocedure),
    $p$if\s+v_desk\s+is\s+not\s+null\s+and\s+v_res\.rented\s+then$p$, $n$if v_res.rented then$n$);
  if v_def is null then
    raise exception '1408: the update_reservation place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- ── a rental is changed and ended by the business ───────────────────────────────────────────────────────────────────
-- (what is put before a place stands on one line with it: a line that begins with a backslash is a command to psql)

-- Whether the booking [p_reservation] is a place rented out that the caller may not end: they hold neither the bookings nor
-- the billing of the business. Asked by the commands a person gives, and by no trigger: leaving the business, erasing a
-- membership, a removed place and the night go on with a rental standing.
create or replace function public.rental_kept_from_caller(p_reservation public.reservations)
returns boolean language sql stable security definer set search_path = public as $fn$
  select p_reservation.rented
     and not public.has_permission(p_reservation.workspace_id, 'manageReservations')
     and not public.has_permission(p_reservation.workspace_id, 'manageBilling');
$fn$;
revoke execute on function public.rental_kept_from_caller(public.reservations) from public, anon, authenticated;

-- Refuses what only the business does with a place rented out.
create or replace function public.rental_kept_refuse()
returns void language plpgsql stable security definer set search_path = public as $fn$
begin
  raise exception 'a rented booking is changed by the business' using errcode = 'DKK46',
    detail = '{"reason": "business_changes"}';
end
$fn$;
revoke execute on function public.rental_kept_refuse() from public, anon, authenticated;

-- one booking
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.cancel_reservation(uuid)'::regprocedure),
    $p$if\s+v_res\.status\s+not\s+in\s*\(\s*'reserved'\s*,\s*'checked_in'\s*\)\s*then$p$,
    $n$if public.rental_kept_from_caller(v_res) then perform public.rental_kept_refuse(); end if; \&$n$);
  if v_def is null then
    raise exception '1408: the cancel_reservation place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- a series: the rented days stand
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.cancel_series(uuid, timestamptz)'::regprocedure),
    $p$and\s+r\.status\s*=\s*'reserved'$p$,
    $n$\&
      and not public.rental_kept_from_caller(r)$n$);
  if v_def is null then
    raise exception '1408: the cancel_series place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- and where nothing else was left, that is what is said
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.cancel_series(uuid, timestamptz)'::regprocedure),
    $p$if\s+v_count\s*=\s*0\s+then$p$,
    $n$if v_count = 0 and exists (
       select 1 from public.reservations r join public.members m on m.id = r.member_id
        where r.series_id = p_series_id and m.user_id = auth.uid() and r.status = 'reserved' and r.rented
          and (p_from is null or r.starts_at >= p_from)) then
    perform public.rental_kept_refuse();
  end if; \&$n$);
  if v_def is null then
    raise exception '1408: the cancel_series place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- a repeat books the seat again without the rent, so a rental becomes none, whoever asks
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.convert_to_series(uuid, text, timestamptz, timestamptz, timestamptz)'::regprocedure),
    $p$if\s+v_res\.status\s*<>\s*'reserved'\s*then$p$,
    $n$if v_res.rented then perform public.rental_kept_refuse(); end if; \&$n$);
  if v_def is null then
    raise exception '1408: the convert_to_series place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- somebody who came before the rent begins: earlier times would raise the rent, and be refused where it is on an invoice
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.complete_check_out(uuid)'::regprocedure),
    $p$v_start\s*:=\s*(least\([^;]*\))\s*;$p$,
    $n$v_start := case when v_res.rented then v_res.starts_at else \1 end;$n$);
  if v_def is null then
    raise exception '1408: the complete_check_out place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- a record of use written before today does not shorten a rental
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.apply_usage_correction(uuid, uuid)'::regprocedure),
    $p$and\s+ends_at\s*>\s*v_rec\.checked_out_at$p$,
    $n$\&
       and not rented$n$);
  if v_def is null then
    raise exception '1408: the apply_usage_correction place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- the renter asks for it; an answer nobody gave is no answer of the business
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.request_reservation_deletion(uuid, text)'::regprocedure),
    $p$update\s+public\.events\s+set\s+status\s*=\s*'expired'$p$,
    $n$v_auto := v_auto and not public.rental_kept_from_caller(v_res); \&$n$);
  if v_def is null then
    raise exception '1408: the request_reservation_deletion place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- A check-in asks whether the person is somewhere else. A place rented out says nothing about where they sit: it neither
-- counts there nor is it held back by a seat of their own, as with the bookings of one period (enforce_one_place). The kiosk
-- asks it twice, for a floor and for a seat.
do $patch$
declare
  v_def text;
  v_place record;
begin
  for v_place in
    select * from (values
      ('public.check_in_reservation(uuid)'::regprocedure, $p$r\.status\s*=\s*'checked_in'\s+and\s+r\.ends_at\s*>\s*now\(\)$p$, 'r', 1),
      ('public.kiosk_act(uuid, text, text, uuid, timestamptz, timestamptz, uuid)'::regprocedure,
       $p$r2\.status\s*=\s*'checked_in'\s+and\s+r2\.ends_at\s*>\s*now\(\)$p$, 'r2', 2)) x (fn, pattern, alias, times)
  loop
    v_def := pg_get_functiondef(v_place.fn);
    if (select count(*) from regexp_matches(v_def, v_place.pattern, 'gi')) is distinct from v_place.times then
      raise exception '1408: the check-in elsewhere is not found as often as expected in %', v_place.fn using errcode = 'P0001';
    end if;
    execute regexp_replace(v_def, v_place.pattern, format('\& and not %s.rented and not v_res.rented', v_place.alias), 'gi');
  end loop;
end
$patch$;

-- The person's own bookings, as their page under Me lists them: each row says whether the place is rented out to them, so that
-- the page offers no cancelling of it. The list is read the earliest first and the latest first, so it stands there twice.
-- Nothing else differs; an app of the last release does not read the new key.
do $patch$
declare
  v_def text := pg_get_functiondef('public.my_reservations_page_v1(timestamptz, timestamptz, uuid, text, timestamptz, uuid)'::regprocedure);
  v_pattern constant text := $p$r\.checked_in_at,\s*r\.checked_out_at(?=\s+from\s+public\.reservations\s+r\M)$p$;
begin
  if (select count(*) from regexp_matches(v_def, v_pattern, 'gi')) is distinct from 2 then
    raise exception '1408: the rows of my_reservations_page_v1 are not found exactly twice' using errcode = 'P0001';
  end if;
  execute regexp_replace(v_def, v_pattern, '\&, r.rented', 'gi');
end
$patch$;

-- An assistant cancels a booking of the person who asks.
-- restates 1328
create or replace function public.mcp_op_cancel_reservation(c public.mcp_call_context, p_args jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v uuid;
  v_refusal jsonb;
  v_args jsonb := p_args;
  v_invoice text;
  v_told text;
begin
  -- a place rented out: told before the person is asked about its invoice, which they could not act on
  perform public.rental_kept_refuse() from public.reservations r
    where r.id = public.mcp_uuid_arg(p_args, 'reservation_id') and r.workspace_id = c.workspace_id
      and r.member_id = c.member_id and r.status in ('reserved', 'checked_in') and public.rental_kept_from_caller(r);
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
$fn$;
revoke execute on function public.mcp_op_cancel_reservation(public.mcp_call_context, jsonb) from public, anon, authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1408);
