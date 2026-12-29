-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- A payment that counts on an earlier day than it was entered, and what may happen to it afterwards: undone at the bank or at the till,
-- its month closed in between, more paid than was due, one payment over several invoices, a grouping, an export made before the entry, a
-- deposit whose month has a filed return. The journal, the VAT return, the statement and the period check agree each time, and every entry
-- balances. The businesses are those of 935. Rolled back.
begin;
select plan(24);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005712' || lpad(n::text, 4, '0'))::uuid
$$;
-- a statement as user n: its first value, or the code of the refusal
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then v := 'ERR ' || sqlstate || ' ' || sqlerrm;
  end;
  execute 'reset role';
  return coalesce(v, 'null');
end $f$;
-- a step of a case: refused, it stops the file
create function pg_temp.must(n int, p_sql text) returns text language plpgsql as $f$
declare v text := pg_temp.run_as(n, p_sql);
begin
  if v like 'ERR %' then raise exception 'step refused (%): %', v, p_sql; end if;
  return v;
end $f$;
-- the first day of last month, of this month, and of the next
create function pg_temp.month(n int) returns date language sql stable as $$
  select (date_trunc('month', (now() at time zone 'Europe/Paris')) + make_interval(months => n))::date
$$;
-- a day of last month
create function pg_temp.day(n int) returns date language sql stable as $$ select pg_temp.month(-1) + n - 1 $$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'payday' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 3) n;

-- Business k: the owner is user 1, user 2 validates, user 3 is the customer. Its records are numbered from k * 100.
create function pg_temp.business(k int) returns void language plpgsql as $f$
declare r record; b int := k * 100;
begin
  insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags,
                                 vat_regime, vat_id, legal_id, street, city, postal_code, address, vat_regime_confirmed_at)
  values (pg_temp.u(b), 'Business ' || k, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'prod',
          '{"moneyTab": true, "invoicing": true, "accountingBook": true, "accountingPeriods": true, "vatManagement": true, "vatDeclarations": true, "bankImport": true, "bankPayments": true}',
          'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pezenas', '34120', '4 avenue de Castelnau', now());
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
    (pg_temp.u(b + 1), pg_temp.u(b), pg_temp.u(1), true, true, 'active'), (pg_temp.u(b + 2), pg_temp.u(b), pg_temp.u(2), false, true, 'active'),
    (pg_temp.u(b + 3), pg_temp.u(b), pg_temp.u(3), false, false, 'active');
  insert into public.sites (id, workspace_id, name, legal_id, country_code, is_default) values (pg_temp.u(b + 9), pg_temp.u(b), 'Main', '111', 'FR', true);
  delete from public.validation_policies where workspace_id = pg_temp.u(b);
  for r in select * from (values ('customers', '411', 'asset'), ('bank', '512', 'asset'), ('cash', '530', 'asset'), ('card_receipts', '511', 'asset'), ('revenue', '706', 'income'), ('write_off', '654', 'expense'),
                                 ('vat_output', '44571', 'liability'), ('vat_pending', '44574', 'liability')) x(role, code, kind) loop
    perform pg_temp.must(1, format('select public.save_book_mapping(%1$L, %2$L, %3$L, (public.save_book_account(%1$L, %2$L, null, %4$L, %4$L, %5$L, true, ''manual'', 0) ->> ''id'')::uuid, ''2020-01-01'', 0)::text',
      pg_temp.u(b), pg_temp.u(b + 9), r.role, r.code, r.kind));
  end loop;
  perform pg_temp.bill(k, 5, 'F' || k, 20);
