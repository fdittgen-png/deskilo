-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The jobs of the studio go on after a record that cannot be done. In each of three businesses one record is due, and the one in
-- the middle cannot be written: the first and the last are done, nothing of the middle one stays, and it stands in the record of the
-- jobs with its reason and since when. A second run does nothing twice; once the cause is gone it is done, and the record says that
-- nothing is stuck. For each job: the classes to close, the places offered and the classes below their smallest number, the requests to
-- join, the deposits, the places bought, the notices.
begin;
select plan(36);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005621' || lpad(n::text, 4, '0'))::uuid;
$$;
-- a run of a job as the scheduler makes it: its answer, or the code of the error that ended it
create function pg_temp.run(p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  execute p_sql into v;
  return v;
exception when others then
  return 'ERR ' || sqlstate;
end $f$;
-- what the latest row of a job says is stuck: the number of the test and the reason, or "nothing"
create function pg_temp.stuck(p_job text) returns text language sql as $f$
  select coalesce((select coalesce((select string_agg(replace(f ->> 'item', '00000000-0000-4000-8000-00005621', '') || ' ' || (f ->> 'reason'),
                                                      ', ' order by f ->> 'item' collate "C")
                                      from jsonb_array_elements(r.failures) f), 'nothing')
                     from public.maintenance_runs r where r.job = p_job order by r.finished_at desc limit 1), 'no row');
$f$;
-- since when the first record of the latest row is stuck
create function pg_temp.since(p_job text) returns text language sql as $f$
  select r.failures -> 0 ->> 'since' from public.maintenance_runs r where r.job = p_job order by r.finished_at desc limit 1;
$f$;
-- the rows of a job, and how often the latest was renewed
create function pg_temp.rows(p_job text) returns text language plpgsql as $f$
begin
  return (select count(*) || ' rows, repeated ' || (array_agg(r.repeats order by r.finished_at desc))[1] from public.maintenance_runs r where r.job = p_job);
end $f$;
-- a record named in t.fault cannot be written: what a rule of the database or a refusal of a function does to it
create function pg_temp.fault() returns trigger language plpgsql as $f$
begin
  if position((to_jsonb(new) ->> tg_argv[0]) in current_setting('t.fault', true)) > 0 then
    raise exception 'this record cannot be written' using errcode = current_setting('t.code');
  end if;
  return new;
end $f$;
do $$ begin perform set_config('t.fault', '', true); perform set_config('t.code', '23514', true); end $$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'goeson-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, street, city, postal_code, address, default_locale)
select pg_temp.u(100 + b), 'Studio ' || b, 'DE', 'EUR', 'Europe/Paris', pg_temp.u(1),
       '{"invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "services": true, "sessions": true,
         "sessionPasses": true, "sessionRequests": true, "sessionNotices": true}',
       '{"member": ["makeReservations"]}', 'not_subject', 'Hauptstraße 1', 'Leipzig', '04109', 'Hauptstraße 1, 04109 Leipzig', 'de'
  from generate_series(1, 3) b;
update public.workspaces set vat_regime_confirmed_at = now() where id in (pg_temp.u(101), pg_temp.u(102), pg_temp.u(103));
delete from public.validation_policies where workspace_id in (pg_temp.u(101), pg_temp.u(102), pg_temp.u(103));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + 10 * (n - 1) + b), pg_temp.u(100 + b), pg_temp.u(n), n = 1, n = 1, 'active', '2026-01-01'
  from generate_series(1, 3) b, generate_series(1, 2) n;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery)
select pg_temp.u(300 + b), pg_temp.u(100 + b), 'Yoga', 0, 60, 'class', 5, 'on_site' from generate_series(1, 3) b;
insert into public.session_rule_versions (workspace_id, service_id, version, rules)
select pg_temp.u(100 + b), pg_temp.u(300 + b), 1, '{"no_show_cost": "credit"}' from generate_series(1, 3) b;
insert into public.session_rooms (id, workspace_id, name, kind, capacity)
select pg_temp.u(400 + b), pg_temp.u(100 + b), 'Studio 1', 'yoga', 12 from generate_series(1, 3) b;
insert into public.session_practitioners (id, workspace_id, display_name)
select pg_temp.u(500 + b), pg_temp.u(100 + b), 'Ana' from generate_series(1, 3) b;
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(100 + b), pg_temp.u(500 + b), pg_temp.u(300 + b) from generate_series(1, 3) b;

