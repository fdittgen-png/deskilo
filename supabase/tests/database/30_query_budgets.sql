-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- #1236 — the database half of the performance budgets.
--
-- "Feels fast on my phone" was the standard, and it was the one thing in
-- the #1225 programme with no evidence at all. `grep -rniE "Stopwatch|
-- elapsedMilliseconds|benchmark"` over the repository returned nothing;
-- the only number anywhere was a 12-second Android boot budget whose own
-- comment says it was set to stop a flake.
--
-- Two kinds of assertion here, and the difference matters:
--
--   * **the indexes exist** — deterministic, machine-independent, and
--     the thing that actually decides whether a query is fast. A table
--     added without one, or an index dropped in a refactor, fails here
--     rather than on somebody's phone eighteen months later.
--
--   * **the plan uses them at realistic scale** — 5 000 reservations in
--     one workspace, analyzed, then EXPLAIN. Postgres will happily seq
--     scan a fixture-sized table and be right to, so a plan assertion is
--     meaningless until there are enough rows for the planner to have a
--     choice. This is that many.
--
-- A wall-clock ceiling sits at the end, deliberately loose. On the dev
-- project `member_statement` over twelve months of ledger measures 73 ms;
-- the budget is 400. Its job is to catch a 5x regression on a shared
-- runner, not to measure the runner.
begin;
select plan(10);

-- ------------------------------------------------------- the indexes
select has_index('public', 'reservations', 'reservations_workspace_time_idx',
  'the hub''s window query — workspace and a time range — has its index');
select has_index('public', 'reservations', 'reservations_member_idx',
  'and "my bookings" has its own');
select has_index('public', 'ledger_entries', 'ledger_member_period_idx',
  'a member''s statement for one period has its index');
-- 0400: the register reads through the unique (workspace_id, number)
-- index; the single-column one it duplicated is gone.
select has_index('public', 'invoices', 'invoices_workspace_id_number_key',
  'the invoice register has its index');
select has_index('public', 'events', 'events_pending_idx',
  'the bell badge — what is waiting on me — has its index');

-- --------------------------------------------------- at realistic scale
-- Fires in the seed's trigger-free part too; the transaction rolls it back.
alter table public.reservations enable always trigger zz_system_columns_stamp;

create or replace function pg_temp.seed() returns void language plpgsql as $seed$
declare
  u uuid := '00000000-0000-4000-8000-0000000000e9';
  ws uuid; m uuid;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password,
                          email_confirmed_at, created_at, updated_at)
  values (u, '00000000-0000-0000-0000-000000000000', 'authenticated',
          'authenticated', 'scale@deskilo.test', '', now(), now(), now());
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by)
  values ('Scale', 'FR', 'EUR', 'Europe/Paris', u) returning id into ws;
  insert into public.members (workspace_id, user_id, is_owner, is_admin)
  values (ws, u, true, true) returning id into m;

  -- The bookings go in without their row triggers, except the stamp of the
  -- system columns (made to fire always, above). This file measures plans and
  -- reads, and those triggers (one place at a time, credits, the event log)
  -- look at all earlier bookings for every new one: they took most of the 164
  -- seconds this file ran for, with every other file already done.
  set local session_replication_role = replica;

  -- Five-hour spacing so the blocks do not overlap: `enforce_one_place`
  -- allows a member one reservation at a time, and 5 000 overlapping
  -- rows is not a shape this app can ever hold.
  insert into public.reservations (workspace_id, member_id, starts_at, ends_at,
                                   space_label)
  select ws, m,
         now() - (i * 5 || ' hours')::interval,
         now() - (i * 5 || ' hours')::interval + interval '4 hours',
         'seat ' || i
    from generate_series(1, 5000) i;

  set local session_replication_role = origin;

  -- Twelve rows is not a scale. The planner seq scans a one-page table
  -- and is RIGHT to — this file says so three paragraphs up, and then
  -- the first version of it asserted an index scan over twelve rows and
  -- was correctly refused. A real workspace's ledger is every member's
  -- charges, credits and payments for years: 5 000 rows across five
  -- years of periods is the shape, and it is the volume at which
  -- `ledger_member_period_idx` earns its keep.
  insert into public.ledger_entries (workspace_id, member_id, kind, category,
                                     amount_cents, description, period)
  select ws, m, 'charge', 'subscription', 10000 + i, 'month',
         to_char(now() - ((i % 60) || ' months')::interval, 'YYYY-MM')
    from generate_series(1, 5000) i;

  -- Without this the planner is working from an empty table's statistics
  -- and every plan below is a guess about a table it thinks has one row.
  -- #3099 — the inbox's page: 5 000 events of one workspace, newest first.
  insert into public.events (workspace_id, type, action, actor_member_id,
                             subject_member_id, status, created_at)
  select ws, 'payment', 'created', m, m, 'applied',
         now() - (i || ' minutes')::interval
    from generate_series(1, 5000) i;

  analyze public.reservations;
  analyze public.ledger_entries;
  analyze public.events;

  perform set_config('deskilo.scale.ws', ws::text, false);
  perform set_config('deskilo.scale.member', m::text, false);
  perform set_config('request.jwt.claims',
    json_build_object('sub', u::text, 'role', 'authenticated')::text, false);