end $f$;
-- an invoice of 600.00 of business k, issued on day p_day of last month
create function pg_temp.bill(k int, n int, p_number text, p_day int) returns void language sql as $f$
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, vat_totals, issued_at, period)
  values (pg_temp.u(k * 100 + n), pg_temp.u(k * 100), pg_temp.u(k * 100 + 3), pg_temp.u(k * 100 + 1), p_number, 'Advice',
          '[{"label": "Advice", "amount_cents": 60000, "vat_percent": 20}]', 60000, 'EUR', 'Customer', 'Business', 'Owner', 'sig',
          '[{"percent": 20, "category": "S", "gross_cents": 60000, "net_cents": 50000, "vat_cents": 10000}]',
          (pg_temp.day(p_day) + time '10:00') at time zone 'Europe/Paris',
          -- one invoice of a customer and a month: a further one names an earlier month, its day is its own
          to_char(pg_temp.month(4 - n), 'YYYY-MM'))
$f$;
-- a payment on the invoice of business k, entered now with the day the money came
create function pg_temp.pay(k int, p_cents int, p_day date, n int default 5) returns text language sql as $f$
  select pg_temp.must(1, format('select public.take_invoice_payment_v1(%L, %L, %s, ''bank_transfer'', %L, '''', gen_random_uuid())::text',
    pg_temp.u(k * 100), pg_temp.u(k * 100 + n), p_cents, p_day))
$f$;
-- a second person approves what waits in business k
create function pg_temp.approve(k int) returns void language plpgsql as $f$
declare r record;
begin
  for r in select e.id from public.events e where e.workspace_id = pg_temp.u(k * 100) and e.status = 'pending' order by e.created_at, e.id loop
    perform pg_temp.must(2, format('select public.respond_to_event(%L, true)::text', r.id));
  end loop;
end $f$;
-- the entries of money received in month m, in the journal: day of the month (or "today") and amount
create function pg_temp.journal(k int, m int) returns text language sql as $f$
  select coalesce(string_agg(case when (e ->> 'date')::date = (now() at time zone 'Europe/Paris')::date then 'today' else to_char((e ->> 'date')::date, 'DD') end || ':' || (select max(coalesce((l ->> 'debit_cents')::bigint, 0)) from jsonb_array_elements(e -> 'lines') l), ' '
                             order by e ->> 'date' collate "C", coalesce(e ->> 'part', '1') collate "C"), 'none')
    from jsonb_array_elements(pg_temp.must(1, format('select public.compute_postings(%L, %L, %L, %L)::text', pg_temp.u(k * 100), pg_temp.u(k * 100 + 9),
           pg_temp.month(m), pg_temp.month(m + 1) - 1))::jsonb -> 'postings') e where e ->> 'kind' = 'receipt'
$f$;
-- the VAT of the return of month m
create function pg_temp.vat(k int, m int) returns text language sql as $f$
  select coalesce(total_vat_cents, 0)::text from public.vat_return_summary(pg_temp.u(k * 100), pg_temp.month(m), pg_temp.month(m + 1) - 1)
$f$;
-- what the customer owes on the statement of the last day of month m; of the day p_day, where one is named
create function pg_temp.owed(k int, m int, p_day date default null) returns text language sql as $f$
  select coalesce((select c ->> 'balance_cents' from jsonb_array_elements(pg_temp.must(1, format('select public.customer_statement_v1(%L, %L, %L)::text',
    pg_temp.u(k * 100), pg_temp.u(k * 100 + 3), coalesce(p_day, pg_temp.month(m + 1) - 1)))::jsonb -> 'currencies') c), '0')
$f$;
-- the recorded payments of month m
create function pg_temp.recorded(k int, m int) returns text language sql as $f$
  select coalesce(string_agg(i ->> 'amount_minor', ' ' order by (i ->> 'amount_minor')::int), 'none')
    from jsonb_array_elements(pg_temp.must(1, format('select public.workspace_recorded_payments_v1(%L, %L, %L)::text', pg_temp.u(k * 100),
      pg_temp.month(m), pg_temp.month(m + 1) - 1))::jsonb -> 'items') i
$f$;
-- the customers of the period check: its answer, and what was paid in month m
create function pg_temp.checked(k int, m int) returns text language sql as $f$
  select concat_ws(' ', a #>> '{receivables,state}', a #>> '{receivables,currencies,0,movements,paid}')
    from (select pg_temp.must(1, format('select public.period_check_v1(%L, %L, %L, %L)::text', pg_temp.u(k * 100), pg_temp.u(k * 100 + 9),
      pg_temp.month(m), pg_temp.month(m + 1) - 1))::jsonb as a) x
$f$;
-- all of it for last month, then for this one
create function pg_temp.told(k int) returns text language sql as $f$
  select string_agg(format('journal %s, VAT %s, recorded %s, owed %s, check %s', pg_temp.journal(k, m), pg_temp.vat(k, m), pg_temp.recorded(k, m),
                           pg_temp.owed(k, m), pg_temp.checked(k, m)), ' | ' order by m)
    from (values (-1), (0)) x(m)
$f$;
-- everything business k has just written was entered on day p_day of last month, at noon
create function pg_temp.entered(k int, p_day int) returns void language plpgsql as $f$
declare v_at timestamptz := (pg_temp.day(p_day) + time '12:00') at time zone 'Europe/Paris'; v_ws uuid := pg_temp.u(k * 100);
begin
  set local session_replication_role = replica;
  update public.ledger_entries set created_at = v_at where workspace_id = v_ws and created_at >= now();
  update public.invoice_match_payments set matched_at = v_at where workspace_id = v_ws and matched_at >= now();
  update public.invoice_match_payments set created_datetime = v_at where workspace_id = v_ws and created_datetime >= now();
  update public.invoice_matches set matched_at = v_at where workspace_id = v_ws and matched_at >= now();
  update public.invoice_match_history set at = v_at where workspace_id = v_ws and at >= now();
  update public.events set created_at = v_at, decided_at = case when decided_at is not null then v_at end where workspace_id = v_ws and created_at >= now();
  set local session_replication_role = origin;
end $f$;
-- a bank line of business k: p_cents came in on day p_day of last month
create function pg_temp.line(k int, n int, p_cents int, p_day int) returns void language plpgsql as $f$
declare v_st uuid; b int := k * 100;
begin
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (pg_temp.u(b), 'camt053', 'FR7630006000011234567890189', 'EUR', lpad(n::text, 64, 'c'), pg_temp.day(1), pg_temp.day(28)) returning id into v_st;
  insert into public.bank_statement_lines (id, statement_id, workspace_id, account, position, booking_date, value_date, amount_cents, currency,
                                           transaction_id, reference, line_hash)
  values (pg_temp.u(b + n), v_st, pg_temp.u(b), 'FR7630006000011234567890189', 1, pg_temp.day(p_day), pg_temp.day(p_day), p_cents, 'EUR', 'L' || n, 'R' || n,
          lpad(n::text, 64, '7'));
end $f$;
-- bank line n of business k is put on its invoice
create function pg_temp.allocate(k int, n int, p_cents int, p_invoice int default 5, p_due int default 60000) returns text language sql as $f$
  select pg_temp.must(1, format('select public.allocate_bank_line_v1(%L, %L, ''note'', gen_random_uuid())::text', pg_temp.u(k * 100 + n),
    jsonb_build_array(jsonb_build_object('invoice_id', pg_temp.u(k * 100 + p_invoice), 'amount_cents', p_cents, 'due_cents', p_due))))
$f$;


create function pg_temp.close(k int) returns void language sql as $f$
  insert into public.book_periods (workspace_id, period_from, period_to, reason) values (pg_temp.u(k * 100), pg_temp.month(-1), pg_temp.month(0) - 1, 'owner')
$f$;
-- the return of last month of business k is prepared and filed; the business closes no books, so filing does not close them
create function pg_temp.filed(k int) returns void language plpgsql as $f$
begin
  update public.workspaces set feature_flags = feature_flags || '{"accountingPeriods": false}' where id = pg_temp.u(k * 100);
  perform pg_temp.must(1, format('select public.save_vat_declaration(%L, %L, %L)::text', pg_temp.u(k * 100), pg_temp.month(-1), pg_temp.month(0) - 1));
  perform pg_temp.must(1, format('select public.mark_vat_declaration_submitted(%L, ''manual'', ''R1'')::text',
    (select id from public.vat_declarations where workspace_id = pg_temp.u(k * 100))));
end $f$;
-- invoices p_of of business k are grouped into invoice n
create function pg_temp.grouped(k int, n int, p_of int[]) returns void language plpgsql as $f$
begin
  perform pg_temp.bill(k, n, 'G' || k, 21);
  set local session_replication_role = replica;
  update public.invoices set kind = 'settlement', vat_totals = '[]', total_cents = 60000 * cardinality(p_of), settles = (select jsonb_agg(jsonb_build_object(
      'invoice_id', pg_temp.u(k * 100 + o), 'number', 'x', 'total_cents', 60000) order by o) from unnest(p_of) o) where id = pg_temp.u(k * 100 + n);
  update public.invoices set settled_by_invoice_id = pg_temp.u(k * 100 + n) where id = any (select pg_temp.u(k * 100 + o) from unnest(p_of) o);
  set local session_replication_role = origin;
end $f$;
-- bank line n of business k no longer pays invoice p_invoice: the code of the refusal, or done
create function pg_temp.undone(k int, n int, p_invoice int default 5) returns text language sql as $f$
  select case when v like 'ERR %' then substr(v, 5, 5) else 'done' end
    from (select pg_temp.run_as(1, format('select public.unallocate_bank_line_v1(%L, %L, ''wrong'', gen_random_uuid())::text',
                                          pg_temp.u(k * 100 + n), pg_temp.u(k * 100 + p_invoice))) as v) x
$f$;
-- the day of the match of an invoice: a day of last month, today, or none
create function pg_temp.match_day(k int, n int default 5) returns text language sql as $f$
  select coalesce((select case when d = (now() at time zone 'Europe/Paris')::date then 'today' else to_char(d, 'DD') end
                     from (select (matched_at at time zone 'Europe/Paris')::date as d from public.invoice_matches where invoice_id = pg_temp.u(k * 100 + n)) x), 'none')
$f$;
-- how many entries of last month and this one do not balance
create function pg_temp.unbalanced(k int) returns int language sql as $f$
  select count(*)::int from (values (-1), (0)) x(m),
    jsonb_array_elements(pg_temp.must(1, format('select public.compute_postings(%L, %L, %L, %L)::text', pg_temp.u(k * 100), pg_temp.u(k * 100 + 9),
      pg_temp.month(m), pg_temp.month(m + 1) - 1))::jsonb -> 'postings') e
   where (select sum(coalesce((l ->> 'debit_cents')::bigint, 0) - coalesce((l ->> 'credit_cents')::bigint, 0)) from jsonb_array_elements(e -> 'lines') l) <> 0
$f$;
-- the movements of the statement of month m, each with the day it is decided on and its own day
create function pg_temp.moved(k int, m int) returns text language sql as $f$
  select coalesce(string_agg(format('%s %s on %s', e ->> 'what', e ->> 'amount_cents', to_char((e ->> 'decided_on')::date, 'DD')), ', '
                             order by e ->> 'at' collate "C", e ->> 'what' collate "C"), 'none')
    from jsonb_array_elements(pg_temp.must(1, format('select public.customer_statement_period_v1(%L, %L, %L, %L)::text', pg_temp.u(k * 100), pg_temp.u(k * 100 + 3),
      pg_temp.month(m), pg_temp.month(m + 1) - 1))::jsonb #> '{currencies,0,movements}') e
$f$;
-- the open invoices of the statement of the last day of month m, with their state
create function pg_temp.open_invoices(k int, m int) returns text language sql as $f$
  select coalesce(string_agg(i ->> 'state' || ' ' || (i ->> 'still_due_cents'), ', ' order by i ->> 'number' collate "C"), 'none')
    from jsonb_array_elements(pg_temp.must(1, format('select public.customer_statement_v1(%L, %L, %L)::text', pg_temp.u(k * 100), pg_temp.u(k * 100 + 3),
      pg_temp.month(m + 1) - 1))::jsonb -> 'currencies') c, jsonb_array_elements(c -> 'invoices') i
$f$;
-- the exports of month m, as the period check sees them
create function pg_temp.exports(k int, m int) returns text language sql as $f$
  select concat_ws(' ', a #>> '{exports,state}', a #>> '{exports,differences,0,reason}')
    from (select pg_temp.must(1, format('select public.period_check_v1(%L, %L, %L, %L)::text', pg_temp.u(k * 100), pg_temp.u(k * 100 + 9),
      pg_temp.month(m), pg_temp.month(m + 1) - 1))::jsonb as a) x
$f$;
-- money of business k that is on the account, not yet on an invoice
create function pg_temp.money(k int, n int, p_cents int, p_day int) returns void language sql as $f$
  insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, allocation_mode)
  values (pg_temp.u(k * 100 + n), pg_temp.u(k * 100), pg_temp.u(k * 100 + 3), 'credit', 'payment', p_cents, 'Transfer', to_char(pg_temp.month(-1), 'YYYY-MM'),
          pg_temp.day(p_day), 'explicit')
$f$;
-- a sale of business k is paid at the till today, and that payment is taken back
create function pg_temp.till_open(k int) returns void language plpgsql as $f$
declare v text;
begin
  update public.workspaces set feature_flags = feature_flags || '{"services": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true}'
   where id = pg_temp.u(k * 100);
  insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(k * 100), 'counter.fiscal_obligation', '"none"');
  v := pg_temp.must(1, format('select public.counter_till_save_v1(%L, gen_random_uuid(), null, ''Till'', null, true) ->> ''till_id''', pg_temp.u(k * 100)));
  v := pg_temp.must(1, format('select public.counter_session_open_v1(%L, gen_random_uuid(), %L, 10000, null::jsonb) ->> ''session_id''', pg_temp.u(k * 100), v));
  perform set_config('t.session', v, true);
