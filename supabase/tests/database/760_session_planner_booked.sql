-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3636 (1168, studio S7): what a published change does to a class somebody booked. Each change of the draft carries its
-- answer (`booked`): keep, move with the change, or cancel. Move and cancel always work: with the session notices off a
-- cancelled date lets its people go all the same, queues no notice and says nobody was notified; an answer other than
-- the three is refused when the draft is saved. A publication refused at a later change applies
-- nothing: nobody is cancelled, told or paid back. Published: a cancelled date lets every person booked go, gives back
-- what paid for each booking once and tells each person once; a moved date keeps its people and tells each once. The
-- same request again answers the same publication and writes nothing more (a retry after a lost answer); giving back a
-- second time gives nothing. The job sends each notice as one account entry, once. A class taken off the timetable
-- cannot move with its people; a change without an answer keeps the booked class as it was. Rolled back.
begin;
select plan(30);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00003637' || lpad(n::text, 4, '0'))::uuid;
$$;
-- a statement as person n; its error with detail and hint, or its value
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text; h text;
begin
  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail, h = pg_exception_hint;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '') || coalesce(' @' || nullif(h, ''), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- the first planned date: a week from today, the entry's weekday
create function pg_temp.d() returns date language sql stable as $$ select public.workspace_today(pg_temp.u(101)) + 7 $$;
create function pg_temp.rev() returns int language sql stable as $$
  select revision from public.session_timetable_entries where id = pg_temp.u(701)
$$;
create function pg_temp.session_on(p_day date) returns uuid language sql stable as $$
  select id from public.sessions where entry_id = pg_temp.u(701) and recurrence_date = p_day
$$;
-- one date's change with its answer
create function pg_temp.dated(p_day date, p_change jsonb, p_booked text) returns jsonb language sql stable as $$
  select jsonb_strip_nulls(jsonb_build_object('kind', 'exception', 'entry_id', pg_temp.u(701),
    'expected_revision', pg_temp.rev(), 'recurrence_date', p_day, 'change', p_change, 'booked', p_booked))
$$;
-- a draft saved and published by the owner under request p_req
create function pg_temp.publish(p_items jsonb, p_req int) returns text language sql as $$
  select pg_temp.run_as(1, format($s$select public.session_change_set_publish(pg_temp.u(101),
    (public.session_change_set_save(pg_temp.u(101), null, null, 'plan', %L::jsonb) ->> 'set_id')::uuid, 1,
    pg_temp.u(%s))::text$s$, p_items, p_req))
$$;
create function pg_temp.notices(p_member int, p_kind text) returns text language sql stable as $$
  select coalesce(string_agg(state, ',' order by created_datetime), 'none')
    from public.session_notices where member_id = pg_temp.u(p_member) and kind = p_kind
$$;
create function pg_temp.booking(p_member int) returns text language sql stable as $$
  select string_agg(state, ',') from public.session_bookings where member_id = pg_temp.u(p_member)
$$;
grant execute on all functions in schema pg_temp to authenticated;

do $setup$
begin
  delete from public.push_config;
end
$setup$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'planner3636-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Studio booked', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionNotices": false}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01'),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(5), false, false, 'active', '2026-01-01'),
  (pg_temp.u(206), pg_temp.u(101), pg_temp.u(6), false, false, 'active', '2026-01-01');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 1500, 60, 'class', 12, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(501), pg_temp.u(101), 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301));
-- Ana in Studio 1 at 10:00, four weeks from next week
insert into public.session_timetable_entries (id, workspace_id, service_id, practitioner_id, room_id, weekday, starts_local,
  duration_minutes, capacity, valid_from, valid_until)
select pg_temp.u(701), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401), extract(isodow from pg_temp.d())::int,
       '10:00', 60, 12, pg_temp.d(), pg_temp.d() + 21;
