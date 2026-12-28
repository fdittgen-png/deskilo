-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- A customer's payment counts on the day the money came: in the journal, in the VAT return, in the period check, on the
-- customer's statement and in the recorded payments. Every case is a business of its own in France, whose VAT on services
-- falls due when the customer pays; it issued one invoice of 600.00 (500.00 and 100.00 VAT) on the 20th of last month.
-- The money came on the 28th of last month and is entered today. Rolled back.
begin;
select plan(19);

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
  for r in select * from (values ('customers', '411', 'asset'), ('bank', '512', 'asset'), ('revenue', '706', 'income'), ('write_off', '654', 'expense'),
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
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── 1. the cases of the issue ──
-- by hand
select pg_temp.business(1);
select pg_temp.pay(1, 60000, pg_temp.day(28));
select is(pg_temp.told(1), 'journal 28:60000, VAT 10000, recorded 60000, owed 0, check clean -60000 | journal none, VAT 0, recorded none, owed 0, check clean 0',
  'a transfer of the 28th that is entered today counts in last month');

-- from a line of the bank
select pg_temp.business(2);
select pg_temp.line(2, 10, 60000, 28);
select pg_temp.allocate(2, 10, 60000);
select is(pg_temp.told(2), 'journal 28:60000, VAT 10000, recorded 60000, owed 0, check clean -60000 | journal none, VAT 0, recorded none, owed 0, check clean 0',
  'a bank line of the 28th that is put on its invoice today counts in last month');

-- approved by a second person
select pg_temp.business(3);
insert into public.validation_policies (workspace_id, event_type, required_count) values (pg_temp.u(300), 'invoice_payment', 1);
select pg_temp.pay(3, 60000, pg_temp.day(28));
select is(pg_temp.told(3), 'journal none, VAT 0, recorded none, owed 60000, check clean 0 | journal none, VAT 0, recorded 60000, owed 60000, check clean 0',
  'a payment that waits for its approval counts nowhere');
select pg_temp.approve(3);
select is(pg_temp.told(3), 'journal 28:60000, VAT 10000, recorded 60000, owed 0, check clean -60000 | journal none, VAT 0, recorded none, owed 0, check clean 0',
  'approved, it counts on the day the money came');

-- a first part entered in time, the rest later
select pg_temp.business(4);
select pg_temp.pay(4, 20000, pg_temp.day(25));
select pg_temp.entered(4, 25);
select pg_temp.pay(4, 40000, pg_temp.day(28));
select is(pg_temp.told(4), 'journal 25:20000 28:40000, VAT 10000, recorded 20000 40000, owed 0, check clean -60000 | journal none, VAT 0, recorded none, owed 0, check clean 0',
  'the rest of an invoice counts on its own day, beside a first part');

-- the same, approved: the first part and a later one follow one rule
select pg_temp.business(5);
insert into public.validation_policies (workspace_id, event_type, required_count) values (pg_temp.u(500), 'invoice_payment', 1);
select pg_temp.pay(5, 20000, pg_temp.day(25));
select pg_temp.approve(5);
select pg_temp.pay(5, 40000, pg_temp.day(28));
select pg_temp.approve(5);
select is(pg_temp.told(5), 'journal 25:20000 28:40000, VAT 10000, recorded 20000 40000, owed 0, check clean -60000 | journal none, VAT 0, recorded none, owed 0, check clean 0',
  'two parts that were approved today count on their own days');

-- entered in the wrong order
select pg_temp.business(6);
select pg_temp.pay(6, 40000, pg_temp.day(28));
select pg_temp.pay(6, 20000, pg_temp.day(25));
select is(pg_temp.told(6), 'journal 25:20000 28:40000, VAT 10000, recorded 20000 40000, owed 0, check clean -60000 | journal none, VAT 0, recorded none, owed 0, check clean 0',
  'two parts entered in the wrong order count on their own days');
select is((select (matched_at at time zone 'Europe/Paris')::date from public.invoice_matches where invoice_id = pg_temp.u(605)), pg_temp.day(28),
  'the invoice keeps the day of its last payment');

-- ── 2. where the day is closed ──
-- the money was on the account when the books of last month were closed: put on the invoice today it counts from today, and its entry names the day the money came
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
select pg_temp.business(7);
insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, allocation_mode, created_at)
values (pg_temp.u(710), pg_temp.u(700), pg_temp.u(703), 'credit', 'payment', 60000, 'Transfer', to_char(pg_temp.month(-1), 'YYYY-MM'), pg_temp.day(28), 'explicit',
        (pg_temp.day(28) + time '18:00') at time zone 'Europe/Paris');