-- one class in each business, its number and the hours from now to its start
create function pg_temp.classes(p_from int, p_hours numeric, p_state text) returns void language sql as $f$
  insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state, hold_until)
  select pg_temp.u(p_from + b), pg_temp.u(100 + b), pg_temp.u(300 + b), pg_temp.u(500 + b), pg_temp.u(400 + b),
         date_trunc('minute', now()) + make_interval(mins => (60 * p_hours)::int),
         date_trunc('minute', now()) + make_interval(mins => (60 * p_hours)::int + 60), 5, 'single', p_state,
         case when p_state = 'held_for_payment' then now() - interval '1 minute' end
    from generate_series(1, 3) b;
$f$;
-- one booking in each of them
create function pg_temp.bookings(p_from int, p_class int, p_state text) returns void language sql as $f$
  insert into public.session_bookings (id, workspace_id, session_id, member_id, state, rule_version, offered_until, held_until)
  select pg_temp.u(p_from + b), pg_temp.u(100 + b), pg_temp.u(p_class + b), pg_temp.u(210 + b), p_state, 1,
         case when p_state = 'offered' then now() - interval '1 minute' end, case when p_state = 'held' then now() - interval '1 minute' end
    from generate_series(1, 3) b;
$f$;
-- one invoice in each business
create function pg_temp.invoices(p_from int) returns void language sql as $f$
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, period, issued_at, kind, source, service_date, due_on)
  select pg_temp.u(p_from + b), pg_temp.u(100 + b), pg_temp.u(210 + b), pg_temp.u(200 + b), 'G-' || p_from + b, 'Class',
         '[{"label": "Class", "qty": 1, "unit_cents": 1000, "amount_cents": 1000, "vat_percent": 0}]'::jsonb, 1000, 'EUR',
         'Bea', 'Studio', 'Owner', 'sig', null, now(), 'full', 'standalone', public.workspace_today(pg_temp.u(100 + b)),
         public.workspace_today(pg_temp.u(100 + b)) + 10
    from generate_series(1, 3) b;
$f$;
-- the states of the three records of one kind, first to last
create function pg_temp.states(p_table text, p_from int) returns text language plpgsql as $f$
declare v text;
begin
  execute format('select string_agg(t.state, '' '' order by t.id) from public.%I t where t.id in ($1, $2, $3)', p_table)
    into v using pg_temp.u(p_from + 1), pg_temp.u(p_from + 2), pg_temp.u(p_from + 3);
  return v;
end $f$;
-- the record with this number cannot be written, with this code; none: every cause is gone
create function pg_temp.broken(p_code text, variadic p_n int[] default '{}') returns void language sql as $f$
  select set_config('t.fault', coalesce((select string_agg(pg_temp.u(n)::text, ',') from unnest(p_n) n), ''), true), set_config('t.code', p_code, true);
$f$;
do $$
declare t text;
begin
  foreach t in array array['sessions', 'session_bookings', 'session_join_requests', 'session_deposits', 'session_place_purchases', 'session_notices'] loop
    execute format('create trigger zz_test_fault before update on public.%I for each row execute function pg_temp.fault(''id'')', t);
  end loop;
end $$;

-- ── the classes whose attendance closes ──
do $$ begin
  perform pg_temp.classes(710, -4, 'scheduled');
  perform pg_temp.bookings(810, 710, 'booked');
  perform pg_temp.broken('23514', 712);
end $$;
select is(pg_temp.run('select public.session_attendance_close_tick()'), '2', 'the classes of two businesses are closed');
select is(pg_temp.states('sessions', 710), 'completed scheduled completed', 'the first and the last, not the one in the middle');
select is(pg_temp.states('session_bookings', 810), 'no_show booked no_show', 'and nothing of the one in the middle was written');
select is(pg_temp.stuck('session-attendance'), 'session:0712 broken_rule', 'it stands in the record with its reason');
do $$ begin perform set_config('t.since', pg_temp.since('session-attendance'), true); end $$;
select is(pg_temp.run('select public.session_attendance_close_tick()'), '0', 'the next run closes none twice');
select is(pg_temp.rows('session-attendance') || ', ' || (pg_temp.since('session-attendance') = current_setting('t.since')),
          '1 rows, repeated 1, true', 'and renews the row, with the time since when it is stuck');
