-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- What a lease covers: its places in the answer, what is refused, and that no place is covered twice at one time.
--
-- The plan of business A, written by hand:
--   Main house (the default site)   Ground floor (says no site)   Studio: Long table: Seat 1, and the Shared room
--   Annex                           First floor                   Attic
-- Every lease starts in 2031 or later, so that a notice is never past on the day the test runs. Real roles; a refusal is
-- followed by a readback.
--   A the answer   B one lease   C two leases   D becoming active   E what stays   F rights   G a place that is gone
--   H the first amount a draft keeps
-- NOT RUN here: two sessions saving a lease at once (both functions wait for the lock of the business).
-- Rolled back.
begin;
select plan(82);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005403' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.a() returns uuid language sql stable as $$ select current_setting('t.a')::uuid $$;
-- the plan by name: the id of a place of business A or B
create function pg_temp.at(p_name text) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-9000-00005403' || lpad((array_position(array['Main house', 'Annex', 'Ground floor', 'First floor',
    'Studio', 'Shared room', 'Attic', 'Long table', 'Seat 1', 'Foreign floor', 'Foreign room'], p_name))::text, 4, '0'))::uuid;
$$;
-- p_sql as user n: its answer, or the refusal as {code, error, detail}
create function pg_temp.run_as(n int, p_sql text) returns jsonb language plpgsql as $$
declare
  v jsonb;
  v_detail text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics v_detail = pg_exception_detail;
    v := jsonb_build_object('code', sqlstate, 'error', sqlerrm, 'detail', case when v_detail like '{%' then v_detail::jsonb end);
  end;
  execute 'reset role';
  return v;
end;
$$;
-- one entry of the list a lease is saved with
create function pg_temp.p(p_kind text, p_name text, p_from date default null, p_to date default null) returns jsonb language sql stable as $$
  select jsonb_strip_nulls(jsonb_build_object('kind', p_kind, 'id', case when p_name = 'default site' then
    (select id from public.sites where workspace_id = pg_temp.a() and is_default) else pg_temp.at(p_name) end, 'from', p_from, 'to', p_to));
$$;
create function pg_temp.save(n int, p_lease text, p_rev int, p_payload jsonb, p_req int) returns jsonb language sql as $$
  select pg_temp.run_as(n, format('select public.save_premises_lease_v1(%L, %L, %s, %L::jsonb, %L)', pg_temp.a(), p_lease, p_rev,
    p_payload, pg_temp.u(5000 + p_req)));
$$;
-- a new draft of the owner, from 1 January 2031 unless p_start says otherwise
create function pg_temp.draft(p_premises text, p_places jsonb, p_req int, p_start date default '2031-01-01') returns jsonb language sql as $$
  select pg_temp.save(1, null, 0, jsonb_build_object('supplier_id', pg_temp.u(91), 'premises', p_premises, 'starts_on', p_start,
    'covered_levels', 'as written') || case when p_places is null then '{}' else jsonb_build_object('places', p_places) end, p_req);
$$;
-- the first rent of a draft, which makes it active
create function pg_temp.activate(p_lease jsonb, p_req int) returns jsonb language sql as $$
  select pg_temp.run_as(1, format('select public.add_lease_term_v1(%L, %L, %s, %L, %L, 100000, 1, %L, %L)', pg_temp.a(),
    p_lease ->> 'id', p_lease ->> 'revision', 'rent', '', p_lease ->> 'starts_on', pg_temp.u(5000 + p_req)));
$$;
create function pg_temp.notice(p_lease jsonb, p_end date, p_req int) returns jsonb language sql as $$
  select pg_temp.run_as(1, format('select public.give_lease_notice_v1(%L, %L, %s, %L, %L, %L, %L)', pg_temp.a(),
    p_lease ->> 'id', p_lease ->> 'revision', p_lease ->> 'starts_on', p_end, 'moving out', pg_temp.u(5000 + p_req)));
$$;
-- the kinds and names of what a lease covers, as its answer lists them
create function pg_temp.names(p_lease jsonb) returns text language sql immutable as $$
  select string_agg(coalesce(x.e ->> 'name', '-'), ', ' order by x.i) from jsonb_array_elements(p_lease -> 'places') with ordinality x(e, i);
