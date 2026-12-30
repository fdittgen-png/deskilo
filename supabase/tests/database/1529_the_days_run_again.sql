-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1529: a date that goes back passes the days after it again, and each job makes only what is missing; the seconds of a minute go on;
-- a file on the own desk is no handover, and the sandbox of the tax office stays open. Rolled back.
begin;
select no_plan();
create function pg_temp.u(n int) returns uuid language sql immutable as $f$ select ('15220000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $f$;
-- what a person gets from a call, or the code of its refusal; 0 is the server itself
create function pg_temp.as_(p_user int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', case when p_user > 0 then jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2')::text else '' end, true);
  if p_user > 0 then execute 'set local role authenticated'; end if;
  begin execute p_sql into v;
  exception when others then get stacked diagnostics d = pg_exception_detail; v := 'ERR ' || sqlstate || coalesce(' ' || (case when d like '{%' then d::jsonb ->> 'reason' end), ''); end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'days-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 6) n;
insert into public.workspaces (id, name, environment, country_code, currency_code, timezone, created_by, street, city, postal_code, vat_regime, vat_id, legal_id, vat_regime_confirmed_at, billing_rules, feature_flags)
select pg_temp.u(100 + n), 'Days ' || n, case when n = 3 then 'prod' else 'dev' end, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '1 Synthetic Street', 'Capital', '1000', 'vat_registered', 'FR123456789', 'REG-FR', now(),
  '{"subscription_advance_days": 0, "usage_auto": false}',
  '{"systemDate": true, "dunning": true, "paymentReminders": true, "accountingConnectors": true, "vatManagement": true, "vatDeclarations": true, "mtdSubmission": true, "accountingBook": true, "invoicing": true, "moneyTab": true, "subscriptionInvoices": true, "expenses": true, "scheduledExpenses": true, "services": true}'
  from generate_series(1, 4) n;
update public.workspaces set vat_regime_confirmed_at = now() where id in (select pg_temp.u(100 + n) from generate_series(1, 4) n);
insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from)
select pg_temp.u(100 + n), 'Synthetic standard', 20, 'S', true, true, '2000-01-01' from generate_series(1, 4) n on conflict do nothing;
delete from public.fee_bands where workspace_id = pg_temp.u(101);
insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents) values (pg_temp.u(101), 0, 100, 4000, 1000);
update public.profiles set first_name = 'Synthetic', last_name = 'Person ' || right(id::text, 2), country_code = 'FR', street = '2 Synthetic Street', city = 'Capital', postal_code = '1000', legal_id = 'REG-CUSTOMER'
 where id in (select pg_temp.u(n) from generate_series(1, 6) n);
-- 1 the owner everywhere, 2 a customer, 3 a co-owner, 4 an administrator, 5 the platform owner, 6 nobody here
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, co_owner, status, subscription_pct, overage_policy, joined_at, customer_capacity)
select pg_temp.u(200 + 10 * w + n), pg_temp.u(100 + w), pg_temp.u(n), n = 1, n in (1, 4), case when n = 3 then 'active' else 'none' end, 'active', case when n = 2 then 100 else 0 end, 'blocked', '2020-01-01',
       case when n = 2 then 'business' end
  from generate_series(1, 4) w, generate_series(1, 4) n where w = 1 or n = 1;
insert into public.platform_admins (user_id) values (pg_temp.u(5));
create function pg_temp.rev(w int) returns bigint language sql as $f$ select coalesce((select revision from public.workspace_clocks where workspace_id = pg_temp.u(100 + w)), 0) $f$;
create function pg_temp.set_(p_user int, w int, p_local text, p_more text default '') returns text language sql as $f$
  select pg_temp.as_(p_user, format('select ''ok'' from public.set_workspace_clock_v1(%L, %L, %s%s) x where x is not null', pg_temp.u(100 + w), p_local, pg_temp.rev(w), p_more)) $f$;