do $$ begin perform pg_temp.broken('23514'); end $$;
select is(pg_temp.run('select public.session_attendance_close_tick()') || ' ' || pg_temp.states('sessions', 710)
          || ' ' || pg_temp.stuck('session-attendance'), '1 completed completed completed nothing', 'once the cause is gone it is closed, and nothing is stuck');

-- ── the places offered that nobody took, and the classes below their smallest number ──
do $$ begin
  perform pg_temp.classes(720, 72, 'scheduled');
  perform pg_temp.bookings(820, 720, 'offered');
  insert into public.setting_values (scope, workspace_id, key, value)
  select 'workspace', pg_temp.u(100 + b), 'sessions.min_participants', '2'::jsonb from generate_series(1, 3) b;
  perform pg_temp.classes(730, 1.5, 'scheduled');
  perform pg_temp.bookings(830, 730, 'booked');
  perform pg_temp.broken('DKO02', 822, 732);
end $$;
select is(pg_temp.run('select public.session_offers_tick()'), '{"offers_lapsed": 2, "sessions_called_off": 2}', 'both parts of the job go on');
select is(pg_temp.states('session_bookings', 820) || ', ' || pg_temp.states('sessions', 730) || ', ' || pg_temp.states('session_bookings', 830),
          'cancelled offered cancelled, cancelled scheduled cancelled, cancelled booked cancelled', 'the first and the last are done');
select is(pg_temp.stuck('session-offers'), 'session:0722 refused, session:0732 refused', 'the two in the middle stand in the record');
select is((select count(*)::int from public.session_notices n where n.kind = 'session_called_off'), 2, 'only the people of the classes called off are told');
do $$ begin perform pg_temp.broken('DKO02', 732); end $$;
select is(pg_temp.run('select public.session_offers_tick()') || ' ' || pg_temp.stuck('session-offers') || ' ' || pg_temp.rows('session-offers'),
          '{"offers_lapsed": 1, "sessions_called_off": 0} session:0732 refused 2 rows, repeated 0', 'one cause gone: that one is done, the other stays');
do $$ begin perform pg_temp.broken('DKO02'); end $$;
select is(pg_temp.run('select public.session_offers_tick()') || ' ' || pg_temp.stuck('session-offers'),
          '{"offers_lapsed": 0, "sessions_called_off": 1} nothing', 'and then the other');

-- ── the requests to join a class that nobody answered ──
do $$ begin
  perform pg_temp.classes(740, 120, 'scheduled');
  insert into public.session_join_requests (id, workspace_id, session_id, member_id, requested_by, lapses_at)
  select pg_temp.u(750 + b), pg_temp.u(100 + b), pg_temp.u(740 + b), pg_temp.u(210 + b), pg_temp.u(210 + b), now() - interval '1 minute'
    from generate_series(1, 3) b;
  perform pg_temp.broken('42501', 752);
end $$;
select is(pg_temp.run('select public.session_join_requests_lapse_tick()') || ' ' || pg_temp.states('session_join_requests', 750),
          '2 lapsed requested lapsed', 'the requests of two businesses lapse');
select is(pg_temp.stuck('session-join-requests'), 'join_request:0752 not_allowed', 'the one in the middle stands in the record');
select is(pg_temp.run('select public.session_join_requests_lapse_tick()'), '0', 'the next run lets none lapse twice');
do $$ begin perform pg_temp.broken('42501'); end $$;
select is(pg_temp.run('select public.session_join_requests_lapse_tick()') || ' ' || pg_temp.stuck('session-join-requests'), '1 nothing',
          'once the cause is gone it lapses, and nothing is stuck');
select is((select count(*)::int from public.events e where e.type = 'session_join_request' and e.workspace_id in (pg_temp.u(101), pg_temp.u(102), pg_temp.u(103))),
          3, 'each is written down once');

