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
select plan(46);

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

-- ------------------------------------- a receipt split over its invoices
-- 5 000 lines in two statements, the later one of 200: 4 998 matched to an invoice each, two still open, and as many
-- requests answered. The
-- commands read a line, its payment, the parts of that payment and the request id, each by an index.
alter table public.invoices enable always trigger zz_system_columns_stamp;
alter table public.ledger_entries enable always trigger zz_system_columns_stamp;
alter table public.invoice_matches enable always trigger zz_system_columns_stamp;
alter table public.invoice_match_payments enable always trigger zz_system_columns_stamp;
alter table public.bank_statement_lines enable always trigger zz_system_columns_stamp;
alter table public.purchase_requests enable always trigger zz_system_columns_stamp;
alter table public.members enable always trigger zz_system_columns_stamp;

-- The first statement of a new business, read before anything analyzed the tables of the bank: the server knows nothing of
-- how many movements they hold. 200 movements in and 200 out of one amount; each of those in could be any of 60 payments
-- declared, or bring back any of the debits before it.
create or replace function pg_temp.seed_unread() returns void language plpgsql as $unread$
declare
  u uuid := '00000000-0000-4000-8000-0000000000e9';
  ws uuid := md5('unread')::uuid;
  m uuid := md5('unread owner')::uuid;
  acc uuid := md5('unread account')::uuid;
  st uuid := md5('unread statement')::uuid;
begin
  insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
  values (ws, 'Unread', 'FR', 'EUR', 'Europe/Paris', u, '{"moneyTab": true, "invoicing": true, "bankImport": true, "purchases": true}');
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin) values (m, ws, u, true, true);
  insert into public.bank_accounts (id, workspace_id, name, currency) values (acc, ws, 'Current', 'EUR');
  insert into public.bank_statements (id, workspace_id, bank_account_id, format, account, currency, source_sha256, period_from, period_to)
  values (st, ws, acc, 'camt053', 'Current', 'EUR', repeat('d', 64), '2026-10-01', '2026-10-31');
  set local session_replication_role = replica;
  insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, event_id)
  select md5('unread declared ' || i)::uuid, ws, m, 'credit', 'payment', 5000, 'T', '2026-10', date '2026-10-01' + i % 28, md5('unread event ' || i)::uuid
    from generate_series(1, 60) i;
  insert into public.bank_statement_lines (id, statement_id, workspace_id, bank_account_id, account, position, booking_date, value_date,
                                           amount_cents, currency, transaction_id, reference, line_hash, movement_hash)
  select md5('unread ' || i)::uuid, st, ws, acc, 'Current', i, date '2026-10-01' + i / 14, date '2026-10-01' + i / 14,
         case when i % 2 = 0 then -5000 else 5000 end, 'EUR', 'UN' || i, '', repeat(md5('unread ' || i), 2), repeat(md5('unread ' || i), 2)
    from generate_series(1, 400) i;
  set local session_replication_role = origin;
end;
$unread$;
do $s$ begin perform pg_temp.seed_unread(); end $s$;
do $unread$
declare
  t0 timestamptz := clock_timestamp();
  v jsonb := public.bank_statement_lines_v1(md5('unread statement')::uuid);
begin
  perform set_config('deskilo.scale.unread_ms', round(extract(epoch from clock_timestamp() - t0) * 1000)::text, false);
  perform set_config('deskilo.scale.unread', (select count(*) || ' ' || sum(jsonb_array_length(x -> 'declared_candidates')) || ' '
      || sum(jsonb_array_length(x -> 'return_candidates')) from jsonb_array_elements(v) x), false);
end;
$unread$;
select is(current_setting('deskilo.scale.unread'), '400 12000 20498',
  'a statement of 400 movements is read whole before the tables have statistics, with every payment and debit that fits');
-- 0.85 seconds on a machine of ours, and twelve while every list was built again for each of the 400 movements.
select cmp_ok(current_setting('deskilo.scale.unread_ms')::int, '<', 4500,
  'and opens in the time it takes with them (the ceiling is loose on purpose)');

create or replace function pg_temp.seed_bank() returns void language plpgsql as $bank$
declare
  ws uuid := current_setting('deskilo.scale.ws')::uuid;
  m uuid := current_setting('deskilo.scale.member')::uuid;
  st uuid;
  late uuid;
begin
  update public.workspaces
     set feature_flags = feature_flags || '{"moneyTab": true, "invoicing": true, "bankImport": true,
                                            "standaloneInvoicing": true}'::jsonb
   where id = ws;
  delete from public.validation_policies where workspace_id = ws;
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (ws, 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('c', 64), '2026-10-01', '2026-10-31')
  returning id into st;
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (ws, 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('e', 64), '2026-10-01', '2026-10-31')
  returning id into late;
  perform set_config('deskilo.scale.statement', late::text, false);
  -- Without the row triggers, except the stamp, as the bookings above.
  set local session_replication_role = replica;
  insert into public.members (id, workspace_id, status, person_id)
  values (md5('second customer')::uuid, ws, 'customer', md5('second person')::uuid);
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                               member_name, workspace_name, issuer_name, signature, period, kind, source, service_date, due_on)
  select md5('invoice ' || i)::uuid, ws, m, m, 'SCALE-' || i, 'Scale', '[]'::jsonb, 10000, 'EUR', 'Scale', 'Scale', 'Scale',
         'sig', null, 'full', 'standalone', date '2026-10-01', date '2026-10-31'
    from generate_series(1, 5000) i
  union all
  select md5('invoice of the second customer')::uuid, ws, md5('second customer')::uuid, m, 'SCALE-S', 'Scale', '[]'::jsonb, 7500, 'EUR',
         'Second', 'Scale', 'Scale', 'sig', null, 'full', 'standalone', date '2026-10-01', date '2026-10-31';
  insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on)
  select md5('payment ' || i)::uuid, ws, m, 'credit', 'payment', 10000, 'RF' || i, '2026-10', '2026-10-21'
    from generate_series(1, 4998) i;
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, note, status, payment_ledger_id, by_name)
  select ws, md5('invoice ' || i)::uuid, 10000, 'exact', '', 'confirmed', md5('payment ' || i)::uuid, 'Scale'
    from generate_series(1, 4998) i;
  insert into public.invoice_match_payments (workspace_id, invoice_id, payment_ledger_id, amount_cents, resolution, note, by_name)
  select ws, md5('invoice ' || i)::uuid, md5('payment ' || i)::uuid, 10000, 'exact', '', 'Scale'
    from generate_series(1, 4998) i;
  insert into public.bank_statement_lines (id, statement_id, workspace_id, account, position, booking_date, value_date,
                                           amount_cents, currency, transaction_id, reference, line_hash, movement_hash,
                                           payment_ledger_id, invoice_id)
  select md5('line ' || i)::uuid, case when i > 4800 then late else st end, ws, 'FR7630006000011234567890189', i, '2026-10-21', '2026-10-21',
         case when i > 4998 then 20000 else 10000 end, 'EUR', 'SC' || i, 'RF' || i, lpad(i::text, 64, '0'), lpad(i::text, 64, '0'),
         case when i > 4998 then null else md5('payment ' || i)::uuid end,
         case when i > 4998 then null else md5('invoice ' || i)::uuid end
    from generate_series(1, 5000) i;
  insert into public.purchase_requests (workspace_id, request_id, operation, digest, result)
  select ws, md5('request ' || i)::uuid, 'scale', 'scale', '{}'::jsonb from generate_series(1, 5000) i;
  set local session_replication_role = origin;
  analyze public.invoices;
  analyze public.ledger_entries;
  analyze public.invoice_matches;
  analyze public.invoice_match_payments;
  analyze public.bank_statement_lines;
  analyze public.purchase_requests;
