-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- The figures the Overview of a small business shows. Yoga Lumen has five people and one membership sold, two accounts in
-- euros with a transfer between them, and a class of twelve places with four taken. The figures count a person once,
-- leave out who has neither plan nor running membership, add the accounts of one currency without what only moved
-- between them, count the classes of seven days of the business's calendar and the passes that end soon; each behind the
-- right that opens its list, alone and through the batch.
begin;
select plan(45);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-0000899' || lpad(n::text, 5, '0'))::uuid $$;
create function pg_temp.today() returns date language sql stable as $$ select (now() at time zone 'Europe/Paris')::date $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'lumen' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags) values
  (pg_temp.u(101), 'Yoga Lumen', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'dev',
   '{"workspaceOverview": true, "sessions": true, "sessionPasses": true, "invoiceCreditNotes": true, "standaloneInvoicing": true, "moneyTab": true, "invoicing": true, "bankImport": true, "customRoles": true}'),
  (pg_temp.u(102), 'Elsewhere', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4), 'dev',
   '{"workspaceOverview": true, "sessions": true, "sessionPasses": true, "invoiceCreditNotes": true, "standaloneInvoicing": true}');
-- the owner, a teacher who reads the analytics and the rosters, one who reads the analytics alone, and two clients
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, managed_name, subscription_pct, overage_policy, origin) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '', 0, 'blocked', 'founder'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '', 0, 'blocked', 'invited'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '', 0, 'blocked', 'invited'),
  (pg_temp.u(204), pg_temp.u(101), null, false, false, 'active', 'Mia', 0, 'blocked', 'guest'),
  (pg_temp.u(205), pg_temp.u(101), null, false, false, 'active', 'Noé', 0, 'blocked', 'guest'),
  (pg_temp.u(299), pg_temp.u(102), pg_temp.u(4), true, true, 'active', '', 50, 'blocked', 'founder');
insert into public.workspace_roles (id, workspace_id, key, permissions) values
  (pg_temp.u(251), pg_temp.u(101), 'teacher', array['viewAnalytics', 'viewRoster']),
  (pg_temp.u(252), pg_temp.u(101), 'analyst', array['viewAnalytics']);
insert into public.workspace_role_members (workspace_id, role_id, member_id) values
  (pg_temp.u(101), pg_temp.u(251), pg_temp.u(202)), (pg_temp.u(101), pg_temp.u(252), pg_temp.u(203));

create function pg_temp.as_user(n int) returns void language sql as $$
  select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true) $$;
-- One function of the figures as the person n: its answer, or the code it was refused with.
create function pg_temp.fig(n int, p_fn text, p_ws int default 101, p_from text default null, p_to text default null) returns jsonb language plpgsql as $$
declare v jsonb; v_m text := to_char(pg_temp.today(), 'YYYY-MM');
begin
  perform pg_temp.as_user(n);
  if p_fn like '%\_v1' then execute format('select public.%I($1)', p_fn) into v using pg_temp.u(p_ws);
  else execute format('select public.%I($1, $2, $3)', p_fn) into v using pg_temp.u(p_ws), coalesce(p_from, v_m), coalesce(p_to, v_m); end if;
  return v;
exception when others then return jsonb_build_object('refused', sqlstate);
end $$;
-- One metric through the batch as the person n, with the version the app reads; null names none.
create function pg_temp.batch(n int, p_metric text, p_fn text, p_version int default null) returns jsonb language plpgsql as $$
declare v_m text := to_char(pg_temp.today(), 'YYYY-MM');
begin
  perform pg_temp.as_user(n);
  return public.bi_query_batch_v1(pg_temp.u(101), jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('request_key', 'k',
    'metric_id', p_metric, 'function', p_fn, 'metric_version', p_version, 'from_month', v_m, 'to_month', v_m)))) #> '{results,0}';
exception when others then return jsonb_build_object('refused', sqlstate);
end $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── the memberships ──
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, price_minor, currency) values
  (pg_temp.u(901), pg_temp.u(101), 'membership', 'Unlimited', null, null, 9000, 'EUR'),
  (pg_temp.u(902), pg_temp.u(101), 'session_pass', 'Ten classes', 10, 180, 12000, 'EUR'),
  (pg_temp.u(903), pg_temp.u(102), 'session_pass', 'Their pass', 10, 180, 12000, 'EUR');
