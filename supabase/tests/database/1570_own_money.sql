-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- Own money: 5,000.00 the owner puts into the business and 800.00 taken out are booked from their movements (book_bank_line_v1
-- with p_own_money). The bank and the own account hold them; the result, the VAT return, the cost figures and the figures of
-- the bank do not. Undoing, no account chosen, one account for both ways or one each, a closed period, the statement imported
-- again, a movement set aside as "Private" before, and a transfer between two own accounts of the same amount beside it.
begin;
select plan(85);

create or replace function pg_temp.v(p_key text) returns text language sql as $v$ select current_setting('om.' || p_key) $v$;
create or replace function pg_temp.keep(p_key text, p_value text) returns void language sql as $k$ select set_config('om.' || p_key, p_value, false) $k$;
-- The jsonb answer of p_sql as p_who, or {"refused": sqlstate}.
create or replace function pg_temp.ask(p_who text, p_sql text) returns jsonb language plpgsql as $j$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.v(p_who), 'role', 'authenticated')::text, true);
  execute p_sql into v;
  return v;
exception when others then
  return jsonb_build_object('refused', sqlstate, 'message', sqlerrm);
end
$j$;
-- One movement of a file of the bank.
create or replace function pg_temp.move(p_id text, p_cents bigint, p_day date, p_name text) returns jsonb language sql as $m$
  select jsonb_build_object('booking_date', p_day, 'value_date', p_day, 'amount_cents', p_cents, 'currency', 'EUR',
    'transaction_id', p_id, 'counterparty_name', p_name, 'remittance', p_name)
$m$;
-- Imports p_lines into the account p_account as the file p_sha.
create or replace function pg_temp.import(p_account text, p_sha text, p_lines jsonb) returns jsonb language sql as $i$
  select pg_temp.ask('owner', format('select public.import_bank_statement_v2(%L, %L, %L, %L)', pg_temp.v('ws'), pg_temp.v(p_account),
    jsonb_build_object('format', 'camt053', 'account', '', 'currency', 'EUR', 'source_sha256', repeat(p_sha, 64), 'file_name', 'bank.xml'), p_lines))
$i$;