end;
$bank$;
do $s$ begin perform pg_temp.seed_bank(); end $s$;

select ok(
  pg_temp.plan_for($$ select * from public.bank_statement_lines where id = md5('line 5000')::uuid $$)
    not like '%Seq Scan on bank_statement_lines%',
  'a line among 5 000 is found by an index');
select ok(
  pg_temp.plan_for($$ select * from public.invoice_match_payments where payment_ledger_id = md5('payment 7')::uuid $$)
    not like '%Seq Scan on invoice_match_payments%',
  'the parts of a payment are found by an index');
select ok(
  pg_temp.plan_for(format(
    $$ select * from public.purchase_requests where workspace_id = %L::uuid and request_id = md5('request 7')::uuid $$,
    current_setting('deskilo.scale.ws'))) not like '%Seq Scan on purchase_requests%',
  'a request answered before is found by an index');

do $split$
declare
  t0 timestamptz := clock_timestamp();
begin
  perform public.allocate_bank_line_v1(md5('line 5000')::uuid, jsonb_build_array(
    jsonb_build_object('invoice_id', md5('invoice 4999')::uuid, 'amount_cents', 10000, 'due_cents', 10000),
    jsonb_build_object('invoice_id', md5('invoice 5000')::uuid, 'amount_cents', 10000, 'due_cents', 10000)),
    'scale', md5('split')::uuid);
  perform set_config('deskilo.scale.split_ms', round(extract(epoch from clock_timestamp() - t0) * 1000)::text, false);
  t0 := clock_timestamp();
  perform public.unallocate_bank_line_v1(md5('line 5000')::uuid, md5('invoice 5000')::uuid, 'scale', md5('undo')::uuid);
  perform set_config('deskilo.scale.undo_ms', round(extract(epoch from clock_timestamp() - t0) * 1000)::text, false);
end;
$split$;
select cmp_ok(current_setting('deskilo.scale.split_ms')::int, '<', 1000,
  'a receipt is split over two invoices well inside its budget (the ceiling is loose on purpose)');
select cmp_ok(current_setting('deskilo.scale.undo_ms')::int, '<', 1000,
  'and one part is undone well inside its budget (the ceiling is loose on purpose)');

-- Another movement of the statement is spread over two customers, with a rest on it. The page reads the statements of the
-- workspace and every movement of this one, each with its parts, its customers and what is free on it.
do $spread$
declare
  t0 timestamptz := clock_timestamp();
  v jsonb;
begin
  perform public.allocate_bank_line_v1(md5('line 4999')::uuid, jsonb_build_array(
    jsonb_build_object('invoice_id', md5('invoice 5000')::uuid, 'amount_cents', 10000, 'due_cents', 10000),
    jsonb_build_object('invoice_id', md5('invoice of the second customer')::uuid, 'amount_cents', 7500, 'due_cents', 7500)),
    'scale', md5('spread')::uuid);
  perform set_config('deskilo.scale.spread_ms', round(extract(epoch from clock_timestamp() - t0) * 1000)::text, false);
  t0 := clock_timestamp();
  v := public.bank_statement_lines_v1(current_setting('deskilo.scale.statement')::uuid);
  perform set_config('deskilo.scale.lines_ms', round(extract(epoch from clock_timestamp() - t0) * 1000)::text, false);
  perform set_config('deskilo.scale.lines', (select jsonb_array_length(v) || ' ' || (x ->> 'left_on_line_cents') || ' '
      || jsonb_array_length(x -> 'allocations') from jsonb_array_elements(v) x where x ->> 'id' = md5('line 4999')::uuid::text), false);
  t0 := clock_timestamp();
  v := public.bank_statements_v1(current_setting('deskilo.scale.ws')::uuid);
  perform set_config('deskilo.scale.statements_ms', round(extract(epoch from clock_timestamp() - t0) * 1000)::text, false);
end;
$spread$;
select is(current_setting('deskilo.scale.lines'), '200 2500 2',
  'a statement of 200 movements is read whole, one of them spread over two customers with 25.00 free on it');
select cmp_ok(current_setting('deskilo.scale.spread_ms')::int, '<', 1000,
  'a movement is spread over two customers well inside its budget (the ceiling is loose on purpose)');
select cmp_ok(current_setting('deskilo.scale.lines_ms')::int, '<', 4000,
  'its movements are read well inside the time a statement of a signed-in person has');
select cmp_ok(current_setting('deskilo.scale.statements_ms')::int, '<', 1000,
  'and so are the statements of the workspace, with what is to do among their 5 000 movements');

-- Beside them 1 000 credit notes, each with one part paid back, and a statement of 200 open movements out. The page of the
-- statement looks for the refunds each movement can have paid; the command takes one.
create or replace function pg_temp.seed_refunds() returns void language plpgsql as $refunds$
declare
  ws uuid := current_setting('deskilo.scale.ws')::uuid;
  m uuid := current_setting('deskilo.scale.member')::uuid;
  st uuid;
begin
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (ws, 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('d', 64), '2026-11-01', '2026-11-30')
  returning id into st;
  perform set_config('deskilo.scale.refund_statement', st::text, false);
  alter table public.credit_note_refunds enable always trigger zz_system_columns_stamp;
  set local session_replication_role = replica;
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                               member_name, workspace_name, issuer_name, signature, period, kind, source, service_date, due_on)
  select md5('credit note ' || i)::uuid, ws, m, m, 'SCALE-C-' || i, 'Scale', '[]'::jsonb, -20000, 'EUR', 'Scale', 'Scale',
         'Scale', 'sig', null, 'full', 'standalone', '2026-10-01', '2026-10-31'
    from generate_series(1, 1000) i;
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, note, status, by_name)
  select ws, md5('credit note ' || i)::uuid, 5000 + i, 'refunded', '', 'confirmed', 'Scale' from generate_series(1, 1000) i;
  insert into public.credit_note_refunds (id, workspace_id, invoice_id, member_id, amount_cents, paid_at, way, status, by_name)
  select md5('refund ' || i)::uuid, ws, md5('credit note ' || i)::uuid, m, 5000 + i, '2026-11-02 10:00+00', 'transfer',
         'confirmed', 'Scale'
    from generate_series(1, 1000) i;
  insert into public.bank_statement_lines (id, statement_id, workspace_id, account, position, booking_date, value_date,
                                           amount_cents, currency, transaction_id, reference, line_hash, movement_hash)
  select md5('line out ' || i)::uuid, st, ws, 'FR7630006000011234567890189', i, '2026-11-03', '2026-11-03', -5000 - i, 'EUR',
         'SO' || i, 'RO' || i, lpad(i::text, 64, 'd'), lpad(i::text, 64, 'd')
    from generate_series(1, 200) i;
  set local session_replication_role = origin;
  analyze public.invoices;
  analyze public.invoice_matches;
  analyze public.credit_note_refunds;
  analyze public.bank_statement_lines;