select pg_temp.close(7);
select pg_temp.must(1, format('select public.match_invoice(%L, %L, ''exact'', '''')::text', pg_temp.u(705), pg_temp.u(710)));
select is(pg_temp.told(7), 'journal none, VAT 0, recorded none, owed 0, check clean 0 | journal today:60000, VAT 10000, recorded 60000, owed 0, check clean -60000',
  'the books of the day are closed: the payment counts from today');
select is((select e ->> 'received_on' from jsonb_array_elements(pg_temp.must(1, format('select public.compute_postings(%L, %L, %L, %L)::text', pg_temp.u(700), pg_temp.u(709),
    pg_temp.month(0), pg_temp.month(1) - 1))::jsonb -> 'postings') e where e ->> 'kind' = 'receipt'), pg_temp.day(28)::text, 'and its entry names the day the money came');
-- closed while the payment waited
select pg_temp.business(8);
insert into public.validation_policies (workspace_id, event_type, required_count) values (pg_temp.u(800), 'invoice_payment', 1);
select pg_temp.pay(8, 60000, pg_temp.day(28));
select pg_temp.close(8);
select pg_temp.approve(8);
select is(pg_temp.told(8), 'journal none, VAT 0, recorded none, owed 60000, check clean 0 | journal today:60000, VAT 10000, recorded 60000, owed 0, check clean -60000',
  'closed while the payment waited: it counts from its approval');
-- the return is filed, the books are open
select pg_temp.business(9);
select pg_temp.filed(9);
select pg_temp.pay(9, 60000, pg_temp.day(28));
select is(pg_temp.told(9), 'journal none, VAT 0, recorded none, owed 60000, check clean 0 | journal today:60000, VAT 10000, recorded 60000, owed 0, check clean -60000',
  'the return of the day is filed: it does not change, the payment is in the next one');

select is((select d.status || ' ' || d.total_vat_cents || ' ' || (select count(*) from public.book_periods where workspace_id = d.workspace_id) from public.vat_declarations d
            where d.workspace_id = pg_temp.u(900)), 'filed 0 0', 'the filed return is as it was sent, and no books were closed');

-- ── 3. before the invoice, and credits ──
select pg_temp.business(10);
select pg_temp.pay(10, 60000, pg_temp.day(12));
select is(pg_temp.told(10), replace('journal 28:60000, VAT 10000, recorded 60000, owed 0, check clean -60000 | journal none, VAT 0, recorded none, owed 0, check clean 0', '28:', '20:'), 'money that came before the invoice counts from the day of the invoice');
select is((select string_agg(m ->> 'what' || ' ' || (m ->> 'amount_cents'), ', ' order by m ->> 'at' collate "C")
             from jsonb_array_elements(pg_temp.must(1, format('select public.customer_statement_period_v1(%L, %L, %L, %L)::text', pg_temp.u(1000), pg_temp.u(1003),
               pg_temp.month(-1), pg_temp.month(0) - 1))::jsonb #> '{currencies,0,movements}') m), 'invoice 60000, paid -60000', 'the statement shows the invoice first, then the payment');
select pg_temp.business(11);
insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, allocation_mode)
values (pg_temp.u(1110), pg_temp.u(1100), pg_temp.u(1103), 'credit', 'adjustment', 60000, 'Credit', to_char(pg_temp.month(-1), 'YYYY-MM'), pg_temp.day(22), 'explicit');
select pg_temp.must(1, format('select public.match_invoice(%L, %L, ''exact'', '''')::text', pg_temp.u(1105), pg_temp.u(1110)));
select is((select matched_at >= now() from public.invoice_matches where invoice_id = pg_temp.u(1105)), true, 'a credit is no money that came: it counts from the day it is put on the invoice');

-- ── 4. more than was due, and undone ──
select pg_temp.business(12);
select pg_temp.pay(12, 70000, pg_temp.day(28));
select is(pg_temp.told(12), replace('journal 28:60000, VAT 10000, recorded 60000, owed 0, check clean -60000 | journal none, VAT 0, recorded none, owed 0, check clean 0', 'owed 0, check clean 0', 'owed -10000, check clean 0'),
  'what was paid above the invoice stands on the account from its entry');
select pg_temp.business(13);
select pg_temp.line(13, 10, 20000, 25);
select pg_temp.line(13, 11, 40000, 25);
select pg_temp.allocate(13, 10, 20000);
select pg_temp.allocate(13, 11, 40000, 5, 40000);
select is(pg_temp.told(13), 'journal 25:20000 25:40000, VAT 10000, recorded 20000 40000, owed 0, check clean -60000 | journal none, VAT 0, recorded none, owed 0, check clean 0',
  'two payments of one day');
select is((select (matched_at at time zone 'Europe/Paris')::date from public.invoice_matches where invoice_id = pg_temp.u(1305)), pg_temp.day(25), 'the match has their day');
select * from finish();
rollback;