do $seed$
declare
  u uuid[] := array(select ('00000000-0000-4000-8000-0000157000a' || n)::uuid from generate_series(1, 5) n);
  ws uuid; other_ws uuid; r uuid; k record; d date; a jsonb;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select x, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'own-money-' || x || '@deskilo.test', '', now(), now(), now() from unnest(u) x;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Own money', 'FR', 'EUR', 'Europe/Paris', u[1],
    '{"moneyTab": true, "invoicing": true, "bankImport": true, "customRoles": true, "accountingBook": true, "accountingPeriods": true, "accountingExport": true, "inputVat": true, "vatDeclarations": true, "vatManagement": true, "expenses": true, "purchases": true, "purchaseAnalytics": true}'::jsonb)
  returning id into ws;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Next door', 'FR', 'EUR', 'Europe/Paris', u[5], '{"moneyTab": true, "invoicing": true, "bankImport": true}'::jsonb) returning id into other_ws;
  delete from public.validation_policies where workspace_id in (ws, other_ws);
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  select ws, u[n], n = 1, n = 1, 'active', '2026-01-01' from generate_series(1, 4) n;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at) values (other_ws, u[5], true, true, 'active', '2026-01-01');
  insert into public.sites (workspace_id, name, legal_id, country_code, is_default) values (ws, 'Main', '123456782', 'FR', true) returning id into r;
  perform pg_temp.keep('site', r::text);
  for k in select * from (values ('payer', 2, array['recordOutgoingPayments']), ('biller', 3, array['issueInvoices']), ('reader', 4, array['viewFinances'])) x(key, n, rights) loop
    insert into public.workspace_roles (workspace_id, key, permissions) values (ws, k.key, k.rights) returning id into r;
    insert into public.workspace_role_members (workspace_id, role_id, member_id) select ws, r, id from public.members where workspace_id = ws and user_id = u[k.n];
    perform pg_temp.keep(k.key, u[k.n]::text);
  end loop;
  perform pg_temp.keep('ws', ws::text); perform pg_temp.keep('owner', u[1]::text); perform pg_temp.keep('stranger', u[5]::text);
  insert into public.bank_accounts (workspace_id, name, currency) values (ws, 'Current', 'EUR') returning id into r;
  perform pg_temp.keep('acc_a', r::text);
  insert into public.bank_accounts (workspace_id, name, currency) values (ws, 'Savings', 'EUR') returning id into r;
  perform pg_temp.keep('acc_b', r::text);
  -- the first day of a month that is over, so that the figures of one month hold every movement
  d := (date_trunc('month', public.workspace_today(ws)) - interval '2 months')::date + 9;
  perform pg_temp.keep('day', d::text);
  perform pg_temp.keep('lines_a', jsonb_build_array(
    pg_temp.move('PUT', 500000, d, 'A. Owner'), pg_temp.move('TAKEN', -80000, d, 'A. Owner'),
    pg_temp.move('MOVED', -500000, d, 'Savings'), pg_temp.move('PRIV', 30000, d, 'Loan of A. Owner'),
    pg_temp.move('PRIV2', 30000, d, 'Loan of A. Owner'), pg_temp.move('PRIVOUT', -2500, d, 'Hairdresser'),
    pg_temp.move('INTEREST', 1240, d, 'Bank'), pg_temp.move('CHARGE', -1890, d, 'Bank'),
    pg_temp.move('AGAIN', 12000, d + 5, 'A. Owner'), pg_temp.move('OLD', 100000, d - 40, 'A. Owner'))::text);
  a := pg_temp.import('acc_a', 'a', pg_temp.v('lines_a')::jsonb);
  if a ->> 'created' is distinct from '10' then raise exception 'the statement was not imported: %', a; end if;
  a := pg_temp.import('acc_b', 'b', jsonb_build_array(pg_temp.move('ARRIVED', 500000, d, 'Current')));
  if a ->> 'created' is distinct from '1' then raise exception 'the other statement was not imported: %', a; end if;
  for k in select id, transaction_id from public.bank_statement_lines where workspace_id = ws loop
    perform pg_temp.keep('line_' || lower(k.transaction_id), k.id::text);
  end loop;
  perform pg_temp.keep('st', (select id::text from public.bank_statements where workspace_id = ws and source_sha256 = repeat('a', 64)));
  perform pg_temp.keep('cat', (select id::text from public.expense_categories where workspace_id = ws and code = 'bank_charges'));
  insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', ws, 'purchase.single_approval_below_units', '100');
end
$seed$;

-- Books p_line as own money, as p_who.
create or replace function pg_temp.own(p_who text, p_line text, p_note text default '', p_request uuid default gen_random_uuid(),
  p_cat text default null, p_fee bigint default null) returns jsonb language sql as $b$
  select pg_temp.ask(p_who, format('select public.book_bank_line_v1(p_line_id => %L, p_category_id => %L, p_vat_rate_id => null, p_note => %L, p_request_id => %L, p_fee_cents => %L, p_own_money => true)',
    pg_temp.v('line_' || p_line), case when p_cat is not null then pg_temp.v(p_cat) end, p_note, p_request, p_fee))
$b$;
-- Books p_line the way every app did before: a cost with its category, an income without.
create or replace function pg_temp.book(p_line text, p_cat text default null) returns jsonb language sql as $b$
  select pg_temp.ask('owner', format('select public.book_bank_line_v1(%L, %L, null, '''', gen_random_uuid())', pg_temp.v('line_' || p_line),
    case when p_cat is not null then pg_temp.v(p_cat) end))
$b$;
create or replace function pg_temp.unbook(p_who text, p_line text) returns jsonb language sql as $b$
  select pg_temp.ask(p_who, format('select public.unbook_bank_line_v1(%L, ''wrong'', gen_random_uuid())', pg_temp.v('line_' || p_line)))
$b$;
create or replace function pg_temp.aside(p_line text, p_kind text) returns jsonb language sql as $b$
  select pg_temp.ask('owner', format('select public.set_aside_bank_line_v1(%L, %L, '''', gen_random_uuid())', pg_temp.v('line_' || p_line), p_kind))
