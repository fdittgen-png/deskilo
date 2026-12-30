-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The jobs pass a business at rest by: every one that goes through businesses asks for it, none notes a failure or stops for the
-- others, and after waking the work is done once. A job on neither side of the rule below fails. Rolled back.
begin;
select plan(17);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8502-%s', lpad(n::text, 12, '0'))::uuid
$f$;
-- a statement as person n, with the second factor unless p_aal says otherwise: its answer, or ERR, the code and the reason
create or replace function pg_temp.as_user(n int, p_sql text, p_aal text default 'aal2') returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', p_aal)::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || case when d like '{%' then d::jsonb ->> 'reason' end, '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
-- a statement of the server itself, as in a transaction of its own: the rows it wrote, or the code of its refusal
create or replace function pg_temp.writes(p_sql text) returns text language plpgsql as $f$
declare n bigint;
begin
  perform set_config('deskilo.at_rest', '', true), set_config('deskilo.rest_lets', '', true);
  execute p_sql;
  get diagnostics n = row_count;
  return n::text;
exception when others then return sqlstate;
end $f$;
create or replace function pg_temp.shop(p_name text) returns uuid language sql stable as $f$
  select id from public.workspaces where name = p_name and environment = 'dev'
$f$;
create or replace function pg_temp.person(p_name text, n int) returns uuid language sql stable as $f$
  select id from public.members where workspace_id = pg_temp.shop(p_name) and user_id = pg_temp.u(n)
$f$;
-- person 1 runs the server, 2 owns the business that rests, 3 the one that works on, 4 and 5 are members of the first
do $$
declare r text;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'rest-' || n || '@test.example', '', now(), now(), now()
    from generate_series(1, 5) n;
  insert into public.platform_admins (user_id) values (pg_temp.u(1));
  r := pg_temp.as_user(2, format('select public.create_workspace_once(%L, ''Rest shop'', ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', true, ''{"environmentPairs": true}'')::text', pg_temp.u(11)));
  if r like 'ERR%' then raise exception 'fixture: %', r; end if;
  r := pg_temp.as_user(3, format('select public.create_workspace_once(%L, ''Open shop'', ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', false, ''{}'')::text', pg_temp.u(12)));
  if r like 'ERR%' then raise exception 'fixture: %', r; end if;
  insert into public.members (workspace_id, user_id, status) values (pg_temp.shop('Rest shop'), pg_temp.u(4), 'active'), (pg_temp.shop('Rest shop'), pg_temp.u(5), 'active');
end $$;

-- ── the rule ────────────────────────────────────────────────────────────────────────────────────────────────────────
-- What a job, or a function a server function calls for a job, need not ask, and why.
create temp table need_not_ask (name text primary key, because text not null);
insert into need_not_ask values
  ('federation_retention_purge', 'clears the messages between servers about persons, no row of a business'),
  ('membership_snapshot_issue', 'says for the whole server who is a member where, from what it keeps of them; no row of a business'),
  ('business_old_records_go', 'goes only through businesses that moved away and whose owner said yes: they rest, and that is when their old records go'),
  ('business_old_files_claim_v1', 'names the files of a business whose rows are gone: there is none left that could rest'),
  ('till_terminal_claim_v1', 'a till that connects, no job; the guard refuses it'),
  ('trace_timings_purge', 'clears a measurement of this server'),
  ('payment_reconciliation_tick', 'clears its own runs and wakes the server function, whose claim asks'),
  ('settlement_poll_tick', 'wakes the server function, whose claim asks'),
  ('maintenance_tick', 'wakes the server function, whose claim asks'),
  ('business_outbox_tick', 'wakes the server function when business_outbox_may_go lets a message go: it asks business_at_rest, and only the word of where a business has moved passes');
-- the functions the scheduler calls, and those that hand out work to a server function
create or replace function pg_temp.workers() returns table (name text, prosrc text) language sql stable as $f$
  select distinct p.proname::text, p.prosrc from cron.job j, regexp_matches(j.command, 'public\.([a-z_0-9]+)', 'g') m
    join pg_proc p on p.proname = m[1] and p.pronamespace = 'public'::regnamespace
  union
  select p.proname::text, p.prosrc from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
     and (p.proname ~ '_claim_v1$' or p.proname in ('business_outbox_take', 'counter_journal_unsigned_v1'))
     and not has_function_privilege('authenticated', p.oid, 'execute')
$f$;
create or replace function pg_temp.does_not_ask() returns text language sql stable as $f$
  select string_agg(w.name, ', ' order by w.name collate "C") from pg_temp.workers() w
   where w.prosrc !~ 'business_at_rest\(' and w.prosrc !~ 'maintenance_failure\(' and w.name not in (select name from need_not_ask)
$f$;
select is(pg_temp.does_not_ask(), null,
  'every job that goes through businesses asks business_at_rest, or takes each record in a savepoint and notes it with maintenance_failure');
create function public.rest_probe_tick() returns void language sql as 'select 1';
do $$ begin perform cron.schedule('deskilo-rest-probe', '1 1 * * *', 'select public.rest_probe_tick()'); end $$;
select is(pg_temp.does_not_ask(), 'rest_probe_tick', 'a new job that does not ask is named');
select is((select string_agg(n.name, ', ') from need_not_ask n where n.name not in (select name from pg_temp.workers())), null, 'the list names only jobs that are there');
do $$ begin perform cron.unschedule('deskilo-rest-probe'); end $$;

-- ── two businesses with the same work, one at rest ──────────────────────────────────────────────────────────────────
do $$
declare s text; n int := 40;
begin
  foreach s in array array['Rest shop', 'Open shop'] loop
    n := n + 1;
    insert into public.take_on_batches (workspace_id, kind, file_name, sha256, state, brought_at)
    values (pg_temp.shop(s), 'items', s || '.csv', repeat('b', 64), 'applied', now() - interval '900 days');
    insert into public.payment_intents (id, workspace_id, member_id, provider, order_id, period, amount_cents, currency, created_at)
    select pg_temp.u(n), pg_temp.shop(s), m.id, 'mollie', 'tr_' || n, '2026-12', 1000, 'EUR', now() - interval '2 hours'
      from public.members m where m.workspace_id = pg_temp.shop(s) and m.is_owner;
    insert into public.expense_schedules (workspace_id, member_id, title, amount_cents, starts_on, unit, next_due, status)
    select pg_temp.shop(s), m.id, 'Rent', 5000, public.workspace_today(m.workspace_id) - 65, 'month', public.workspace_today(m.workspace_id) - 65, 'active' from public.members m where m.workspace_id = pg_temp.shop(s) and m.is_owner;
    update public.workspaces set feature_flags = feature_flags || '{"scheduledExpenses": true, "moneyTab": true}' where id = pg_temp.shop(s);
  end loop;
end $$;
select is(pg_temp.as_user(1, format('select public.operator_rest_business_v1(%L, ''moving_away'') ->> ''at_rest''', pg_temp.shop('Rest shop'))), 'true', 'one of them rests');

-- the fingerprint of everything the business has, table by table
create or replace function pg_temp.prints() returns jsonb language plpgsql as $f$
declare r record; v text; o jsonb := '{}';
begin
  for r in select c.relname from pg_class c join pg_attribute a on a.attrelid = c.oid and a.attname = 'workspace_id' and not a.attisdropped
            where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and c.relname not in (select table_name from public.tables_open_at_rest()) loop
    execute format('select count(*) || md5(coalesce(string_agg(t::text, '''' order by t::text), '''')) from public.%I t where workspace_id = $1', r.relname)
      into v using pg_temp.shop('Rest shop');
    if v not like '0%' then o := o || jsonb_build_object(r.relname, v); end if;
  end loop;
  return o;
end $f$;
create temp table before as select pg_temp.prints() as p;
-- every job as the scheduler calls it, each in a transaction of its own as far as the remembered answer goes
create or replace function pg_temp.run_jobs() returns text language plpgsql as $f$
declare r record; v text := '';
begin
  for r in select jobname, command from cron.job where jobname like 'deskilo-%' order by jobname loop
    begin
      perform set_config('deskilo.at_rest', '', true);
      execute r.command;
    exception when others then v := v || r.jobname || ': ' || sqlstate || ' ' || sqlerrm || '; ';
    end;
  end loop;
  return v;
end $f$;
select is(pg_temp.run_jobs(), '', 'every job runs through');
select is((select string_agg(coalesce(b.key, n.key), ', ') from (select * from before, jsonb_each_text(p)) b full join jsonb_each_text(pg_temp.prints()) n on n.key = b.key
            where b.value is distinct from n.value), null, 'and nothing of the business at rest has changed');
select is((select count(*)::int from public.maintenance_runs r, jsonb_array_elements(r.failures) f), 0, 'no job notes a failure');
select is((select string_agg(w.name || ' ' || (b.emptied_at is not null), ', ' order by w.name) from public.take_on_batches b join public.workspaces w on w.id = b.workspace_id),
  'Open shop true, Rest shop false', 'the other business has its work done');
select is((select count(*)::int from public.expense_occurrences where workspace_id = pg_temp.shop('Open shop')), 3, 'with each date of its schedule');
select is((select string_agg(distinct w.name, ', ') from public.payment_reconciliation_claim_v1(300, now() + interval '1 minute', 50) c join public.workspaces w on w.id = c.workspace_id),
  'Open shop', 'a server function is handed the payments of the other business');
select is((select count(*)::int from public.payment_reconciliation_claim_v1(300, now() + interval '1 minute', 50)), 0, 'and none of the one at rest');
select is(public.maintenance_failure('session', 'x', 'DKR24'), '[]'::jsonb, 'a record of a business at rest is no failure');
select is('[{"item": "a"}]'::jsonb || public.maintenance_failure('session', 'x', 'DKR24'), '[{"item": "a"}]'::jsonb, 'and leaves those of the others as they are');

-- ── awake ───────────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.as_user(1, format('select public.operator_wake_business_v1(%L) ->> ''at_rest''', pg_temp.shop('Rest shop'))), 'false', 'it wakes');
select is(pg_temp.run_jobs() || pg_temp.run_jobs(), '', 'the jobs run twice');
select is((select count(*)::int || ' ' || count(distinct due_on) from public.expense_occurrences where workspace_id = pg_temp.shop('Rest shop')), '3 3',
  'each date the schedule owes stands there once, none for each day missed');
select is((select count(*)::int from public.take_on_batches where emptied_at is null), 0, 'what was to be cleared is cleared');
select * from finish();
rollback;