end $f$;
create function pg_temp.till_pay(k int, p_cents int) returns text language sql as $f$
  select pg_temp.must(1, format('select public.counter_invoice_payment_v1(%L, gen_random_uuid(), %L, %L, %s, %L::jsonb) ->> ''receipt_id''', pg_temp.u(k * 100),
    current_setting('t.session'), pg_temp.u(k * 100 + 5), p_cents, format('[{"kind": "cash", "amount_minor": %s}]', p_cents)))
$f$;
create function pg_temp.till_back(k int, p_receipt text) returns text language sql as $f$
  select left(pg_temp.run_as(1, format('select ''done'' from (select public.counter_invoice_payment_reverse_v1(%L, gen_random_uuid(), %L, %L)) x', pg_temp.u(k * 100),
    current_setting('t.session'), p_receipt)), 60)
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── a. undone at the bank ──
select pg_temp.business(1);
select pg_temp.line(1, 10, 60000, 28);
select pg_temp.allocate(1, 10, 60000);
select is(pg_temp.undone(1, 10) || ', match ' || pg_temp.match_day(1) || ': ' || pg_temp.told(1), 'done, match none: journal none, VAT 0, recorded none, owed 60000, check clean 0 | journal none, VAT 0, recorded none, owed 0, check clean -60000',
  'a payment that counted in last month is undone at the bank: it pays no invoice, and stands on the account from its entry');
