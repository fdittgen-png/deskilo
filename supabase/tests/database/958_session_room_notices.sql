-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The business reserves or moves a room for a practitioner, and the practitioner is told (session_room_notice): one notice
-- per reservation made for them and per move, never for what they or an assistant acting for them do, for a room blocked
-- for nobody, for a practitioner without an account, or while the notices are off. Just before the send the job judges
-- again: cancelled, or moved again before it was sent, the notice of the time it left is dropped and only the last one goes
-- out. The account entry leads to the reservation and says the room, as it is called by then, and the time; it is read by
-- the person told alone. No price is in the notice, in its delivery or in the entry: the practitioner reads it from the
-- reservation, and with it what cancelling now would cost them, which is what the cancelling then charges. Another business's
-- people are told nothing. The notices about sessions keep their judge. Rolled back.
begin;
select plan(33);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009581' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text, p_client text default null) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')
    || case when p_client is null then '{}'::jsonb else jsonb_build_object('client_id', p_client) end)::text, true);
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
-- wall time [p_time] of the business, [p_day] days from today
create function pg_temp.at(p_day int, p_time text) returns timestamptz language sql stable as $f$
  select ((now() at time zone 'Europe/Paris')::date + p_day + p_time::time) at time zone 'Europe/Paris'
$f$;
-- person [p_user] reserves room [p_room] for [p_practitioner]: the state of the reservation, or the refusal
create function pg_temp.reserve(p_user int, p_req int, p_room int, p_purpose text, p_day int, p_from text, p_to text,
                                p_practitioner int default null, p_ws int default 101)
returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(p_user, format('select public.reserve_session_room_once(%L, %L, %L, %L, %L, %L, %L, null)::text',
    pg_temp.u(p_ws), pg_temp.u(p_req), pg_temp.u(p_room), p_purpose, pg_temp.at(p_day, p_from), pg_temp.at(p_day, p_to),
    pg_temp.u(p_practitioner)));
  return case when v like '{%' then v::jsonb ->> 'state' else v end;
end $f$;
-- the reservation the request [p_req] made
create function pg_temp.rid(p_req int) returns uuid language sql as $f$
  select (outcome ->> 'reservation_id')::uuid from public.session_requests where request_id = pg_temp.u(p_req)
$f$;
create function pg_temp.move(p_user int, p_req int, p_of int, p_day int, p_from text, p_to text, p_room int default 401)
returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(p_user, format('select public.move_session_room_reservation_v1(%L, %L, %L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.rid(p_of), pg_temp.at(p_day, p_from), pg_temp.at(p_day, p_to), pg_temp.u(p_room)));
  return case when v like '{%' then v::jsonb ->> 'state' else v end;
end $f$;
create function pg_temp.cancel(p_user int, p_req int, p_of int) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(p_user, format('select public.cancel_session_room_reservation_v1(%L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.rid(p_of)));
  return case when v like '{%' then v::jsonb ->> 'state' else v end;
end $f$;
-- the notices of the reservation of [p_req], in the order they were written: whom, which, and what became of it
create function pg_temp.told(p_req int) returns text language sql as $f$
  select coalesce(string_agg(right(n.member_id::text, 3) || ' ' || replace(n.kind, 'session_room_', '') || ' ' || n.state
                             || coalesce(':' || n.dropped_reason, ''), ', ' order by n.revision), 'none')
    from public.session_notices n where n.room_reservation_id = pg_temp.rid(p_req)
$f$;
create function pg_temp.sends() returns text language sql as $f$
  select (public.session_notices_dispatch() - 'answered' - 'retried' - 'reminders_queued')::text
$f$;
grant execute on all functions in schema pg_temp to authenticated;

do $setup$
begin
  -- no push configured on this installation: the account entry is what is checked here
  delete from public.push_config;
end
$setup$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'room9581-' || n || '@example.test',
       '', now(), now(), now() from unnest(array[1, 2, 4, 9]) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags, role_permissions)
select pg_temp.u(ws), 'Studio ' || ws, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(owner), 'dev',
  '{"configurableSettings": true, "invoicing": true, "standaloneInvoicing": true, "services": true, "billingCustomers": true,
    "sessions": true, "sessionNotices": true, "sessionRoomReservations": true, "sessionRoomHire": true}'::jsonb,
  '{"member": ["makeReservations", "reserveRooms"], "admin": ["manageServices", "reserveRooms"]}'::jsonb
  from (values (101, 1), (102, 9)) w(ws, owner);
-- 201 Olga, the business; 202 Emil practises; 204 Mia practises too, and manages the services; 205 Noor has no account
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(case n when 9 then 102 else 101 end), case when n <> 5 then pg_temp.u(n) end, n in (1, 9),
       n in (1, 4, 9), 'active', '2026-01-01' from unnest(array[1, 2, 4, 5, 9]) n;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery, supply_class)
values (pg_temp.u(301), pg_temp.u(101), 'Room hire', 0, 60, 'class', 1, 'on_site', 'general');
insert into public.session_rooms (id, workspace_id, name, kind, capacity, reserve_own_work) values
  (pg_temp.u(401), pg_temp.u(101), 'Treatment room', 'treatment', 6, true),
  (pg_temp.u(402), pg_temp.u(101), 'Studio A', 'studio', 12, true),
  (pg_temp.u(409), pg_temp.u(102), 'Elsewhere', 'studio', 12, true);
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(502), pg_temp.u(101), 'Emil', pg_temp.u(202)), (pg_temp.u(504), pg_temp.u(101), 'Mia', pg_temp.u(204)),
  (pg_temp.u(505), pg_temp.u(101), 'Noor', pg_temp.u(205)), (pg_temp.u(509), pg_temp.u(102), 'Olga elsewhere', null);