-- ── the deposits nobody paid ──
do $$ begin
  perform pg_temp.classes(760, 144, 'held_for_payment');
  perform pg_temp.bookings(860, 760, 'held');
  perform pg_temp.invoices(900);
  insert into public.session_deposits (id, workspace_id, session_id, booking_id, invoice_id, percent, amount_minor, currency, hold_until)
  select pg_temp.u(770 + b), pg_temp.u(100 + b), pg_temp.u(760 + b), pg_temp.u(860 + b), pg_temp.u(900 + b), 30, 1000, 'EUR', now() - interval '1 minute'
    from generate_series(1, 3) b;
  perform pg_temp.broken('22003', 772);
end $$;
select is(pg_temp.run('select public.session_deposit_holds_tick()') || ' ' || pg_temp.states('session_deposits', 770),
          '{"holds_lapsed": 2} lapsed held lapsed', 'the holds of two businesses end');
select is(pg_temp.stuck('session-deposit-holds'), 'deposit:0772 bad_value', 'the one in the middle stands in the record');
select is(pg_temp.run('select public.session_deposit_holds_tick()'), '{"holds_lapsed": 0}', 'the next run ends none twice');
select is((select count(*)::int from public.invoices c where c.credit_of_invoice_id in (pg_temp.u(901), pg_temp.u(902), pg_temp.u(903))), 2,
          'and the invoice of the one in the middle has no credit note');
do $$ begin perform pg_temp.broken('22003'); end $$;
select is(pg_temp.run('select public.session_deposit_holds_tick()') || ' ' || pg_temp.stuck('session-deposit-holds'), '{"holds_lapsed": 1} nothing',
          'once the cause is gone it ends, and nothing is stuck');

-- ── the places bought and not paid ──
do $$ begin
  perform pg_temp.classes(780, 168, 'scheduled');
  perform pg_temp.bookings(880, 780, 'held');
  perform pg_temp.invoices(920);
  insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, category_ids, price_minor, currency)
  select pg_temp.u(940 + b), pg_temp.u(100 + b), 'session_pass', 'One class', 1, 30, '{}', 1000, 'EUR' from generate_series(1, 3) b;
  insert into public.session_entitlements (id, workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                           state, source_kind, granted_by_member_id, grant_reason)
  select pg_temp.u(950 + b), pg_temp.u(100 + b), pg_temp.u(210 + b), pg_temp.u(940 + b),
         '{"kind": "session_pass", "name": "One class", "sessions": 1, "validity_days": 30, "category_ids": []}'::jsonb, 1,
         public.workspace_today(pg_temp.u(100 + b)), public.workspace_today(pg_temp.u(100 + b)) + 29, 'active', 'grant', pg_temp.u(200 + b), 'x'
    from generate_series(1, 3) b;
  insert into public.session_place_purchases (id, workspace_id, session_id, booking_id, entitlement_id, invoice_id, request_id, amount_minor, currency, hold_until)
  select pg_temp.u(790 + b), pg_temp.u(100 + b), pg_temp.u(780 + b), pg_temp.u(880 + b), pg_temp.u(950 + b), pg_temp.u(920 + b), gen_random_uuid(),
         1000, 'EUR', now() - interval '1 minute' from generate_series(1, 3) b;
  perform pg_temp.broken('23514', 792);
end $$;
select is(pg_temp.run('select public.session_place_purchase_holds_tick()') || ' ' || pg_temp.states('session_place_purchases', 790),
          '{"holds_failed": 1, "holds_lapsed": 2} lapsed held lapsed', 'the places of two businesses are let go');
select is(pg_temp.stuck('class-purchase-holds'), 'place_purchase:0792 broken_rule', 'the one in the middle stands in the record');
select is(pg_temp.run('select public.session_place_purchase_holds_tick()') || ' ' || pg_temp.rows('class-purchase-holds'),
          '{"holds_failed": 1, "holds_lapsed": 0} 1 rows, repeated 1', 'the next run lets none go twice');
