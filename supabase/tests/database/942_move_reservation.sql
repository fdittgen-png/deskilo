-- SPDX-License-Identifier: AGPL-3.0-or-later
-- (1247) move_reservation: a booking still to come moves to another place, and optionally to another time, in one
-- step. The booking keeps its id, no booking is cancelled or added, and the move leaves one line in the history. The
-- new place meets the checks a new booking meets: a place taken by another booking in the window is DKK26, a blocked
-- seat DKK07. A booking that has started keeps its place (DKK43), checked in or not; one a decision is pending on keeps
-- it too (DKK44); someone else's booking is not the caller's to move (DKK29); an ask naming two places is DKK41. A
-- refused move leaves the booking as it was, and the same request sent again changes nothing. Rolled back.
-- utc-date: the hours are UTC hours 9 to 16 of a day three days ahead; the workspace is in Paris (UTC+1 or +2), so
-- each window lies inside one Paris day whatever the season, and every hour of every day is open.
begin;
select plan(17);

create function pg_temp.act_as(p_user uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
end $$;
create function pg_temp.u(p text) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-0000004972' || p)::uuid $$;
create function pg_temp.ws() returns uuid language sql as $$ select current_setting('t.ws')::uuid $$;
create function pg_temp.owner() returns uuid language sql as $$ select current_setting('t.owner')::uuid $$;
create function pg_temp.at(p_hours numeric) returns timestamptz language sql as $$
  select date_trunc('day', now() + interval '3 days') + make_interval(secs => p_hours * 3600) $$;
-- 'moved', or the refusal's code and words: [p_user] moves booking [p_res] to seat [p_seat], at the hours given (null
-- keeps the booking's own times), under the request id [p_req] (a new one when null). A move that succeeds is kept.
create function pg_temp.moves(p_user text, p_res text, p_seat text, p_from numeric default null,
                              p_to numeric default null, p_req text default null) returns text language plpgsql as $$
declare v text;
begin
  perform pg_temp.act_as(pg_temp.u(p_user));
  begin
    perform public.move_reservation(pg_temp.u(p_res),
      coalesce(pg_temp.u(p_req), gen_random_uuid()), p_seat_id => pg_temp.u(p_seat),
      p_starts_at => case when p_from is null then null else pg_temp.at(p_from) end,
      p_ends_at => case when p_to is null then null else pg_temp.at(p_to) end);
    v := 'moved';
  exception when others then
    v := sqlstate || ' ' || sqlerrm;
  end;
  reset role;
  return v;
end $$;
-- the owner asks to move booking [p_res] to a seat and a desk at once: the refusal's code and words
create function pg_temp.moves_to_seat_and_desk(p_res text) returns text language plpgsql as $$
declare v text;
begin
  perform pg_temp.act_as(pg_temp.u('a1'));
  begin
    perform public.move_reservation(pg_temp.u(p_res), gen_random_uuid(), p_seat_id => pg_temp.u('16'),
      p_desk_id => pg_temp.u('13'));
    v := 'moved';
  exception when others then
    v := sqlstate || ' ' || sqlerrm;
  end;
  reset role;
  return v;
end $$;
-- where booking [p_res] stands: its seat's fixture suffix, its hours and its status
create function pg_temp.state(p_res text) returns text language sql as $$
  select right(r.seat_id::text, 2) || ' ' || (extract(epoch from r.starts_at - pg_temp.at(0)) / 3600)::int || '-'
         || (extract(epoch from r.ends_at - pg_temp.at(0)) / 3600)::int || ' ' || r.status
    from public.reservations r where r.id = pg_temp.u(p_res) $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(s), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       s || '@move-booking.test', '', now(), now(), now()
  from unnest(array['a1', 'a2']) s;
-- a1 the owner, whose bookings move; a2 another member, who holds a seat
select pg_temp.act_as(pg_temp.u('a1'));
select set_config('t.ws', public.create_workspace('Move booking', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null)::text,
                  true);
reset role;
update public.workspaces
   set booking_rules = booking_rules ||
        '{"open_weekdays":[1,2,3,4,5,6,7],"granularity":"flexible","work_start_minutes":0,"work_end_minutes":1440,"min_duration_minutes":1}'
 where id = pg_temp.ws();
select set_config('t.owner', (select id::text from public.members where workspace_id = pg_temp.ws()
                                and user_id = pg_temp.u('a1')), true);
insert into public.members (id, workspace_id, user_id, status, is_admin) values
  (pg_temp.u('b2'), pg_temp.ws(), pg_temp.u('a2'), 'active', false);
-- level L1 > office O1 > desk D1 > seats S1 (14), S2 (15), S3 (16), S4 (17, blocked from today without an end)
insert into public.levels (id, workspace_id, name) values (pg_temp.u('11'), pg_temp.ws(), 'L1');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u('12'), pg_temp.ws(), pg_temp.u('11'), 'O1', 0, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, x, y, w, h) values
  (pg_temp.u('13'), pg_temp.ws(), pg_temp.u('12'), 1, 1, 6, 2);
insert into public.seats (id, workspace_id, desk_id, x, y, blocked_from) values
  (pg_temp.u('14'), pg_temp.ws(), pg_temp.u('13'), 1, 1, null),
  (pg_temp.u('15'), pg_temp.ws(), pg_temp.u('13'), 2, 1, null),
  (pg_temp.u('16'), pg_temp.ws(), pg_temp.u('13'), 3, 1, null),
  (pg_temp.u('17'), pg_temp.ws(), pg_temp.u('13'), 4, 1, date_trunc('day', now()));

