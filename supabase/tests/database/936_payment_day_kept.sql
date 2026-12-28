-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- A customer's payment that was recorded before the rule of the day the money came keeps its day: the journal, the VAT return, the
-- period check, the statement and the recorded payments say what they said. The businesses are those of 935. Rolled back.
begin;
select plan(10);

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

-- What stands was recorded before the rule: a part of invoice n of business k as the former functions wrote it. The money came on
-- p_came, the part was entered at p_at and decided at p_decided (null: at once). p_kind is the category of the credit.
create function pg_temp.old(k int, n int, i int, p_cents int, p_came date, p_at timestamptz, p_decided timestamptz default null, p_kind text default 'payment')
returns void language plpgsql as $f$
declare b int := k * 100; v_paid int; v_total int; v_first boolean;
begin
  select not exists (select 1 from public.invoice_matches where invoice_id = pg_temp.u(b + n)) into v_first;
  insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, created_at)
  values (pg_temp.u(b + i), pg_temp.u(b), pg_temp.u(b + 3), 'credit', p_kind, p_cents, 'P' || i, to_char(p_came, 'YYYY-MM'), p_came, p_at);
  insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status, created_at, decided_at)
  values (pg_temp.u(b + i + 1), pg_temp.u(b), 'invoice_payment', 'submitted', pg_temp.u(b + 1), pg_temp.u(b + 3),
          jsonb_build_object('invoice_id', pg_temp.u(b + n), 'payment_ledger_id', pg_temp.u(b + i), 'paid_cents', p_cents, 'additional', not v_first),
          'confirmed', p_at, coalesce(p_decided, p_at));
  insert into public.invoice_match_payments (id, workspace_id, invoice_id, payment_ledger_id, amount_cents, resolution, note, event_id, by_name, matched_at)
  values (pg_temp.u(b + i + 2), pg_temp.u(b), pg_temp.u(b + n), pg_temp.u(b + i), p_cents, 'under_accepted', '', pg_temp.u(b + i + 1), 'Owner', p_at);
  if v_first then
    insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, note, status, event_id, payment_ledger_id, by_name, matched_at)
    values (pg_temp.u(b), pg_temp.u(b + n), p_cents, 'under_accepted', '', 'confirmed', pg_temp.u(b + i + 1), pg_temp.u(b + i), 'Owner', p_at);
  else
    update public.invoice_matches set paid_cents = paid_cents + p_cents, payment_ledger_id = pg_temp.u(b + i), matched_at = coalesce(p_decided, p_at)
     where invoice_id = pg_temp.u(b + n);
  end if;
  set local session_replication_role = replica;
  update public.invoice_match_payments set created_datetime = p_at where id = pg_temp.u(b + i + 2);
  update public.invoice_match_history set at = coalesce(p_decided, p_at) where workspace_id = pg_temp.u(b) and at >= now();
  set local session_replication_role = origin;
end $f$;
-- a moment of last month, at 10:00
create function pg_temp.at(p_day int) returns timestamptz language sql stable as $$ select (pg_temp.day(p_day) + time '10:00') at time zone 'Europe/Paris' $$;
-- month m of business k is closed at p_at
create function pg_temp.closed(k int, m int, p_at timestamptz, p_summed boolean default false) returns void language sql as $f$
  insert into public.book_periods (workspace_id, period_from, period_to, closed_at, receipts_summed, reason)
  values (pg_temp.u(k * 100), pg_temp.month(m), pg_temp.month(m + 1) - 1, p_at, p_summed, 'owner')
$f$;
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
select pg_temp.business(k) from generate_series(1, 7) k;
-- 1: two parts, both entered later than the money came
select pg_temp.old(1, 5, 10, 20000, pg_temp.day(21), pg_temp.at(23));
select pg_temp.old(1, 5, 20, 40000, pg_temp.day(22), pg_temp.at(26));
-- 2: approved later: the first part keeps the day of its entry, the further one has the day of its approval
select pg_temp.old(2, 5, 10, 20000, pg_temp.day(21), pg_temp.at(22), pg_temp.at(24));
select pg_temp.old(2, 5, 20, 40000, pg_temp.day(22), pg_temp.at(23), pg_temp.at(27));
-- 3: approved after its month was closed: the day of the approval
select pg_temp.old(3, 5, 10, 60000, pg_temp.day(21), pg_temp.at(22), now());
select pg_temp.closed(3, -1, now() - interval '1 second');
-- 4: a credit and a payment on one invoice
select pg_temp.old(4, 5, 10, 20000, pg_temp.day(20), pg_temp.at(22), null, 'adjustment');
select pg_temp.old(4, 5, 20, 40000, pg_temp.day(21), pg_temp.at(25));
-- 5: two invoices grouped, paid in two parts
select pg_temp.bill(5, 6, 'F5b', 20);
select pg_temp.grouped(5, 7, array[5, 6]);
select pg_temp.old(5, 7, 10, 50000, pg_temp.day(21), pg_temp.at(23));
select pg_temp.old(5, 7, 20, 70000, pg_temp.day(22), pg_temp.at(26));
-- 6: a further part undone at the bank
select pg_temp.old(6, 5, 10, 20000, pg_temp.day(21), pg_temp.at(23));
select pg_temp.old(6, 5, 20, 40000, pg_temp.day(22), pg_temp.at(26));
select pg_temp.line(6, 30, 40000, 22);
update public.bank_statement_lines set payment_ledger_id = pg_temp.u(620), invoice_id = pg_temp.u(605), matched_by_member_id = pg_temp.u(601), matched_at = pg_temp.at(26)
 where id = pg_temp.u(630);