end;
$refunds$;
do $s$ begin perform pg_temp.seed_refunds(); end $s$;

do $refund$
declare
  t0 timestamptz := clock_timestamp();
  v jsonb;
begin
  v := public.bank_statement_lines_v1(current_setting('deskilo.scale.refund_statement')::uuid);
  perform set_config('deskilo.scale.out_ms', round(extract(epoch from clock_timestamp() - t0) * 1000)::text, false);
  t0 := clock_timestamp();
  perform public.reconcile_bank_line_refund_part_v1(md5('line out 7')::uuid, md5('credit note 7')::uuid,
                                                    md5('refund 7')::uuid, md5('refund request')::uuid);
  perform set_config('deskilo.scale.part_ms', round(extract(epoch from clock_timestamp() - t0) * 1000)::text, false);
end;
$refund$;
select cmp_ok(current_setting('deskilo.scale.out_ms')::int, '<', 4000,
  'a statement of 200 open movements out is read beside 1 000 credit notes well inside the time a statement has');
select cmp_ok(current_setting('deskilo.scale.part_ms')::int, '<', 1000,
  'and one of them pays back a part of a refund well inside its budget (the ceiling is loose on purpose)');

-- ------------------------------------- the costs and the income booked from the bank
-- Two statements of 200 movements beside the ones above: each of the first carries a cost, as 2 000 older ones do, and each of
-- the second is still open. The page reads both, counts what is to do, and asks for the open ones what the newest movement
-- like each ended as: half are found by the account of the other side, half by their text.
create or replace function pg_temp.seed_entries() returns void language plpgsql as $entries$
declare
  ws uuid := current_setting('deskilo.scale.ws')::uuid;
  m uuid := current_setting('deskilo.scale.member')::uuid;
  cat uuid;
  st uuid;
begin
  perform public.expense_categories_seed(ws);
  select id into cat from public.expense_categories where workspace_id = ws and code = 'bank_charges';
  alter table public.bank_line_entries enable always trigger zz_system_columns_stamp;
  for n in 1..3 loop
    insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
    values (ws, 'camt053', 'FR7630006000011234567890189', 'EUR', repeat(n::text, 64), '2026-12-01', '2026-12-31')
    returning id into st;
    perform set_config('deskilo.scale.entries_' || n, st::text, false);
  end loop;
  set local session_replication_role = replica;
  insert into public.bank_statement_lines (id, statement_id, workspace_id, account, position, booking_date, value_date,
                                           amount_cents, currency, transaction_id, reference, line_hash, movement_hash,
                                           counterparty_iban, remittance)
  select md5('line booked ' || i)::uuid,
         current_setting('deskilo.scale.entries_' || case when i <= 2000 then 1 when i <= 2200 then 2 else 3 end)::uuid,
         ws, 'FR7630006000011234567890189', i, '2026-12-03', '2026-12-03', -1890, 'EUR', 'SE' || i, '',
         lpad(i::text, 64, 'e'), lpad(i::text, 64, 'e'),
         case when i % 2 = 0 then 'FR76' || lpad((i % 200)::text, 23, '0') else '' end,
         -- a text without its digits: one of 100, in letters
         'Card fee ' || translate((i % 200)::text, '0123456789', 'abcdefghij') || ' of day ' || i
    from generate_series(1, 2400) i;
  insert into public.bank_line_entries (id, workspace_id, line_id, direction, amount_cents, category_id, category, net_cents,
                                        entry_day, request_id, actor_member_id)
  select md5('entry ' || i)::uuid, ws, md5('line booked ' || i)::uuid, 'cost', 1890, cat, 'Bank charges', 1890, '2026-12-03',
         md5('entry request ' || i)::uuid, m
    from generate_series(1, 2200) i;
  set local session_replication_role = origin;
  analyze public.bank_statement_lines;
  analyze public.bank_line_entries;
end;
$entries$;
do $s$ begin perform pg_temp.seed_entries(); end $s$;

select ok(
  pg_temp.plan_for($$ select * from public.bank_line_entries where line_id = md5('line booked 7')::uuid $$)
    not like '%Seq Scan on bank_line_entries%',
  'the entries of a movement are found by an index');

do $booked$
declare
  t0 timestamptz := clock_timestamp();
  v jsonb;
