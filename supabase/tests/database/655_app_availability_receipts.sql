-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3732 (K5) / 1051: the support window counts from when a newer app is available on every promised channel. The
-- review's fixture: web available on day 0, a store on day 3, a third promised channel with no receipt -- no floor
-- raise is due; when the third becomes available on day 5, with a 7-day window, the earliest raise is day 12. A later
-- correction never makes it earlier. Receipts are append-only, recorded and read by the platform owner alone, and a
-- floor-raising migration's check refuses before the day. Rolled back.
begin;
select plan(28);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00003732' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the answer of a statement run as a user, or ERR, its SQLSTATE and its detail
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  return coalesce(v, 'null');
end $f$;
-- day [n] of the fixture: day 0 is thirty days before the platform's today
create function pg_temp.day(n int) returns date language sql stable as $$
  select public.platform_today() - 30 + n
$$;
create function pg_temp.record(p_actor int, p_number int, p_channel text, p_since date, p_evidence text default 'store listing',
                               p_corrects uuid default null) returns text language sql as $$
  select pg_temp.run_as(p_actor, format('select public.record_app_availability_v1(%s, %L, %L, %L, %L)::text',
    p_number, p_channel, p_since, p_evidence, p_corrects))
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── the fixture: the platform owner and another person; a 7-day window ──
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'availability-' || n || '@example.invalid', '', now(), now(), now() from generate_series(1, 2) n;
insert into public.platform_admins (user_id) values (pg_temp.u(1));
insert into public.setting_values (scope, workspace_id, key, value, note)
values ('platform', null, 'apps.support_window_days', '7'::jsonb, 'pgTAP 655');

-- ── the six channels, off by default ──
select is((select count(*)::int from public.setting_definitions
            where key like 'apps.promises\_%' and type = 'bool' and default_value = 'false'::jsonb and scopes = array['platform']),
  6, 'six channel settings, booleans of the installation, off by default');
select is(public.app_promised_channels(), '{}'::text[], 'nothing is promised by default');
select is(public.app_floor_raise_earliest(2), null, 'with nothing promised, no floor raise is ever due');

insert into public.setting_values (scope, workspace_id, key, value, note)
values ('platform', null, 'apps.promises_web', 'true'::jsonb, 'pgTAP 655'),
       ('platform', null, 'apps.promises_android_play', 'true'::jsonb, 'pgTAP 655'),
       ('platform', null, 'apps.promises_ios', 'true'::jsonb, 'pgTAP 655');
select is(public.app_promised_channels(), array['android_play', 'ios', 'web'], 'three channels are promised');

-- ── who may record and read ──
select ok(pg_temp.record(2, 2, 'web', pg_temp.day(0)) like 'ERR DKN01%', 'another person may not record a receipt (DKN01)');
select ok(pg_temp.run_as(2, 'select public.app_availability_v1()::text') like 'ERR DKN01%', 'nor read them (DKN01)');
select ok(not has_table_privilege('authenticated', 'public.app_availability_receipts', 'SELECT,INSERT,UPDATE,DELETE'),
  'no client reads or writes the table: only the owner''s two functions do');

-- ── what a receipt must carry ──
select ok(pg_temp.record(1, 2, 'teletext', pg_temp.day(0)) like 'ERR DKY03%channel%', 'an unknown channel is refused (DKY03)');
select ok(pg_temp.record(1, 2, 'web', public.platform_today() + 1) like 'ERR DKY03%since%', 'a day not yet come is refused');
select ok(pg_temp.record(1, 2, 'web', pg_temp.day(0), '  ') like 'ERR DKY03%evidence%', 'a receipt without evidence is refused');
select ok(pg_temp.record(1, 0, 'web', pg_temp.day(0)) like 'ERR DKY03%number%', 'a number below 1 is refused');

-- ── the review's fixture ──
select ok(pg_temp.record(1, 2, 'web', pg_temp.day(0), 'served commit on the web host') like '{%', 'web: available on day 0');
select ok(pg_temp.record(1, 2, 'android_play', pg_temp.day(3), 'Play listing') like '{%', 'Google Play: available on day 3');
select is(public.app_floor_raise_earliest(2), null, 'the App Store has no receipt: no floor raise is due');
select is((select count(*)::int from public.app_availability_receipts where compatibility_number = 2), 2,
  'two receipts are recorded');
select set_config('r.ios', pg_temp.record(1, 2, 'ios', pg_temp.day(5), 'App Store listing'), false);
select ok(current_setting('r.ios') like '{%', 'the App Store: available on day 5');
select is(public.app_floor_raise_earliest(2), pg_temp.day(12), 'the last promised channel on day 5, a 7-day window: day 12');
select is((current_setting('r.ios')::jsonb ->> 'earliest')::date, pg_temp.day(12), 'and the recording answers it');

-- ── a correction never makes it earlier; a later one moves it ──
select ok(pg_temp.record(1, 2, 'ios', pg_temp.day(4), 'App Store review date', (current_setting('r.ios')::jsonb ->> 'receipt_id')::uuid)
  like '{%', 'a correction is a new receipt that names the one it corrects');
select is(public.app_floor_raise_earliest(2), pg_temp.day(12), 'an earlier correcting day does not move the window earlier');
select ok(pg_temp.record(1, 2, 'ios', pg_temp.day(6), 'the listing went live a day later', (current_setting('r.ios')::jsonb ->> 'receipt_id')::uuid)
  like '{%', 'a later correction is recorded');
select is(public.app_floor_raise_earliest(2), pg_temp.day(13), 'and moves the earliest raise to day 13');
select ok(pg_temp.record(1, 2, 'web', pg_temp.day(1), 'x', (current_setting('r.ios')::jsonb ->> 'receipt_id')::uuid)
  like 'ERR DKY03%corrects%', 'a correction names a receipt of the same number and channel');

-- ── append-only ──
select throws_ok($$update public.app_availability_receipts set available_since = available_since - 10$$, 'DKY02',
  'an availability receipt is never changed or deleted', 'a receipt is never changed (DKY02), not even by the owner of the table');
select throws_ok($$delete from public.app_availability_receipts$$, 'DKY02',
  'an availability receipt is never changed or deleted', 'nor deleted');

-- ── the floor-raising migration's check ──
select lives_ok($$select public.app_floor_raise_check(2)$$, 'day 13 has passed: raising the floor to 2 is allowed');
select ok(pg_temp.record(1, 3, 'web', public.platform_today() - 1) like '{%'
      and pg_temp.record(1, 3, 'android_play', public.platform_today() - 1) like '{%'
      and pg_temp.record(1, 3, 'ios', public.platform_today() - 2) like '{%',
  'app 3 became available everywhere yesterday');
select throws_ok($$select public.app_floor_raise_check(3)$$, 'DKY01', 'the app floor may not be raised yet',
  'its window has not passed: raising the floor to 3 is refused (DKY01)');

select * from finish();
rollback;