do $hire$
begin
  perform pg_temp.run_as(1, format('select public.session_practitioner_billing_customer_set_v1(%L, %L, %L)::text', pg_temp.u(101),
                                   pg_temp.u(500 + n), pg_temp.u(200 + n))) from unnest(array[2, 4, 5]) n;
  perform pg_temp.run_as(1, format('select public.set_setting(%L, %L, %L, %L)::text', pg_temp.u(101),
                                   'sessions.room_hire_service', to_jsonb(pg_temp.u(301)), ''));
  perform pg_temp.run_as(1, format('select public.set_setting(%L, %L, %L, %L)::text', pg_temp.u(101),
                                   'sessions.room_hire_late_share', '50', ''));
  perform pg_temp.run_as(1, format('select public.set_price_rule_lines_v1(%L, %L, %L, %L)::text', pg_temp.u(101), 'session_room',
                                   pg_temp.u(n), '[{"unit": "hour", "price_minor": 4321}]')) from unnest(array[401, 402]) n;
end
$hire$;

-- ── who is told, and who is not ─────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.reserve(1, 1, 401, 'own_work', 5, '09:00', '11:00', 502), 'reserved', 'the business reserves a room for Emil');
select is(pg_temp.told(1), '202 reserved queued', 'and Emil is told');
select is(pg_temp.reserve(1, 1, 401, 'own_work', 5, '09:00', '11:00', 502) || ' ' || pg_temp.told(1), 'reserved 202 reserved queued',
  'the same request answered again tells nobody twice');
select is(pg_temp.reserve(2, 2, 401, 'own_work', 6, '09:00', '11:00'), 'reserved', 'Emil reserves for himself');
select is(pg_temp.told(2), 'none', 'and is told nothing');
select is(pg_temp.reserve(4, 3, 401, 'own_work', 7, '09:00', '11:00', 504), 'reserved', 'Mia, who manages the services, reserves for herself');
select is(pg_temp.told(3), 'none', 'and is told nothing either');
select is(pg_temp.reserve(4, 4, 402, 'business', 5, '09:00', '11:00', 502) || ' ' || pg_temp.reserve(1, 5, 402, 'own_work', 6, '09:00', '11:00', 505)
  || ' ' || pg_temp.reserve(1, 6, 402, 'not_bookable', 7, '09:00', '11:00'), 'reserved reserved reserved',
  'a room for the business''s sessions, one for a practitioner without an account, one blocked');