select pg_temp.business(2);
select pg_temp.line(2, 10, 20000, 25);
select pg_temp.line(2, 11, 40000, 28);
select pg_temp.allocate(2, 10, 20000);
select pg_temp.allocate(2, 11, 40000, 5, 40000);
select is(pg_temp.undone(2, 11) || ', match ' || pg_temp.match_day(2) || ': ' || pg_temp.told(2),
  'done, match 25: journal 25:20000, VAT 3333, recorded 20000, owed 40000, check clean -20000 | journal none, VAT 0, recorded none, owed 0, check clean -40000',
  'one of two parts is undone: the other keeps its day, and the match has it');

-- ── b. taken back at the till ──
select pg_temp.business(3);
select pg_temp.till_open(3);
select pg_temp.pay(3, 20000, pg_temp.day(28));
select set_config('t.r3', pg_temp.till_pay(3, 40000), true);
select is(pg_temp.told(3), 'journal 28:20000, VAT 3333, recorded 20000, owed 40000, check clean -20000 | journal today:40000, VAT 6667, recorded 40000, owed 0, check clean -40000',
  'a transfer of last month, and the rest at the till today');
select is(pg_temp.till_back(3, current_setting('t.r3')) || ', match ' || pg_temp.match_day(3) || ': ' || pg_temp.told(3),
  'done, match 28: journal 28:20000, VAT 3333, recorded 20000, owed 40000, check clean -20000 | journal none, VAT 0, recorded none, owed 40000, check clean -40000',
  'taken back at the till: the transfer keeps its day, and the match has it');