end;
$seed$;
grant execute on all functions in schema pg_temp to authenticated, anon;

select pg_temp.seed();

create or replace function pg_temp.plan_for(p_sql text) returns text
language plpgsql as $p$
declare r record; out text := '';
begin
  for r in execute 'explain (format text) ' || p_sql loop
    out := out || r."QUERY PLAN" || E'\n';
  end loop;
  return out;
end;
$p$;
grant execute on all functions in schema pg_temp to authenticated, anon;

select matches(
  pg_temp.plan_for(format(
    $$ select * from public.reservations
        where workspace_id = %L::uuid
          and starts_at >= now() - interval '7 days'
          and starts_at < now() $$,
    current_setting('deskilo.scale.ws'))),
  'Index Scan using reservations_workspace_time_idx',
  'the hub''s week window uses its index at 5 000 rows, not a seq scan');

-- `ok(... not like ...)` rather than pgTAP's `unlike`: that function
-- takes its pattern as `text` and a bare literal arrives as `unknown`,
-- so the overload does not resolve. The assertion is the same one.
select ok(
  pg_temp.plan_for(format(
    $$ select * from public.reservations
        where workspace_id = %L::uuid
          and starts_at >= now() - interval '7 days'
          and starts_at < now() $$,
    current_setting('deskilo.scale.ws'))) not like '%Seq Scan on reservations%',
  'and reads none of the rows outside the window');

select ok(
  pg_temp.plan_for(format(
    $$ select * from public.ledger_entries
        where member_id = %L::uuid and period = %L $$,
    current_setting('deskilo.scale.member'),
    to_char(now(), 'YYYY-MM'))) not like '%Seq Scan on ledger_entries%',
  'a member''s month of ledger is found by an index, not by reading five '
  'years of it');

-- ------------------------------------------------------ the one ceiling
do $time$
declare t0 timestamptz := clock_timestamp();
begin
  perform public.member_statement(
    current_setting('deskilo.scale.member')::uuid,
    to_char(now(), 'YYYY-MM'));
  perform set_config('deskilo.scale.ms',
    round(extract(epoch from clock_timestamp() - t0) * 1000)::text, false);
end;
$time$;

select cmp_ok(
  current_setting('deskilo.scale.ms')::int, '<', 400,
  'member_statement over twelve months answers well inside its budget '
  '(73 ms on the dev project; 400 is the ceiling, loose on purpose)');

-- #3099 (PERF-2) — the 100-row events page as the owner, through RLS:
-- events_select asks event_types_in_view() once per statement. On the dev
-- project this fixture measures 30 ms with the 0400 helper and 8 ms with
-- 0613's; 100 is the ceiling, loose on purpose.
do $page$
declare t0 timestamptz;
begin
  set local role authenticated;
  t0 := clock_timestamp();
  perform count(*) from (
    select * from public.events
     where workspace_id = current_setting('deskilo.scale.ws')::uuid
     order by created_at desc, id desc
     limit 100) page;
  perform set_config('deskilo.scale.events_ms',
    round(extract(epoch from clock_timestamp() - t0) * 1000)::text, false);
  reset role;
end;
$page$;

select cmp_ok(
  current_setting('deskilo.scale.events_ms')::int, '<', 100,
  'the inbox''s 100-row events page answers well inside its budget '
  '(8 ms on the dev project; 100 is the ceiling, loose on purpose)');

select * from finish();
rollback;
