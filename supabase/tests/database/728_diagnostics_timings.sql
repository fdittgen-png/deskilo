-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4731 T1 (1127): a form's timings reach the installation through submit_trace_timings_v1 only: a signed-in member of
-- the business, never an assistant's session, and only where the business turned `performanceTraces` on (off by
-- default). What arrives is redacted again by the server: no query, no e-mail, no id, no long number. A span under the
-- shortest kept is not stored, a form's own time always is; the hourly budget, the batch cap and the retention are the
-- installation's settings and answer, never raise. Old spans go once a day, never with a sending. Nobody reads the table; only the operator reads, per form and for one
-- form. Rolled back.
begin;
select plan(30);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004731' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the answer of a statement run as a signed-in user (null = nobody, negative = that user's assistant session)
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
-- [n] sends [p_rows] for the business [p_ws]
create function pg_temp.send(n int, p_ws int, p_rows jsonb, p_device text default 'device-aaaa-1') returns text
language sql as $$
  select pg_temp.as_user(n, format($q$select public.submit_trace_timings_v1(%L, %L::jsonb, %L::jsonb)$q$,
    pg_temp.u(p_ws), jsonb_build_object('device_id', p_device, 'launch_id', 'launch-aaaa-1', 'app_version', '3.4.0',
      'schema_version', 1127, 'platform', 'android'), p_rows))