select is(pg_temp.told(4) || ' / ' || pg_temp.told(5) || ' / ' || pg_temp.told(6), '202 reserved queued / none / none',
  'whatever the room is for, its practitioner is told; nobody is told who has no account, nor of a room blocked for nobody');
select is(pg_temp.reserve(9, 7, 409, 'business', 5, '09:00', '11:00', 509, 102) || ' '
  || (select count(*) from public.session_notices where workspace_id = pg_temp.u(102)), 'reserved 0', 'another business tells nobody here');

-- ── moved, moved twice, cancelled: judged again before the send ───────────────────────────────────────────────────
select is(pg_temp.sends(), '{"sent": 2, "dropped": 0}', 'the job tells Emil of the two rooms');
select is(pg_temp.move(1, 11, 1, 5, '14:00', '16:00') || ' ' || pg_temp.move(1, 12, 1, 5, '15:00', '17:00', 402), 'reserved reserved',
  'the business moves the first one twice, the second time to another room');
select is(pg_temp.told(1), '202 reserved sent, 202 moved queued, 202 moved queued', 'each move is a notice of its own');
select is(pg_temp.move(2, 13, 2, 6, '14:00', '16:00') || ' ' || pg_temp.told(2), 'reserved none', 'Emil moves his own and is told nothing');
select is(pg_temp.move(1, 14, 2, 6, '16:00', '18:00') || ' ' || pg_temp.move(2, 15, 2, 6, '17:00', '18:00') || ' ' || pg_temp.told(2),
  'reserved reserved 202 moved queued', 'the business moves it, and Emil moves it on before he was told');
select is(pg_temp.reserve(1, 16, 401, 'own_work', 8, '09:00', '11:00', 502) || ' ' || pg_temp.cancel(1, 17, 16), 'reserved cancelled',
  'a reservation cancelled before anything was sent');
update public.session_rooms set name = 'Studio Azur' where id = pg_temp.u(402);
select is(pg_temp.sends(), '{"sent": 1, "dropped": 3}', 'the job sends one notice and drops three');
select is(pg_temp.told(1) || ' / ' || pg_temp.told(2) || ' / ' || pg_temp.told(16),
  '202 reserved sent, 202 moved dropped:superseded, 202 moved sent / 202 moved dropped:superseded / 202 reserved dropped:superseded',
  'only the last move is told, not the time it left, not one he changed himself, not a room given up');

-- ── what the entry says, to whom, and that no price is in it ───────────────────────────────────────────────────────
select is(pg_temp.run_as(2, format('select string_agg((payload ->> %L) || %L || (payload ->> %L) || %L || ((payload ->> %L)::timestamptz = %L)
    || ((payload ->> %L)::timestamptz = %L), %L) from public.events where type = %L', 'room_reservation_id', ' ', 'room', ' ', 'starts_at',
    pg_temp.at(5, '15:00'), 'ends_at', pg_temp.at(5, '17:00'), ',', 'session_room_moved')),
  pg_temp.rid(1)::text || ' Studio Azur truetrue', 'the entry leads to the reservation and says the room as it is called now, and the time');
select is(pg_temp.run_as(1, 'select count(*)::text from public.events where type like ''session_room_moved'' or type like ''session_room_reserved'''), '0',
  'nobody reads it but the person told');
select ok((select count(*) = 1 from public.session_room_hires where reservation_id = pg_temp.rid(1) and superseded_at is null and amount_minor = 8642),
  'the reservation has its price');
-- ids and times are taken out first: their digits are chance, and could spell the price
create or replace function pg_temp.names_a_price(p jsonb) returns boolean language sql immutable as $f$
  select regexp_replace(p::text, '[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}|\d{4}-\d\d-\d\d[T ][0-9:.]+', '', 'g') ~ '8642|4321|amount|price|currency'
