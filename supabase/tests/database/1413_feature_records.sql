-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What stays stored when a function is switched off: how many records it has, of this business only, for whoever may switch
-- functions. And the businesses that rent places out while the pages of money, which a rental now needs, are off. Rolled back.
begin;
select plan(26);

create function pg_temp.u(p_n int) returns uuid language sql immutable as $f$
  select ('00000000-0000-4000-8000-0000141' || lpad(p_n::text, 5, '0'))::uuid $f$;
grant execute on function pg_temp.u(int) to authenticated;
create function pg_temp.act(p_n int) returns void language sql as $f$
  select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(p_n), 'role', 'authenticated')::text, true) $f$;
create function pg_temp.flags(p_n int) returns jsonb language sql stable as $f$
  select feature_flags from public.workspaces where id = pg_temp.u(p_n) $f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'kept' || n || '@records.test', '', now(), now(), now()
  from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
select pg_temp.u(n), 'Kept ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), f::jsonb
  from (values
    (10, '{"services": true, "sessions": true}'),
    (11, '{"services": true, "sessions": true}'),
    -- 20: rents places out, nobody ever chose the pages of money: they are on
    (20, '{"spaceRental": true}'),
    -- 21: rents places out, the pages of money switched off by the owner
    (21, '{"spaceRental": true, "moneyTab": false}'),
    -- 22: the switch is on and no place was ever rented out
    (22, '{"spaceRental": true, "moneyTab": false}'),
    -- 23: places were rented out, and the function is off
    (23, '{"spaceRental": false, "moneyTab": false}')) b(n, f);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
select pg_temp.u(100 + n), pg_temp.u(n), pg_temp.u(1), true, true, 'active' from unnest(array[10, 11, 20, 21, 22, 23]) n;
insert into public.members (id, workspace_id, user_id, status) values (pg_temp.u(210), pg_temp.u(10), pg_temp.u(2), 'active');
-- a record is a row of its business here: what else it points to plays no part in the count
do $bare$
declare
  c record;
  t text;
begin
  foreach t in array array['session_entitlements', 'sessions', 'reservations', 'project_entries'] loop
    execute format('alter table public.%I disable trigger user', t);
    execute format('alter table public.%I enable trigger zz_system_columns_stamp', t);
    for c in select conname from pg_constraint where conrelid = ('public.' || t)::regclass and contype = 'f' loop
      execute format('alter table public.%I drop constraint %I', t, c.conname);
    end loop;
  end loop;
end $bare$;
-- business 10: three classes, one of them cancelled, and an appointment; business 11: one class
insert into public.sessions (workspace_id, service_id, practitioner_id, starts_at, ends_at, occupied, capacity, origin, state)
select pg_temp.u(b), gen_random_uuid(), gen_random_uuid(), d, d + interval '1 hour', tstzrange(d, d + interval '1 hour'), 8, o, s
  from (values (10, 1, 'single', 'scheduled'), (10, 2, 'single', 'scheduled'), (10, 3, 'timetable', 'cancelled'),
               (10, 4, 'appointment', 'scheduled'), (11, 5, 'single', 'scheduled')) v(b, n, o, s)
 cross join lateral (select timestamptz '2026-03-02 09:00+00' + make_interval(days => n)) t(d);
-- two passes; a membership of the space that stands in the same table is none
insert into public.session_entitlements (workspace_id, member_id, product_id, product, valid_from, state, source_kind, granted_by_member_id)
select pg_temp.u(b), pg_temp.u(100 + b), gen_random_uuid(), '{}', '2026-01-01', 'active', 'grant', pg_temp.u(100 + b)
  from unnest(array[10, 10, 11]) b;
insert into public.reservations (workspace_id, member_id, office_id, starts_at, ends_at, rented)
select pg_temp.u(b), pg_temp.u(100 + b), gen_random_uuid(), '2026-03-02 09:00+00', '2026-03-02 11:00+00', r
  from (values (20, true), (21, true), (21, true), (22, false), (23, true)) v(b, r);
-- one time a member worked, a time without a member, a planned event and a sale
insert into public.project_entries (id, workspace_id, project, kind, label, day, at_time, minutes, sell, worker)
select gen_random_uuid(), pg_temp.u(10), gen_random_uuid(), k, k, date '2026-03-02', timestamptz '2026-03-02 09:00+00', 60, s, w
  from (values ('Time', 50, pg_temp.u(110)), ('Time', 50, null::uuid), ('Event', null, null), ('Sale', 100, null)) v(k, s, w);

-- ── the numbers ──
do $act$ begin perform pg_temp.act(1); end $act$;
set local role authenticated;
select is(public.feature_records_v1(pg_temp.u(10), array['sessions', 'sessionPasses']),
  '[{"feature": "sessionPasses", "records": 2}, {"feature": "sessions", "records": 3}]'::jsonb,
  'three classes and two passes, not those of another business');
select is(public.feature_records_v1(pg_temp.u(11), array['sessionPasses', 'sessions']),
  '[{"feature": "sessionPasses", "records": 1}, {"feature": "sessions", "records": 1}]'::jsonb, 'the other business has its own');
select is(public.feature_records_v1(pg_temp.u(10), array['sessionAppointments']), '[{"feature": "sessionAppointments", "records": 1}]'::jsonb,
  'an appointment is no class, though they share a table');
select is(public.feature_records_v1(pg_temp.u(10), array['sessions', 'sessions']), '[{"feature": "sessions", "records": 3}]'::jsonb,
  'a function asked twice is answered once');