begin
  v := public.bank_statement_lines_v1(current_setting('deskilo.scale.entries_2')::uuid);
  perform set_config('deskilo.scale.booked_ms', round(extract(epoch from clock_timestamp() - t0) * 1000)::text, false);
  perform set_config('deskilo.scale.booked', (select count(*) || ' ' || count(*) filter (where x ->> 'status' = 'reconciled'
      and x #>> '{entries,0,amount_cents}' = '1890') from jsonb_array_elements(v) x), false);
  t0 := clock_timestamp();
  v := public.bank_line_last_time_v1(current_setting('deskilo.scale.entries_3')::uuid);
  perform set_config('deskilo.scale.last_ms', round(extract(epoch from clock_timestamp() - t0) * 1000)::text, false);
  perform set_config('deskilo.scale.last', (select count(*) filter (where x ->> 'reason' = 'iban') || ' '
      || count(*) filter (where x ->> 'reason' = 'text') from jsonb_array_elements(v) x), false);
  t0 := clock_timestamp();
  v := public.bank_statements_v1(current_setting('deskilo.scale.ws')::uuid);
  perform set_config('deskilo.scale.todo_ms', round(extract(epoch from clock_timestamp() - t0) * 1000)::text, false);
  perform set_config('deskilo.scale.todo', (select string_agg(x ->> 'open', ' ' order by x ->> 'open') from jsonb_array_elements(v) x
      where x ->> 'id' in (current_setting('deskilo.scale.entries_1'), current_setting('deskilo.scale.entries_2'),
                           current_setting('deskilo.scale.entries_3'))), false);
  t0 := clock_timestamp();
  perform public.book_bank_line_v1(md5('line booked 2201')::uuid,
    (select id from public.expense_categories where workspace_id = current_setting('deskilo.scale.ws')::uuid and code = 'bank_charges'),
    null, 'scale', md5('book')::uuid);
  perform set_config('deskilo.scale.book_ms', round(extract(epoch from clock_timestamp() - t0) * 1000)::text, false);
end;
$booked$;
select is(current_setting('deskilo.scale.booked'), '200 200', 'a statement of 200 movements names the cost booked from each');
select is(current_setting('deskilo.scale.last'), '100 100', 'each of 200 open movements finds the one like it among 2 200');
select is(current_setting('deskilo.scale.todo'), '0 0 200', 'only the open ones are to do');
select cmp_ok(current_setting('deskilo.scale.booked_ms')::int, '<', 4000,
  'a statement of booked movements is read well inside the time a statement of a signed-in person has');
select cmp_ok(current_setting('deskilo.scale.last_ms')::int, '<', 4000,
  'and so is what happened last time');
select cmp_ok(current_setting('deskilo.scale.todo_ms')::int, '<', 1000,
  'and what is to do in every statement, 2 200 of the movements booked');
select cmp_ok(current_setting('deskilo.scale.book_ms')::int, '<', 1000,
  'a cost is booked well inside its budget (the ceiling is loose on purpose)');

-- ------------------------------------------------- three years of movements
-- 2 400 more in 24 statements bring the business to 10 000 movements, about 9 000 of them settled in every way there is. Of
-- each twelve: two customers share one whole, two share one with a rest, a bill is paid, two bills are paid whole, two with a
-- rest, a supplier pays back, one is set aside, one is a payout, one is a pair, one came with a fee kept, one is a cost or an
-- income, and one is open, to clarify or to review. The list took 2.6 s of these when it asked movement by movement; from
-- sums it takes 0.04 s.
create or replace function pg_temp.seed_ways() returns void language plpgsql as $ways$
declare
  ws uuid := current_setting('deskilo.scale.ws')::uuid;
  m uuid := current_setting('deskilo.scale.member')::uuid;
  cat uuid;
  t text;
begin
  select id into cat from public.expense_categories where workspace_id = ws and code = 'bank_charges';
  foreach t in array array['bank_statements', 'bank_line_receipts', 'outgoing_payments', 'bank_line_payments', 'purchase_supplier_refunds',
                           'bank_line_closures', 'provider_payouts'] loop
    execute format('alter table public.%I enable always trigger zz_system_columns_stamp', t);
  end loop;
  set local session_replication_role = replica;
  insert into public.bank_statements (id, workspace_id, format, account, currency, source_sha256, period_from, period_to)
  select md5('month ' || n)::uuid, ws, 'camt053', 'FR7630006000011234567890189', 'EUR', repeat(md5('month ' || n), 2),
         (date '2025-01-01' + make_interval(months => n))::date, (date '2025-01-31' + make_interval(months => n))::date
    from generate_series(0, 23) n;
  create temp table way as
  select i, i % 12 as k, md5('way ' || i)::uuid as id, md5('way paid ' || i)::uuid as paid, md5('way ended ' || i)::uuid as ended,
         case when i % 12 in (2, 3, 4) or i % 24 = 10 then -5000 else 5000 end as cents
    from generate_series(1, 2400) i;
  insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on)
  select w.paid, ws, m, 'credit', 'payment', case when k = 9 then 5100 else 3000 end, 'way', '2026-10', date '2026-10-21' from way w where k in (0, 1, 9)
  union all
  select md5('way second ' || i)::uuid, ws, md5('second customer')::uuid, 'credit', 'payment', case when k = 0 then 2000 else 1500 end,
         'way', '2026-10', date '2026-10-21' from way w where k in (0, 1);
  insert into public.outgoing_payments (id, workspace_id, payee_kind, payee_member_id, currency, amount_cents, method, reported_paid_on,
                                        state, actor_member_id, request_id)
  select w.paid, ws, 'member', m, 'EUR', case when k = 2 then 5000 else 3000 end, 'bank_transfer', date '2026-10-21', 'reconciled', m, w.paid
    from way w where k in (2, 3, 4)
  union all
  select md5('way second ' || i)::uuid, ws, 'member', m, 'EUR', case when k = 3 then 2000 else 1500 end, 'bank_transfer', date '2026-10-21',
         'reconciled', m, md5('way second ' || i)::uuid from way w where k in (3, 4);
  insert into public.provider_payouts (id, workspace_id, provider, payout_id, amount_cents, currency, status)
  select w.paid, ws, 'stripe', 'po_' || i, 5000, 'EUR', 'paid' from way w where k = 7;
  insert into public.bank_line_closures (id, workspace_id, line_id, ending, payout_id, kind, request_id, actor_member_id)
  select w.ended, ws, w.id, case when k = 7 then 'payout' else 'set_aside' end, case when k = 7 then w.paid end,
         case k when 6 then 'private' when 8 then 'own_transfer' when 11 then 'to_clarify' end, w.ended, m
    from way w where k in (6, 7, 8) or i % 36 = 11;
  insert into public.bank_statement_lines (id, statement_id, workspace_id, account, position, booking_date, value_date, amount_cents,
                                           currency, transaction_id, reference, line_hash, movement_hash, payment_ledger_id,
                                           outgoing_payment_id, state, closure_id, payout_id, paired_line_id, clarify_id, resembles_line_id)
  select w.id, md5('month ' || (i - 1) / 100)::uuid, ws, 'FR7630006000011234567890189', i, (date '2025-01-01' + make_interval(months => (i - 1) / 100))::date,
         (date '2025-01-01' + make_interval(months => (i - 1) / 100))::date, cents, 'EUR',
         'WAY' || i, '', lpad(i::text, 64, 'f'), lpad(i::text, 64, 'f'), case when k in (0, 1, 9) then w.paid end,
         case when k in (2, 3, 4) then w.paid end,
         case when k in (6, 8) then 'set_aside' when k = 7 then 'payout' when i % 36 = 23 then 'review' else 'open' end,
         case when k in (6, 7, 8) then w.ended end, case when k = 7 then w.paid end, case when k = 8 then md5('way ' || (i + 12))::uuid end,
         case when i % 36 = 11 then w.ended end, case when i % 36 = 23 then md5('way 1')::uuid end
    from way w;
  insert into public.bank_line_receipts (workspace_id, line_id, payment_ledger_id, member_id, amount_cents, actor_member_id)
  select ws, w.id, md5('way second ' || i)::uuid, md5('second customer')::uuid, case when k = 0 then 2000 else 1500 end, m from way w where k in (0, 1);
  insert into public.bank_line_payments (workspace_id, line_id, outgoing_payment_id, amount_cents, actor_member_id)
  select ws, w.id, md5('way second ' || i)::uuid, case when k = 3 then 2000 else 1500 end, m from way w where k in (3, 4);
  insert into public.purchase_supplier_refunds (workspace_id, supplier_credit_id, line_id, amount_cents, received_on, request_id, actor_member_id)
  select ws, w.ended, w.id, 5000, date '2026-10-21', w.id, m from way w where k = 5;
  insert into public.bank_line_entries (workspace_id, line_id, direction, amount_cents, category_id, category, net_cents, entry_day,
                                        request_id, actor_member_id)
  select ws, w.id, case when k = 9 or cents < 0 then 'cost' else 'income' end, case when k = 9 then 100 else 5000 end,
         case when k = 9 or cents < 0 then cat end, '', case when k = 9 then 100 else 5000 end, date '2026-10-21', w.id, m
    from way w where k in (9, 10);
  set local session_replication_role = origin;
  analyze public.bank_statements;
  analyze public.bank_statement_lines;
  analyze public.ledger_entries;
  analyze public.bank_line_receipts;
  analyze public.bank_line_payments;
  analyze public.outgoing_payments;
  analyze public.purchase_supplier_refunds;
  analyze public.bank_line_entries;
end;
$ways$;
do $s$ begin perform pg_temp.seed_ways(); end $s$;
do $years$
declare
  t0 timestamptz := clock_timestamp();
  v jsonb;
begin
  v := public.bank_statements_v1(current_setting('deskilo.scale.ws')::uuid);
  perform set_config('deskilo.scale.years_ms', round(extract(epoch from clock_timestamp() - t0) * 1000)::text, false);
  perform set_config('deskilo.scale.years', (select sum((x ->> 'lines')::int) || ' ' || sum((x ->> 'open')::int) from jsonb_array_elements(v) x), false);
  t0 := clock_timestamp();
  v := public.kpi_bank_movements(current_setting('deskilo.scale.ws')::uuid, '2025-01', '2026-12');
  perform set_config('deskilo.scale.figures_ms', round(extract(epoch from clock_timestamp() - t0) * 1000)::text, false);
  perform set_config('deskilo.scale.figures', (v #>> '{accounts,0,lines}') || ' ' || jsonb_array_length(v -> 'months'), false);
end;
$years$;
select is(current_setting('deskilo.scale.years'), '10000 999',
  'the statements of three years hold 10 000 movements, and count the ones still to do');
select cmp_ok(current_setting('deskilo.scale.years_ms')::int, '<', 1000,
  'and they are read about as fast as those of one month (the ceiling is loose on purpose)');
select is(current_setting('deskilo.scale.figures'), '10000 24', 'the bank figures of 24 months count the same 10 000 movements');
select cmp_ok(current_setting('deskilo.scale.figures_ms')::int, '<', 1000,
  'and are worked out from sums as well (the ceiling is loose on purpose)');

-- ------------------------------------------- years of equal payments
-- The movements above get their account, and 2 400 debits of one and the same amount stand beside them. Three statements are
-- read: 200 open movements out, 200 open movements in, and 40 open movements in of the amount of those debits, each of which
-- any of the 2 400 could have come back as.
create or replace function pg_temp.seed_equal() returns void language plpgsql as $equal$
declare
  ws uuid := current_setting('deskilo.scale.ws')::uuid;
  acc uuid;
begin
  update public.workspaces set feature_flags = feature_flags || '{"purchases": true, "scheduledExpenses": true, "premisesLease": true}'::jsonb where id = ws;
  insert into public.bank_accounts (workspace_id, name, currency) values (ws, 'Current', 'EUR') returning id into acc;
  set local session_replication_role = replica;
  update public.bank_statement_lines set bank_account_id = acc where workspace_id = ws;
  insert into public.bank_statements (id, workspace_id, bank_account_id, format, account, currency, source_sha256, period_from, period_to)
  select md5('equal ' || k)::uuid, ws, acc, 'camt053', 'Current', 'EUR', repeat(md5('equal ' || k), 2), d, d + 27
    from (values ('old', date '2026-01-01'), ('out', date '2027-01-01'), ('in', date '2027-01-01'), ('same', date '2027-01-01')) x(k, d);
  insert into public.bank_statement_lines (id, statement_id, workspace_id, bank_account_id, account, position, booking_date, value_date,
                                           amount_cents, currency, transaction_id, reference, line_hash, movement_hash)
  select md5('equal ' || k || i)::uuid, md5('equal ' || k)::uuid, ws, acc, 'Current', i, d + i % 28, d + i % 28,
         case k when 'old' then -7777 when 'out' then -200000 - i when 'in' then 300000 + i else 7777 end,
         'EUR', 'EQ' || k || i, '', repeat(md5(k || i), 2), repeat(md5(k || i), 2)
    from (values ('old', date '2026-01-01', 2400), ('out', date '2027-01-01', 200), ('in', date '2027-01-01', 200),
                 ('same', date '2027-01-01', 40)) x(k, d, n)
   cross join lateral generate_series(1, n) i;
  set local session_replication_role = origin;
  analyze public.bank_statements;
  analyze public.bank_statement_lines;
end;
$equal$;
do $s$ begin perform pg_temp.seed_equal(); end $s$;
do $equal$
declare
  t0 timestamptz;
  v jsonb;
  k text;
begin
  foreach k in array array['out', 'in', 'same'] loop
    t0 := clock_timestamp();
    v := public.bank_statement_lines_v1(md5('equal ' || k)::uuid);
    perform set_config('deskilo.scale.equal_' || k || '_ms', round(extract(epoch from clock_timestamp() - t0) * 1000)::text, false);
    perform set_config('deskilo.scale.equal_' || k, (select count(*) || ' ' || sum(jsonb_array_length(x -> 'return_candidates'))
      from jsonb_array_elements(v) x), false);
  end loop;
end;
$equal$;
select is(concat_ws(', ', current_setting('deskilo.scale.equal_out'), current_setting('deskilo.scale.equal_in'), current_setting('deskilo.scale.equal_same')),
  '200 0, 200 0, 40 96000', 'the three statements are read whole, each of the 40 with all 2 400 debits it could bring back');
-- 0.35 seconds for the first two and 0.8 for the third on a machine of ours, three times that on a hosted runner; looked for
-- one movement after the other they took 2.6, 3.2 and seven seconds here. Most of the third is its answer: 96 000 debits.
-- A slow runner needed 2.8 seconds for the third, so it has five.
select cmp_ok(current_setting('deskilo.scale.equal_out_ms')::int, '<', 2500,
  'a statement of 200 open movements out opens beside 10 000 older ones as in the first month');
select cmp_ok(current_setting('deskilo.scale.equal_in_ms')::int, '<', 2500, 'and one of 200 open movements in');
select cmp_ok(current_setting('deskilo.scale.equal_same_ms')::int, '<', 5000,
  'and one of 40 movements in beside 2 400 debits of the very same amount');

-- ------------------------------------------- a period of 2 000 customers
-- The month before it is handed to the accountant: every customer owes an invoice of September, pays it on some day of
-- October and is billed again, all on one day. The check reads each customer's statement at both ends of the month, the books and the exports. A
-- signed-in person's statement is stopped after 8 seconds.
alter table public.members enable always trigger zz_system_columns_stamp;
alter table public.invoice_match_history enable always trigger zz_system_columns_stamp;
alter table public.invoice_matches enable always trigger invoice_matches_history;
alter table public.invoice_match_payments enable always trigger invoice_match_payments_history;

create or replace function pg_temp.seed_period() returns void language plpgsql as $period$
declare
  u uuid := '00000000-0000-4000-8000-0000000000e9';
  ws uuid := '00000000-0000-4000-8000-0000000000f0';
  site uuid := '00000000-0000-4000-8000-0000000000f1';
  me uuid := '00000000-0000-4000-8000-0000000000f2';
  r record;
begin
  insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
  values (ws, 'Period', 'FR', 'EUR', 'Europe/Paris', u, '{"moneyTab": true, "invoicing": true, "accountingBook": true, "accountingPeriods": true}');
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values (me, ws, u, true, true, 'active');
  insert into public.sites (id, workspace_id, name, legal_id, country_code, is_default) values (site, ws, 'Main', '111', 'FR', true);
  for r in select * from (values ('customers', '411', 'asset'), ('bank', '512', 'asset'), ('revenue', '706', 'income')) x(role, code, kind) loop
    perform public.save_book_mapping(ws, site, r.role,
      (public.save_book_account(ws, site, null, r.code, r.code, r.kind, true, 'manual', 0) ->> 'id')::uuid, '2020-01-01', 0);
  end loop;
  set local session_replication_role = replica;
  insert into public.members (id, workspace_id, status, person_id)
  select md5('customer ' || i)::uuid, ws, 'customer', md5('person ' || i)::uuid from generate_series(1, 2000) i;
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, period, kind, issued_at)
  select md5(k.n || ' of ' || i)::uuid, ws, md5('customer ' || i)::uuid, me, k.n || '-' || i, 'T', '[]'::jsonb, 10000, 'EUR', 'C', 'P', 'O', 'sig', null, 'full', k.at
    from generate_series(1, 2000) i cross join (values ('SEP', '2026-09-15 10:00+02'::timestamptz), ('OCT', '2026-10-15 10:00+02')) k(n, at);
  insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period, created_at, allocation_mode)
  select md5('paid by ' || i)::uuid, ws, md5('customer ' || i)::uuid, 'credit', 'payment', 10000, 'P', '2026-10', '2026-10-01 10:00+02'::timestamptz + i % 25 * interval '1 day', 'explicit'
    from generate_series(1, 2000) i;
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, note, status, payment_ledger_id, by_name, matched_at)
  select ws, md5('SEP of ' || i)::uuid, 10000, 'exact', '', 'confirmed', md5('paid by ' || i)::uuid, 'O', '2026-10-01 10:00+02'::timestamptz + i % 25 * interval '1 day' from generate_series(1, 2000) i;
  insert into public.invoice_match_payments (workspace_id, invoice_id, payment_ledger_id, amount_cents, resolution, note, by_name, matched_at)
  select ws, md5('SEP of ' || i)::uuid, md5('paid by ' || i)::uuid, 10000, 'exact', '', 'O', '2026-10-01 10:00+02'::timestamptz + i % 25 * interval '1 day' from generate_series(1, 2000) i;
  update public.invoice_match_history set at = (image ->> 'matched_at')::timestamptz where workspace_id = ws;
  set local session_replication_role = origin;
  analyze public.members;
  analyze public.invoices;
  analyze public.ledger_entries;
  analyze public.invoice_matches;
  analyze public.invoice_match_payments;
  analyze public.invoice_match_history;
end;
$period$;
do $s$ begin perform pg_temp.seed_period(); end $s$;
do $check$
declare
  ws uuid := '00000000-0000-4000-8000-0000000000f0';
  site uuid := '00000000-0000-4000-8000-0000000000f1';
  t0 timestamptz := clock_timestamp();
  v jsonb := public.period_check_v1(ws, site, '2026-10-01', '2026-10-31');
begin
  perform set_config('deskilo.scale.period_ms', round(extract(epoch from clock_timestamp() - t0) * 1000)::text, false);
  perform set_config('deskilo.scale.period', concat_ws(' ', v #>> '{receivables,state}', v #>> '{postings,state}', v #>> '{provider,state}',
    v #>> '{checks,state}', v #>> '{receivables,currencies,0,opening_cents}', v #>> '{receivables,currencies,0,closing_cents}',
    jsonb_array_length(v #> '{exports,differences}')), false);
  t0 := clock_timestamp();
  perform public.period_check_receivables(ws, site, '2026-10-01 00:00+02', '2026-11-01 00:00+01'),
          public.period_check_provider(ws, '2026-10-01 00:00+02', '2026-11-01 00:00+01'),
          public.period_check_checks(ws, '2026-10-01 00:00+02', '2026-11-01 00:00+01'),
          public.period_check_exports(ws, site, '2026-10-01', '2026-10-31', 'Europe/Paris', '{}');
  perform set_config('deskilo.scale.own_ms', round(extract(epoch from clock_timestamp() - t0) * 1000)::text, false);
end;
$check$;
select is(current_setting('deskilo.scale.period'), 'clean clean clean clean 20000000 20000000 4000',
  'a month of 2 000 customers adds up, each of its 4 000 documents still to be exported');
select cmp_ok(current_setting('deskilo.scale.own_ms')::int, '<', 8000,
  'its receivables, provider money, checks and exports are read within the time a statement of a signed-in person has');
-- The whole, with the books (compute_postings), ends within that time too: two seconds on a machine of ours, where it took up
-- to four while each customer's statement was read on its own. Two thirds of what is left are the books.
select cmp_ok(current_setting('deskilo.scale.period_ms')::int, '<', 8000,
  format('the whole check of 2 000 customers ends within the time a statement of a signed-in person has (%s ms, %s ms of it without the postings)',
         current_setting('deskilo.scale.period_ms'), current_setting('deskilo.scale.own_ms')));

-- the names of tests that pass are not in the log of CI, a remark is
select diag('the check of a month with 2 000 customers took ' || current_setting('deskilo.scale.period_ms') || ' ms, '
            || current_setting('deskilo.scale.own_ms') || ' ms of it without the postings');

-- -------------------------------------------------- the lists of orders and quotes
-- A shop after some years: 2 000 orders of 300 customers, open, confirmed, invoiced and cancelled, with goods and without, delivered in
-- part, whole or late, their invoices paid, paid in part or open, in two currencies, a hundred of them made from a quote with a deposit,
-- and one return. Beside them 2 000 quotes.
create or replace function pg_temp.seed_orders() returns void language plpgsql as $orders$
declare
  u uuid := '00000000-0000-4000-8000-0000000000e9';
  ws uuid := '00000000-0000-4000-8000-0000000000f3';
  me uuid := '00000000-0000-4000-8000-0000000000f4';
  item uuid := '00000000-0000-4000-8000-0000000000f5';
  co uuid;
begin
  insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
  values (ws, 'Orders', 'FR', 'EUR', 'Europe/Paris', u, '{"moneyTab": true, "invoicing": true, "standaloneInvoicing": true, "billingCustomers": true,
          "customerQuotes": true, "salesOrders": true, "services": true, "stockManagement": true, "goodsDelivery": true}');
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values (me, ws, u, true, true, 'active') returning company_id into co;
  insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values (item, ws, 'Mug', 1000, true, 'piece', 'none', true);
  create temp table scale_order on commit drop as
  select i, md5('order ' || i)::uuid as id, md5('buyer ' || i % 300)::uuid as buyer, md5('goods of ' || i)::uuid as goods_line, md5('work of ' || i)::uuid as work_line,
         case when i = 2000 then 'confirmed' when i % 20 in (0, 10) then 'draft' when i % 20 = 1 then 'cancelled' when i % 20 < 8 then 'confirmed' else 'invoiced' end as status,
         case when i = 2000 then 'return' else 'sales' end as kind, i / 20 % 4 <> 0 as has_goods, 1 + i % 9 as pieces,
         -- what left of the pieces: of a confirmed order nothing, a part or all, of an invoiced one nearly always all
         case when i % 20 < 8 then i / 7 % 3 when i / 7 % 10 = 0 then 1 else 2 end as sent,
         case when i % 8 = 5 then 'USD' else 'EUR' end as currency, now() - i * interval '6 hours' as at, (now() - i * interval '6 hours')::date as day
    from generate_series(1, 2000) i;
  alter table scale_order add lines jsonb, add cents int;
  update scale_order set cents = case when has_goods then pieces * 1200 else 0 end + 6000,
    lines = case when has_goods then jsonb_build_array(jsonb_build_object('line_id', goods_line, 'description', 'Mug', 'quantity', pieces::text, 'unit_price', '10', 'basis', 'net',
                   'supply', 'goods', 'item_id', item, 'base_quantity', '1', 'unit', '{"code": "piece", "label": "pc", "un_ece_code": "C62"}'::jsonb)) else '[]'::jsonb end
            || jsonb_build_array(jsonb_build_object('line_id', work_line, 'description', 'Work', 'quantity', '1', 'unit_price', '50', 'basis', 'net', 'supply', 'general',
                   'base_quantity', '1', 'unit', '{"code": "hour", "label": "h", "un_ece_code": "HUR"}'::jsonb));
  set local session_replication_role = replica;
  insert into public.members (id, workspace_id, status, person_id, company_id) select md5('buyer ' || n)::uuid, ws, 'customer', md5('person of buyer ' || n)::uuid, co from generate_series(0, 299) n;
  insert into public.billing_parties (member_id, workspace_id, company_id, first_name, last_name, company)
  select md5('buyer ' || n)::uuid, ws, co, case when n % 3 = 0 then 'Ana' else '' end, case when n % 3 = 0 then 'Élan ' || n else '' end, case when n % 3 = 0 then '' else 'Atelier ' || n end
    from generate_series(0, 299) n;
  insert into public.customer_quotes (id, workspace_id, company_id, subject_member_id, reference, status, created_datetime, modified_datetime)
  select md5('quote ' || i)::uuid, ws, co, buyer, 'Q-' || i, case when i <= 100 then 'accepted' else (array['draft', 'sent', 'sent', 'accepted', 'declined', 'converted'])[1 + i % 6] end, at, at from scale_order;
  insert into public.customer_quote_revisions (quote_id, workspace_id, company_id, revision, status, issued_on, valid_until, lines, frozen, content_digest, sent_at, created_datetime, modified_datetime)
  select q.id, ws, co, 1, case when q.status = 'draft' then 'draft' else 'sent' end, o.day, o.day + 60, o.lines,
         case when q.status <> 'draft' then jsonb_build_object('lines', o.lines, 'totals', jsonb_build_object('total_cents', o.cents, 'currency', o.currency, 'vat_totals', '[]'::jsonb)) end,
         case when q.status <> 'draft' then 'digest' end, case when q.status <> 'draft' then o.at end, o.at, o.at
    from scale_order o join public.customer_quotes q on q.id = md5('quote ' || o.i)::uuid;
  insert into public.customer_orders (id, workspace_id, company_id, subject_member_id, reference, status, cancelled_at, order_type, returns_order_id, origin_quote_id, created_datetime, modified_datetime)
  select id, ws, co, buyer, 'O-' || i, status, case when status = 'cancelled' then at end, kind, case when kind = 'return' then md5('order 8')::uuid end,
         case when i <= 100 then md5('quote ' || i)::uuid end, at, at from scale_order;
  insert into public.customer_order_revisions (id, order_id, workspace_id, company_id, revision, status, ordered_on, requested_on, lines, header, frozen, content_digest, confirmed_at, created_datetime, modified_datetime)
  select md5('revision of ' || i)::uuid, id, ws, co, 1, case when status = 'draft' then 'draft' else 'confirmed' end, day, case when i % 3 > 0 then day + 14 end, lines, jsonb_build_object('currency', currency),
         case when status <> 'draft' then jsonb_build_object('lines', lines, 'totals', jsonb_build_object('total_cents', cents, 'currency', currency, 'vat_totals', '[]'::jsonb)) end,
         case when status <> 'draft' then 'digest' end, case when status <> 'draft' then at end, at, at from scale_order;
  insert into public.goods_deliveries (id, workspace_id, company_id, source_kind, source_id, request_id, delivered_by_member_id, delivered_at, created_datetime, modified_datetime)
  select md5('delivery of ' || i)::uuid, ws, co, 'order', id, md5('request of ' || i)::uuid, me, at, at, at from scale_order where has_goods and sent > 0 and kind = 'sales' and status in ('confirmed', 'invoiced');
  insert into public.goods_delivery_lines (id, workspace_id, company_id, delivery_id, line_id, quantity)
  select md5('left of ' || i)::uuid, ws, co, md5('delivery of ' || i)::uuid, goods_line, case when sent = 2 or pieces = 1 then pieces else pieces / 2 end
    from scale_order where has_goods and sent > 0 and kind = 'sales' and status in ('confirmed', 'invoiced');
  insert into public.stock_movements (id, workspace_id, company_id, item_id, from_location_id, to_location_id, quantity, entered_unit, entered_quantity, occurred_at, reason, request_id, line_no, invoice_id, invoice_line_id)
  select md5('movement of ' || l.id)::uuid, ws, co, item, md5('shelf')::uuid, md5('customer')::uuid, l.quantity, 'piece', l.quantity, o.at, 'sale', md5('request of ' || o.i)::uuid, 1,
         case when o.status = 'invoiced' then md5('invoice of ' || o.i)::uuid end, case when o.status = 'invoiced' then o.goods_line end
    from scale_order o join public.goods_delivery_lines l on l.id = md5('left of ' || o.i)::uuid;
  insert into public.goods_delivery_movements (workspace_id, company_id, delivery_line_id, movement_id)
  select ws, co, l.id, md5('movement of ' || l.id)::uuid from public.goods_delivery_lines l where l.workspace_id = ws;
  insert into public.invoices (company_id, id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name, issuer_name, signature, kind, issued_at)
  select co, md5('invoice of ' || i)::uuid, ws, buyer, me, 'I-' || i, 'T', (select jsonb_agg(jsonb_build_object('supply', l -> 'supply', 'commercial', l)) from jsonb_array_elements(lines) l),
         cents, currency, 'C', 'O', 'O', 'sig', 'full', at from scale_order where status = 'invoiced'
  union all
  select co, md5('deposit of ' || i)::uuid, ws, buyer, me, 'D-' || i, 'T', '[]'::jsonb, 1000, currency, 'C', 'O', 'O', 'sig', 'full', at from scale_order where i <= 100;
  insert into public.customer_quote_deposits (workspace_id, company_id, quote_id, invoice_id, percent, amount_minor, currency, asked_by_member_id, asked_at)
  select ws, co, md5('quote ' || i)::uuid, md5('deposit of ' || i)::uuid, 20, 1000, currency, me, at from scale_order where i <= 100;
  insert into public.customer_order_invoicings (order_id, workspace_id, company_id, revision_id, draft_id, invoice_id, invoiced_by_member_id, invoiced_at)
  select id, ws, co, md5('revision of ' || i)::uuid, md5('draft of ' || i)::uuid, md5('invoice of ' || i)::uuid, me, at from scale_order where status = 'invoiced';
  -- three invoices in five are paid, one in part, one not at all
  insert into public.ledger_entries (company_id, id, workspace_id, member_id, kind, category, amount_cents, description, period, created_at, allocation_mode)
  select co, md5('money of ' || i)::uuid, ws, buyer, 'credit', 'payment', case when i / 11 % 5 = 1 then cents / 2 else cents end, 'P', to_char(at, 'YYYY-MM'), at, 'explicit'
    from scale_order where status = 'invoiced' and i / 11 % 5 > 0;
  insert into public.invoice_matches (company_id, workspace_id, invoice_id, paid_cents, resolution, note, status, payment_ledger_id, by_name, matched_at)
  select co, ws, md5('invoice of ' || i)::uuid, case when i / 11 % 5 = 1 then cents / 2 else cents end, case when i / 11 % 5 = 1 then 'under_accepted' else 'exact' end, '', 'confirmed', md5('money of ' || i)::uuid, 'O', at
    from scale_order where status = 'invoiced' and i / 11 % 5 > 0;
  insert into public.invoice_match_payments (company_id, workspace_id, invoice_id, payment_ledger_id, amount_cents, resolution, note, by_name, matched_at)
  select co, ws, m.invoice_id, m.payment_ledger_id, m.paid_cents, m.resolution, '', 'O', m.matched_at from public.invoice_matches m where m.workspace_id = ws;
  set local session_replication_role = origin;
  analyze public.members; analyze public.billing_parties; analyze public.customer_quotes; analyze public.customer_quote_revisions; analyze public.customer_orders;
  analyze public.customer_order_revisions; analyze public.customer_order_invoicings; analyze public.goods_deliveries; analyze public.goods_delivery_lines;
  analyze public.goods_delivery_movements; analyze public.stock_movements; analyze public.invoices; analyze public.ledger_entries; analyze public.invoice_matches;
  analyze public.invoice_match_payments; analyze public.customer_quote_deposits;
end;
$orders$;
do $s$ begin perform pg_temp.seed_orders(); end $s$;
do $lists$
declare
  u uuid := '00000000-0000-4000-8000-0000000000e9';
  ws uuid := '00000000-0000-4000-8000-0000000000f3';
  q text; v jsonb; t0 timestamptz; ms int; v_orders int := 0; v_quotes int := 0; v_said text := '';
begin
  perform set_config('request.jwt.claims', json_build_object('sub', u, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  foreach q in array array['{}', '{"standing": "to-deliver"}', '{"standing": "part-delivered"}', '{"standing": "late"}', '{"sort": "payment"}'] loop
    t0 := clock_timestamp();
    v := public.customer_orders_page_v1(ws, q::jsonb);
    ms := round(extract(epoch from clock_timestamp() - t0) * 1000);
    v_orders := greatest(v_orders, ms); v_said := v_said || q || ' ' || ms || ' ms, ';
    if q = '{}' then
      -- a page holds 200 rows at most, whatever is asked
      perform set_config('deskilo.scale.orders', concat_ws(' ', v -> 'matched', jsonb_array_length(v -> 'orders'), jsonb_array_length(public.customer_orders_page_v1(ws, '{}', 500) -> 'orders'), v #> '{counts,draft}', v #> '{counts,confirmed}',
        v #> '{counts,invoiced}', v #> '{counts,cancelled}', jsonb_array_length(v -> 'totals')), false);
    end if;
  end loop;
  foreach q in array array['{}', '{"status": "sent"}', '{"sort": "total"}'] loop
    t0 := clock_timestamp();
    v := public.customer_quotes_page_v1(ws, q::jsonb);
    ms := round(extract(epoch from clock_timestamp() - t0) * 1000);
    v_quotes := greatest(v_quotes, ms); v_said := v_said || 'quotes ' || q || ' ' || ms || ' ms, ';
    if q = '{}' then perform set_config('deskilo.scale.quotes', concat_ws(' ', v -> 'matched', jsonb_array_length(v -> 'quotes'), jsonb_array_length(v -> 'totals')), false); end if;
  end loop;
  perform set_config('deskilo.scale.orders_ms', v_orders::text, false), set_config('deskilo.scale.quotes_ms', v_quotes::text, false),
          set_config('deskilo.scale.lists_said', v_said, false);
end;
$lists$;
select is(current_setting('deskilo.scale.orders'), '2000 50 200 199 601 1100 100 2', 'the first page of 2 000 orders: 50 rows, 200 at most, each state counted over all of them, a total in each of two currencies');
-- The whole list took 59 seconds on a machine of ours, its first page takes 0.2, the first question of a connection: four times that is the ceiling, and a
-- second is what the page promises.
select cmp_ok(current_setting('deskilo.scale.orders_ms')::int, '<', 1000,
  'it is read within a second, by each chip of the deliveries and sorted by payment too (' || current_setting('deskilo.scale.lists_said') || ')');
select is(current_setting('deskilo.scale.quotes'), '2000 50 2', 'the first page of 2 000 quotes likewise');
-- 19 seconds as a whole, 0.1 as a page
select cmp_ok(current_setting('deskilo.scale.quotes_ms')::int, '<', 1000, 'and within a second');
select diag('the lists of 2 000 orders and 2 000 quotes: ' || current_setting('deskilo.scale.lists_said'));

select * from finish();
rollback;