-- What the member p_member holds of the product p_product: from and until are days from today.
create function pg_temp.holds(p_id int, p_member int, p_product int, p_left int, p_from int, p_until int, p_state text default 'active') returns void language sql as $$
  insert into public.session_entitlements (id, workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until, state, source_kind, granted_by_member_id, grant_reason)
  select pg_temp.u(p_id), p.workspace_id, pg_temp.u(p_member), p.id, jsonb_build_object('kind', p.kind, 'name', p.name, 'sessions', p.sessions),
         p_left, pg_temp.today() + p_from, pg_temp.today() + p_until, p_state, 'grant', case p.workspace_id when pg_temp.u(101) then pg_temp.u(201) else pg_temp.u(299) end, 'test'
    from public.session_entitlement_products p where p.id = pg_temp.u(p_product) $$;
do $$ begin perform pg_temp.holds(1001, 204, 901, null, -10, 20); end $$;

select is(pg_temp.fig(1, 'kpi_memberships_current') ->> 'value', '1', 'one membership sold is one');
select is(pg_temp.fig(1, 'kpi_memberships_current') ->> 'people', '5', 'the five people are a line of their own');
select is(pg_temp.fig(1, 'kpi_memberships_current') ->> 'version', '2', 'the answer says it is the second version of the figure');
update public.members set subscription_pct = 50 where id = pg_temp.u(204);
select is(pg_temp.fig(1, 'kpi_memberships_current') ->> 'value', '1', 'somebody with a plan and a studio membership counts once');
update public.members set subscription_pct = 40 where id = pg_temp.u(203);
select is(pg_temp.fig(1, 'kpi_memberships_current') ->> 'value', '2', 'a plan above 0 is a membership');
update public.members set subscription_pct = 0 where id in (pg_temp.u(203), pg_temp.u(204));
do $$ begin perform pg_temp.holds(1002, 205, 901, null, 1, 30); perform pg_temp.holds(1003, 203, 901, null, -30, -1);
  perform pg_temp.holds(1004, 202, 901, null, -1, 30, 'pending'); end $$;
select is(pg_temp.fig(1, 'kpi_memberships_current') ->> 'value', '1', 'one that begins tomorrow, one that ended yesterday and one not settled do not count');
insert into public.session_entitlement_freezes (workspace_id, entitlement_id, from_date, to_date, request_id)
values (pg_temp.u(101), pg_temp.u(1001), pg_temp.today(), pg_temp.today() + 2, gen_random_uuid());
select is(pg_temp.fig(1, 'kpi_memberships_current') ->> 'value', '0', 'a membership frozen today is paused and does not count');
delete from public.session_entitlement_freezes where entitlement_id = pg_temp.u(1001);
update public.members set status = 'paused' where id = pg_temp.u(204);
select is(pg_temp.fig(1, 'kpi_memberships_current') - array['computed_at', 'kpi', 'from', 'to', 'currency', 'version', 'quality', 'reasons'],
  '{"value": 0, "count": 0, "people": 4}', 'a paused person is neither a membership nor one of the people');
