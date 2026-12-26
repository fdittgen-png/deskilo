-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A booked class moved to another date of the same class. What paid for it pays for the new date, the first person
-- waiting for the old one gets the place, and the same request sent again moves nothing twice. Refused, and then nothing
-- has changed: a date that is full, a day nothing pays for, another class, a class the person is in already, a place that
-- waits, a place with its own invoice, after the free cancellation (the desk may still), somebody else's place. Rolled back.
begin;
select plan(28);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001340' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- the field [k] of an answer, or the refusal's code and reason
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k
              when p like 'ERR % {%' then split_part(p, ' ', 2) || ' ' || (substr(p, position('{' in p))::jsonb ->> 'reason')
              else p end
$f$;
-- the class of the entry [p_entry] on its date [p_week]; the first is in three days
create function pg_temp.s(p_entry int, p_week int) returns uuid language sql stable as $f$
  select id from public.sessions where entry_id = pg_temp.u(p_entry)
     and recurrence_date = public.workspace_today(pg_temp.u(101)) + 3 + 7 * p_week
$f$;
create function pg_temp.mine(n int, p_session uuid) returns uuid language sql stable as $f$
  select id from public.session_bookings where session_id = p_session and member_id = pg_temp.u(200 + n) and state <> 'cancelled'
$f$;
create function pg_temp.book(n int, p_req int, p_session uuid) returns text language sql as $f$
  select pg_temp.f(pg_temp.run_as(n, format('select public.book_session_once(%L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_session, pg_temp.u(200 + n))), 'state')
$f$;
-- person [n] moves the place of person [p_of] in one class to another; the answer's field [k]
create function pg_temp.move(n int, p_req int, p_of int, p_from uuid, p_to uuid, k text default 'state') returns text language sql as $f$
  select pg_temp.f(pg_temp.run_as(n, format('select public.session_move_booking_v1(%L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.mine(p_of, p_from), p_to)), k)
$f$;
-- every place of person [n]: the class, its date and how it stands
create function pg_temp.stands(n int) returns text language sql stable as $f$
  select string_agg(v.name || ' ' || (s.recurrence_date - public.workspace_today(pg_temp.u(101)) - 3) / 7 || ' ' || b.state, ', '
                    order by v.name, s.starts_at, b.state)
    from public.session_bookings b join public.sessions s on s.id = b.session_id join public.services v on v.id = s.service_id
   where b.member_id = pg_temp.u(200 + n)
$f$;
create function pg_temp.left_on(n int) returns int language sql stable as $f$
  select sessions_left from public.session_entitlements where member_id = pg_temp.u(200 + n) and unit = 'session'
$f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'moved1340-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Moved Place', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionPasses": true, "invoiceCreditNotes": true, "standaloneInvoicing": true}', '{"member": ["makeReservations"]}');
-- 201 the owner; 202 Camille with a pass of ten; 203 Lena, 204 Theo, 205 Nora and 206 Sami with nothing
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 1, 'active', '2026-01-01' from generate_series(1, 6) n;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery, session_opens_days) values
  (pg_temp.u(301), pg_temp.u(101), 'Yin', 2000, 60, 'class', 12, 'on_site', 40),
  (pg_temp.u(302), pg_temp.u(101), 'Open', 0, 60, 'class', 12, 'on_site', 40);
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(501), pg_temp.u(101), 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(501), pg_temp.u(s) from unnest(array[301, 302]) s;
-- Yin costs a class of a pass and has twelve places; Open is free and has one
insert into public.session_timetable_entries (id, workspace_id, service_id, practitioner_id, room_id, weekday, starts_local,
  duration_minutes, capacity, valid_from)
select pg_temp.u(e), pg_temp.u(101), pg_temp.u(svc), pg_temp.u(501), pg_temp.u(401), extract(isodow from d.day)::int, t::time, 60,
       places, d.day
  from (values (701, 301, '10:00', 12), (702, 302, '14:00', 1)) v(e, svc, t, places),
       (select public.workspace_today(pg_temp.u(101)) + 3 as day) d;
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, category_ids, price_minor,
                                                 currency)
values (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Ten classes', 10, 180, '{}', 16000, 'EUR');
insert into public.session_entitlements (id, workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                         state, source_kind, granted_by_member_id, grant_reason)
select pg_temp.u(952), pg_temp.u(101), pg_temp.u(202), p.id,
       jsonb_build_object('kind', p.kind, 'name', p.name, 'sessions', p.sessions, 'quota_period', null, 'quota', null,
                          'validity_days', p.validity_days, 'category_ids', '[]'::jsonb),
       10, public.workspace_today(pg_temp.u(101)) - 1, public.workspace_today(pg_temp.u(101)) + 12, 'active', 'grant',
       pg_temp.u(201), 'welcome'
  from public.session_entitlement_products p where p.id = pg_temp.u(901);
do $$ begin
  perform public.session_generate(pg_temp.u(e), public.workspace_today(pg_temp.u(101)) + 30) from unnest(array[701, 702]) e;
end $$;

-- ── what paid for the one pays for the other ──
select is(pg_temp.book(2, 1001, pg_temp.s(701, 0)), 'booked', 'Camille books Yin');
select is(pg_temp.left_on(2), 9, 'one class of her pass is used');
select is(pg_temp.move(2, 1002, 2, pg_temp.s(701, 0), pg_temp.s(701, 1)), 'booked', 'and moves it to the week after');
select is(pg_temp.stands(2), 'Yin 0 cancelled, Yin 1 booked', 'she has one place, on the other date');
select is(pg_temp.left_on(2), 9, 'her pass has paid for one class still');
select is((select u.period_date - public.workspace_today(pg_temp.u(101)) from public.session_entitlement_uses u
            where u.booking_id = pg_temp.mine(2, pg_temp.s(701, 1)) and u.state = 'used'), 10, 'of the day it is given now');
select is((select b.cancelled_late || ' ' || b.cancelled_side from public.session_bookings b
            where b.session_id = pg_temp.s(701, 0) and b.member_id = pg_temp.u(202)), 'false person', 'nothing was late');
select is(pg_temp.f(pg_temp.run_as(2, format('select public.session_move_booking_v1(%L, %L, %L, %L)::text', pg_temp.u(101),
            pg_temp.u(1002), (select id from public.session_bookings where session_id = pg_temp.s(701, 0)), pg_temp.s(701, 1))),
            'replayed'), 'true', 'the same request sent again answers what it did');
select is(pg_temp.stands(2), 'Yin 0 cancelled, Yin 1 booked', 'and moves nothing twice');

-- ── refused, and nothing changed ──
select is(pg_temp.move(2, 1003, 2, pg_temp.s(701, 1), pg_temp.s(701, 2)), 'DKO03 nothing_to_take', 'her pass ends before the third week');
select is(pg_temp.stands(2) || ' ' || pg_temp.left_on(2), 'Yin 0 cancelled, Yin 1 booked 9', 'her place and her pass are as they were');
select is(pg_temp.move(2, 1004, 2, pg_temp.s(701, 1), pg_temp.s(702, 1)), 'DKO08 other_class', 'to another class nothing is moved');
select is(pg_temp.move(3, 1005, 2, pg_temp.s(701, 1), pg_temp.s(701, 0)), 'DKO09 unknown', 'nor by somebody else');
select is(pg_temp.move(7, 1006, 2, pg_temp.s(701, 1), pg_temp.s(701, 0)), 'DKO08 not_allowed',
  'who does not belong to the business is told so, whatever place they name');

-- ── a class with one place ──
select is(pg_temp.book(3, 1010, pg_temp.s(702, 0)), 'booked', 'Lena has the one place of Open');
select is(pg_temp.book(4, 1011, pg_temp.s(702, 0)), 'waiting', 'Theo waits for it');
select is(pg_temp.book(5, 1012, pg_temp.s(702, 1)), 'booked', 'Nora has the place of the next date');
select is(pg_temp.move(3, 1013, 3, pg_temp.s(702, 0), pg_temp.s(702, 1)), 'DKO08 full', 'there Lena finds no place, and is not made to wait');
select is(pg_temp.stands(3) || ', ' || pg_temp.stands(4), 'Open 0 booked, Open 0 waiting', 'she keeps hers, and Theo waits on');
select is(pg_temp.move(4, 1014, 4, pg_temp.s(702, 0), pg_temp.s(702, 2)), 'DKO08 not_movable', 'who waits has no place to move');
select is(pg_temp.move(3, 1015, 3, pg_temp.s(702, 0), pg_temp.s(702, 2)), 'booked', 'Lena moves to a date with a place');
select is(pg_temp.stands(4), 'Open 0 booked', 'and Theo, who waited, has hers');

-- ── the end of the free cancellation ──
update public.session_bookings set cancel_deadline = now() - interval '1 hour' where id = pg_temp.mine(3, pg_temp.s(702, 2));
select is(pg_temp.move(3, 1020, 3, pg_temp.s(702, 2), pg_temp.s(702, 3)), 'DKO08 too_late', 'too late for Lena');
select is(pg_temp.move(1, 1021, 3, pg_temp.s(702, 2), pg_temp.s(702, 3)), 'booked', 'the desk still moves her');

-- ── what the desk left open, and what has an invoice ──
insert into public.session_bookings (id, workspace_id, session_id, member_id, state)
values (pg_temp.u(806), pg_temp.u(101), pg_temp.s(701, 0), pg_temp.u(206), 'booked');
select is(pg_temp.move(6, 1030, 6, pg_temp.s(701, 0), pg_temp.s(701, 1)), 'booked', 'Sami''s open place moves, and stays open');
update public.session_bookings set paid_kind = 'invoice', paid_ref = pg_temp.u(999) where id = pg_temp.mine(6, pg_temp.s(701, 1));
select is(pg_temp.move(6, 1031, 6, pg_temp.s(701, 1), pg_temp.s(701, 2)), 'DKO08 place_invoiced', 'with its own invoice he asks the desk');

-- ── who may ──
update public.workspaces set feature_flags = feature_flags || '{"sessions": false}' where id = pg_temp.u(101);
select is(pg_temp.move(2, 1040, 2, pg_temp.s(701, 1), pg_temp.s(701, 0)), 'ERR DKN01', 'without the classes there is nothing to move');
select ok(not has_function_privilege('anon', 'public.session_move_booking_v1(uuid,uuid,uuid,uuid)', 'execute'), 'nobody without an account');

select * from finish();
rollback;