do $gen$ begin perform public.session_generate(pg_temp.u(701), public.session_horizon(pg_temp.u(101))); end $gen$;
-- 202 and 203 booked the first date (202 with a pass of five), 204 the second, 205 the third, 206 the fourth
insert into public.session_bookings (id, workspace_id, session_id, member_id, state) values
  (pg_temp.u(602), pg_temp.u(101), pg_temp.session_on(pg_temp.d()), pg_temp.u(202), 'booked'),
  (pg_temp.u(603), pg_temp.u(101), pg_temp.session_on(pg_temp.d()), pg_temp.u(203), 'booked'),
  (pg_temp.u(604), pg_temp.u(101), pg_temp.session_on(pg_temp.d() + 7), pg_temp.u(204), 'booked'),
  (pg_temp.u(605), pg_temp.u(101), pg_temp.session_on(pg_temp.d() + 14), pg_temp.u(205), 'booked'),
  (pg_temp.u(606), pg_temp.u(101), pg_temp.session_on(pg_temp.d() + 21), pg_temp.u(206), 'booked');
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, price_minor, currency)
values (pg_temp.u(801), pg_temp.u(101), 'session_pass', 'Five classes', 5, 90, 6000, 'EUR');
insert into public.session_entitlements (id, workspace_id, member_id, product_id, product, sessions_left, valid_from, state,
                                         source_kind, granted_by_member_id, grant_reason)
values (pg_temp.u(802), pg_temp.u(101), pg_temp.u(202), pg_temp.u(801), '{"kind": "session_pass", "sessions": 5}', 4,
        public.workspace_today(pg_temp.u(101)), 'active', 'grant', pg_temp.u(201), 'welcome');
insert into public.session_entitlement_uses (id, workspace_id, entitlement_id, booking_id, period_date)
values (pg_temp.u(803), pg_temp.u(101), pg_temp.u(802), pg_temp.u(602), pg_temp.d());
update public.session_bookings set paid_kind = 'session_entitlement', paid_ref = pg_temp.u(803) where id = pg_temp.u(602);

-- ── with the notices off, a cancel is applied and nobody is told ───────────────────────────────────────────────────
create temp table quiet as
select pg_temp.publish(jsonb_build_array(pg_temp.dated(pg_temp.d() + 21, '{"kind": "cancelled"}', 'cancel')), 901)::jsonb r;
grant select on quiet to authenticated;
select is((select r -> 'called_off' -> 0 ->> 'session_id' from quiet), pg_temp.session_on(pg_temp.d() + 21)::text,
          'with the notices off, the booked date is cancelled all the same');
select is(pg_temp.booking(206), 'cancelled', 'its person is let go');
select is(pg_temp.notices(206, 'session_called_off'), 'none', 'and no notice is queued');
select is((select r ->> 'notified' from quiet), 'false', 'the publication says nobody was notified');
update public.workspaces set feature_flags = feature_flags || '{"sessionNotices": true}' where id = pg_temp.u(101);
select is(pg_temp.run_as(1, format($s$select public.session_change_set_save(pg_temp.u(101), null, null, 'x', %L::jsonb)::text$s$,
            jsonb_build_array(pg_temp.dated(pg_temp.d(), '{"kind": "cancelled"}', 'drop')))),
          'ERR DKO01 item_malformed @item:1', 'an answer other than keep, move or cancel is refused when saved');

-- ── refused at a later change: nothing is applied, nobody told or paid back ────────────────────────────────────────
select alike(pg_temp.publish(jsonb_build_array(
            pg_temp.dated(pg_temp.d(), '{"kind": "cancelled"}', 'cancel'),
            pg_temp.dated(pg_temp.d() + 14, '{"kind": "cancelled"}', 'move')), 902),
          'ERR DKO06 booked_move_removed @item:2 %', 'the second change, which cannot be applied, refuses the publication');
select is(pg_temp.booking(202) || '/' || pg_temp.booking(203), 'booked/booked', 'nobody booked is let go');
select is(pg_temp.notices(202, 'session_called_off'), 'none', 'nobody is told');
select is((select sessions_left from public.session_entitlements where id = pg_temp.u(802)), 4, 'nothing is given back');

-- ── published: one date cancelled, the next moved ──────────────────────────────────────────────────────────────────
create temp table published as
select pg_temp.publish(jsonb_build_array(
         pg_temp.dated(pg_temp.d(), '{"kind": "cancelled"}', 'cancel'),
         pg_temp.dated(pg_temp.d() + 7, jsonb_build_object('kind', 'moved', 'moved_to_date', pg_temp.d() + 7,
                                                           'moved_to_time', '11:00'), 'move')), 903)::jsonb r;