-- ── c. the month is closed in between ──
-- the first part stands in the closed month, the second counts from today
select pg_temp.business(4);
select pg_temp.line(4, 10, 20000, 25);
select pg_temp.line(4, 11, 40000, 28);
select pg_temp.allocate(4, 10, 20000);
select pg_temp.close(4);
select pg_temp.allocate(4, 11, 40000, 5, 40000);
select is(pg_temp.told(4), 'journal 25:20000, VAT 3333, recorded 20000, owed 40000, check clean -20000 | journal today:40000, VAT 6667, recorded 40000, owed 0, check clean -40000',
  'the part that is entered after the closing counts from today');
select is(pg_temp.undone(4, 11) || ': ' || pg_temp.told(4),
  'done: journal 25:20000, VAT 3333, recorded 20000, owed 40000, check clean -20000 | journal none, VAT 0, recorded none, owed 0, check clean -40000',
  'undone at the bank, it leaves the open month, and the closed one says what it said');
select pg_temp.business(5);
select pg_temp.till_open(5);
select pg_temp.pay(5, 20000, pg_temp.day(28));
select set_config('t.r5', pg_temp.till_pay(5, 40000), true);
select pg_temp.close(5);
select is(pg_temp.till_back(5, current_setting('t.r5')) || ': ' || pg_temp.told(5),
  'done: journal 28:20000, VAT 3333, recorded 20000, owed 40000, check clean -20000 | journal none, VAT 0, recorded none, owed 40000, check clean -40000',
  'taken back at the till, the closed month says what it said');