select pg_temp.must(1, format('select public.unallocate_bank_line_v1(%L, %L, ''wrong'', gen_random_uuid())::text', pg_temp.u(630), pg_temp.u(605)));
-- 7: the parts of a month whose books kept the sum of the payments
select pg_temp.old(7, 5, 10, 20000, pg_temp.day(21), pg_temp.at(23));
select pg_temp.old(7, 5, 20, 40000, pg_temp.day(22), pg_temp.at(26));
select pg_temp.closed(7, -1, now() - interval '1 second', true);
select is(pg_temp.told(1), 'journal 23:20000 26:40000, VAT 10000, recorded 20000 40000, owed 0, check clean -60000 | journal none, VAT 0, recorded none, owed 0, check clean',
  'parts entered later than the money came keep the day of their entry');
select is(pg_temp.told(2), 'journal 22:20000 27:40000, VAT 10000, recorded 20000 40000, owed 0, check clean -60000 | journal none, VAT 0, recorded none, owed 0, check clean',
  'parts approved later keep the days of the former rule');
select is(pg_temp.told(3), 'journal none, VAT 10000, recorded 60000, owed 0, check differences 0 | journal today:60000, VAT 0, recorded none, owed 0, check differences -60000',
  'a payment approved after its month was closed keeps the day of its approval');
select is(pg_temp.told(4), 'journal 25:40000, VAT 10000, recorded 40000, owed 0, check clean -60000 | journal none, VAT 0, recorded none, owed 0, check clean',
  'a credit and a payment on one invoice keep their days');
select is(pg_temp.told(5), 'journal 23:50000 26:60000 26:10000, VAT 20000, recorded 50000 70000, owed 0, check clean -120000 | journal none, VAT 0, recorded none, owed 0, check clean',
  'the parts of a grouping keep their days on its invoices');
select is(pg_temp.told(6), 'journal 23:20000, VAT 3333, recorded 20000, owed 0, check clean -60000 | journal none, VAT 0, recorded none, owed 0, check clean 0',
  'what an undone part left behind keeps its day');
select is(pg_temp.told(7), 'journal 26:60000, VAT 10000, recorded 20000 40000, owed 0, check clean -60000 | journal none, VAT 0, recorded none, owed 0, check clean',
  'a month whose books kept the sum of the payments still says it');

-- ── what is entered from now on leaves it as it is ──
select pg_temp.business(8);
select pg_temp.old(8, 5, 10, 20000, pg_temp.day(21), pg_temp.at(23));
select pg_temp.pay(8, 40000, pg_temp.day(22));
select is(pg_temp.told(8), 'journal 22:40000 23:20000, VAT 10000, recorded 20000 40000, owed 0, check clean -60000 | journal none, VAT 0, recorded none, owed 0, check clean 0',
  'a payment that came before it does not move the part that was recorded');
select is((select (matched_at at time zone 'Europe/Paris')::date from public.invoice_matches where invoice_id = pg_temp.u(805)), pg_temp.day(23),
  'and the invoice keeps the later day of the two');
-- of a grouping, the first invoice stays the one the recorded part paid
select pg_temp.business(9);
select pg_temp.bill(9, 6, 'F9b', 20);
select pg_temp.grouped(9, 7, array[5, 6]);
select pg_temp.old(9, 7, 10, 60000, pg_temp.day(21), pg_temp.at(25));
select pg_temp.pay(9, 60000, pg_temp.day(23), 7);
select is((select string_agg(to_char(r.day, 'DD') || ' ' || i.number, ', ' order by r.day) from public.invoice_receipts(pg_temp.u(900), pg_temp.day(1), pg_temp.day(28)) r
             join public.invoices i on i.id = r.invoice_id), '23 F9b, 25 F9', 'the recorded part pays the invoice it paid before');
select * from finish();
rollback;