grant select on published to authenticated;
select is((select jsonb_array_length(r -> 'applied') from published), 2, 'both changes are applied');
select is((select r -> 'called_off' -> 0 ->> 'session_id' from published), pg_temp.session_on(pg_temp.d())::text,
          'the publication names the class it called off');
select is((select r -> 'moved' -> 0 ->> 'session_id' from published), pg_temp.session_on(pg_temp.d() + 7)::text,
          'and the class it moved with its people');
select is((select r -> 'kept' from published), '[]'::jsonb, 'and keeps none as it was');
select is((select r ->> 'notified' from published), 'true', 'with the notices on, the people were notified');
select is(pg_temp.booking(202) || '/' || pg_temp.booking(203) || '/' || pg_temp.booking(204), 'cancelled/cancelled/booked',
          'the people of the cancelled date are let go; the moved date keeps its person');
select is((select state from public.sessions where id = pg_temp.session_on(pg_temp.d())), 'cancelled', 'the date is off');
select is((select to_char(starts_at at time zone 'Europe/Paris', 'HH24:MI') from public.sessions
            where id = pg_temp.session_on(pg_temp.d() + 7)), '11:00', 'the moved date is at 11:00');
select is((select sessions_left from public.session_entitlements where id = pg_temp.u(802)), 5,
          'the class that paid for the cancelled booking comes back to the pass');
select is(pg_temp.notices(202, 'session_called_off') || '/' || pg_temp.notices(203, 'session_called_off'), 'queued/queued',
          'each person of the cancelled date is told once');
select is(pg_temp.notices(204, 'session_moved'), 'queued', 'the person of the moved date is told once');
select is((select (facts ->> 'paid_kind') from public.session_notices
            where member_id = pg_temp.u(202) and kind = 'session_called_off'), 'session_entitlement',
          'the notice knows what paid for the booking');

-- ── the same request again: the same answer, nothing more ──────────────────────────────────────────────────────────
select is(pg_temp.run_as(1, $s$select public.session_change_set_publish(pg_temp.u(101),
            (select id from public.session_change_sets where published_request_id = pg_temp.u(903)), 1, pg_temp.u(903))::text$s$)::jsonb,
          (select r from published) || '{"replayed": true}', 'a retry after a lost answer gets the first publication');
select is((select count(*)::int from public.session_notices where kind in ('session_called_off', 'session_moved')), 3,
          'and writes no second notice');
select is((select sessions_left from public.session_entitlements where id = pg_temp.u(802)), 5, 'nor gives back twice');
select is(public.session_entitlement_give_back(pg_temp.u(101), pg_temp.u(602)) ->> 'given_back', 'false',
          'giving back again gives nothing');

-- ── the job sends each once ────────────────────────────────────────────────────────────────────────────────────────
select lives_ok($$select public.session_notices_dispatch()$$, 'the job runs');
select lives_ok($$select public.session_notices_dispatch()$$, 'and runs again');
select is((select string_agg(e.type || ':' || coalesce(e.payload ->> 'paid_back', '-'), ',' order by e.type)
             from public.events e where e.subject_member_id in (pg_temp.u(202), pg_temp.u(204))
              and e.type in ('session_called_off', 'session_moved')),
          'session_called_off:true,session_moved:-', 'one account entry each: the call-off says the pass was paid back');

-- ── a class taken off cannot move with its people; no answer keeps it ──────────────────────────────────────────────
select is(pg_temp.publish(jsonb_build_array(pg_temp.dated(pg_temp.d() + 14, '{"kind": "cancelled"}', 'move')), 904),
          'ERR DKO06 booked_move_removed @item:1 ' || (pg_temp.d() + 14)::text,
          'a cancelled date cannot move with the people who booked it');
select is((select r -> 'kept' -> 0 ->> 'session_id' from (select pg_temp.publish(jsonb_build_array(
            pg_temp.dated(pg_temp.d() + 14, jsonb_build_object('kind', 'moved', 'moved_to_date', pg_temp.d() + 14,
                                                               'moved_to_time', '12:00'), null)), 905)::jsonb r) p)
          || '/' || pg_temp.notices(205, 'session_moved'),
          pg_temp.session_on(pg_temp.d() + 14)::text || '/none', 'a change without an answer keeps the booked class and tells nobody');

select * from finish();
rollback;
