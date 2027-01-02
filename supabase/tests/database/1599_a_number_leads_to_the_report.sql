-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The number a person was shown leads the installation's operator to the report, and to nothing for anybody else. An app
-- that sends no number is served as before. The failed run of a scheduled job that a server function does keeps its time
-- and the number of its log line, for as long as error reports are kept. Rolled back.
begin;
select plan(25);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001598' || lpad(n::text, 4, '0'))::uuid;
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
-- a report with the number the app showed; every report has a device id of its own
create function pg_temp.send(n int, p_device text, p_number text) returns text language sql as $$
  select pg_temp.as_user(n, format(
    $q$select public.submit_trace_report_v1(p_device_id => %L, p_app_version => '3.0.0', p_schema_version => 1599,
         p_platform => 'web', p_failure_type => 'form/StateError', p_failure_code => null, p_stack => '', p_source => null,
         p_number => %L)$q$, p_device, p_number))
$$;
-- the devices whose reports person [n] finds by a number
create function pg_temp.found(n int, p_number text) returns text language sql as $$
  select pg_temp.as_user(n, format(
    $q$select coalesce(string_agg(r->>'device_id', ' ' order by r->>'device_id'), 'none')
         from jsonb_array_elements(public.instance_trace_reports_v1(50, null, %L)) r$q$, p_number))
$$;
-- what the operator reads beside a job: when its server function failed, and the number
create function pg_temp.job(p_job text) returns text language sql as $$
  select pg_temp.as_user(2, format(
    $q$select (j->>'service_failed_at' is not null)::text || ' ' || coalesce(j->>'service_number', '-')
         from jsonb_array_elements(public.instance_jobs_v1()->'jobs') j where j->>'job' = %L$q$, p_job))
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'number' || n || '@example.test', '', now(), now(), now() from generate_series(1, 2) n;
insert into public.platform_admins (user_id) values (pg_temp.u(2));

-- ── the number leads to the report ──
select is(pg_temp.send(1, 'device-num-1', 'k7m2p9xa'), 'stored', 'a report with its number is stored');
select is(pg_temp.send(1, 'device-num-2', '3f2504e0'), 'stored', 'so is one with the number of a server function');
select is(pg_temp.found(2, 'k7m2p9xa'), 'device-num-1', 'the operator finds the report by the number');
select is(pg_temp.found(2, ' K7M2P9XA '), 'device-num-1', 'also as somebody typed it from a letter');
select is(pg_temp.found(2, 'aaaaaaaa'), 'none', 'a number nobody was given finds nothing');
select is(pg_temp.found(2, '%'), 'none', 'and a part or a sign finds nothing either');
select is(pg_temp.found(1, 'k7m2p9xa'), pg_temp.found(1, 'aaaaaaaa'), 'to anybody else a given number answers like one that is not');
select matches(pg_temp.found(1, 'k7m2p9xa'), '^ERR ', 'which is the refusal of the page');
select is(pg_temp.as_user(2, $q$select r->>'support_number' from jsonb_array_elements(public.instance_trace_reports_v1(50)) r
  where r->>'device_id' = 'device-num-1'$q$), 'k7m2p9xa', 'the list names the number of each report');

-- ── what is no number ──
select is(pg_temp.send(1, 'device-num-3', 'ada@example.test'), 'stored', 'a word of another shape does not cost the report');
select is((select support_number from public.trace_reports where device_id = 'device-num-3'), null, 'and is left out');

-- ── an app of the last release ──
select is(pg_temp.as_user(1, $q$select public.submit_trace_report_v1(p_device_id => 'device-old-app', p_app_version => '2.9.0',
  p_schema_version => 1589, p_platform => 'web', p_failure_type => 'form/StateError', p_failure_code => null, p_stack => '',
  p_source => 'aReading')$q$), 'stored', 'an app that sends no number is served as before');
select is(pg_temp.as_user(2, $q$select count(*)::text from jsonb_array_elements(public.instance_trace_reports_v1(p_limit => 50,
  p_before => null))$q$), '4', 'and its operator reads the whole list as before');
select is((select count(*)::int from pg_proc where pronamespace = 'public'::regnamespace
            and proname in ('submit_trace_report_v1', 'instance_trace_reports_v1')), 2, 'one function each answers both');

-- ── the failed run of a job ──
select is(pg_temp.job('deskilo-settlement-poll'), 'false -', 'a job whose server function never failed has no number');
select ok(public.scheduled_job_failed_v1('deskilo-settlement-poll', '3f2504e0'), 'a failed run is kept');
select is(pg_temp.job('deskilo-settlement-poll'), 'true 3f2504e0', 'the operator reads its time and number');
select is((select public.scheduled_job_failed_v1('deskilo-settlement-poll', '3f2504e0')::text || ' '
             || (select count(*) from public.maintenance_state where job = 'settlement-poll')), 'true 1', 'said twice, it is one failed run');
select ok(public.scheduled_job_failed_v1('deskilo-settlement-poll', 'a long word'), 'a run without a drawn number is kept too');
select is(pg_temp.job('deskilo-settlement-poll'), 'true -', 'and takes the place of the one before, without a number');
select ok(not public.scheduled_job_failed_v1('deskilo-of-nobody', '3f2504e0'), 'a job that is not scheduled is not kept');
update public.maintenance_state set failed_at = now() - make_interval(days =>
  (public.setting_value(null, 'trace.report_retention_days') #>> '{}')::integer + 1) where job = 'settlement-poll';
select is(pg_temp.job('deskilo-settlement-poll'), 'false -', 'it is shown for as long as error reports are kept');

-- ── who may ──
select ok(not has_function_privilege('anon', 'public.submit_trace_report_v1(text, text, integer, text, text, text, text, text, text)', 'execute')
  and not has_function_privilege('anon', 'public.instance_trace_reports_v1(integer, timestamptz, text)', 'execute'),
  'nobody signed out sends or reads a report');
select ok(not has_function_privilege('authenticated', 'public.scheduled_job_failed_v1(text, text)', 'execute')
  and not has_function_privilege('anon', 'public.scheduled_job_failed_v1(text, text)', 'execute'),
  'no person writes the failed run of a job');
select ok(has_function_privilege('service_role', 'public.scheduled_job_failed_v1(text, text)', 'execute'), 'the server functions do');

select * from finish();
rollback;