$b$;
-- The movement p_line as the owner reads it.
create or replace function pg_temp.line(p_line text) returns jsonb language sql as $t$
  select x from public.bank_statement_lines l, jsonb_array_elements(pg_temp.ask('owner', format('select public.bank_statement_lines_v1(%L)', l.statement_id))) x
   where l.id = pg_temp.v('line_' || p_line)::uuid and x ->> 'id' = l.id::text
$t$;
-- The books from the day of the oldest movement to the last one's.
create or replace function pg_temp.books() returns jsonb language sql as $p$
  select pg_temp.ask('owner', format('select public.compute_postings(%L, %L, %L, %L)', pg_temp.v('ws'), pg_temp.v('site'), pg_temp.v('day')::date - 40, pg_temp.v('day')::date + 10))
$p$;
-- What each account holds: "role debit-credit", in the order of the roles.
create or replace function pg_temp.held() returns text language sql as $p$
  select coalesce(string_agg(x.role || ' ' || x.sum, ', ' order by x.role collate "C"), 'nothing') from (
    select (l ->> 'role') || coalesce(':' || (l ->> 'qualifier'), '') as role, sum((l ->> 'debit_cents')::bigint - (l ->> 'credit_cents')::bigint) as sum
      from jsonb_array_elements(pg_temp.books() -> 'postings') p, jsonb_array_elements(p -> 'lines') l group by 1) x
$p$;
-- What stops the books, by its subject.
create or replace function pg_temp.stopped() returns text language sql as $p$
  select coalesce(string_agg((b ->> 'block') || ' ' || (b ->> 'subject'), ', ' order by b ->> 'subject' collate "C"), 'nothing')
    from jsonb_array_elements(pg_temp.books() -> 'blockers') b
$p$;
-- What the accounts of income and cost come to: the result.
create or replace function pg_temp.result() returns bigint language sql as $p$
  select coalesce(sum((l ->> 'credit_cents')::bigint - (l ->> 'debit_cents')::bigint), 0)::bigint
    from jsonb_array_elements(pg_temp.books() -> 'postings') p, jsonb_array_elements(p -> 'lines') l
    join public.book_accounts a on a.workspace_id = pg_temp.v('ws')::uuid and a.code = l ->> 'account_code' and a.account_type in ('income', 'expense')
$p$;
create or replace function pg_temp.month() returns text language sql as $p$ select to_char(pg_temp.v('day')::date, 'YYYY-MM') $p$;
-- What must not move: the VAT return and the purchases' figure of the month.
create or replace function pg_temp.elsewhere() returns text language sql as $p$
  select concat_ws(' ', (select count(*) from public.vat_return_lines(pg_temp.v('ws')::uuid, pg_temp.v('day')::date - 40, pg_temp.v('day')::date + 10)),
    pg_temp.ask('owner', format('select public.kpi_costs_summary(%L, %L, %L)', pg_temp.v('ws'), pg_temp.month(), pg_temp.month())) ->> 'operating_costs_minor')
$p$;
-- The figures of the bank of the month: both accounts together, then what is named apart.
create or replace function pg_temp.figures() returns text language sql as $p$
  select concat_ws(' ', k #>> '{currencies,0,in_minor}', k #>> '{currencies,0,out_minor}', 'own',
    (select concat_ws(' ', sum((a ->> 'own_money_in_minor')::bigint), sum((a ->> 'own_money_out_minor')::bigint)) from jsonb_array_elements(k -> 'accounts') a))
    from pg_temp.ask('owner', format('select public.kpi_bank_movements(%L, %L, %L)', pg_temp.v('ws'), pg_temp.month(), pg_temp.month())) k