-- the payment itself stands in the closed month
select pg_temp.business(6);
select pg_temp.line(6, 10, 60000, 28);
select pg_temp.allocate(6, 10, 60000);
select pg_temp.close(6);
select is(pg_temp.undone(6, 10) || ': ' || pg_temp.told(6),
  'DKB06: journal 28:60000, VAT 10000, recorded 60000, owed 0, check clean -60000 | journal none, VAT 0, recorded none, owed 0, check clean 0',
  'a payment that counts in the closed month is not undone: the refusal says that its books are closed, and nothing changes');

-- ── d. more than was due ──
select pg_temp.business(7);
select pg_temp.bill(7, 6, 'F7b', 22);
select pg_temp.pay(7, 70000, pg_temp.day(28));
select pg_temp.must(1, format('select public.apply_payment_to_invoices(%L, %L, %L::jsonb, ''rest'')::text', pg_temp.u(700),
  (select le.id from public.ledger_entries le where le.workspace_id = pg_temp.u(700) and le.kind = 'credit' order by le.amount_cents limit 1),
  jsonb_build_array(jsonb_build_object('invoice_id', pg_temp.u(706), 'amount_cents', 10000))));
select is(pg_temp.told(7), 'journal 28:60000 28:10000, VAT 11667, recorded 10000 60000, owed 50000, check clean -70000 | journal none, VAT 0, recorded none, owed 50000, check clean 0',
  'what was paid above the invoice then pays the next one');