-- a2 holds S2 from 11 to 12. The owner's: 41 on S1 from 11 to 12 (the one that moves); 42 on S1, reserved, started an
-- hour ago; 43 on S3, checked in, from in an hour; 44 on S1 from 15 to 16, with a decision pending on it
insert into public.reservations (id, workspace_id, member_id, seat_id, starts_at, ends_at, status, checked_in_at) values
  (pg_temp.u('31'), pg_temp.ws(), pg_temp.u('b2'), pg_temp.u('15'), pg_temp.at(11), pg_temp.at(12), 'reserved', null),
  (pg_temp.u('41'), pg_temp.ws(), pg_temp.owner(), pg_temp.u('14'), pg_temp.at(11), pg_temp.at(12), 'reserved', null),
  (pg_temp.u('42'), pg_temp.ws(), pg_temp.owner(), pg_temp.u('14'), now() - interval '1 hour', now() + interval '1 hour',
   'reserved', null),
  (pg_temp.u('43'), pg_temp.ws(), pg_temp.owner(), pg_temp.u('16'), now() + interval '1 hour',
   now() + interval '2 hours', 'checked_in', now()),
  (pg_temp.u('44'), pg_temp.ws(), pg_temp.owner(), pg_temp.u('14'), pg_temp.at(15), pg_temp.at(16), 'reserved', null);
-- a space rented out to the owner: the office as a whole, with no fees, so no charge is made for it here
insert into public.reservations (id, workspace_id, member_id, office_id, starts_at, ends_at, status, rented) values
  (pg_temp.u('45'), pg_temp.ws(), pg_temp.owner(), pg_temp.u('12'), pg_temp.at(18), pg_temp.at(19), 'reserved', true);
insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, reservation_id, payload, status)
values (pg_temp.ws(), 'reservation', 'created', pg_temp.owner(), pg_temp.owner(), pg_temp.u('44'), '{}', 'pending');

-- ── a move to a free seat: one booking, the same id, one line in the history ──
select is(pg_temp.moves('a1', '41', '16', p_req => '91'), 'moved',
  'the owner moves a booking still to come to a free seat');
select is(pg_temp.state('41'), '16 11-12 reserved', 'the same booking stands on the new seat, at its own times');
select is((select count(*)::int from public.events e
            where e.reservation_id = pg_temp.u('41') and e.action = 'modified'
              and e.payload -> 'moved_from' ->> 'seat_id' = pg_temp.u('14')::text
              and e.payload ->> 'seat_id' = pg_temp.u('16')::text), 1,
  'the history says where it moved from and to');
select is(pg_temp.moves('a1', '41', '16', p_req => '91') || ' ' ||
          (select count(*) from public.events e where e.reservation_id = pg_temp.u('41') and e.action = 'modified'),
          'moved 1', 'the same request sent again is answered by the first move and leaves no second line');
select is((select count(*)::int || ' ' || count(*) filter (where status = 'cancelled')
             from public.reservations where member_id = pg_temp.owner()), '5 0',
  'nothing was cancelled and nothing added');

-- ── a move to another place and another time ───────────────────────────────
select is(pg_temp.moves('a1', '41', '14', 13, 14), 'moved', 'a move may also take another time');
select is(pg_temp.state('41'), '14 13-14 reserved', 'the booking has its new place and its new times');

-- ── a taken place, a blocked seat: refused, the booking unchanged ───────────
select is(pg_temp.moves('a1', '41', '15', 11, 12), 'DKK26 the place is already reserved in that period',
  'a place another booking holds in the window is refused');
select is(pg_temp.state('41'), '14 13-14 reserved', 'a refused move leaves the booking where it was');
select is(pg_temp.moves('a1', '41', '17'), 'DKK07 seat is blocked in that period', 'a blocked seat is refused');

-- ── a rented booking keeps its place: its rent is priced for it ─────────────
select is(pg_temp.moves('a1', '45', '16'), 'DKK46 a rented booking keeps its place',
  'a rented booking is not moved by its holder');

-- ── a started booking keeps its place ────────────────────────────────────────
select is(pg_temp.moves('a1', '42', '16'), 'DKK43 a booking that has started keeps its place',
  'a reserved booking whose start has passed is not moved');
select is(pg_temp.moves('a1', '43', '15'), 'DKK43 a booking that has started keeps its place',
  'a checked-in booking is not moved');

-- ── someone else's booking, a pending decision, two places ──────────────────
select is(pg_temp.moves('a2', '41', '16'), 'DKK29 not your reservation', 'another member cannot move the booking');
select is(pg_temp.moves('a1', '44', '16'), 'DKK44 a booking awaiting a decision keeps its place',
  'a booking a decision is pending on keeps its place');
select is(pg_temp.moves_to_seat_and_desk('41'), 'DKK41 exactly one of seat, desk, office or level required',
  'an ask naming two places is refused');
select ok(has_function_privilege('authenticated',
            'public.move_reservation(uuid,uuid,uuid,uuid,uuid,uuid,timestamp with time zone,timestamp with time zone)',
            'execute')
          and not has_function_privilege('anon',
            'public.move_reservation(uuid,uuid,uuid,uuid,uuid,uuid,timestamp with time zone,timestamp with time zone)',
            'execute'),
  'a signed-in member may ask for a move; an anonymous caller may not');

select * from finish();
rollback;