$$;
-- field, reason and the names of a refusal, or null when nothing was refused
create function pg_temp.why(p_answer jsonb) returns text language sql immutable as $$
  select concat_ws(' ', p_answer ->> 'code', p_answer #>> '{detail,field}', p_answer #>> '{detail,reason}');
$$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(i), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'u' || i || '@lease-places.test', '', now(), now(), now()
  from generate_series(1, 5) i;
-- 1 owner of A, 2 plain member, 4 admin (reads the finances, has no right to the lease), 5 owner of B
do $do$
begin
  perform set_config('t.a', pg_temp.run_as(1, $q$ select to_jsonb(public.create_workspace('Places A', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null)) $q$) #>> '{}', true);
  perform set_config('t.b', pg_temp.run_as(5, $q$ select to_jsonb(public.create_workspace('Places B', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null)) $q$) #>> '{}', true);
end $do$;
update public.workspaces set feature_flags = coalesce(feature_flags, '{}'::jsonb)
  || '{"supplyExpenses": true, "scheduledExpenses": true, "premisesLease": true}' where id in (pg_temp.a(), current_setting('t.b')::uuid);
insert into public.members (workspace_id, user_id, is_owner, is_admin, status, subscription_pct, joined_at) values
  (pg_temp.a(), pg_temp.u(2), false, false, 'active', 100, '2026-01-01'),
  (pg_temp.a(), pg_temp.u(4), false, true, 'active', 100, '2026-01-01');
insert into public.suppliers (id, workspace_id, supplier_number, name, status) values
  (pg_temp.u(91), pg_temp.a(), '1', 'SCI Les Halles', 'active');
update public.sites set name = 'Main house' where workspace_id = pg_temp.a() and is_default;
insert into public.sites (id, workspace_id, name, sort_order) values (pg_temp.at('Annex'), pg_temp.a(), 'Annex', 5);
insert into public.levels (id, workspace_id, name, sort_order, site_id) values
  (pg_temp.at('Ground floor'), pg_temp.a(), 'Ground floor', 50, null),
  (pg_temp.at('First floor'), pg_temp.a(), 'First floor', 40, pg_temp.at('Annex')),
  (pg_temp.at('Foreign floor'), current_setting('t.b')::uuid, 'Foreign floor', 50, null);
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.at('Studio'), pg_temp.a(), pg_temp.at('Ground floor'), 'Studio', 0, 0, 40, 40),
  (pg_temp.at('Shared room'), pg_temp.a(), pg_temp.at('Ground floor'), 'Shared room', 0, 60, 40, 40),
  (pg_temp.at('Attic'), pg_temp.a(), pg_temp.at('First floor'), 'Attic', 0, 0, 40, 40),
  (pg_temp.at('Foreign room'), current_setting('t.b')::uuid, pg_temp.at('Foreign floor'), 'Foreign room', 0, 0, 40, 40);
insert into public.desks (id, workspace_id, office_id, name, x, y, w, h) values
  (pg_temp.at('Long table'), pg_temp.a(), pg_temp.at('Studio'), 'Long table', 0, 0, 20, 10);
insert into public.seats (id, workspace_id, desk_id, name, x, y) values
  (pg_temp.at('Seat 1'), pg_temp.a(), pg_temp.at('Long table'), 'Seat 1', 0, 0);

-- ── A: the answer names the places ─────────────────────────────────────
select set_config('t.l', pg_temp.draft('First lease', jsonb_build_array(pg_temp.p('office', 'Attic'),
  pg_temp.p('office', 'Shared room', '2031-02-01', '2031-12-31'), pg_temp.p('seat', 'Seat 1')), 1)::text, true);
select is(current_setting('t.l')::jsonb ->> 'status', 'draft', 'A: a draft is saved with its places');
select is(current_setting('t.l')::jsonb -> 'places' -> 0, jsonb_build_object('kind', 'seat', 'id', pg_temp.at('Seat 1'), 'name', 'Seat 1',
  'path', jsonb_build_array('Main house', 'Ground floor', 'Studio', 'Long table', 'Seat 1'), 'from', '2031-01-01', 'to', null),
  'A: a seat with its path from the site down; without a from it is covered from the start of the lease');
select is(current_setting('t.l')::jsonb -> 'places' -> 1, jsonb_build_object('kind', 'office', 'id', pg_temp.at('Shared room'),
  'name', 'Shared room', 'path', jsonb_build_array('Main house', 'Ground floor', 'Shared room'), 'from', '2031-02-01', 'to', '2031-12-31'),
  'A: a room with the period it was given');
select is(pg_temp.names(current_setting('t.l')::jsonb), 'Seat 1, Shared room, Attic', 'A: in the order of the plan, not as they were sent');
select is(pg_temp.run_as(1, format('select public.premises_leases_v1(%L)', pg_temp.a())) #> '{leases,0,places}',
  current_setting('t.l')::jsonb -> 'places', 'A: the list of the leases says the same');
select is(current_setting('t.l')::jsonb ->> 'covered_levels', 'as written', 'A: the written levels are kept beside them');
select is(pg_temp.draft('First lease', jsonb_build_array(pg_temp.p('office', 'Attic'),
  pg_temp.p('office', 'Shared room', '2031-02-01', '2031-12-31'), pg_temp.p('seat', 'Seat 1')), 1), current_setting('t.l')::jsonb,
  'A: the same request again answers the same');
select is((select count(*)::int from public.premises_leases where workspace_id = pg_temp.a()), 1, 'A: and made no second lease');
select is((select count(*)::int from public.lease_places where workspace_id = pg_temp.a()), 3, 'A: nor a place twice');

-- ── E: what stays and what the list replaces ───────────────────────────
select set_config('t.l', pg_temp.save(1, current_setting('t.l')::jsonb ->> 'id', 1, '{"notice_months": 3}', 2)::text, true);
select is(pg_temp.names(current_setting('t.l')::jsonb), 'Seat 1, Shared room, Attic', 'E: a payload without the key keeps the places');
select ok(pg_temp.save(1, current_setting('t.l')::jsonb ->> 'id', 1, '{"places": []}', 3) ->> 'error' like '%stale revision%', 'E: a stale revision is refused');
select is((select count(*)::int from public.lease_places where workspace_id = pg_temp.a()), 3, 'E: and the places are untouched');
select set_config('t.l', pg_temp.save(1, current_setting('t.l')::jsonb ->> 'id', 2, '{"starts_on": "2031-01-15"}', 4)::text, true);
select is(jsonb_path_query_array(current_setting('t.l')::jsonb, '$.places[*].from'), '["2031-01-15", "2031-02-01", "2031-01-15"]'::jsonb,
  'E: the start of a draft moves: what was covered from the start moves with it, a day of its own stays');
select is(pg_temp.why(pg_temp.save(1, current_setting('t.l')::jsonb ->> 'id', 3, '{"starts_on": "2031-03-01"}', 5)), 'DKG11 places[1].from before_start',
  'E: a start after the first day of a place is refused');
select set_config('t.l', pg_temp.save(1, current_setting('t.l')::jsonb ->> 'id', 3, jsonb_build_object('places', jsonb_build_array(pg_temp.p('level', 'First floor'))), 6)::text, true);
select is(pg_temp.names(current_setting('t.l')::jsonb), 'First floor', 'E: the list replaces the places');
select set_config('t.l', pg_temp.save(1, current_setting('t.l')::jsonb ->> 'id', 4, '{"places": []}', 7)::text, true);
select is(current_setting('t.l')::jsonb -> 'places', '[]'::jsonb, 'E: an empty list clears them');

-- ── B: one lease ───────────────────────────────────────────────────────
select set_config('t.r', pg_temp.draft('Refused', jsonb_build_array(pg_temp.p('office', 'Studio'), pg_temp.p('level', 'Ground floor')), 10)::text, true);
select is(current_setting('t.r')::jsonb ->> 'error', 'Studio is part of Ground floor', 'B: a room and its floor in one lease: refused by name');
select is(current_setting('t.r')::jsonb -> 'detail', jsonb_build_object('field', 'places', 'reason', 'part_of',
  'place', jsonb_build_object('kind', 'office', 'id', pg_temp.at('Studio'), 'name', 'Studio', 'path', jsonb_build_array('Main house', 'Ground floor', 'Studio')),
  'other', jsonb_build_object('kind', 'level', 'id', pg_temp.at('Ground floor'), 'name', 'Ground floor', 'path', jsonb_build_array('Main house', 'Ground floor'))),
  'B: with both places for the app');
select is(pg_temp.draft('Refused', jsonb_build_array(pg_temp.p('site', 'default site'), pg_temp.p('level', 'Ground floor')), 11) ->> 'error',
  'Ground floor is part of Main house', 'B: a floor that says no site belongs to the default site');
select is(pg_temp.draft('Refused', jsonb_build_array(pg_temp.p('site', 'Annex'), pg_temp.p('office', 'Attic')), 12) ->> 'error',
  'Attic is part of Annex', 'B: a room and the site of its floor');
select is(pg_temp.draft('Refused', jsonb_build_array(pg_temp.p('seat', 'Seat 1'), pg_temp.p('office', 'Studio')), 13) ->> 'error',
  'Seat 1 is part of Studio', 'B: a seat and the room of its table');
select set_config('t.r', pg_temp.draft('Refused', jsonb_build_array(pg_temp.p('office', 'Studio'), pg_temp.p('office', 'Studio')), 14)::text, true);
select is(pg_temp.why(current_setting('t.r')::jsonb), 'DKG11 places twice', 'B: the same place twice');
select is(current_setting('t.r')::jsonb ->> 'error', 'Studio is named twice for the same time', 'B: by its name');
select set_config('t.r', pg_temp.draft('Refused', jsonb_build_array(pg_temp.p('office', 'Attic'), pg_temp.p('office', 'Foreign room')), 15)::text, true);
select is(pg_temp.why(current_setting('t.r')::jsonb), 'DKG11 places[1].id unknown', 'B: a room of another business is refused');
select ok(current_setting('t.r') not like '%Foreign%', 'B: without a word on its name');
select is(pg_temp.why(pg_temp.draft('Refused', jsonb_build_array(jsonb_build_object('kind', 'office', 'id', pg_temp.u(77))), 16)),
  'DKG11 places[0].id unknown', 'B: so is a place that does not exist');
select is(pg_temp.why(pg_temp.draft('Refused', jsonb_build_array(pg_temp.p('desk', 'Studio')), 17)), 'DKG11 places[0].id unknown', 'B: and a room said to be a table');
select is(pg_temp.why(pg_temp.draft('Refused', jsonb_build_array(pg_temp.p('garden', 'Studio')), 18)), 'DKG11 places[0].kind unknown', 'B: a kind nobody knows');
select is(pg_temp.why(pg_temp.draft('Refused', '[{"kind": "office", "id": "studio"}]', 19)), 'DKG11 places[0].id malformed', 'B: an id that is none');
select is(pg_temp.why(pg_temp.draft('Refused', '{"kind": "office"}', 20)), 'DKG11 places malformed', 'B: places that are no list');
select is(pg_temp.why(pg_temp.draft('Refused', jsonb_build_array(pg_temp.p('office', 'Studio') || '{"from": "2031-02-30"}'), 21)),
  'DKG11 places[0].from malformed', 'B: a day that does not exist');
select is(pg_temp.draft('Refused', jsonb_build_array(pg_temp.p('office', 'Studio', '2030-12-31')), 22) ->> 'error',
  'Studio cannot be covered before the lease starts', 'B: a place from before the lease');
select is(pg_temp.draft('Refused', jsonb_build_array(pg_temp.p('office', 'Studio', '2031-03-01', '2031-02-28')), 23) ->> 'error',
  'Studio cannot be covered until a day before it begins', 'B: an end before the beginning');
select is((select count(*)::int from public.premises_leases where workspace_id = pg_temp.a()), 1, 'B: readback: no refusal left a lease');
select is((select count(*)::int from public.lease_places where workspace_id = pg_temp.a()), 0, 'B: nor a place');
select is(pg_temp.names(pg_temp.draft('In turns', jsonb_build_array(pg_temp.p('office', 'Attic', '2031-01-01', '2031-03-31'),
  pg_temp.p('level', 'First floor', '2031-04-01', '2031-06-30'), pg_temp.p('office', 'Attic', '2031-07-01')), 24)), 'First floor, Attic, Attic',
  'B: the room, then its floor, then the room again: one after the other is allowed');

-- ── C: two leases ──────────────────────────────────────────────────────
select set_config('t.one', pg_temp.activate(pg_temp.save(1, pg_temp.draft('Rue Haute', jsonb_build_array(pg_temp.p('office', 'Studio')), 30) ->> 'id', 1,
  '{"fixed_until": "2031-03-31"}', 31), 32)::text, true);
select is(current_setting('t.one')::jsonb ->> 'status', 'active', 'C: the first lease runs and covers the Studio');
select set_config('t.r', pg_temp.draft('Second', jsonb_build_array(pg_temp.p('office', 'Studio', '2031-05-01', '2031-08-31')), 33)::text, true);
select is(current_setting('t.r')::jsonb ->> 'error', 'Studio is already covered by the lease "Rue Haute"',
  'C: the same room in a second lease; the fixed term of the first does not end it');
select is(current_setting('t.r')::jsonb #- '{detail,place}' #- '{detail,other}' -> 'detail', jsonb_build_object('field', 'places', 'reason', 'covered',
  'lease', jsonb_build_object('id', current_setting('t.one')::jsonb ->> 'id', 'premises', 'Rue Haute', 'supplier_name', 'SCI Les Halles'),
  'from', '2031-05-01', 'to', '2031-08-31'), 'C: with that lease and the time both cover');
select is(pg_temp.draft('Second', jsonb_build_array(pg_temp.p('level', 'Ground floor')), 34) ->> 'error',
  'Studio is part of Ground floor, and the lease "Rue Haute" covers it already', 'C: nor its floor');
select is(pg_temp.draft('Second', jsonb_build_array(pg_temp.p('site', 'default site')), 35) ->> 'error',
  'Studio is part of Main house, and the lease "Rue Haute" covers it already', 'C: nor its site, which its floor does not name');
select is(pg_temp.draft('Second', jsonb_build_array(pg_temp.p('desk', 'Long table')), 36) ->> 'error',
  'Long table is part of Studio, which the lease "Rue Haute" covers already', 'C: nor a table inside it');
select is(pg_temp.names(pg_temp.draft('Second', jsonb_build_array(pg_temp.p('office', 'Shared room')), 37)), 'Shared room', 'C: the room beside it is free');
select set_config('t.annex', pg_temp.activate(pg_temp.draft('Annex lease', jsonb_build_array(pg_temp.p('site', 'Annex')), 38), 39)::text, true);
select is(pg_temp.draft('Third', jsonb_build_array(pg_temp.p('office', 'Attic')), 40) ->> 'error',
  'Attic is part of Annex, which the lease "Annex lease" covers already', 'C: a room of a site another lease covers');
select is(pg_temp.draft('Third', jsonb_build_array(pg_temp.p('level', 'First floor')), 41) ->> 'error',
  'First floor is part of Annex, which the lease "Annex lease" covers already', 'C: and a floor of it');
select set_config('t.late', pg_temp.activate(pg_temp.draft('Later on', jsonb_build_array(pg_temp.p('office', 'Shared room', '2032-06-01')), 46), 47)::text, true);
select is(pg_temp.draft('Third', jsonb_build_array(pg_temp.p('office', 'Shared room', '2032-05-01')), 48) #>> '{detail,from}', '2032-06-01',
  'C: a room another lease covers from a later day on is refused from that day');
select is(pg_temp.notice(current_setting('t.late')::jsonb, '2032-01-31', 49) ->> 'status', 'notice_given', 'C: that lease ends before the day comes');
select is(pg_temp.names(pg_temp.draft('Third', jsonb_build_array(pg_temp.p('office', 'Shared room')), 57)), 'Shared room', 'C: then it never covered the room');
select set_config('t.one', pg_temp.notice(current_setting('t.one')::jsonb, '2031-06-30', 42)::text, true);
select is(current_setting('t.one')::jsonb ->> 'status', 'notice_given', 'C: the first lease is given notice for 30 June');
select is(pg_temp.why(pg_temp.draft('Next', jsonb_build_array(pg_temp.p('office', 'Studio')), 43, '2031-06-30')), 'DKG11 places covered',
  'C: its last day is still its own');
select set_config('t.next', pg_temp.draft('Next', jsonb_build_array(pg_temp.p('office', 'Studio')), 44, '2031-07-01')::text, true);
select is(pg_temp.activate(current_setting('t.next')::jsonb, 45) ->> 'status', 'active', 'C: the next lease takes the room from the day after');

-- ── D: becoming active ─────────────────────────────────────────────────
select set_config('t.d1', pg_temp.draft('Draft one', jsonb_build_array(pg_temp.p('desk', 'Long table', '2032-01-01', '2032-06-30')), 50, '2031-01-01')::text, true);
select is(pg_temp.why(current_setting('t.d1')::jsonb), 'DKG11 places covered', 'D: a draft is checked against the running leases when it is saved');
select set_config('t.d1', pg_temp.draft('Draft one', jsonb_build_array(pg_temp.p('office', 'Shared room')), 51)::text, true);
select set_config('t.d2', pg_temp.draft('Draft two', jsonb_build_array(pg_temp.p('office', 'Shared room')), 52)::text, true);
select is(pg_temp.names(current_setting('t.d2')::jsonb), 'Shared room', 'D: a draft blocks nobody: two drafts name one room');
select is(pg_temp.activate(current_setting('t.d1')::jsonb, 53) ->> 'status', 'active', 'D: the first becomes active');
select is(pg_temp.activate(current_setting('t.d2')::jsonb, 54) ->> 'error', 'Shared room is already covered by the lease "Draft one"', 'D: the second does not');
select is((select status || revision from public.premises_leases where id = (current_setting('t.d2')::jsonb ->> 'id')::uuid), 'draft1', 'D: readback: it is still a draft');
select is((select count(*)::int from public.expense_schedules where contract_id = (current_setting('t.d2')::jsonb ->> 'id')::uuid), 0, 'D: and no rent was planned');
select set_config('t.d1', pg_temp.save(1, current_setting('t.d1')::jsonb ->> 'id', 2, jsonb_build_object('places',
  jsonb_build_array(pg_temp.p('office', 'Shared room', '2031-01-01', '2031-01-31'))), 55)::text, true);
select is(pg_temp.save(1, current_setting('t.d2')::jsonb ->> 'id', 1, jsonb_build_object('places',
  jsonb_build_array(pg_temp.p('office', 'Shared room', '2031-02-01'))), 56) ->> 'revision', '2', 'D: a running lease gives the room back early, and the second may have it');

-- ── F: rights ──────────────────────────────────────────────────────────
select ok(pg_temp.save(2, current_setting('t.d2')::jsonb ->> 'id', 2, '{"places": []}', 60) ->> 'error' like '%may not manage the lease%', 'F: a member without the right changes nothing');
select ok(pg_temp.run_as(2, format('select public.premises_leases_v1(%L)', pg_temp.a())) ->> 'error' like '%may not read the lease%', 'F: nor reads the leases');
select is(pg_temp.run_as(2, 'select to_jsonb(count(*)) from public.lease_places'), '0'::jsonb, 'F: nor a place of one');
select isnt(pg_temp.run_as(4, 'select to_jsonb(count(*)) from public.lease_places'), '0'::jsonb, 'F: who sees the finances reads them');
select is(pg_temp.run_as(1, 'with gone as (delete from public.lease_places returning 1) select to_jsonb(count(*)) from gone') ->> 'code', '42501', 'F: nobody writes the table directly');

-- ── G: a place that is gone ────────────────────────────────────────────
select set_config('t.g', pg_temp.save(1, current_setting('t.l')::jsonb ->> 'id', 5, jsonb_build_object('places',
  jsonb_build_array(pg_temp.p('office', 'Shared room', '2031-02-01'))), 70)::text, true);
do $do$ begin perform pg_temp.run_as(1, format('select to_jsonb(public.delete_plan_object(%L, %L)::text)', 'office', pg_temp.at('Shared room'))); end $do$;
select is((select count(*)::int from public.offices where id = pg_temp.at('Shared room')), 0, 'G: a room a lease covers may be deleted from the plan');
select set_config('t.g', pg_temp.save(1, current_setting('t.g')::jsonb ->> 'id', 6, '{"notice_months": 2}', 71)::text, true);
select is(current_setting('t.g')::jsonb -> 'places' -> 0, jsonb_build_object('kind', 'office', 'id', pg_temp.at('Shared room'), 'name', null, 'path', '[]'::jsonb,
  'from', '2031-02-01', 'to', null), 'G: the lease keeps it with its id and without a name');
select is(pg_temp.save(1, current_setting('t.g')::jsonb ->> 'id', 7, jsonb_build_object('places', current_setting('t.g')::jsonb -> 'places'), 72) -> 'places',
  current_setting('t.g')::jsonb -> 'places', 'G: and the list may be saved again as it was read');

-- ── H: the first amount of a draft ─────────────────────────────────────
select set_config('t.h', pg_temp.save(1, null, 0, jsonb_build_object('supplier_id', pg_temp.u(91), 'premises', 'With an amount',
  'starts_on', '2035-01-01', 'first_amount_cents', 125000, 'first_every_months', 3), 80)::text, true);
select is(current_setting('t.h')::jsonb -> 'first_amount_cents', '125000'::jsonb, 'H: a draft keeps the first amount that was typed');
select is(current_setting('t.h')::jsonb -> 'first_every_months', '3'::jsonb, 'H: and how often it is paid');
select set_config('t.h', pg_temp.save(1, current_setting('t.h')::jsonb ->> 'id', 1, '{"notice_months": 2}', 81)::text, true);
select is(current_setting('t.h')::jsonb -> 'first_amount_cents', '125000'::jsonb, 'H: a payload without the keys keeps the amount');
select is(current_setting('t.h')::jsonb -> 'first_every_months', '3'::jsonb, 'H: and how often');
select is(pg_temp.why(pg_temp.save(1, current_setting('t.h')::jsonb ->> 'id', 2, '{"first_amount_cents": 0}', 82)),
  'DKG11 first_amount_cents out_of_range', 'H: an amount of nothing is refused');
select is(pg_temp.why(pg_temp.save(1, current_setting('t.h')::jsonb ->> 'id', 2, '{"first_amount_cents": "a lot"}', 83)),
  'DKG11 first_amount_cents out_of_range', 'H: so is a word');
select is(pg_temp.why(pg_temp.save(1, current_setting('t.h')::jsonb ->> 'id', 2, '{"first_every_months": 2}', 84)),
  'DKG11 first_every_months out_of_range', 'H: and every two months');
select is((select first_amount_cents || ' ' || first_every_months || ' ' || revision from public.premises_leases
  where id = (current_setting('t.h')::jsonb ->> 'id')::uuid), '125000 3 2', 'H: readback: the refusals changed nothing');
select set_config('t.h', pg_temp.save(1, current_setting('t.h')::jsonb ->> 'id', 2, '{"first_amount_cents": "", "first_every_months": null}', 85)::text, true);
select is(current_setting('t.h')::jsonb -> 'first_amount_cents', 'null'::jsonb, 'H: an empty amount clears it');
select is(current_setting('t.h')::jsonb -> 'first_every_months', 'null'::jsonb, 'H: and null clears how often');
select set_config('t.h', pg_temp.save(1, current_setting('t.h')::jsonb ->> 'id', 3, '{"first_amount_cents": 90000, "first_every_months": 1}', 86)::text, true);
select is(pg_temp.run_as(1, format('select public.premises_leases_v1(%L)', pg_temp.a())) #> '{leases,0,first_amount_cents}', '90000'::jsonb,
  'H: the list of the leases gives it too');
select set_config('t.h', pg_temp.activate(current_setting('t.h')::jsonb, 87)::text, true);
select is(current_setting('t.h')::jsonb ->> 'status', 'active', 'H: the first term makes the lease active');
select is((select num_nonnulls(first_amount_cents, first_every_months) from public.premises_leases
  where id = (current_setting('t.h')::jsonb ->> 'id')::uuid), 0, 'H: and clears both, for the term says them now');
select is(pg_temp.why(pg_temp.save(1, current_setting('t.h')::jsonb ->> 'id', 5, '{"first_amount_cents": 1000}', 88)),
  'DKG11 first_amount_cents not_draft', 'H: a running lease takes no first amount');
select is(pg_temp.why(pg_temp.save(1, current_setting('t.h')::jsonb ->> 'id', 5, '{"first_every_months": 1}', 89)),
  'DKG11 first_every_months not_draft', 'H: nor how often');
select is(pg_temp.save(1, current_setting('t.h')::jsonb ->> 'id', 5, '{"notice_months": 4}', 90) ->> 'revision', '6', 'H: anything else is amended as before');

select * from finish();
rollback;