$p$;
create or replace function pg_temp.account(p_code text, p_type text) returns void language sql as $m$
  insert into public.book_accounts (workspace_id, issuer_site_id, code, name, account_type)
  values (pg_temp.v('ws')::uuid, pg_temp.v('site')::uuid, p_code, 'Account ' || p_code, p_type)
$m$;
-- Chooses the account p_code for p_role, as the page of the books does.
create or replace function pg_temp.choose(p_role text, p_code text, p_who text default 'owner') returns jsonb language sql as $m$
  select pg_temp.ask(p_who, format('select public.save_book_mapping(%L, %L, %L, %L, %L, 0)', pg_temp.v('ws'), pg_temp.v('site'), p_role,
    (select id from public.book_accounts where workspace_id = pg_temp.v('ws')::uuid and code = p_code), '2020-01-01'))
$m$;
-- The account the page names for p_line, as p_who.
create or replace function pg_temp.named(p_line text, p_who text default 'owner') returns jsonb language sql as $m$
  select pg_temp.ask(p_who, format('select public.own_money_account_v1(%L)', pg_temp.v('line_' || p_line)))
$m$;

do $map$ begin
  perform pg_temp.account('512', 'asset'), pg_temp.account('706', 'income'), pg_temp.account('627', 'expense'),
          pg_temp.account('108', 'equity'), pg_temp.account('455', 'liability'), pg_temp.account('580', 'asset');
  perform pg_temp.choose('bank', '512'), pg_temp.choose('revenue', '706'), pg_temp.choose('expenses', '627');
  -- an income and a cost of the month, to see that they stay as they are
  perform pg_temp.book('interest'), pg_temp.book('charge', 'cat');
  perform pg_temp.keep('elsewhere', pg_temp.elsewhere());
end $map$;
select is(pg_temp.held() || ' | ' || pg_temp.result(), 'bank -650, expenses 1890, revenue -1240 | -650', 'before: interest and a bank charge');
select is(pg_temp.figures(), '1073240 584390 own 0 0', 'before: every movement counts in the figures of the bank');

-- ── who may, and what it takes ──
select is(pg_temp.own('payer', 'put') ->> 'refused', '42501', 'who pays does not book money in');
select is(pg_temp.own('biller', 'taken') ->> 'refused', '42501', 'who only bills does not book money out');
select is(pg_temp.own('reader', 'put') ->> 'refused', '42501', 'who only reads books nothing');
select is(pg_temp.own('stranger', 'put') ->> 'refused', '42501', 'another business does not see the movement');
select is(pg_temp.own('owner', 'taken', '', gen_random_uuid(), 'cat') ->> 'refused', 'DKB02', 'own money names no category of costs');
select is(pg_temp.own('owner', 'put', '', gen_random_uuid(), null, 100) ->> 'refused', 'DKB02', 'and is no fee the bank kept');
select is((select count(*)::int from public.bank_line_entries where line_id in (pg_temp.v('line_put')::uuid, pg_temp.v('line_taken')::uuid)), 0, 'nothing was written');

-- ── no account chosen: booked, and the books name what is missing ──
select is(pg_temp.named('put'), '{"asked": true, "code": null, "name": null}'::jsonb, 'before anything is booked the page knows that no account is chosen');
select is(pg_temp.own('biller', 'put', 'start', '00000000-0000-4000-8000-000015700001') - '{id,entry_id,entries}'::text[],
  '{"left_cents": 0, "status": "matched", "replayed": false}'::jsonb, '5,000.00 are booked as own money put in');
select is(pg_temp.own('biller', 'put', 'start', '00000000-0000-4000-8000-000015700001') ->> 'replayed', 'true', 'the same request again answers the same');
select is(pg_temp.own('biller', 'put') ->> 'refused', 'DKB01', 'nothing is left to book');
select is((pg_temp.line('put') #> '{entries,0}') - '{id,by}'::text[], jsonb_build_object('kind', 'own', 'category_id', null, 'category_code', null, 'category', '',
  'amount_cents', 500000, 'vat_percent', null, 'tax_cents', 0, 'deductible_cents', 0, 'day', pg_temp.v('day'), 'note', 'start'), 'the movement says what it is');
