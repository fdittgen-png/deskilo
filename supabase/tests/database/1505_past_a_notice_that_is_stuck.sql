-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The notices of the classes get past those that are stuck. A run takes three; three that cannot be sent stand at the front and one
-- that can behind them. New notices and second tries: the first run sends none, the second the one behind. Reminders: three
-- bookings that cannot be reminded take no place of the fourth. A notice whose row cannot be written at all ends no run. The notices
-- of a business at rest wait and take nobody's place.
begin;
select plan(22);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005734' || lpad(n::text, 4, '0'))::uuid;
$$;
-- a run of three as the scheduler makes it: one figure of its answer, or the code of the error that ended it
create function pg_temp.run(p_figure text) returns text language plpgsql as $f$
begin
  return public.session_notices_dispatch(3) ->> p_figure;
exception when others then
  return 'ERR ' || sqlstate;
end $f$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'stuck-notice-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
values (pg_temp.u(101), 'Studio', 'DE', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "sessions": true, "sessionNotices": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 1, 'active', now() - interval '1 year' from generate_series(1, 5) n;

-- the records numbered in t.stuck cannot be sent; the one in t.rigid cannot be written at all
create function pg_temp.fault() returns trigger language plpgsql as $f$
declare v jsonb := to_jsonb(new);
begin
  if (v ->> 'state' <> tg_argv[1] and position((v ->> tg_argv[0]) in current_setting('t.stuck', true)) > 0)
     or v ->> tg_argv[0] = current_setting('t.rigid', true) then
    raise exception 'this notice cannot be sent' using errcode = '23514';
  end if;
  return new;
end $f$;
create function pg_temp.stuck(p_n int[], p_rigid int default null) returns void language sql as $f$
  select set_config('t.stuck', coalesce((select string_agg(pg_temp.u(n)::text, ',') from unnest(p_n) n), ''), true),
         set_config('t.rigid', coalesce(pg_temp.u(p_rigid)::text, ''), true)
$f$;
do $$ begin perform pg_temp.stuck('{}'); end $$;
create trigger zz_fault before update on public.session_notices for each row execute function pg_temp.fault('id', 'queued');
create trigger zz_fault before update on public.session_notice_deliveries for each row execute function pg_temp.fault('id', 'retry');

-- four notices to the owner about four teachers' accounts, the last the newest
create function pg_temp.notices(p_from int) returns void language sql as $f$
  insert into public.session_notices (id, workspace_id, kind, member_id, occasion, revision, due_at, facts)
  select pg_temp.u(p_from + n), pg_temp.u(101), 'session_teacher_account', pg_temp.u(201), '1', 1, now() - make_interval(mins => 10 - n),
         jsonb_build_object('practitioner_id', pg_temp.u(p_from + 50 + n), 'practitioner', 'Ana', 'linked', false) from generate_series(1, 4) n;
$f$;
create function pg_temp.told(p_from int) returns text language sql as $f$
  select string_agg(n.state, ' ' order by n.id) from public.session_notices n where n.id between pg_temp.u(p_from + 1) and pg_temp.u(p_from + 4)
$f$;

-- ── new notices ──
do $$ begin perform pg_temp.notices(300); perform pg_temp.stuck(array[301, 302, 303]); end $$;
select is(pg_temp.run('sent') || ' ' || pg_temp.told(300), '0 queued queued queued queued', 'a run full of notices that cannot be sent');
select is(pg_temp.run('sent') || ' ' || pg_temp.told(300), '1 queued queued queued sent', 'the next run sends the one behind them');
select is((select count(*)::int from public.session_notices n where n.state = 'queued' and n.tried_at is not null and n.due_at < now() - interval '6 minutes'), 3,
          'the others say when they were tried, and since when they are due');
do $$ begin perform pg_temp.stuck('{}'); end $$;
select is(pg_temp.run('sent') || ' ' || pg_temp.told(300), '3 sent sent sent sent', 'and are sent once they can be');
select is(pg_temp.run('sent'), '0', 'none twice');
do $$ begin perform pg_temp.notices(320); perform pg_temp.stuck('{}', 321); end $$;
select is(pg_temp.run('sent') || ' ' || pg_temp.run('sent') || ' ' || pg_temp.told(320), '2 1 queued sent sent sent', 'a notice whose row cannot be written at all ends no run');
do $$ begin perform pg_temp.stuck('{}'); perform public.session_notices_dispatch(); end $$;

-- ── second tries ──
do $$ begin
  delete from public.session_notice_attempts;
  delete from public.session_notice_deliveries;
  perform pg_temp.notices(340);
  update public.session_notices set state = 'sent' where state = 'queued';
  insert into public.session_notice_deliveries (id, workspace_id, notice_id, member_id, kind, channel, revision, state, attempts, next_attempt_at)
  select pg_temp.u(400 + n), pg_temp.u(101), pg_temp.u(340 + n), pg_temp.u(201), 'session_teacher_account', 'push', 1, 'retry', 1,
         now() - make_interval(mins => 10 - n) from generate_series(1, 4) n;
  perform pg_temp.stuck(array[401, 402, 403]);
end $$;
create function pg_temp.tried() returns text language sql as $f$
  select string_agg(case when d.state = 'retry' then 'waits' else 'tried' end || ' ' || d.attempts, ', ' order by d.id) from public.session_notice_deliveries d
$f$;
select is(pg_temp.run('retried') || ' ' || pg_temp.tried(), '0 waits 1, waits 1, waits 1, waits 1', 'a run full of second tries that fail: none counts as an attempt');
select is((select count(*)::int from public.session_notice_deliveries d where d.next_attempt_at > now() and d.next_attempt_at <= now() + interval '5 minutes'), 3,
          'they come again in a few minutes');
select is(pg_temp.run('retried') || ' ' || pg_temp.tried(), '1 waits 1, waits 1, waits 1, tried 2', 'the next run tries the one behind them');
do $$ begin
  update public.session_notice_deliveries set next_attempt_at = now() - interval '1 minute' where state = 'retry';
  perform pg_temp.stuck('{}', 401);
end $$;
select is(pg_temp.run('retried') || ' ' || pg_temp.tried(), '2 waits 1, tried 2, tried 2, tried 2', 'one whose row cannot be written at all ends no run');
do $$ begin delete from public.session_notice_attempts; delete from public.session_notice_deliveries; perform pg_temp.stuck('{}'); end $$;

-- ── a business at rest beside one that is not ──
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
values (pg_temp.u(102), 'Beside', 'DE', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "sessions": true, "sessionNotices": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(211), pg_temp.u(102), pg_temp.u(1), true, true, 'active', now() - interval '1 year');
-- in each business notices that wait and second tries that are due; those of the one beside are the newest
do $$ begin
  delete from public.session_notices;
  perform pg_temp.notices(340);
  update public.session_notices set state = 'sent' where state = 'queued';
  perform pg_temp.notices(360);
  insert into public.session_notices (id, workspace_id, kind, member_id, occasion, revision, due_at, state, facts)
  select pg_temp.u(370 + n), pg_temp.u(102), 'session_teacher_account', pg_temp.u(211), '1', 1, now() - interval '1 minute', x.state,
         jsonb_build_object('practitioner_id', pg_temp.u(380 + n), 'practitioner', 'Ana', 'linked', false) from (values (1, 'queued'), (2, 'sent')) x(n, state);
  insert into public.session_notice_deliveries (id, workspace_id, notice_id, member_id, kind, channel, revision, state, attempts, next_attempt_at)
  select pg_temp.u(410 + n), pg_temp.u(101), pg_temp.u(340 + n), pg_temp.u(201), 'session_teacher_account', 'push', 1, 'retry', 1,
         now() - make_interval(mins => 10 - n) from generate_series(1, 4) n
  union all select pg_temp.u(419), pg_temp.u(102), pg_temp.u(372), pg_temp.u(211), 'session_teacher_account', 'push', 1, 'retry', 1, now() - interval '1 minute';
  insert into public.businesses_at_rest (workspace_id, reason) values (pg_temp.u(101), 'moving_away');
end $$;
create function pg_temp.both() returns text language plpgsql as $f$
declare v jsonb := public.session_notices_dispatch(3);
begin
  return (v ->> 'sent') || ' ' || (v ->> 'retried');
end $f$;
select is(pg_temp.both(), '1 1', 'a run goes past a business at rest to the one beside it');
select is((select n.state from public.session_notices n where n.id = pg_temp.u(371)) || ', ' || pg_temp.told(360), 'sent, queued queued queued queued', 'whose notice is sent');
select is((select count(*)::int from public.session_notices n where n.workspace_id = pg_temp.u(101) and n.tried_at is not null)
          + (select count(*)::int from public.session_notice_deliveries d where d.workspace_id = pg_temp.u(101) and d.attempts > 1), 0, 'nothing of the one at rest was tried');
do $$ begin delete from public.businesses_at_rest; end $$;
select is(pg_temp.both(), '3 3', 'once it goes on its notices are sent');
select is(pg_temp.both(), '1 1', 'to the last');
do $$ begin
  delete from public.session_notice_attempts;
  delete from public.session_notice_deliveries;
  delete from public.session_notices;
end $$;

-- ── reminders the queue lacks ──
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery)
values (pg_temp.u(501), pg_temp.u(101), 'Yoga', 0, 60, 'class', 9, 'on_site');
insert into public.session_rule_versions (workspace_id, service_id, version, rules) values (pg_temp.u(101), pg_temp.u(501), 1, '{"no_show_cost": "credit"}');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values (pg_temp.u(502), pg_temp.u(101), 'Studio 1', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(503), pg_temp.u(101), 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values (pg_temp.u(101), pg_temp.u(503), pg_temp.u(501));
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'sessions.reminder_lead_minutes', '1440'::jsonb);
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
select pg_temp.u(510 + n), pg_temp.u(101), pg_temp.u(501), pg_temp.u(503), pg_temp.u(502), date_trunc('minute', now()) + make_interval(hours => 2 * n),
       date_trunc('minute', now()) + make_interval(hours => 2 * n + 1), 9, 'single', 'scheduled' from generate_series(1, 4) n;
