-- SPDX-License-Identifier: AGPL-3.0-or-later
-- An error report says which reading or which server function failed, by a name of the program. The server checks the
-- name itself: a text that is no name is left out and the report is taken all the same. An app that sends no name is
-- served as before, the operator reads the name, and the budget, the size cap and the rights are what they were.
-- Rolled back.
begin;
select plan(20);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001435' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the answer of a statement run as a signed-in user (null = nobody, negative = that user's assistant session),
-- or ERR and its code
create function pg_temp.as_user(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', case
    when n is null then ''
    when n < 0 then json_build_object('sub', pg_temp.u(-n), 'role', 'authenticated', 'client_id', 'assistant')::text
    else json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text end, true);
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  return coalesce(v, 'null');
end $f$;
-- a report of this app's shape, with the name it gives; every report has a device id of its own
create function pg_temp.send(n int, p_device text, p_source text, p_stack text default 'at main (app.dart:1)') returns text
language sql as $$
  select pg_temp.as_user(n, format(
    $q$select public.submit_trace_report_v1(p_device_id => %L, p_app_version => '3.0.0', p_schema_version => 1432,
         p_platform => 'web', p_failure_type => 'provider/minified:ci', p_failure_code => null, p_stack => %L,
         p_source => %L)$q$, p_device, p_stack, p_source))
$$;
-- the name kept with the report of a device, or '-' for a report without one
create function pg_temp.kept(p_device text) returns text language sql as $$
  select coalesce(source, '-') from public.trace_reports where device_id = p_device
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'source' || n || '@example.test', '', now(), now(), now() from generate_series(1, 3) n;
insert into public.platform_admins (user_id) values (pg_temp.u(2));

-- ── a report says which reading failed, and a text that is no name is left out ──
select is(pg_temp.send(1, 'device-name-1', 'myReservationsProvider'), 'stored', 'a report with a name is stored');
select is(pg_temp.kept('device-name-1'), 'myReservationsProvider', 'and says which reading failed');
select is(pg_temp.send(1, 'device-name-2', 'billing.create_invoice_v2'), 'stored', 'a dotted name is a name');
select is(pg_temp.kept('device-name-2'), 'billing.create_invoice_v2', 'and is kept whole');
select is(pg_temp.send(1, 'device-name-3', 'ada@example.test may not'), 'stored', 'a sentence does not cost the report');
select is(pg_temp.kept('device-name-3'), '-', 'but the sentence is left out');
select is(pg_temp.send(1, 'device-name-4', repeat('a', 81)), 'stored', 'nor does a name too long');
select is(pg_temp.kept('device-name-4'), '-', 'which is left out too');
select is(pg_temp.send(1, 'device-name-5', E'reading\n'), 'stored', 'nor a name with a line break behind it');
select is(pg_temp.kept('device-name-5'), '-', 'which is no name');
select is(pg_temp.send(1, 'device-name-6', ''), 'stored', 'nor an empty one');
select is(pg_temp.kept('device-name-6'), '-', 'which is none');

-- ── an app of the last release: the seven arguments it knows ──
select is(pg_temp.as_user(1, $q$select public.submit_trace_report_v1(p_device_id => 'device-old-app', p_app_version =>
  '2.9.0', p_schema_version => 1426, p_platform => 'web', p_failure_type => 'provider/StateError',
  p_failure_code => null, p_stack => '')$q$), 'stored', 'an app that knows no name is served as before');
select is((select count(*)::int from pg_proc where proname = 'submit_trace_report_v1'
            and pronamespace = 'public'::regnamespace), 1, 'and one function answers both');

-- ── what the installation decides stays as it was ──
select is(pg_temp.send(1, 'device-big-01', 'aReading', repeat('x', 16384)), 'too_large', 'the size cap holds');
select is(pg_temp.send(-1, 'device-mcp-01', 'aReading'), 'ERR DKN01', 'an assistant''s session sends nothing');
select ok(not has_function_privilege('anon',
  'public.submit_trace_report_v1(text, text, integer, text, text, text, text, text, text)', 'execute'),
  'nobody signed out may call it');
insert into public.setting_values (scope, key, value) values ('platform', 'trace.reports_per_hour', '1');
select is(pg_temp.send(3, 'device-hour-1', 'aReading') || ', ' || pg_temp.send(3, 'device-hour-2', 'another'),
  'stored, rate_limited', 'another name is no way around the hourly budget');

-- ── the operator reads it ──
select is(pg_temp.as_user(2, $q$select r->>'source' from jsonb_array_elements(public.instance_trace_reports_v1(50)) r
  where r->>'device_id' = 'device-name-1'$q$), 'myReservationsProvider', 'the operator reads the name');
select is(pg_temp.as_user(2, $q$select (r ? 'source' and r->>'source' is null)::text
  from jsonb_array_elements(public.instance_trace_reports_v1(50)) r where r->>'device_id' = 'device-old-app'$q$),
  'true', 'and an empty one where none was sent');

select * from finish();
rollback;