select is(pg_temp.stopped(), 'unmappedRole own_money', 'without an account the books stop and name what is missing');
select ok(pg_temp.held() !~ 'own_money', 'and nothing stands on a guessed account');

-- ── the account ──
select is(pg_temp.choose('own_money', '706') ->> 'refused', '22023', 'an account of income is refused: own money is no result');
select is(pg_temp.choose('own_money', '627') ->> 'refused', '22023', 'so is one of costs');
select is(pg_temp.choose('own_money', '580') ->> 'refused', '22023', 'and one of what the business has');
select is(pg_temp.choose('own_money', '108', 'biller') ->> 'refused', '42501', 'who only bills does not choose it');
select is(pg_temp.choose('own_money', '108') ->> 'role', 'own_money', 'an account of the own capital is taken');
select is(pg_temp.named('put'), '{"asked": true, "code": "108", "name": "Account 108"}'::jsonb, 'the page names it');
select is(pg_temp.named('put', 'biller') ->> 'code', '108', 'also to who may only bill');
select is(pg_temp.named('put', 'stranger') ->> 'refused', '42501', 'not to another business');

-- ── 5,000.00 put in ──
select is(pg_temp.stopped(), 'nothing', 'nothing stops the books any more');
select is(pg_temp.held(), 'bank 499350, expenses 1890, own_money:in -500000, revenue -1240', 'bank and own account hold 5,000.00');
select is(pg_temp.result(), -650::bigint, 'the result is what it was');
select is(pg_temp.elsewhere(), pg_temp.v('elsewhere'), 'so are the VAT return and the costs of the month');
select is(pg_temp.figures(), '573240 584390 own 500000 0', 'the figures of the bank name it apart and do not count it');
select is((select string_agg(distinct concat_ws(' ', p ->> 'journal', p ->> 'kind', p ->> 'date', p ->> 'currency'), ',')
             from jsonb_array_elements(pg_temp.books() -> 'postings') p where p ->> 'kind' ~ '^own_money'),
  'bank own_money_in ' || pg_temp.v('day') || ' EUR', 'it is an entry of the bank''s journal on the day of the movement');
select is((select count(*)::int from public.ledger_entries where workspace_id = pg_temp.v('ws')::uuid), 0, 'no customer paid it');

-- ── 800.00 taken out ──
select is(pg_temp.own('payer', 'taken') ->> 'status', 'reconciled', '800.00 are booked as own money taken out, above the limit for a cost: it is none');
select is(pg_temp.held(), 'bank 419350, expenses 1890, own_money:in -500000, own_money:out 80000, revenue -1240', 'bank and own account hold it');
select is(pg_temp.result(), -650::bigint, 'the result is what it was');
select is(pg_temp.elsewhere(), pg_temp.v('elsewhere'), 'and the rest too');
select is(pg_temp.figures(), '573240 504390 own 500000 80000', 'the figures of the bank name both apart');

-- ── one account for each way ──
select is(pg_temp.choose('own_money:out', '455') ->> 'role', 'own_money:out', 'money taken out can have an account of its own, a debt to the partners too');
select is((select string_agg(distinct (l ->> 'account_code') || ' ' || (l ->> 'qualifier'), ', ') from jsonb_array_elements(pg_temp.books() -> 'postings') p,
             jsonb_array_elements(p -> 'lines') l where l ->> 'role' = 'own_money'), '108 in, 455 out', 'each way stands on its account');
select is(pg_temp.named('taken') ->> 'code', '455', 'the page names the one of the way');