$$;
create function pg_temp.span(p_route text, p_kind text, p_label text, p_ms int) returns jsonb language sql immutable as $$
  select jsonb_build_object('route', p_route, 'kind', p_kind, 'label', p_label, 'started_ms', 10, 'duration_ms', p_ms)
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'timings' || n || '@example.test', '', now(), now(), now() from generate_series(1, 3) n;
insert into public.platform_admins (user_id) values (pg_temp.u(2));
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Timed', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"performanceTraces": true}'),
  (pg_temp.u(102), 'Untimed', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{}');
insert into public.members (workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(102), pg_temp.u(1), true, true, 'active');

-- 1-3. the feature and the settings
select is(public.feature_registry() -> 'performanceTraces' ->> 'default', 'false', 'form timings are off by default');
select is((select (default_value, min_value, max_value)::text from public.setting_definitions
            where key = 'trace.timings_per_hour'), '(2000,0,20000)', 'timings per person and hour: 2000, 0..20000');
select is((select array_agg(distinct s) from public.setting_definitions, unnest(scopes) s where key like 'trace.timing%'),
  array['platform'], 'the four settings belong to the installation');

-- 4-6. the table: no door but the two functions
select ok((select relrowsecurity from pg_class where oid = 'public.trace_timings'::regclass), 'row level security is on');
select ok(not has_table_privilege('authenticated', 'public.trace_timings', 'select, insert, update, delete'),
  'a signed-in person cannot touch the table itself');
select ok(not exists (select 1 from pg_policies where tablename = 'trace_timings' and cmd in ('SELECT', 'ALL')
                       and permissive = 'PERMISSIVE'), 'and no policy lets anybody read it');

-- 7-11. who may send, and where
select is(pg_temp.send(null, 101, '[]'), 'ERR DKN01', 'nobody signed in sends nothing');
select is(pg_temp.send(-1, 101, '[]'), 'ERR DKN01', 'an assistant''s session sends nothing');
select is(pg_temp.send(3, 101, '[]'), 'not_member', 'a person who is not a member of the business sends nothing');
select is(pg_temp.send(1, 102, jsonb_build_array(pg_temp.span('/money', 'screen', '', 900))), 'off',
  'where the business left form timings off nothing is stored');
select is(pg_temp.send(1, 101, '[]', 'bad id'), 'malformed', 'a malformed device id is answered, not stored');
select is(pg_temp.as_user(1, format($q$select public.submit_trace_timings_v1(%L, %L::jsonb, '[]'::jsonb)$q$, pg_temp.u(101),
    '{"device_id": "device-aaaa-1", "launch_id": "launch-aaaa-1", "app_version": "3.4.0 jean.dupont@example.test", "platform": "android"}')),
  'malformed', 'a version or a platform that is not a word of its shape is answered, never stored');

-- 12-16. what is stored, redacted again
select is(pg_temp.send(1, 101, jsonb_build_array(
    pg_temp.span('/money/invoices/0d6f3b0c-1c2d-4e5f-8a9b-0c1d2e3f4a5b?filter=ana@example.test', 'screen', '', 1200),
    pg_temp.span('/money/invoices/:id', 'rpc', 'invoice_detail_v1 page 123456 for jean.dupont@example.test', 640),
    pg_temp.span('/money/invoices/:id', 'provider', 'invoicesProvider', 12),
    pg_temp.span('/money/invoices/:id', 'teleport', 'x', 900))), 'stored', 'a member sends a form''s timings');
select is((select route from public.trace_timings where kind = 'screen'), '/money/invoices/:id',
  'the route loses its id and its query');
select is((select label from public.trace_timings where kind = 'rpc'), 'invoice_detail_v1 page :n for :email',
  'a name loses every e-mail and long number');
select is((select count(*)::int from public.trace_timings where kind = 'provider'), 0,
  'a span under the shortest kept (50 ms) is not stored');
select is((select count(*)::int from public.trace_timings where kind not in ('screen', 'provider', 'rpc', 'task', 'frame')), 0,
  'an unknown kind is not stored');

-- 17-19. the batch cap and the hourly budget
insert into public.setting_values (scope, key, value) values ('platform', 'trace.timings_batch_max', '10');
select is(pg_temp.send(1, 101, (select jsonb_agg(pg_temp.span('/calendar', 'screen', '', 300)) from generate_series(1, 11))),
  'too_large', 'a sending over the cap is answered, not stored');
insert into public.setting_values (scope, key, value) values ('platform', 'trace.timings_per_hour', '4');
select is(pg_temp.send(1, 101, (select jsonb_agg(pg_temp.span('/calendar', 'screen', '', 300)) from generate_series(1, 5))),
  'stored', 'a sending is cut to what is left of the hour');
select is(pg_temp.send(1, 101, jsonb_build_array(pg_temp.span('/calendar', 'screen', '', 300))), 'rate_limited',
  'the next is answered over budget, not stored');

-- 21-26. the retention: a sending deletes nothing, the daily run deletes what is past the setting's days
update public.setting_values set value = '100' where scope = 'platform' and key = 'trace.timings_per_hour';
insert into public.trace_timings (space_id, device_id, launch_id, app_version, platform, route, kind, started_ms, duration_ms, reported_at)
values (pg_temp.u(101), 'device-old-0001', 'launch-old-0001', '3.3.0', 'ios', '/old', 'screen', 0, 100, now() - make_interval(days => 15));
select pg_temp.send(1, 101, jsonb_build_array(pg_temp.span('/calendar', 'screen', '', 250)));
select is((select count(*)::int from public.trace_timings where route = '/old'), 1, 'a sending leaves the old spans alone');
select set_config('t.kept', (select count(*)::text from public.trace_timings where route <> '/old'), true);
insert into public.setting_values (scope, key, value) values ('platform', 'trace.timings_retention_days', '16');
select is(public.trace_timings_purge(), 0, 'with 16 days kept, a span of 15 days stays');
delete from public.setting_values where scope = 'platform' and key = 'trace.timings_retention_days';
select is(public.trace_timings_purge(), 1, 'past the retention (14 days) it is deleted');
select is((select count(*)::text from public.trace_timings), current_setting('t.kept'), 'and nothing else');
select ok(not has_function_privilege('authenticated', 'public.trace_timings_purge()', 'execute')
          and not has_function_privilege('anon', 'public.trace_timings_purge()', 'execute'), 'no person starts it');
select is((select schedule from cron.job where jobname = 'deskilo-trace-timings-retention'), '50 3 * * *', 'it runs once a day');

-- 27-30. who reads, and what
select ok(pg_temp.as_user(1, $q$select public.instance_trace_timings_v1(now() - interval '1 day', now() + interval '1 day')::text$q$)
  like 'ERR %', 'a member who is no operator reads nothing');
select is(pg_temp.as_user(2, $q$select public.instance_trace_timings_v1(now() - interval '1 day', now() + interval '1 day')
                                -> 'forms' -> 0 ->> 'route'$q$), '/money/invoices/:id',
  'the operator reads the forms, the slowest first');
select is(pg_temp.as_user(2, $q$select public.instance_trace_timings_v1(now() - interval '1 day', now() + interval '1 day')
                                -> 'forms' -> 0 ->> 'opened'$q$), '1', 'with how often each was opened');
select is(pg_temp.as_user(2, $q$select public.instance_trace_timings_v1(now() - interval '1 day', now() + interval '1 day',
                                '/money/invoices/:id') -> 'longest' -> 0 ->> 'duration_ms'$q$), '640',
  'and for one form, its longest spans');

select * from finish();
rollback;