insert into public.session_bookings (id, workspace_id, session_id, member_id, state, rule_version, created_datetime)
select pg_temp.u(520 + n), pg_temp.u(101), pg_temp.u(510 + n), pg_temp.u(201 + n), 'booked', 1, now() - interval '3 days' from generate_series(1, 4) n;
-- the system stamps the time of a booking: these are older than the queue
set local session_replication_role = replica;
update public.session_bookings set created_datetime = now() - interval '3 days' where workspace_id = pg_temp.u(101);
set local session_replication_role = origin;
delete from public.session_notices;
create function pg_temp.no_reminder() returns trigger language plpgsql as $f$
begin
  if position(new.booking_id::text in current_setting('t.stuck', true)) > 0 then raise exception 'no reminder' using errcode = '23514'; end if;
  return new;
end $f$;
create trigger zz_fault_new before insert on public.session_notices for each row execute function pg_temp.no_reminder();
create function pg_temp.reminded() returns text language sql as $f$
  select coalesce(string_agg(right(n.booking_id::text, 1), ' ' order by n.booking_id), 'none') from public.session_notices n where n.kind = 'session_reminder'
$f$;
do $$ begin perform pg_temp.stuck(array[521, 522, 523]); end $$;
select is(pg_temp.run('reminders_queued') || ' ' || pg_temp.reminded(), '1 4', 'three bookings that cannot be reminded take no place of the fourth');
do $$ begin perform pg_temp.stuck('{}'); end $$;
select is(pg_temp.run('reminders_queued') || ' ' || pg_temp.reminded(), '3 1 2 3 4', 'then come the three');
do $$ begin delete from public.session_notice_attempts; delete from public.session_notice_deliveries; delete from public.session_notices; end $$;
select is(pg_temp.run('reminders_queued') || ' ' || pg_temp.reminded(), '3 1 2 3', 'a run still queues no more than it may');
select is(pg_temp.run('reminders_queued') || ' ' || pg_temp.reminded(), '1 1 2 3 4', 'the next one the rest');