-- ── e. several invoices, and a grouping ──
select pg_temp.business(8);
select pg_temp.bill(8, 6, 'F8b', 22);
select pg_temp.money(8, 20, 90000, 28);
select pg_temp.must(1, format('select public.apply_payment_to_invoices(%L, %L, %L::jsonb, ''both'')::text', pg_temp.u(800), pg_temp.u(820),
  jsonb_build_array(jsonb_build_object('invoice_id', pg_temp.u(805), 'amount_cents', 60000), jsonb_build_object('invoice_id', pg_temp.u(806), 'amount_cents', 30000))));
select is(pg_temp.told(8), 'journal 28:60000 28:30000, VAT 15000, recorded 30000 60000, owed 30000, check clean -90000 | journal none, VAT 0, recorded none, owed 30000, check clean 0',
  'one payment over two invoices counts on its day on both');
select pg_temp.business(9);
select pg_temp.bill(9, 6, 'F9b', 20);
select pg_temp.grouped(9, 7, array[5, 6]);
select pg_temp.pay(9, 50000, pg_temp.day(25), 7);
select pg_temp.pay(9, 70000, pg_temp.day(28), 7);
select is(pg_temp.told(9), 'journal 25:50000 28:60000 28:10000, VAT 20000, recorded 50000 70000, owed 0, check clean -120000 | journal none, VAT 0, recorded none, owed 0, check clean 0',
  'a grouping that is paid in two parts counts on their days, an entry for each invoice it reaches');

-- ── f. an export made before the entry ──
create function pg_temp.exported(k int, m int) returns void language sql as $f$
  insert into public.book_exports (workspace_id, format_id, period_from, period_to, sha256, byte_count, row_count, document_count, closed_period, exported_at)
  values (pg_temp.u(k * 100), 'fr_fec', pg_temp.month(m), pg_temp.month(m + 1) - 1, repeat('a', 64), 1, 1, 1, false, now() - interval '1 second')
$f$;
select pg_temp.business(10);
select pg_temp.exported(10, -1);
select is(pg_temp.exports(10, -1), 'clean', 'an export of last month, before the payment is entered');
select pg_temp.pay(10, 60000, pg_temp.day(28));
select is(pg_temp.exports(10, -1), 'differences changed_after_export', 'the payment is entered: the export of last month is reported as changed');
select pg_temp.business(11);
select pg_temp.line(11, 10, 60000, 28);
select pg_temp.exported(11, -1);
select pg_temp.allocate(11, 10, 60000);
select is(pg_temp.exports(11, -1), 'differences changed_after_export', 'the same from a line of the bank');

-- ── g. the statement and the history of the invoice ──
select is(pg_temp.moved(1, -1) || ' | ' || pg_temp.moved(10, -1), 'invoice 60000 on 20 | invoice 60000 on 20, paid -60000 on 28', 'the statement of last month names the day of the money');
select is(pg_temp.open_invoices(10, -1) || ' | ' || pg_temp.open_invoices(4, -1), 'none | partly_paid 40000', 'an invoice paid whole is not on it as partly paid');
insert into public.validation_policies (workspace_id, event_type, required_count) values (pg_temp.u(1100), 'invoice_payment', 1);
select pg_temp.bill(11, 6, 'F11b', 22);
select pg_temp.pay(11, 60000, pg_temp.day(28), 6);
select is(pg_temp.open_invoices(11, 0), 'awaiting_approval 60000', 'the payment that waits is said to wait');
select pg_temp.approve(11);
select is(pg_temp.open_invoices(11, -1) || ' | ' || pg_temp.open_invoices(11, 0), 'none | none', 'approved, the invoice is paid from the day of the money');
select is((select string_agg(to_char(p.matched_at at time zone 'Europe/Paris', 'DD') || ' ' || (p.booked_at >= now())::text, ', ') from public.invoice_match_payments p
            where p.invoice_id = pg_temp.u(1106)), '28 true', 'its payment keeps both days: that of the money and that of the approval');