$f$;
select is((select count(*)::int from public.session_notices n where n.room_reservation_id is not null and pg_temp.names_a_price(to_jsonb(n)))
  + (select count(*)::int from public.events e where e.type in ('session_room_reserved', 'session_room_moved') and pg_temp.names_a_price(e.payload)),
  0, 'and neither the notice nor the entry holds it');
select is((pg_temp.run_as(2, format('select public.session_room_hire_v1(%L, %L)::text', pg_temp.u(101), pg_temp.rid(1)))::jsonb
    -> 'prices' -> 0 ->> 'amount_minor'), '8642', 'Emil reads it from the reservation, under his own right');

-- ── what cancelling now would cost, and what it then costs ─────────────────────────────────────────────────────────
create function pg_temp.costs(p_user int, p_of int) returns text language sql as $f$
  select coalesce(pg_temp.run_as(p_user, format('select public.session_room_hire_v1(%L, %L)::text', pg_temp.u(101), pg_temp.rid(p_of)))::jsonb
                    ->> 'cancel_now_minor', 'nothing left')
$f$;
grant execute on function pg_temp.costs(int, int) to authenticated;
select is(pg_temp.reserve(2, 31, 401, 'own_work', 12, '09:00', '11:00') || ' ' || pg_temp.costs(2, 31), 'reserved 0', 'before the deadline Emil cancels for nothing');
update public.session_room_hires set cancel_until = now() - interval '1 minute' where reservation_id = pg_temp.rid(31);
select is(pg_temp.costs(2, 31) || ' ' || pg_temp.costs(1, 31), '4321 0', 'a minute after it he would owe the half, and the business nothing');
select is(pg_temp.costs(2, 1), '0', 'what the business moved for him he cancels for nothing');
select is(pg_temp.cancel(2, 32, 31), 'cancelled', 'he cancels his own late');
select is((select kind || ' ' || amount_minor || ' ' || currency from public.session_room_hire_charges where reservation_id = pg_temp.rid(31)),
  'late_cancellation 4321 EUR', 'and is charged what he was told');
select is(pg_temp.costs(2, 31), 'nothing left', 'after which there is nothing left to cancel');

-- ── the notices off, the hour under way, one that is over ──────────────────────────────────────────────────────────
update public.workspaces set feature_flags = feature_flags || '{"sessionNotices": false}' where id = pg_temp.u(101);
select is(pg_temp.reserve(1, 21, 401, 'own_work', 9, '09:00', '11:00', 502) || ' ' || pg_temp.told(21), 'reserved none',
  'with the notices off nobody is told');
update public.workspaces set feature_flags = feature_flags || '{"sessionNotices": true}' where id = pg_temp.u(101);
insert into public.session_room_reservations (id, workspace_id, room_id, practitioner_id, purpose, starts_at, ends_at, occupied, reserved_by)
select pg_temp.u(700 + n), pg_temp.u(101), pg_temp.u(400 + n), pg_temp.u(502), 'business', s, e, tstzrange(s, e, '[)'), pg_temp.u(201)
  from (values (1, now() - interval '30 minutes', now() + interval '30 minutes'),
               (2, now() - interval '3 hours', now() - interval '1 hour')) x(n, s, e);
do $$ begin perform public.session_room_notice(pg_temp.u(700 + n), 'session_room_reserved', pg_temp.u(201)) from unnest(array[1, 2]) n; end $$;
select is(pg_temp.sends(), '{"sent": 1, "dropped": 1}', 'a room reserved for the hour under way is told, one that is over is not');

-- ── the notices about sessions are as they were ─────────────────────────────────────────────────────────────────────
select throws_ok($$insert into public.session_notices (workspace_id, kind, member_id, occasion)
                   values (pg_temp.u(101), 'session_room_moved', pg_temp.u(202), 'x')$$, '23514', null,
  'a notice about a room always names its reservation');
select throws_ok($$insert into public.session_notices (workspace_id, kind, member_id, occasion, room_reservation_id)
                   values (pg_temp.u(101), 'session_below_minimum', pg_temp.u(202), 'x', pg_temp.u(701))$$, '23514', null,
  'and a notice about a session names a session, not a reservation');

select * from finish();
rollback;