create function pg_temp.run_(p_user int, w int) returns text language sql as $f$
  select pg_temp.as_(p_user, format('select (x ->> ''days_left'') || coalesce('' '' || (x -> ''stopped'' ->> ''job''), '''') from public.workspace_day_run_v1(%L) x', pg_temp.u(100 + w))) $f$;
create function pg_temp.local_(w int) returns text language sql as $f$ select to_char(public.business_now(pg_temp.u(100 + w)) at time zone 'Europe/Paris', 'YYYY-MM-DD HH24:MI') $f$;


create function pg_temp.days_(p_user int, w int) returns text language plpgsql as $f$
declare v text;
begin
  for i in 1 .. 100 loop v := pg_temp.run_(p_user, w); exit when v !~ '^[1-9][0-9]*$'; end loop;
  return v;
end $f$;

-- ── the same minute again: its seconds go on ──
select is(pg_temp.set_(1, 1, '2026-01-29T10:00'), 'ok', 'the end of January');
create function pg_temp.older(p_time interval) returns void language sql as $f$
  update public.workspace_clocks set moved_at = moved_at - p_time where workspace_id = pg_temp.u(101); select set_config('deskilo.clock', '', true); $f$;
create temp table seen (what text primary key, at timestamptz);
create function pg_temp.see(p_what text) returns timestamptz language sql as $f$
  select set_config('deskilo.clock', '', true); insert into seen values (p_what, public.business_now(pg_temp.u(101))) returning at $f$;
do $$ begin perform pg_temp.older('5 hours'); perform pg_temp.see('stands'); end $$;
select is(date_part('second', at)::int, 18, 'five hours later it is eighteen seconds further') from seen where what = 'stands';
select is(pg_temp.set_(1, 1, '2026-01-29T10:00'), 'ok', 'the same minute is chosen again');
select ok(pg_temp.see('again') >= (select at from seen where what = 'stands'), 'and it goes on where it was');
select is(pg_temp.set_(1, 1, '2026-01-29T10:00', ', true'), 'ok', 'now it is to run on');
select ok(pg_temp.see('runs') >= (select at from seen where what = 'again'), 'from there');
do $$ begin perform pg_temp.older('30 seconds'); perform pg_temp.see('ran'); end $$;
select is(round(extract(epoch from (select at from seen where what = 'ran') - (select at from seen where what = 'runs')))::int, 30, 'at normal speed, not from the moment it was chosen first');
select is(pg_temp.set_(1, 1, '2026-01-29T10:00'), 'ok', 'it stands still again');
select ok(pg_temp.see('still') >= (select at from seen where what = 'ran'), 'also from there');
do $$ begin perform pg_temp.older('90 hours'); end $$;
select is(to_char(pg_temp.see('full') at time zone 'Europe/Paris', 'HH24:MI:SS.MS'), '10:00:59.999', 'it never leaves its minute');
select is(pg_temp.set_(1, 1, '2026-01-30T10:00'), 'ok', 'a later day is chosen');
select ok(pg_temp.see('waits') >= (select at from seen where what = 'full'), 'while it waits for its days the seconds go on as well');
select is(pg_temp.set_(1, 1, '2026-01-29T09:59') || ' ' || pg_temp.local_(1), 'ok 2026-01-29 09:59', 'an earlier minute may be chosen');

-- ── the days again ──
update public.workspaces set dunning_rules = coalesce(dunning_rules, '{}') || '{"automatic": true, "levels": 3, "between_days": 14}' where id = pg_temp.u(101);
insert into public.billing_runs (workspace_id, looked_through, started_on, advance_days) values (pg_temp.u(101), '2026-01-29', '2026-01-29', 0)
  on conflict (workspace_id) do update set looked_through = excluded.looked_through, started_on = excluded.started_on;
insert into public.expense_schedules (id, workspace_id, member_id, title, description, amount_cents, unit, every, starts_on, anchor_on, next_due, status)
values (pg_temp.u(301), pg_temp.u(101), pg_temp.u(211), 'Synthetic rent', '', 5000, 'month', 1, '2026-02-01', '2026-02-01', '2026-02-01', 'active');
insert into public.member_term_changes (workspace_id, member_id, kind, from_status, to_status, due_on, state, source)
values (pg_temp.u(101), pg_temp.u(212), 'status', 'active', 'paused', '2026-02-20', 'scheduled', 'scheduled');
select is(pg_temp.as_(1, format('select ''made'' where public.create_invoice(%L, %L, ''2026-01'', null, false, ''subscription'', false) is not null', pg_temp.u(101), pg_temp.u(212))), 'made', 'an invoice of January');
update public.invoice_maturities set basis = 'document_term', due_on = '2026-02-03', terms_days = 0, evidence = 'synthetic'
 where invoice_id = (select id from public.invoices where member_id = pg_temp.u(212));
-- what the four jobs made: invoices by month, expenses by day, the stages reminded with their days, the terms that ended
create function pg_temp.made() returns text language sql as $f$
  select concat_ws(' | ',
    (select string_agg(right(m.id::text, 3) || ' ' || i.period, ', ' order by m.id, i.period) from public.invoices i join public.members m on m.id = i.member_id where i.workspace_id = pg_temp.u(101) and i.kind = 'subscription'),
    (select string_agg(due_on::text, ', ' order by due_on) from public.expense_occurrences where schedule_id = pg_temp.u(301)),
    (select string_agg(r.level || ' ' || (r.sent_at at time zone 'Europe/Paris')::date, ', ' order by r.sent_at) from public.invoice_reminders r where r.workspace_id = pg_temp.u(101)),
    (select string_agg(state || ' ' || applied_on, ', ' order by due_on) from public.member_term_changes where member_id = pg_temp.u(212) and source = 'scheduled')) $f$;
select is(pg_temp.set_(1, 1, '2026-03-02T10:00') || pg_temp.days_(1, 1), 'ok0', 'to the second of March');
select is(pg_temp.made(), '212 2026-01, 212 2026-02 | 2026-02-01, 2026-03-01 | 1 2026-02-04, 2 2026-02-18 | applied 2026-02-20', 'one invoice a month until the pause, one expense a month, one reminder a stage, one end of a term');
select is((select count(*) || ' ' || count(*) filter (where counts) from public.workspace_clock_days), '128 128', 'four jobs for each of 32 days');
select is(pg_temp.set_(1, 1, '2026-01-29T10:00'), 'ok', 'back to the end of January');
select is((select count(*) || ' ' || count(*) filter (where counts) from public.workspace_clock_days), '128 0', 'the days after it count as not run, and their record stays');
insert into public.members (id, workspace_id, user_id, status, subscription_pct, overage_policy, joined_at, customer_capacity)
values (pg_temp.u(216), pg_temp.u(101), pg_temp.u(6), 'active', 100, 'blocked', '2026-01-10', 'business');
select is(pg_temp.set_(1, 1, '2026-03-02T10:00') || pg_temp.days_(1, 1), 'ok0', 'and the same way again');
select is(pg_temp.made(), '212 2026-01, 212 2026-02, 216 2026-02, 216 2026-03 | 2026-02-01, 2026-03-01 | 1 2026-02-04, 2 2026-02-18 | applied 2026-02-20', 'who was entered in January after all has the invoices since, and nothing else came twice');
select is((select count(*) || ' ' || count(*) filter (where counts) || ' ' || max(tries) from public.workspace_clock_days), '256 128 1', 'both runs of each day stand in the record, the second one counts');
select is(pg_temp.as_(1, format('select count(*) from jsonb_array_elements(public.workspace_clock_days_v1(%L, 1000) -> ''days'') d where d ->> ''day'' = ''2026-02-10''', pg_temp.u(101))), '8', 'the owner reads both');
do $$ begin perform pg_temp.as_(1, format('select public.reset_workspace_clock_v1(%L, %s)', pg_temp.u(101), pg_temp.rev(1))); end $$;
select is((select count(*) filter (where counts and day > public.workspace_today(pg_temp.u(101))) from public.workspace_clock_days)::int, 0, 'with real time no day after today counts as run');

