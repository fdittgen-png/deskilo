-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A month that still runs is compared with the same days of the month before: the finance summary of months that are over says what was
-- invoiced, credited and collected in them until the present day and hour. New York, and it is 31 March 2026 there, 10:00. The same days
-- of February end on the 28th at 10:00, those of March 2025 on the 31st at 10:00:
--   A  100.00  2 February                                  E   50.00  28 February, 11:00: of February, but after the hour
--   B  200.00  10 February                                 b  -20.00  the credit note of B, 12 February
--   C   40.00  the month of February of a member, issued on 1 March: nobody had seen it on 28 February
--   D   60.00  27 February, 23:30, the 28th in UTC         F  500.00  15 March 2025
-- February: 450.00 and 20.00 credited; its same days 360.00 and 20.00. Its strongest days: 200.00, 100.00, 60.00.
-- Collected in February: 100.00 on the 3rd, 30.00 on the 28th at 12:00. In the last quarter of 2025: G 30.00 on 1 October, H 70.00 on
-- 31 December at 11:00.
begin;
select plan(15);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-1584' || lpad(n::text, 8, '0'))::uuid;
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'owner@same-days-1584.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags) values
  (pg_temp.u(10), 'Same days', 'FR', 'EUR', 'America/New_York', pg_temp.u(1), 'dev', '{"systemDate": true, "invoicing": true, "workspaceStatus": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values (pg_temp.u(21), pg_temp.u(10), pg_temp.u(1), true, true, 'active');
do $$ begin perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true); end $$;
insert into public.workspace_clocks (workspace_id, chosen_at, stands_at, set_by)
values (pg_temp.u(10), '2026-03-31T14:00:00Z', '2026-03-31T14:00:00Z', pg_temp.u(1));
do $$ begin perform set_config('deskilo.clock', '', true), set_config('request.jwt.claims', '', true); end $$;

create function pg_temp.invoice(n int, p_total int, p_period text, p_issued timestamptz, p_credits int default null) returns void language sql as $$
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, issued_at, period, kind, vat_totals, credit_of_invoice_id)
  values (pg_temp.u(n), pg_temp.u(10), pg_temp.u(21), pg_temp.u(21), 'N-' || n, 'T', '[]', p_total, 'EUR', 'Name', 'Same days', 'Owner', 'sig',
          p_issued, p_period, 'full', '[]', case when p_credits is not null then pg_temp.u(p_credits) end);
$$;
select pg_temp.invoice(101, 10000, null, '2026-02-02T15:00:00Z');
select pg_temp.invoice(102, 20000, null, '2026-02-10T15:00:00Z');
select pg_temp.invoice(103, 4000, '2026-02', '2026-03-01T15:00:00Z');
select pg_temp.invoice(104, 6000, null, '2026-02-28T04:30:00Z');
select pg_temp.invoice(105, 5000, null, '2026-02-28T16:00:00Z');
select pg_temp.invoice(106, -2000, null, '2026-02-12T15:00:00Z', p_credits => 102);
select pg_temp.invoice(107, 50000, null, '2025-03-15T15:00:00Z');
select pg_temp.invoice(108, 3000, null, '2025-10-01T15:00:00Z');
select pg_temp.invoice(109, 7000, null, '2025-12-31T16:00:00Z');
insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period) values
  (pg_temp.u(61), pg_temp.u(10), pg_temp.u(21), 'credit', 'payment', 10000, 'bank transfer', '2026-02'),
  (pg_temp.u(62), pg_temp.u(10), pg_temp.u(21), 'credit', 'payment', 3000, 'bank transfer', '2026-02');
insert into public.invoice_match_payments (workspace_id, invoice_id, payment_ledger_id, amount_cents, resolution, matched_at) values
  (pg_temp.u(10), pg_temp.u(101), pg_temp.u(61), 10000, 'exact', '2026-02-03T15:00:00Z'),
  (pg_temp.u(10), pg_temp.u(102), pg_temp.u(62), 3000, 'exact', '2026-02-28T17:00:00Z');

create function pg_temp.summary(p_from text, p_to text default null) returns jsonb language sql as $$
  select public.kpi_finance_summary(pg_temp.u(10), p_from, coalesce(p_to, p_from));
$$;
create function pg_temp.days(p_key text, p_from text, p_to text default null) returns text language sql as $$
  select pg_temp.summary(p_from, p_to) -> 'same_days' ->> p_key;
$$;
do $$ begin perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true); end $$;

-- until when, to the minute
create function pg_temp.until(p_from text, p_to text default null) returns text language sql as $$
  select to_char((pg_temp.days('until', p_from, p_to))::timestamptz at time zone 'UTC', 'YYYY-MM-DD HH24:MI');
$$;

-- ── the month before ──
select is(pg_temp.until('2026-02'), '2026-02-28 15:00',
  'on the 31st the same days of February end on its last day, at the same hour on the clock of the business');
select is(pg_temp.days('invoiced_minor', '2026-02'), '36000', 'what was invoiced until then: not an hour later, and not the month of a member issued in March');
select is(pg_temp.days('credit_notes_minor', '2026-02'), '2000', 'what was credited until then');
select is(pg_temp.days('collected_minor', '2026-02'), '10000', 'what came in until then');
select is(pg_temp.days('few_days_invoiced_minor', '2026-02'), '36000', 'the three strongest days of the whole month, a day being one of the business');
select is(pg_temp.days('few_days_collected_minor', '2026-02'), '13000', 'the strongest days on which money came in');
select is(j ->> 'invoiced_minor' || ' ' || (j ->> 'credit_notes_minor') || ' ' || (j ->> 'collected_minor'), '45000 2000 13000', 'the figure of the month stays what it was')
  from pg_temp.summary('2026-02') j;

-- ── a year earlier, and longer periods ──
select is(pg_temp.until('2025-03') || ' ' || pg_temp.days('invoiced_minor', '2025-03'), '2025-03-31 14:00 50000',
  'the same month a year earlier, in summer time');
select is(pg_temp.until('2025-10', '2025-12') || ' ' || pg_temp.days('invoiced_minor', '2025-10', '2025-12'), '2025-12-31 15:00 3000',
  'the quarter before, as far into it as the present one is');
select is(pg_temp.until('2025-01', '2025-03'), '2025-03-31 14:00', 'the same quarter a year earlier');

-- ── what has none ──
select ok(not pg_temp.summary('2026-03') ? 'same_days', 'the running month has no same days: it is what is compared');
select ok(not pg_temp.summary('2026-02', '2026-03') ? 'same_days', 'nor have months that reach into it');
select ok(not pg_temp.summary('2026-01') ? 'same_days' and not pg_temp.summary('2025-04') ? 'same_days', 'nor a month that nothing compares with the present one');

-- ── how many days are a few ──
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(10), 'kpi.few_days', '1');
select is(pg_temp.days('few_days_invoiced_minor', '2026-02'), '20000', 'one day, when the business says so');
select ok(not has_function_privilege('authenticated', 'public.kpi_same_days(uuid, text, text, text)', 'execute'), 'nobody asks for the days beside the figure');

select * from finish();
rollback;