update public.members set status = 'active' where id = pg_temp.u(204);
select is(pg_temp.batch(1, 'people.active_memberships_current', 'kpi_memberships_current', 2) #>> '{result,value}', '1', 'the batch answers version 2 to an app that reads it');
select is(pg_temp.batch(1, 'people.active_memberships_current', 'kpi_memberships_current', 1) #>> '{metric_version}', '1', 'an app of the last release is answered its own version');
select is(pg_temp.batch(1, 'people.active_memberships_current', 'kpi_memberships_current', 1) #>> '{result,value}', '5', 'with the count that version stands for');
select is(pg_temp.batch(1, 'people.active_memberships_current', 'kpi_memberships_current', 3) ->> 'code', '0A000', 'a version nobody knows is unsupported');

-- ── the bank ──
insert into public.bank_statements (id, workspace_id, format, account, currency, source_sha256, period_from, period_to) values
  (pg_temp.u(601), pg_temp.u(101), 'camt053', 'FR-MAIN', 'EUR', repeat('a', 64), '2026-03-01', '2026-03-31'),
  (pg_temp.u(602), pg_temp.u(101), 'camt053', 'FR-SAVE', 'EUR', repeat('b', 64), '2026-03-01', '2026-03-31'),
  (pg_temp.u(603), pg_temp.u(101), 'camt053', 'FR-MAIN', 'EUR', repeat('c', 64), '2026-04-01', '2026-04-30'),
  (pg_temp.u(604), pg_temp.u(101), 'camt053', 'FR-MAIN', 'EUR', repeat('d', 64), '2026-05-01', '2026-05-31'),
  (pg_temp.u(605), pg_temp.u(101), 'camt053', 'CH-MAIN', 'CHF', repeat('e', 64), '2026-05-01', '2026-05-31'),
  (pg_temp.u(606), pg_temp.u(101), 'camt053', 'FR-MAIN', 'EUR', repeat('f', 64), '2026-06-01', '2026-06-30'),
  (pg_temp.u(607), pg_temp.u(101), 'camt053', 'FR-SAVE', 'EUR', repeat('0', 64), '2026-06-10', '2026-06-30');
-- A line of the statement p_st, set aside with p_kind where one is given.
create function pg_temp.line(p_st int, p_pos int, p_amount bigint, p_kind text default null) returns void language plpgsql as $$
declare v_line uuid; v_c uuid;
begin
  insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date, amount_cents, currency, transaction_id, line_hash)
  select s.id, s.workspace_id, s.account, p_pos, s.period_from + p_pos, s.period_from + p_pos, p_amount, s.currency, 'T' || p_st || p_pos, lpad(p_st::text || p_pos, 64, '7')
    from public.bank_statements s where s.id = pg_temp.u(p_st) returning id into v_line;
  if p_kind is null then return; end if;
  insert into public.bank_line_closures (workspace_id, line_id, ending, kind, note, request_id, actor_member_id)
  values (pg_temp.u(101), v_line, 'set_aside', p_kind, 'own_transfer', gen_random_uuid(), pg_temp.u(201)) returning id into v_c;
  update public.bank_statement_lines set state = 'set_aside', closure_id = v_c where id = v_line;
end $$;
do $$ begin
  -- March, two accounts: 405.00 in and 120.00 out (20.00 of it a fee set aside), and 200.00 moved from one to the other
  perform pg_temp.line(601, 1, 30500); perform pg_temp.line(601, 2, -10000); perform pg_temp.line(601, 3, -2000, 'bank_fee');
  perform pg_temp.line(601, 4, -20000, 'own_transfer'); perform pg_temp.line(602, 5, 20000, 'own_transfer'); perform pg_temp.line(602, 6, 10000);
  -- April, one account; May, one per currency; June, one of the two begins on the tenth
  perform pg_temp.line(603, 1, 5000); perform pg_temp.line(603, 2, -20000, 'own_transfer');
  perform pg_temp.line(604, 1, 1000); perform pg_temp.line(604, 2, -300, 'own_transfer'); perform pg_temp.line(605, 1, 700);
  perform pg_temp.line(606, 1, 100); perform pg_temp.line(607, 1, 200);
end $$;
create function pg_temp.sums(p_month text) returns jsonb language sql as $$ select pg_temp.fig(1, 'kpi_bank_movements', 101, p_month, p_month) -> 'currencies' $$;
select is(pg_temp.sums('2026-03') -> 0 ->> 'in_minor', '40500', 'two accounts in euros: 405.00 came in, without the transfer between them');
select is(pg_temp.sums('2026-03') -> 0 ->> 'out_minor', '12000', 'and 120.00 went out; a fee set aside stays counted, whatever its note says');
select is((pg_temp.sums('2026-03') -> 0) - array['in_minor', 'out_minor', 'unexplained_in_minor', 'unexplained_out_minor'],
  '{"currency": "EUR", "accounts": 2, "covers_period": true, "own_transfers_left_out": true}', 'the sum says what was added and what was left out');
select is(pg_temp.sums('2026-03') -> 0 ->> 'unexplained_in_minor', '40500', 'the lines nobody explained are added too');
select is(pg_temp.fig(1, 'kpi_bank_movements', 101, '2026-03', '2026-03') #>> '{accounts,0,out_minor}', '32000', 'an account alone still answers with its transfer');
select is(pg_temp.sums('2026-04'), '[{"currency": "EUR", "accounts": 1, "covers_period": true, "own_transfers_left_out": false, "in_minor": "5000", "out_minor": "20000", "unexplained_in_minor": "5000", "unexplained_out_minor": "0"}]',
  'one account in euros keeps its transfer, as its own figure does');
select is((select jsonb_agg(x ->> 'currency' || ' ' || (x ->> 'in_minor') || ' ' || (x ->> 'out_minor') order by x ->> 'currency') from jsonb_array_elements(pg_temp.sums('2026-05')) x),
  '["CHF 700 0", "EUR 1000 300"]', 'two currencies are two sums, and neither leaves anything out');
select is(pg_temp.sums('2026-06') -> 0 ->> 'covers_period', 'false', 'a sum with an account whose statements begin later says so');

-- ── the classes of the coming days ──
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 0, 30, 'class', 12, 'on_site'), (pg_temp.u(302), pg_temp.u(102), 'Theirs', 0, 30, 'class', 12, 'on_site');
insert into public.session_rule_versions (workspace_id, service_id, version, rules) values
  (pg_temp.u(101), pg_temp.u(301), 1, '{}'), (pg_temp.u(102), pg_temp.u(302), 1, '{}');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio', 'yoga', 12), (pg_temp.u(402), pg_temp.u(102), 'Theirs', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(501), pg_temp.u(101), 'Ana'), (pg_temp.u(502), pg_temp.u(102), 'Bo');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301)), (pg_temp.u(102), pg_temp.u(502), pg_temp.u(302));
-- A class of the business p_ws at the wall time p_at of its own clock.
create function pg_temp.class(p_id int, p_ws int, p_at timestamp, p_places int, p_state text default 'scheduled', p_origin text default 'single') returns void language sql as $$
  insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
  values (pg_temp.u(p_id), pg_temp.u(p_ws), pg_temp.u(200 + p_ws), pg_temp.u(400 + p_ws), pg_temp.u(300 + p_ws), p_at at time zone 'Europe/Paris', (p_at at time zone 'Europe/Paris') + interval '30 minutes', p_places, p_origin, p_state) $$;
do $$ begin
  perform pg_temp.class(701, 101, pg_temp.today() + time '18:00', 12);
  perform pg_temp.class(702, 101, pg_temp.today() + 7 + time '00:30', 9);
  perform pg_temp.class(703, 101, pg_temp.today() + 2 + time '10:00', 8, 'cancelled');
  perform pg_temp.class(704, 101, pg_temp.today() + 3 + time '10:00', 1, 'scheduled', 'appointment');
  perform pg_temp.class(705, 102, pg_temp.today() + 1 + time '10:00', 12);
end $$;
insert into public.session_bookings (id, workspace_id, session_id, member_id, state, waiting_position, rule_version)
select pg_temp.u(800 + n), pg_temp.u(101), pg_temp.u(701), pg_temp.u(200 + n), case n when 5 then 'waiting' else 'booked' end, case n when 5 then 1 end, 1 from generate_series(1, 5) n;
select is(pg_temp.fig(1, 'kpi_class_places') - array['computed_at', 'kpi', 'from', 'to', 'currency', 'quality', 'reasons'],
  '{"version": 1, "value": 4, "count": 1, "places": 12, "days": 7}',
  '4 of 12 places: no waiting list, no cancelled class, no appointment, no eighth day and no other business');
do $$ begin perform pg_temp.class(706, 101, pg_temp.today() + 6 + time '23:30', 10); end $$;
select is(pg_temp.fig(1, 'kpi_class_places') ->> 'places', '22', 'a class at 23:30 of the seventh day counts');
select is(pg_temp.fig(2, 'class_places_ahead_v1') #> '{classes,0}' ->> 'taken', '4', 'the list names each class with its places');
select is((select sum((c ->> 'places')::int)::int from jsonb_array_elements(pg_temp.fig(2, 'class_places_ahead_v1') -> 'classes') c), 22, 'and adds up to the figure');
-- The clock of Paris goes forward on the last Sunday of March and back on the last Sunday of October: the seventh day is
-- whole in both weeks. Next year's Sundays, so that no class of the days around today is among them.
create function pg_temp.clock_change(p_month int) returns date language sql stable as $$
  select m - extract(dow from m)::int from (select make_date(extract(year from pg_temp.today())::int + 1, p_month, 31) as m) x $$;
do $$ declare v_spring date := pg_temp.clock_change(3); v_autumn date := pg_temp.clock_change(10); begin
  perform pg_temp.class(711, 101, v_spring + 3 + time '23:30', 5); perform pg_temp.class(712, 101, v_spring + 4 + time '00:30', 6);
  perform pg_temp.class(713, 101, v_autumn + 3 + time '23:30', 5); perform pg_temp.class(714, 101, v_autumn + 4 + time '00:30', 6);
end $$;
select is((select array_agg(c.session_id) from public.class_places_on_days(pg_temp.u(101), pg_temp.clock_change(3) - 3, 7) c), array[pg_temp.u(711)], 'over the change to summer time the seventh day ends at its own midnight');
select is((select array_agg(c.session_id) from public.class_places_on_days(pg_temp.u(101), pg_temp.clock_change(10) - 3, 7) c), array[pg_temp.u(713)], 'and over the change back');

-- ── the passes that end soon ──
do $$ begin
  perform pg_temp.holds(1101, 204, 902, 2, -5, 100); perform pg_temp.holds(1102, 204, 902, 3, -5, 100);
  perform pg_temp.holds(1103, 205, 902, 8, -5, 14); perform pg_temp.holds(1104, 205, 902, 8, -5, 15);
  perform pg_temp.holds(1105, 205, 902, 0, -5, 10); perform pg_temp.holds(1106, 205, 902, 1, -50, -1);
  perform pg_temp.holds(1107, 205, 902, 1, 1, 100); perform pg_temp.holds(1108, 299, 903, 1, -5, 5);
end $$;
select is((select array_agg(p.entitlement_id order by p.entitlement_id) from public.passes_ending_on(pg_temp.u(101), pg_temp.today()) p), array[pg_temp.u(1101), pg_temp.u(1103)],
  'two classes left and fourteen days left are ending; three classes, fifteen days, used up, over and not begun are not');
select is(pg_temp.fig(1, 'kpi_passes_ending') - array['computed_at', 'kpi', 'from', 'to', 'currency', 'quality', 'reasons'],
  '{"version": 1, "value": 2, "count": 2, "max_sessions": 2, "max_days": 14}', 'the figure counts them and says its limits');
select is(pg_temp.fig(1, 'passes_ending_v1') #> '{passes,0}' ->> 'name', 'Noé', 'the list names the person, the one that ends first on top');
select is((pg_temp.fig(1, 'passes_ending_v1') #> '{passes,1}') - array['entitlement_id', 'member_id'],
  jsonb_build_object('name', 'Mia', 'pass', 'Ten classes', 'sessions_left', 2, 'valid_until', pg_temp.today() + 100), 'with the pass, what is left and the last day');

-- ── who may read them ──
select is(pg_temp.fig(2, 'kpi_class_places') ->> 'value', '4', 'a teacher with the rosters reads the places');
select is(pg_temp.fig(2, 'kpi_passes_ending') ->> 'refused', '42501', 'and not the passes, which are read by whoever manages the services');
select is(pg_temp.fig(2, 'passes_ending_v1') ->> 'refused', '42501', 'nor their list');
select is(pg_temp.fig(3, 'kpi_class_places') ->> 'refused', '42501', 'a reader of the analytics alone reads no places');
select is(pg_temp.fig(3, 'class_places_ahead_v1') ->> 'refused', '42501', 'nor their list');
select is(pg_temp.fig(4, 'kpi_class_places') ->> 'refused', '42501', 'the owner of another business is refused the places');
select is(pg_temp.fig(4, 'passes_ending_v1') ->> 'refused', '42501', 'and the passes');
select is(pg_temp.batch(1, 'sessions.places_booked_ahead', 'kpi_class_places', 1) #>> '{result,places}', '22', 'the batch answers the places');
select is(pg_temp.batch(1, 'sessions.passes_ending', 'kpi_passes_ending', 1) #>> '{result,value}', '2', 'and the passes');
select is(pg_temp.batch(2, 'sessions.passes_ending', 'kpi_passes_ending', 1) ->> 'refused', '42501', 'and refuses who may not read them');
select is(pg_temp.batch(4, 'sessions.places_booked_ahead', 'kpi_class_places', 1) ->> 'refused', '42501', 'and another business');
select is((select string_agg(k || ' ' || (public.kpi_registry() #>> array[k, 'permissions']), '; ' order by k)
    from unnest(array['sessions.places_booked_ahead', 'sessions.passes_ending']) k),
  'sessions.passes_ending ["viewAnalytics", "manageServices"]; sessions.places_booked_ahead ["viewAnalytics", "viewRoster"]',
  'the registry asks for the right that opens each list');
update public.workspaces set feature_flags = feature_flags || '{"sessionPasses": false}' where id = pg_temp.u(101);
select is(pg_temp.fig(1, 'kpi_passes_ending') ->> 'refused', 'DKN01', 'with the passes off there is no figure on them');
update public.workspaces set feature_flags = feature_flags || '{"sessions": false}' where id = pg_temp.u(101);
select is(pg_temp.fig(1, 'class_places_ahead_v1') ->> 'refused', 'DKN01', 'with the classes off there is no list of them');
select ok(not has_function_privilege('anon', 'public.passes_ending_v1(uuid)', 'execute')
  and not has_function_privilege('authenticated', 'public.passes_ending_on(uuid, date)', 'execute')
  and not has_function_privilege('authenticated', 'public.class_places_on_days(uuid, date, int)', 'execute'), 'nobody calls the parts that ask no right');

select * from finish();
rollback;
