-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1546: an export of the books and a note in a client's file on a chosen date: both carry the day of their business, the check of the
-- month finds the export after the invoice, and a file begun on that day is not due for disposal at once. Rolled back.
begin;
select no_plan();
create function pg_temp.u(n int) returns uuid language sql immutable as $f$ select ('15460000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $f$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'done-1@example.test', '', now(), now(), now());
-- 1 stands on a chosen date, 2 in real time
insert into public.workspaces (id, name, environment, country_code, currency_code, timezone, created_by, feature_flags)
select pg_temp.u(100 + w), 'Synthetic ' || w, 'dev', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"systemDate": true, "accountingBook": true, "accountingPeriods": true, "accountingConnectors": true, "invoicing": true, "moneyTab": true}' from generate_series(1, 2) w;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) select pg_temp.u(210 + w), pg_temp.u(100 + w), pg_temp.u(1), true, true, 'active' from generate_series(1, 2) w;
insert into public.members (id, workspace_id, status) select pg_temp.u(220 + w), pg_temp.u(100 + w), 'customer' from generate_series(1, 2) w;
select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
insert into public.workspace_clocks (workspace_id, chosen_at, stands_at, set_by) values (pg_temp.u(101), '2031-02-10 10:00+01', '2031-02-10 10:00+01', pg_temp.u(1));
select set_config('deskilo.clock', '', true);

-- ── the books ──
create temp table answers as select w, public.record_book_export_v1(pg_temp.u(100 + w), 'csv', '2031-01-01', '2031-01-31', repeat('a', 64), 1, 1, 1) as j from generate_series(1, 2) w;
select is((select to_char((j ->> 'exported_at')::timestamptz at time zone 'Europe/Paris', 'YYYY-MM-DD HH24:MI') from answers where w = 1), '2031-02-10 10:00', 'the books are exported on the day of their business');
select is((select (j ->> 'exported_at')::timestamptz from answers where w = 2), now(), 'without a chosen date in real time');
select is((select (public.period_check_exports(pg_temp.u(101), null, '2031-01-01', '2031-01-31', 'Europe/Paris', '{}') ->> 'last_export_at')::timestamptz),
  public.business_now(pg_temp.u(101)), 'the check of the month names that day');
select ok((select bool_and(created_datetime <= clock_timestamp()) from public.book_exports where workspace_id = pg_temp.u(101)), 'the real moment stays beside it');

-- ── the file of a client ──
insert into public.retention_policies (id, workspace_id, name, basis, category, clock_start, period_months, effective_from, version, end_action)
select pg_temp.u(300 + w), pg_temp.u(100 + w), 'Synthetic', 'Synthetic', 'operational', 'last_contact', 1, '2020-01-01', 1, 'anonymise' from generate_series(1, 2) w;
insert into public.client_records (id, workspace_id, member_id, purpose, category, retention_policy_id, retention_policy_version, author_member_id)
select pg_temp.u(400 + w), pg_temp.u(100 + w), pg_temp.u(220 + w), 'Synthetic', 'operational', pg_temp.u(300 + w), 1, pg_temp.u(210 + w) from generate_series(1, 2) w;
insert into public.client_record_note_revisions (workspace_id, record_id, member_id, note_id, revision, category, body, author_member_id, written_by_member_id)
select pg_temp.u(100 + w), pg_temp.u(400 + w), pg_temp.u(220 + w), pg_temp.u(500 + w), 1, 'operational', 'Synthetic', pg_temp.u(210 + w), pg_temp.u(210 + w) from generate_series(1, 2) w;
select is((select string_agg(to_char(written_at at time zone 'Europe/Paris', 'YYYY-MM-DD'), ' ' order by workspace_id) from public.client_record_note_revisions where workspace_id in (pg_temp.u(101), pg_temp.u(102))),
  '2031-02-10 ' || to_char(now() at time zone 'Europe/Paris', 'YYYY-MM-DD'), 'a note is written on the day of the business, for the other on the real one');
select is((select j.due_on || ' ' || j.verdict from public.client_record_disposal_judge(pg_temp.u(100 + w), public.workspace_today(pg_temp.u(100 + w)), pg_temp.u(400 + w)) j),
  (((public.business_now(pg_temp.u(100 + w)) at time zone 'Europe/Paris')::date + interval '1 month')::date)::text || ' not_due', 'the month the file is kept begins on the day of the note, business ' || w) from generate_series(1, 2) w;
insert into public.members (id, workspace_id, status) values (pg_temp.u(231), pg_temp.u(101), 'customer');
insert into public.client_records (id, workspace_id, member_id, purpose, category, retention_policy_id, retention_policy_version, author_member_id)
values (pg_temp.u(411), pg_temp.u(101), pg_temp.u(231), 'Synthetic', 'operational', pg_temp.u(301), 1, pg_temp.u(211));
select is((select j.due_on || ' ' || j.verdict from public.client_record_disposal_judge(pg_temp.u(101), public.workspace_today(pg_temp.u(101)), pg_temp.u(411)) j), '2031-03-10 not_due', 'a file without a note counts from the day it was begun');

-- ── a payment that waited for its approval ──
-- its rows are put in alone: what is asked here is only which day the approval gives it
alter table public.events enable always trigger invoice_part_dated_on_approval;
set local session_replication_role = replica;
insert into public.events (id, workspace_id, type, action, status, payload, actor_member_id, subject_member_id, company_id) select pg_temp.u(600 + w), pg_temp.u(100 + w), 'invoice_payment', 'submitted', 'pending', '{}', pg_temp.u(210 + w), pg_temp.u(220 + w), pg_temp.u(100 + w) from generate_series(1, 2) w;
insert into public.invoice_match_payments (id, workspace_id, invoice_id, payment_ledger_id, amount_cents, resolution, event_id, matched_at, company_id)
select pg_temp.u(610 + w), pg_temp.u(100 + w), pg_temp.u(620 + w), pg_temp.u(630 + w), 1000, 'exact', pg_temp.u(600 + w), '2025-01-01', pg_temp.u(100 + w) from generate_series(1, 2) w;
update public.events set status = 'confirmed' where id in (pg_temp.u(601), pg_temp.u(602));
set local session_replication_role = origin;
select is((select string_agg(to_char(matched_at at time zone 'Europe/Paris', 'YYYY-MM-DD'), ' ' order by id) from public.invoice_match_payments where id in (pg_temp.u(611), pg_temp.u(612))),
  '2031-02-10 ' || to_char(now() at time zone 'Europe/Paris', 'YYYY-MM-DD'), 'a payment that waited counts from the day of the business on which it was approved, for the other from the real one');
select * from finish();
rollback;