-- ── a file on the own desk; a connection; the tax office and its sandbox ──
select is(pg_temp.set_(1, 1, '2026-02-10T10:00'), 'ok', 'a chosen date again');
insert into public.sites (id, workspace_id, name) values (pg_temp.u(401), pg_temp.u(101), 'Synthetic site');
insert into public.book_exports (id, workspace_id, format_id, period_from, period_to, sha256, byte_count, row_count, document_count, closed_period)
values (pg_temp.u(402), pg_temp.u(101), 'generic_journal_csv', '2026-01-01', '2026-01-31', repeat('a', 64), 1, 1, 1, false);
select is(pg_temp.as_(1, format('select public.record_file_deliveries_v1(%L, ''generic_journal_csv'', %L, %L, %L) ->> ''created''', pg_temp.u(101), pg_temp.u(401), pg_temp.u(402),
  jsonb_build_array(jsonb_build_object('kind', 'invoice', 'id', pg_temp.u(403), 'date', '2026-01-10', 'number', 'I-1', 'sha256', repeat('b', 64))))), '1', 'the file for the accountant is written and recorded as in real time');
insert into public.accounting_connections (id, workspace_id, issuer_site_id, target_id, auth_kind, remote_tenant_id, status, connected_at) values
  (pg_temp.u(404), pg_temp.u(101), pg_temp.u(401), 'synthetic_target', 'token', 't-1', 'connected', now()), (pg_temp.u(405), pg_temp.u(101), pg_temp.u(401), 'hmrc_mtd', 'oauth2', '123456789', 'connected', now());
