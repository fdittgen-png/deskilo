-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4690 (1112): a class room is a whole office, table or level of its business, never a seat. A room given a seat is
-- refused (DKO01, saying so), whether new or moved; a table and a level are taken. The upgrade over rooms as 1105 left
-- them (a seat of the room's own business, a seat of another business, a stray link, none): 1112 makes the first the
-- table its seat stands at, and the others keep no place; no room is left on a seat; every seat link is kept as typed.
-- The block between the UPGRADE markers is 1112's own text (707 replays 1105's). Rolled back.
begin;
select plan(10);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004692' || lpad(n::text, 4, '0'))::uuid;
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'noseat4690@deskilo.test',
        '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'No seat', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "sessions": true}'),
  (pg_temp.u(102), 'Elsewhere', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{}');
insert into public.levels (id, workspace_id, name) values
  (pg_temp.u(301), pg_temp.u(101), 'L'),
  (pg_temp.u(311), pg_temp.u(102), 'E');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u(302), pg_temp.u(101), pg_temp.u(301), 'Salle Lumière', 0, 0, 10, 10),
  (pg_temp.u(312), pg_temp.u(102), pg_temp.u(311), 'EO', 0, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, x, y, w, h) values
  (pg_temp.u(303), pg_temp.u(101), pg_temp.u(302), 1, 1, 4, 2),
  (pg_temp.u(313), pg_temp.u(102), pg_temp.u(312), 1, 1, 4, 2);
insert into public.seats (id, workspace_id, desk_id, x, y) values
  (pg_temp.u(304), pg_temp.u(101), pg_temp.u(303), 1, 1),
  (pg_temp.u(314), pg_temp.u(102), pg_temp.u(313), 1, 1);
insert into public.session_rooms (id, workspace_id, name, capacity, place_kind, place_id) values
  (pg_temp.u(501), pg_temp.u(101), 'Studio Lumière', 12, 'office', pg_temp.u(302));

-- ── a seat is refused, a table and a level are taken ──
select throws_ok(format($$insert into public.session_rooms (workspace_id, name, capacity, place_kind, place_id)
                          values (%L, 'Chair', 1, 'seat', %L)$$, pg_temp.u(101), pg_temp.u(304)),
                 'DKO01', 'a class room is an office, a table or a level, never a seat', 'a new room on a seat is refused');
select throws_ok(format($$update public.session_rooms set place_kind = 'seat', place_id = %L where id = %L$$,
                        pg_temp.u(304), pg_temp.u(501)),
                 'DKO01', 'a class room is an office, a table or a level, never a seat', 'and so is a room moved to a seat');
select lives_ok(format($$insert into public.session_rooms (workspace_id, name, capacity, place_kind, place_id)
                         values (%L, 'Table', 4, 'desk', %L)$$, pg_temp.u(101), pg_temp.u(303)), 'a room on a table is taken');
select lives_ok(format($$insert into public.session_rooms (workspace_id, name, capacity, place_kind, place_id)
                         values (%L, 'Floor', 40, 'level', %L)$$, pg_temp.u(101), pg_temp.u(301)), 'a room on a level is taken');

-- ── the upgrade over rooms as 1105 left them ──
-- under 1105's shape and without the rule that refuses a seat: a room that is a seat of its business (with its old
-- seat link), one that is a seat of another business, as an older writer could leave it, a link with no place, none
alter table public.session_rooms drop constraint session_rooms_place_shape;
alter table public.session_rooms add constraint session_rooms_place_shape
  check ((place_kind is null) = (place_id is null) and (place_kind is null or place_kind in ('seat', 'desk', 'office', 'level')));
alter table public.session_rooms disable trigger session_rooms_place;
alter table public.session_rooms disable trigger session_rooms_seat;
insert into public.session_rooms (id, workspace_id, name, capacity, seat_id, place_kind, place_id) values
  (pg_temp.u(601), pg_temp.u(101), 'Linked', 1, pg_temp.u(304), 'seat', pg_temp.u(304)),
  (pg_temp.u(602), pg_temp.u(101), 'Stray link', 1, pg_temp.u(314), null, null),
  (pg_temp.u(603), pg_temp.u(101), 'Unlinked', 4, null, null, null),
  (pg_temp.u(604), pg_temp.u(101), 'Stray seat', 1, null, 'seat', pg_temp.u(314));
alter table public.session_rooms enable trigger session_rooms_seat;
alter table public.session_rooms enable trigger session_rooms_place;

-- BEGIN UPGRADE 1112_class_room_not_a_seat.sql
alter table public.session_rooms disable trigger session_rooms_place;
update public.session_rooms r
   set place_kind = 'desk', place_id = s.desk_id
  from public.seats s
 where r.place_kind = 'seat' and s.id = r.place_id and s.workspace_id = r.workspace_id;
update public.session_rooms r
   set place_kind = null, place_id = null
 where r.place_kind = 'seat';
alter table public.session_rooms enable trigger session_rooms_place;

alter table public.session_rooms drop constraint if exists session_rooms_place_shape;
alter table public.session_rooms add constraint session_rooms_place_shape
  check ((place_kind is null) = (place_id is null) and (place_kind is null or place_kind in ('desk', 'office', 'level')));
-- END UPGRADE

select is((select (place_kind, place_id)::text from public.session_rooms where id = pg_temp.u(601)),
          '(desk,' || pg_temp.u(303) || ')', '1112 makes it the table its seat stands at');
select is((select place_id from public.session_rooms where id = pg_temp.u(604)), null::uuid,
          'a room that is a seat of another business keeps no place');
select is((select place_id from public.session_rooms where id = pg_temp.u(602)), null::uuid,
          'a link to a seat of another business gives no place');
select is((select place_id from public.session_rooms where id = pg_temp.u(603)), null::uuid,
          'a room without a link stays without a place');
select is((select count(*)::int from public.session_rooms where place_kind = 'seat'), 0, 'no room is left on a seat');
select is((select string_agg(coalesce(seat_id::text, '-'), ',' order by name) from public.session_rooms
            where id in (pg_temp.u(601), pg_temp.u(602), pg_temp.u(603))),
          pg_temp.u(304) || ',' || pg_temp.u(314) || ',-', 'every seat link is kept as typed');

select * from finish();
rollback;