-- ── h. a deposit whose month has a filed return ──
select pg_temp.business(12);
set local session_replication_role = replica;
update public.invoices set lines = '[{"label": "Deposit", "amount_cents": 60000, "vat_percent": 20, "commercial": {"deposit": {"role": "asked"}}}]' where id = pg_temp.u(1205);
set local session_replication_role = origin;
select pg_temp.filed(12);
select pg_temp.pay(12, 60000, pg_temp.day(28));
select is(pg_temp.told(12), 'journal none, VAT 0, recorded none, owed 60000, check clean 0 | journal today:60000, VAT 10000, recorded 60000, owed 0, check clean -60000', 'a deposit of a month whose return is filed counts in the open period');
select is((select status || ' ' || total_vat_cents from public.vat_declarations where workspace_id = pg_temp.u(1200)), 'filed 0', 'and the filed return stays as it was sent');
select is((select string_agg(k || ':' || pg_temp.unbalanced(k), ' ' order by k) from generate_series(1, 12) k), '1:0 2:0 3:0 4:0 5:0 6:0 7:0 8:0 9:0 10:0 11:0 12:0', 'every entry of both months balances, in every business');
-- ── a payment at the till in cash and another way ──
-- how the money of business k was booked today: the lines of each receipt but the customer's
create function pg_temp.till_money(k int, n int, p_tenders jsonb) returns text language plpgsql as $f$
begin
  perform pg_temp.till_open(k);
  perform pg_temp.must(1, format('select public.counter_invoice_payment_v1(%L, gen_random_uuid(), %L, %L, %s, %L::jsonb) ->> ''receipt_id''', pg_temp.u(k * 100),
    current_setting('t.session'), pg_temp.u(k * 100 + n), (select sum((t ->> 'amount_minor')::bigint) from jsonb_array_elements(p_tenders) t), p_tenders));
  perform pg_temp.approve(k);
  return (select string_agg((select string_agg(concat_ws(':', l ->> 'role', l ->> 'qualifier') || ' ' || ((l ->> 'debit_cents')::bigint - (l ->> 'credit_cents')::bigint), ' + ' order by i)
                               from jsonb_array_elements(e -> 'lines') with ordinality y(l, i) where l ->> 'role' <> 'customers'), ' | ' order by e ->> 'document_number' collate "C")
            from jsonb_array_elements(pg_temp.must(1, format('select public.compute_postings(%L, %L, %L, %L)::text', pg_temp.u(k * 100), pg_temp.u(k * 100 + 9),
              pg_temp.month(0), pg_temp.month(1) - 1))::jsonb -> 'postings') e where e ->> 'kind' = 'receipt');
end $f$;
select pg_temp.business(21);
select is(pg_temp.till_money(21, 5, '[{"kind": "cash", "amount_minor": 20000}, {"kind": "other", "amount_minor": 40000}]'), 'cash 20000 + card_receipts:other 40000',
  'an invoice paid part in cash and part another way is booked on both accounts');
select pg_temp.business(22);
select pg_temp.bill(22, 6, 'F9b', 20);
select pg_temp.grouped(22, 7, array[5, 6]);
select is(pg_temp.till_money(22, 7, '[{"kind": "cash", "amount_minor": 70000}, {"kind": "other", "amount_minor": 50000}]'),
  'cash 60000 | cash 10000 + card_receipts:other 50000', 'a grouping paid at the till: each invoice takes its stretch of what was paid');
select * from finish();
rollback;