create function pg_temp.sends(p_document int, p_status text, p_remote text) returns text language sql as $f$
  select pg_temp.as_(0, format('select public.record_accounting_delivery(%L, ''invoice'', %L, ''2026-01-10'', ''I-1'', ''2026-01-01'', ''2026-01-31'', %L, %L, %L, '''') ->> ''outcome''',
    pg_temp.u(404), pg_temp.u(p_document), repeat('c', 64), p_status, p_remote)) $f$;
select is(pg_temp.sends(410, 'generated', '{"payment_accounts": true}'), 'ERR DKT05 accounting', 'over a connection nothing is prepared');
select is(pg_temp.as_(0, format('insert into public.accounting_deliveries (workspace_id, issuer_site_id, connection_id, target_id, identity_key, idempotency_key, period_from, period_to, document_kind, document_id, event_date, payload_sha256, status)
  values (%L, %L, %L, ''synthetic_target'', ''c'', %L, ''2026-01-01'', ''2026-01-31'', ''invoice'', %L, ''2026-01-10'', %L, ''sent'') returning ''in''', pg_temp.u(101), pg_temp.u(401), pg_temp.u(404), repeat('d', 64), pg_temp.u(411), repeat('d', 64))), 'ERR DKT05 accounting', 'nor written past the function');
do $$ begin perform pg_temp.as_(1, format('select public.reset_workspace_clock_v1(%L, %s)', pg_temp.u(101), pg_temp.rev(1))); end $$;
select is(pg_temp.sends(410, 'generated', '{"payment_accounts": true}'), 'created', 'in real time it is');
select is(pg_temp.sends(410, 'sent', '{"payment_accounts": true}'), 'updated', 'and sent');
select is(pg_temp.set_(1, 1, '2026-02-10T10:00'), 'ok', 'a date is chosen while the answer is on its way');
select is(pg_temp.sends(410, 'generated', '{"payment_accounts": true}'), 'ERR DKT05 accounting', 'it is not sent a second time');
select is(pg_temp.sends(410, 'acknowledged', '{"payment_accounts": true, "id": "r-1"}'), 'updated', 'its answer is written down');

update public.workspaces set country_code = 'GB', vat_id = 'GB 123 456 789' where id = pg_temp.u(102);
select is(pg_temp.set_(1, 2, '2026-02-10T10:00'), 'ok', 'a business in Britain chooses a date');
do $$ begin
  for n in 0 .. 1 loop
    perform set_config('deskilo.vat_return_writer', 'compute:' || pg_temp.u(420 + n), true);
    insert into public.vat_declarations (id, workspace_id, period_start, period_end, lines, total_net_cents, total_vat_cents, status)
    values (pg_temp.u(420 + n), pg_temp.u(102), make_date(2030 + n, 1, 1), make_date(2030 + n, 3, 31), '[]', 0, 0, 'prepared');
  end loop;
end $$;
create function pg_temp.claims(p_function text, n int, p_more text default ', null') returns text language sql as $f$
  select pg_temp.as_(0, format('select public.%I(%L, ''holder-001'', 60, %L' || p_more || ') ->> ''claimed''', p_function, pg_temp.u(420 + n), repeat('a', 64))) $f$;
create function pg_temp.files(n int) returns text language sql as $f$
  select pg_temp.as_(0, format('select public.file_vat_declaration_hmrc_v1(%L, %L, ''receipt'')::text', pg_temp.u(420 + n), pg_temp.u(1))) $f$;
select is(pg_temp.claims('claim_hmrc_submission_v2', 0), 'ERR DKT05 vat_return', 'a return does not go to the tax office with a chosen date');
select is(pg_temp.claims('claim_hmrc_submission', 0, ''), 'ERR DKT05 vat_return', 'nor by the older name');
select is(pg_temp.files(0), 'ERR DKT05 vat_return', 'and is not marked as filed there');
select is(pg_temp.claims('claim_hmrc_sandbox_submission_v1', 1), 'true', 'its sandbox stays open');
select is(public.record_hmrc_acceptance(pg_temp.u(421), 'holder-001', 'receipt', '', '') is null, false, 'the sandbox answers');
select is(pg_temp.files(1), '', 'and the return carries its receipt');
select ok(not has_function_privilege('authenticated', 'public.claim_hmrc_sandbox_submission_v1(uuid, text, integer, text, text)', 'execute')
      and not has_function_privilege('service_role', 'public.claim_hmrc_submission_core(uuid, text, integer, text, text)', 'execute'), 'only the server of this app says which office it is');

-- ── a payment on a day that is gone through twice ──
create function pg_temp.pays() returns text language sql as $f$
  select pg_temp.as_(1, format('select (public.record_payment(%L, %L, 1500, ''Synthetic'', ''cash'', ''2026-01-29'', null, null, %L) is not null)::text', pg_temp.u(101), pg_temp.u(212), pg_temp.u(999))) $f$;
create function pg_temp.paid() returns text language sql as $f$
  select count(*) || ' ' || coalesce(string_agg(payload ->> 'paid_on', ','), '') from public.events where workspace_id = pg_temp.u(101) and type = 'payment' and payload ->> 'note' = 'Synthetic' $f$;
select is(pg_temp.set_(1, 1, '2026-01-29T10:00') || pg_temp.pays() || ' ' || pg_temp.paid(), 'oktrue 1 2026-01-29', 'a payment on the twenty-ninth');
select is(pg_temp.set_(1, 1, '2026-02-02T10:00') || pg_temp.days_(1, 1), 'ok0', 'the days go on');
select is(pg_temp.set_(1, 1, '2026-01-29T10:00') || pg_temp.pays() || pg_temp.set_(1, 1, '2026-02-02T10:00') || pg_temp.days_(1, 1), 'oktrueok0', 'back on that day the same payment is sent once more, and the days run again');
select is(pg_temp.paid(), '1 2026-01-29', 'it is there once');
select * from finish();
rollback;