do $$ begin perform pg_temp.broken('23514'); end $$;
select is(pg_temp.run('select public.session_place_purchase_holds_tick()') || ' ' || pg_temp.stuck('class-purchase-holds'),
          '{"holds_failed": 0, "holds_lapsed": 1} nothing', 'once the cause is gone it is let go, and nothing is stuck');

-- ── the notices that wait to be sent: the three of the classes called off ──
do $$ begin
  delete from public.session_notices n where n.kind <> 'session_called_off';
  perform set_config('t.fault', (select n.id::text from public.session_notices n where n.session_id = pg_temp.u(732)), true);
end $$;
create function pg_temp.told() returns text language sql as $f$
  select string_agg(n.state, ' ' order by n.session_id) from public.session_notices n where n.kind = 'session_called_off';
$f$;
select is((pg_temp.run('select public.session_notices_dispatch()')::jsonb ->> 'sent') || ' ' || pg_temp.told(), '2 sent queued sent', 'two of three people are told');
select is((select count(*)::int from public.events e where e.type = 'session_called_off' and e.workspace_id = pg_temp.u(102)), 0,
          'nothing of the notice in the middle was written');
select is((select f ->> 'reason' from public.maintenance_runs r, jsonb_array_elements(r.failures) f
            where r.job = 'session-notices' and f ->> 'item' = 'notice:' || current_setting('t.fault')), 'broken_rule', 'it stands in the record');
select is(pg_temp.run('select public.session_notices_dispatch()')::jsonb ->> 'sent', '0', 'the next run tells nobody twice');
do $$ begin perform pg_temp.broken('23514'); end $$;
select is((pg_temp.run('select public.session_notices_dispatch()')::jsonb ->> 'sent') || ' ' || pg_temp.told() || ' ' || pg_temp.stuck('session-notices'),
          '1 sent sent sent nothing', 'once the cause is gone the third is told, and nothing is stuck');

-- the answers of the push function: one that cannot be read keeps no other from being written down
do $$ begin
  update public.session_notice_deliveries d set state = 'queued' where d.channel = 'push' and d.workspace_id in (pg_temp.u(101), pg_temp.u(102), pg_temp.u(103));
  delete from public.session_notice_attempts;
  insert into public.session_notice_attempts (workspace_id, delivery_id, attempt, outcome, net_request_id, at)
  select d.workspace_id, d.id, 1, 'queued', 562100000 + row_number() over (order by d.workspace_id), now()
    from public.session_notice_deliveries d where d.channel = 'push' and d.state = 'queued';
  insert into net._http_response (id, status_code, content, timed_out, created) values
    (562100001, 200, '{"sent": 1}', false, now()), (562100002, 200, '{"sent": "one"}', false, now()), (562100003, 200, '{"sent": 1}', false, now());
end $$;
create function pg_temp.answers() returns text language sql as $f$
  select string_agg(d.state, ' ' order by d.workspace_id) from public.session_notice_deliveries d where d.channel = 'push';
$f$;
select is((pg_temp.run('select public.session_notices_dispatch()')::jsonb ->> 'answered') || ' ' || pg_temp.answers(),
          '2 provider_accepted queued provider_accepted', 'two of three answers are written down');
select is((select f ->> 'reason' from public.maintenance_runs r, jsonb_array_elements(r.failures) f
            where r.job = 'session-notices' and f ->> 'item' = (select 'notice_delivery:' || d.id from public.session_notice_deliveries d where d.state = 'queued')),
          'bad_value', 'the one that cannot be read stands in the record');
update net._http_response set content = '{"sent": 1}' where id = 562100002;
select is((pg_temp.run('select public.session_notices_dispatch()')::jsonb ->> 'answered') || ' ' || pg_temp.stuck('session-notices'), '1 nothing',
          'read, and nothing is stuck');

-- ── nobody but the server writes or reads the record ──
select is_empty($q$select p.proname || ' ' || r from pg_proc p cross join unnest(array['anon', 'authenticated']) r
                    where p.pronamespace = 'public'::regnamespace
                      and p.proname in ('maintenance_reason', 'maintenance_run_ends', 'maintenance_failure', 'maintenance_run_keep', 'session_notice_answers')
                      and has_function_privilege(r, p.oid, 'execute')$q$, 'no person runs the functions that keep it');

select * from finish();
rollback;