-- ── the order is found without sorting what waits ──
do $$ begin
  delete from public.session_notice_attempts;
  delete from public.session_notice_deliveries;
  delete from public.session_notices;
  insert into public.session_notices (workspace_id, kind, member_id, occasion, revision, due_at, facts)
  select pg_temp.u(101), 'session_teacher_account', pg_temp.u(201), n::text, 1, now() - make_interval(secs => n), '{}' from generate_series(1, 20000) n;
  analyze public.session_notices;
end $$;
create function pg_temp.plan_() returns text language plpgsql as $f$
declare v_query text := substring(pg_get_functiondef('public.session_notices_dispatch(integer)'::regprocedure) from 'for v_n in (select \* from public\.session_notices.*?)\s+loop'); v_line text; v text := '';
begin
  for v_line in execute 'explain ' || replace(v_query, 'p_limit', '200') loop v := v || v_line || E'\n'; end loop;
  return v;
end $f$;
select is(pg_temp.plan_() ~ 'Index Scan using session_notices_due' and pg_temp.plan_() !~ 'Sort', true, 'the notices are read in the order of an index');
select is((select count(*)::int from pg_indexes i where i.tablename = 'session_notices' and i.indexname = 'session_notices_due'), 1, 'which is the one there was');
select is((select a.privilege_type from information_schema.column_privileges a where a.table_name = 'session_notices' and a.column_name = 'tried_at' and a.grantee = 'authenticated'), 'SELECT',
          'whoever reads a notice reads when it was tried, and writes nothing');

select * from finish();
rollback;