select is(public.feature_records_v1(pg_temp.u(10), array['customerQuotes', 'pdfExport']), '[]'::jsonb,
  'a function without records is not in the answer');
select is(public.feature_records_v1(pg_temp.u(10), array[]::text[]), '[]'::jsonb, 'nothing asked, nothing said');
select is(public.feature_records_v1(pg_temp.u(21), array['spaceRental', 'placeBooking']), '[{"feature": "spaceRental", "records": 2}]'::jsonb,
  'a rental is no booking of a member');
select is(public.feature_records_v1(pg_temp.u(22), array['spaceRental', 'placeBooking']), '[{"feature": "placeBooking", "records": 1}]'::jsonb,
  'and a booking no rental');
select is(public.feature_records_v1(pg_temp.u(10), array['projectTime']), '[{"feature": "projectTime", "records": 1}]'::jsonb,
  'the time a member recorded counts, not an event, a sale or a time without a member');

-- ── who is refused ──
select throws_ok(format('select public.feature_records_v1(%L, array[''sessions'', ''noSuchFunction''])', pg_temp.u(10)), 'DKN02',
  'unknown feature key noSuchFunction', 'an unknown key is refused, not left out');
select throws_ok(format('select public.feature_records_v1(%L, array[null]::text[])', pg_temp.u(10)), 'DKN02', null, 'so is none at all');
select throws_ok($$select * from public.feature_record_sources()$$, '42501', null, 'the list of the tables is not for callers');
reset role;
do $act$ begin perform pg_temp.act(2); end $act$;
set local role authenticated;
select throws_ok(format('select public.feature_records_v1(%L, array[''sessions''])', pg_temp.u(10)), 'DKN01',
  'only an owner changes the features', 'a member who may not switch functions gets the refusal of the switch');
select throws_ok(format('select public.feature_records_v1(%L, array[''sessions''])', pg_temp.u(11)), 'DKN01', null, 'and so does a stranger');
reset role;
select is(has_function_privilege('anon', 'public.feature_records_v1(uuid, text[])', 'execute'), false, 'nobody asks without an account');

-- ── the list ──
select is((select count(*)::int from public.feature_record_sources() s
            where not exists (select 1 from public.feature_registry_entries e where e.feature_key = s.feature_key)), 0,
  'every line names a function of the registry');
select is((select string_agg(s.table_name, ', ' order by s.table_name collate "C") from public.feature_record_sources() s
            where not exists (select 1 from public.export_tables t where t.table_name = s.table_name)
              and s.table_name not in ('invoices', 'reservations', 'services')), null,
  'every table is in the export of the business; the three it writes on sheets of their own are named here');
select is((select count(*)::int from (select table_name, only_rows from public.feature_record_sources()
             group by table_name, only_rows having count(*) > 1) twice), 0, 'no rows belong to two functions');
do $act$ begin perform pg_temp.act(1); end $act$;
set local role authenticated;
select lives_ok(format('select public.feature_records_v1(%L, (select array_agg(key) from jsonb_object_keys(public.feature_registry()) key))', pg_temp.u(10)),
  'every line of the list can be counted');
reset role;

-- ── the businesses that rent places out ──
create temp table before_upgrade as select id, feature_flags from public.workspaces;
-- BEGIN UPGRADE 1413_feature_records.sql
-- Every business that rents places out and has switched the pages of money off: it goes on as it is under the mark, until the
-- owner has answered on Features. The pages of money are on where nobody ever chose, so there is nothing to switch on, and a
-- business that never rented a place out is not asked.
do $rentals$
declare
  r record;
begin
  perform set_config('deskilo.feature_marks', 'write', true);
  for r in select w.id from public.workspaces w
            where public.feature_effective_in(w.feature_flags || '{"spaceRentalWithoutNeeds": true}', 'spaceRental')
              and not public.feature_effective_in(w.feature_flags, 'spaceRental')
              and exists (select 1 from public.reservations b where b.workspace_id = w.id and b.rented)
            order by w.id loop
    raise notice 'business % function spaceRental: marked (moneyTab)', r.id;
    update public.workspaces w set feature_flags = w.feature_flags || '{"spaceRentalWithoutNeeds": true}' where w.id = r.id;
  end loop;
  perform set_config('deskilo.feature_marks', '', true);
end $rentals$;
-- END UPGRADE
select is(pg_temp.flags(20), (select feature_flags from before_upgrade where id = pg_temp.u(20)), 'where nobody chose the pages of money they are on');
select is(public.feature_effective(pg_temp.u(20), 'spaceRental'), true, 'and places are rented out as before');
select is(pg_temp.flags(21), (select feature_flags || '{"spaceRentalWithoutNeeds": true}' from before_upgrade where id = pg_temp.u(21)),
  'where the owner switched them off the mark is all that is written');
select is(array[public.feature_effective(pg_temp.u(21), 'spaceRental'), public.feature_effective(pg_temp.u(21), 'moneyTab')], array[true, false],
  'the rentals stay to be seen and the switch of the owner stays off');
select is(pg_temp.flags(22), (select feature_flags from before_upgrade where id = pg_temp.u(22)), 'without a rental nothing is asked');
select is(public.feature_effective(pg_temp.u(22), 'spaceRental'), false, 'and the function is off with its need');
select is(pg_temp.flags(23), (select feature_flags from before_upgrade where id = pg_temp.u(23)), 'nor where the function is off');

select * from finish();
rollback;