-- ── every function that writes on a movement, on one that is own money ──
select is(pg_temp.ask('owner', replace(x.q, '@', quote_literal(pg_temp.v('line_taken')))) ->> 'refused', 'DKB01', x.says) from (values
  ('select public.set_aside_bank_line_v1(@, ''private'', '''', gen_random_uuid())', 'it is not set aside'),
  ('select public.reconcile_bank_line_out_v1(@, gen_random_uuid())', 'no payment made is reconciled with it'),
  ('select public.pay_bill_from_bank_line_v1(@, gen_random_uuid(), 1, gen_random_uuid())', 'it pays no bill'),
  ('select public.reopen_bank_line_v1(@, ''x'', gen_random_uuid())', 'the reopening refuses')) x(q, says);

-- ── undoing it ──
select is(pg_temp.unbook('biller', 'taken') ->> 'refused', '42501', 'undoing needs the right of the movement');
select is(pg_temp.unbook('payer', 'taken') - '{id,entry_id}'::text[], '{"entries": [], "left_cents": 80000, "status": "open", "replayed": false}'::jsonb, 'undone, the movement is open again');
select is(pg_temp.held(), 'bank 499350, expenses 1890, own_money:in -500000, own_money:out 0, revenue -1240', 'the reverse stands on the same day and account');
select is(pg_temp.figures(), '573240 584390 own 500000 0', 'and the movement counts again');
select is(pg_temp.own('payer', 'taken') ->> 'status', 'reconciled', 'booked again');

-- ── as last time ──
select is((select jsonb_build_array(x -> 'ended_as', x -> 'reason') from jsonb_array_elements(pg_temp.ask('reader', format('select public.bank_line_last_time_v1(%L)', pg_temp.v('st')))) x
            where x ->> 'line_id' = pg_temp.v('line_again')), '["own", "text"]'::jsonb, 'the next deposit of the owner is proposed as own money');
select is((select count(*)::int from public.bank_line_entries_of(pg_temp.v('line_again')::uuid)), 0, 'nothing is booked by reading');

-- ── a movement set aside as "Private" before ──
do $aside$ begin
  perform pg_temp.aside('priv', 'private'), pg_temp.aside('priv2', 'private'), pg_temp.aside('privout', 'private');
end $aside$;
select is(pg_temp.line('priv') ->> 'status', 'set_aside', 'a movement set aside as Private stays as it is');
select is(pg_temp.held(), 'bank 419350, expenses 1890, own_money:in -500000, own_money:out 80000, revenue -1240', 'and is not in the books');
select is(pg_temp.book('priv') ->> 'refused', 'DKB01', 'an income is not booked from it: it was decided');
select is(pg_temp.own('biller', 'priv', 'a loan of mine') ->> 'status', 'matched', 'one of them is given the new end');
select is(pg_temp.line('priv2') ->> 'status' || ' ' || (pg_temp.line('privout') ->> 'status'), 'set_aside set_aside', 'that one alone');
select is(pg_temp.held(), 'bank 449350, expenses 1890, own_money:in -530000, own_money:out 80000, revenue -1240', 'and its 300.00 stand in the books');
select is((select count(*) || ' ' || min(r.reason) from public.bank_line_reopenings r where r.line_id = pg_temp.v('line_priv')::uuid), '1 a loan of mine', 'the record of the old end stays, with why it was left');
select is(pg_temp.unbook('biller', 'priv') ->> 'status', 'open', 'undone, it is open: nobody set it aside again');
select is(pg_temp.line('priv') -> 'set_aside', 'null'::jsonb, 'and carries no old end');
select is(pg_temp.aside('priv', 'tax') ->> 'status', 'set_aside', 'set aside as something else');
select is(pg_temp.own('biller', 'priv') ->> 'refused', 'DKB01', 'it is no own money without being reopened');

-- ── a transfer between two own accounts of the same amount ──
select is(pg_temp.ask('owner', format('select public.pair_bank_lines_v1(%L, %L, gen_random_uuid())', pg_temp.v('line_moved'), pg_temp.v('line_arrived'))) ->> 'status', 'set_aside',
  '5,000.00 moved from one own account to the other');
select is(pg_temp.held(), 'bank 419350, expenses 1890, own_money:in -500000, own_money:out 80000, revenue -1240', 'do not touch the account of the owner, nor the bank: it holds both accounts');
select is(pg_temp.own('biller', 'arrived') ->> 'refused', 'DKB01', 'the side that arrived is no own money put in');
select is(pg_temp.own('payer', 'moved') ->> 'refused', 'DKB01', 'nor is the side that left taken out');
select is(pg_temp.figures(), '73240 4390 own 500000 80000', 'the figures leave out the transfer and own money, each once');
-- What is explained of both statements is what the bank holds in the books: the transfer nets, 325.00 are still set aside.
select is((select sum(l.amount_cents)::text from public.bank_statement_lines l where l.workspace_id = pg_temp.v('ws')::uuid
             and l.transaction_id in ('PUT', 'TAKEN', 'MOVED', 'ARRIVED', 'INTEREST', 'CHARGE')), '419350', 'the bank in the books ends where the statements end');

-- ── the statement again ──
select is(pg_temp.import('acc_a', 'a', pg_temp.v('lines_a')::jsonb) ->> 'repeated', 'true', 'the same file is known');
select is(pg_temp.import('acc_a', 'c', pg_temp.v('lines_a')::jsonb) - 'statement_id', '{"repeated": false, "created": 0, "known": 10, "review": 0}'::jsonb, 'another file with the same movements brings none');
select is(pg_temp.held(), 'bank 419350, expenses 1890, own_money:in -500000, own_money:out 80000, revenue -1240', 'and the books hold everything once');

-- ── a closed period ──
select is(pg_temp.ask('owner', format('select public.close_book_period_v1(%L, %L, %L)', pg_temp.v('ws'), pg_temp.v('day')::date - 45, pg_temp.v('day')::date - 35)) ->> 'refused', null, 'the month before is closed');
select is(pg_temp.own('biller', 'old') ->> 'refused', 'DKB08', 'own money of a closed period is refused');
select is((select count(*)::int from public.bank_line_entries where line_id = pg_temp.v('line_old')::uuid), 0, 'and nothing was written');
select is(pg_temp.ask('owner', format('select public.close_book_period_v1(%L, %L, %L)', pg_temp.v('ws'), pg_temp.v('day')::date, pg_temp.v('day')::date + 1)) ->> 'refused', null, 'the period of the entry is closed');
select is(pg_temp.unbook('biller', 'put') ->> 'refused', 'DKB06', 'an entry in it is not undone');

-- ── the account suggested for it ──
select ok(public.tax_reference_valid('account_map', '{"format":"coa","role":"own_money","account":"9","legal_forms":["ei"],"account_type":"liability"}'),
  'a suggested account may name the legal forms it is for and its type');
select ok(public.tax_reference_valid('account_map', '{"format":"coa","role":"bank","account":"9"}'), 'and need not');
select ok(not public.tax_reference_valid('account_map', '{"format":"coa","role":"own_money","account":"9","legal_forms":"ei"}'), 'the forms are a list');
select ok(not public.tax_reference_valid('account_map', '{"format":"coa","role":"own_money","account":"9","legal_forms":[1]}'), 'of codes');
select ok(not public.tax_reference_valid('account_map', '{"format":"coa","role":"own_money","account":"9","legal_forms":[""]}'), 'none of them empty');
select ok(not public.tax_reference_valid('account_map', '{"format":"coa","role":"own_money","account":"9","account_type":"debt"}'), 'the type is one of an account');
select is((select count(*)::int from public.tax_reference where domain = 'account_map' and value ->> 'role' like 'own_money%'
    and (confirmed or not value ? 'legal_forms' or not public.tax_reference_valid('account_map', value))), 0,
  'every suggestion for own money names its forms, and nobody confirmed it');
select is((select count(*)::int from public.book_mappings where role like 'own_money%' and workspace_id not in (select pg_temp.v('ws')::uuid)), 0,
  'and none of them became an account of a business by itself');

-- ── who may call it ──
select ok(not has_function_privilege('anon', 'public.book_bank_line_v1(uuid, uuid, uuid, text, uuid, bigint, boolean)', 'execute'), 'booking is not anon''s');
select ok(not has_function_privilege('anon', 'public.own_money_account_v1(uuid)', 'execute'), 'nor is the account''s name');

select * from finish();
rollback;
