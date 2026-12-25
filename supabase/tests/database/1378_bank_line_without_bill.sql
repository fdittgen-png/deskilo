-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- A cost or an income without a bill (book_bank_line_v1): a bank charge of 18.90 and interest of 12.40 are booked from the
-- movement and taken back by a second row; with a rate the tax is split; the fee a bank kept lets 245.00 pay invoices of
-- 250.00. The limit of the business for one person, the same request twice, rights, another business's category, every
-- function that writes on a movement on one that carries an entry, a movement to clarify, and what happened last time.
begin;
select plan(154);

create or replace function pg_temp.v(p_key text) returns text language sql as $v$ select current_setting('be.' || p_key) $v$;
create or replace function pg_temp.keep(p_key text, p_value text) returns void language sql as $k$ select set_config('be.' || p_key, p_value, false) $k$;
do $seed$
declare
  u uuid[] := array(select ('00000000-0000-4000-8000-0000137800a' || n)::uuid from generate_series(1, 7) n);
  ws uuid; other_ws uuid; r uuid; m_o uuid; st uuid; k record; d date;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select x, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'bank-entry-' || x || '@deskilo.test', '', now(), now(), now() from unnest(u) x;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Bank entries', 'CH', 'CHF', 'Europe/Zurich', u[1],
    '{"moneyTab": true, "invoicing": true, "bankImport": true, "customRoles": true, "standaloneInvoicing": true, "inputVat": true, "vatDeclarations": true, "vatManagement": true, "expenses": true, "purchases": true, "purchaseAnalytics": true}'::jsonb) returning id into ws;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Next door', 'CH', 'CHF', 'Europe/Zurich', u[7], '{"moneyTab": true, "bankImport": true}'::jsonb) returning id into other_ws;
  delete from public.validation_policies where workspace_id in (ws, other_ws);
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  select ws, u[n], n = 1, n = 1, 'active', '2026-01-01' from generate_series(1, 6) n;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at) values (other_ws, u[7], true, true, 'active', '2026-01-01');
  select id into m_o from public.members where workspace_id = ws and user_id = u[1];
  insert into public.sites (workspace_id, name, legal_id, country_code, is_default) values (ws, 'Main', 'CHE123456788', 'CH', true) returning id into r;
  perform pg_temp.keep('site', r::text);
  for k in select * from (values ('payer', 2, array['recordOutgoingPayments', 'approveExpenses']), ('biller', 3, array['issueInvoices']),
                                 ('reader', 4, array['viewFinances'])) x(key, n, rights) loop
    insert into public.workspace_roles (workspace_id, key, permissions) values (ws, k.key, k.rights) returning id into r;
    insert into public.workspace_role_members (workspace_id, role_id, member_id) select ws, r, id from public.members where workspace_id = ws and user_id = u[k.n];
    perform pg_temp.keep(k.key, u[k.n]::text);
  end loop;
  insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', ws, 'purchase.single_approval_below_units', '110');
  insert into public.vat_rates (workspace_id, label, percent, category, is_default) values (ws, 'Entry', 8.1, 'S', false) returning id into r;
  perform pg_temp.keep('rate', r::text);
  d := public.workspace_today(ws) - 40;
  for k in select * from (values ('A', 16000, 5), ('B', 8000, 6), ('C', 1000, 1), ('D', 10000, 5), ('E', 25000, 6)) x(number, cents, n) loop
    select id into r from public.members where workspace_id = ws and user_id = u[k.n];
    insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name,
                                 issuer_name, signature, period, kind, source, service_date, due_on)
    values (ws, r, m_o, k.number, k.number, '[]'::jsonb, k.cents, 'CHF', 'Customer ' || k.n, 'Bank entries', 'Owner', 'sig', null, 'full', 'standalone', d, d + 30)
    returning id into r;
    perform pg_temp.keep('inv_' || k.number, r::text);
  end loop;
  insert into public.bank_accounts (workspace_id, name, iban, currency) values (ws, 'Main', 'CH9300762011623852957', 'CHF') returning id into r;
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (ws, 'camt053', 'CH9300762011623852957', 'CHF', repeat('e', 64), d - 30, d + 30) returning id into st;
  for k in select * from (values
    (1, 'charge', -1890),
    (2, 'vat', -10810),
    (3, 'interest', 1240),
    (4, 'fee', 24500),
    (5, 'fee2', 24500),
    (6, 'big', -9000),
    (7, 'again', -500),
    (8, 'clar', -700),
    (9, 'clar2', 30000),
    (10, 'whole', 10000),
    (11, 'mixed', -5000),
    (12, 'back', 700),
    (13, 'iban', -1890),
    (14, 'text', -1300),
    (15, 'none', -4444),
    (16, 'returned', 700),
    (17, 'own', -600),
    (18, 'review', -300),
    (19, 'above', -18000)) x(n, key, cents) loop
    insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date, amount_cents, currency,
                                             transaction_id, reference, line_hash, bank_account_id, counterparty_iban, remittance, state, resembles_line_id)
    values (st, ws, 'CH9300762011623852957', k.n, d, case when k.key in ('iban', 'text') then d + 20 else d end, k.cents, 'CHF', 'BE' || k.n, '',
            lpad(k.n::text, 64, '7'), r, case when k.key in ('charge', 'iban') then 'CH5604835012345678009' else '' end,
            case k.key when 'vat' then 'Card terminal 09/2026 no 4711' when 'text' then 'CARD terminal 10.2026, no 4720' when 'iban' then 'Other words' else '' end,
            case when k.key = 'review' then 'review' else 'open' end, case when k.key = 'review' then pg_temp.v('line_charge')::uuid end)
    returning id into m_o;
    perform pg_temp.keep('line_' || k.key, m_o::text);
  end loop;
  perform pg_temp.keep('ws', ws::text); perform pg_temp.keep('st', st::text); perform pg_temp.keep('day', d::text);
  perform pg_temp.keep('owner', u[1]::text); perform pg_temp.keep('stranger', u[7]::text);
  perform pg_temp.keep('m5', (select id::text from public.members where workspace_id = ws and user_id = u[5]));
  perform pg_temp.keep('cat', coalesce((select id::text from public.expense_categories where workspace_id = ws and code = 'bank_charges'), gen_random_uuid()::text));
  perform pg_temp.keep('cat_supplies', (select id::text from public.expense_categories where workspace_id = ws and code = 'supplies'));
  perform pg_temp.keep('cat_other', (select id::text from public.expense_categories where workspace_id = other_ws and code = 'other'));
end
$seed$;

-- The jsonb answer of p_sql as p_who, or {"refused": sqlstate}.
create or replace function pg_temp.ask(p_who text, p_sql text) returns jsonb language plpgsql as $j$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.v(p_who), 'role', 'authenticated')::text, true);
  execute p_sql into v;
  return v;
exception when others then
  declare d text;
  begin
    get stacked diagnostics d = pg_exception_detail;
    return jsonb_build_object('refused', sqlstate, 'message', sqlerrm, 'detail', d);
  end;
end
$j$;
-- Books p_line as p_who.
create or replace function pg_temp.book(p_who text, p_line text, p_cat text default null, p_rate text default null, p_fee bigint default null,
  p_request uuid default gen_random_uuid()) returns jsonb language sql as $b$
  select pg_temp.ask(p_who, format('select public.book_bank_line_v1(%L, %L, %L, %L, %L, %L)', pg_temp.v('line_' || p_line),
    case when p_cat is not null then pg_temp.v(p_cat) end, case when p_rate is not null then pg_temp.v(p_rate) end, 'note', p_request, p_fee))
$b$;
-- Takes the entry of p_line back as p_who.
create or replace function pg_temp.unbook(p_who text, p_line text, p_reason text default 'wrong') returns jsonb language sql as $b$
  select pg_temp.ask(p_who, format('select public.unbook_bank_line_v1(%L, %L, gen_random_uuid())', pg_temp.v('line_' || p_line), p_reason))
$b$;
-- The code p_sql refuses with, its line and its other names filled in.
create or replace function pg_temp.code(p_who text, p_line text, p_sql text) returns text language sql as $c$
  select pg_temp.ask(p_who, replace(p_sql, '@', quote_literal(pg_temp.v('line_' || p_line)))) ->> 'refused'
$c$;
-- The movement p_line as the owner reads it.
create or replace function pg_temp.line(p_line text) returns jsonb language sql as $t$
  select x from jsonb_array_elements(pg_temp.ask('owner', format('select public.bank_statement_lines_v1(%L)', pg_temp.v('st')))) x
   where x ->> 'id' = pg_temp.v('line_' || p_line)
$t$;
-- Parts of the invoices named, each with what is due now, as the customers' payment.
create or replace function pg_temp.give(p_line text, p_numbers text) returns jsonb language sql as $g$
  select pg_temp.ask('biller', format('select public.allocate_bank_line_v1(%L, %L, %L, gen_random_uuid())', pg_temp.v('line_' || p_line),
    (select jsonb_agg(jsonb_build_object('invoice_id', pg_temp.v('inv_' || n), 'due_cents', public.invoice_still_due_cents(pg_temp.v('inv_' || n)::uuid),
       'amount_cents', public.invoice_still_due_cents(pg_temp.v('inv_' || n)::uuid))) from regexp_split_to_table(p_numbers, ',') n), 'ok'))
$g$;

-- ── a cost ──
select is((select count(*)::int from public.expense_categories where code = 'bank_charges' and workspace_id = pg_temp.v('ws')::uuid), 1, 'a business has the category of bank charges');
select is(pg_temp.book('biller', 'charge', 'cat') ->> 'refused', '42501', 'who only bills does not book money out');
select is(pg_temp.book('reader', 'charge', 'cat') ->> 'refused', '42501', 'who only reads books nothing');
select is(pg_temp.book('stranger', 'charge', 'cat') ->> 'refused', '42501', 'another business does not see the movement');
select is(pg_temp.ask('payer', 'select public.book_bank_line_v1(gen_random_uuid(), null, null, null, gen_random_uuid())') ->> 'refused', '42501', 'an unknown movement answers the same');
select is(pg_temp.book('payer', 'charge', 'cat_other') ->> 'refused', 'DKX01', 'the category of another business is unknown');
select is(pg_temp.book('payer', 'charge') ->> 'refused', 'DKX01', 'a cost names its category');
select is(pg_temp.book('payer', 'review', 'cat') ->> 'refused', 'DKB02', 'a movement to review books nothing');
select is(pg_temp.book('payer', 'charge', 'cat', null, 100) ->> 'refused', 'DKB02', 'money out carries no fee');
select is((select count(*)::int from public.bank_line_entries), 0, 'nothing was written');
select is(pg_temp.book('payer', 'charge', 'cat', null, null, '00000000-0000-4000-8000-000013780001') - '{id,entry_id,entries}'::text[],
  '{"left_cents": 0, "status": "reconciled", "replayed": false}'::jsonb, '18.90 are booked at once');
select is(pg_temp.book('payer', 'charge', 'cat', null, null, '00000000-0000-4000-8000-000013780001') ->> 'replayed', 'true', 'the same request again answers the same');
select is(pg_temp.book('payer', 'again', 'cat', null, null, '00000000-0000-4000-8000-000013780001') ->> 'refused', 'DKG30', 'its id for another movement is refused');
select is((select count(*)::int from public.bank_line_entries), 1, 'one entry stands');
select is(pg_temp.book('payer', 'charge', 'cat') ->> 'refused', 'DKB01', 'nothing is left to book');
select is((pg_temp.line('charge') #> '{entries,0}') - '{id,category_id,by}'::text[],
  jsonb_build_object('kind', 'cost', 'category_code', 'bank_charges', 'category', 'bank_charges', 'amount_cents', 1890, 'vat_percent', null,
    'tax_cents', 0, 'deductible_cents', 0, 'day', pg_temp.v('day'), 'note', 'note'), 'the movement says what was booked');

-- ── every function that writes on a movement, on one that is booked as a cost ──
select is(pg_temp.code('payer', 'charge', x.q), x.code, x.says) from (values
  ('select public.set_aside_bank_line_v1(@, ''private'', '''', gen_random_uuid())', 'DKB01', 'set aside refuses'),
  ('select public.reopen_bank_line_v1(@, ''x'', gen_random_uuid())', 'DKB01', 'the reopening refuses'),
  ('select public.unreconcile_bank_line_out_v1(@, ''x'', gen_random_uuid())', 'DKB01', 'the undoing of the last release refuses'),
  ('select public.reverse_bank_line_bill_payment_v1(@, ''x'', gen_random_uuid())', 'DKB01', 'undoing the payment of a bill refuses'),
  ('select public.reconcile_bank_line_out_v1(@, gen_random_uuid())', 'DKB01', 'a payment made is not reconciled with it'),
  ('select public.pay_bill_from_bank_line_v1(@, gen_random_uuid(), 1, gen_random_uuid())', 'DKB01', 'it pays no bill'),
  ('select public.reconcile_bank_line_refund_v1(@, gen_random_uuid(), gen_random_uuid())', 'DKB01', 'it pays back no credit note')) x(q, code, says);
select is(pg_temp.unbook('payer', 'charge', '') ->> 'refused', 'DKB02', 'undoing states a reason');
select is(pg_temp.unbook('biller', 'charge') ->> 'refused', '42501', 'undoing money out needs its right');
select is(pg_temp.unbook('payer', 'charge') - '{id,entry_id}'::text[], '{"entries": [], "left_cents": 1890, "status": "open", "replayed": false}'::jsonb, 'undone, the movement is open again');
select is(pg_temp.unbook('payer', 'charge') ->> 'refused', 'DKB01', 'an entry is undone once');
select is((select count(*)::int from public.bank_line_entries where line_id = pg_temp.v('line_charge')::uuid), 2, 'both rows stand');
select is(pg_temp.book('payer', 'back', 'cat') ->> 'refused', '42501', 'who pays does not book money in');

-- ── with a rate, and the limit ──
select is((pg_temp.book('payer', 'vat', 'cat', 'rate') #> '{entries,0}') - '{id,category_id,category_code,category,by,day,note,kind}'::text[],
  '{"amount_cents": 10810, "vat_percent": 8.1, "tax_cents": 810, "deductible_cents": 810}'::jsonb, '108.10 at 8.1 % hold 8.10 of tax');
select is(pg_temp.unbook('payer', 'vat') ->> 'status', 'open', 'undone');
update public.setting_values set value = '50' where workspace_id = pg_temp.v('ws')::uuid and key = 'purchase.single_approval_below_units';
select is(r ->> 'refused', 'DKX11', 'a cost above what one person may approve is refused') from pg_temp.book('payer', 'big', 'cat') r;
select ok(jsonb_array_length((pg_temp.book('payer', 'big', 'cat') ->> 'detail')::jsonb -> 'who') > 0, 'the refusal names who may');
select is((select count(*)::int from public.bank_line_entries where line_id = pg_temp.v('line_big')::uuid), 0, 'nothing was written');
update public.setting_values set value = '110' where workspace_id = pg_temp.v('ws')::uuid and key = 'purchase.single_approval_below_units';

-- Every cost follows the limit of the business, its default of 0 included: the charge of a bank and the fee it kept too.
-- Stores the limit of the business, null: nothing is stored, here or for the installation.
create or replace function pg_temp.set_limit(p_units text) returns void language sql as $s$
  delete from public.setting_values where key = 'purchase.single_approval_below_units';
  insert into public.setting_values (scope, workspace_id, key, value)
  select 'workspace', pg_temp.v('ws')::uuid, 'purchase.single_approval_below_units', p_units::jsonb where p_units is not null;
$s$;
-- What a refusal for the second person says: its code, that it names somebody, and that its sentence names the settings.
create or replace function pg_temp.second(p_answer jsonb) returns text language sql as $s$
  select concat_ws(' ', p_answer ->> 'refused', jsonb_array_length((p_answer ->> 'detail')::jsonb -> 'who') > 0,
                   p_answer ->> 'message' ~ 'another person must approve this cost.*limit in the settings')
$s$;
do $limit$ begin perform pg_temp.set_limit(null); end $limit$;
select is(pg_temp.second(pg_temp.book('payer', 'charge', 'cat')), 'DKX11 t t', 'nothing stored: a bank charge of 18.90 asks for a second person');
select is(pg_temp.second(pg_temp.book('payer', 'charge', 'cat_supplies')), 'DKX11 t t', 'nothing stored: so do office supplies');
select is(pg_temp.second(pg_temp.book('biller', 'fee2', 'cat', null, 500)), 'DKX11 t t', 'nothing stored: so does the fee the bank kept');
select is((select count(*)::int from public.bank_line_entries_of(pg_temp.v('line_charge')::uuid)) + (select count(*)::int from public.bank_line_entries_of(pg_temp.v('line_fee2')::uuid)), 0, 'nothing was written');
do $alone$ begin
  update public.workspace_roles set permissions = array['recordOutgoingPayments'] where workspace_id = pg_temp.v('ws')::uuid and key = 'payer';
end $alone$;
select is(pg_temp.book('owner', 'charge', 'cat') ->> 'status', 'reconciled', 'where nobody else may approve, one person books it');
select is(pg_temp.unbook('owner', 'charge') ->> 'status', 'open', 'undone');
do $alone$ begin
  update public.workspace_roles set permissions = array['recordOutgoingPayments', 'approveExpenses'] where workspace_id = pg_temp.v('ws')::uuid and key = 'payer';
  perform pg_temp.set_limit('100');
end $alone$;
select is(pg_temp.book('payer', 'charge', 'cat') ->> 'status', 'reconciled', 'a limit of 100 stored: 18.90 are booked');
select is(pg_temp.unbook('payer', 'charge') ->> 'status', 'open', 'undone');
select is(pg_temp.second(pg_temp.book('payer', 'above', 'cat')), 'DKX11 t t', 'a limit of 100 stored: a bank charge of 180.00 is refused');
select is(pg_temp.book('biller', 'fee2', 'cat', null, 500) ->> 'left_cents', '25000', 'a limit of 100 stored: the fee of 5.00 is booked');
select is(pg_temp.second(pg_temp.book('biller', 'fee2', 'cat', null, 9500)), 'DKX11 t t', 'the costs of one movement count together: 95.00 more reach the limit');
select is(pg_temp.unbook('biller', 'fee2') ->> 'left_cents', '24500', 'undone');
do $limit$ begin perform pg_temp.set_limit('110'); end $limit$;

-- ── income ──
select is(r ->> 'refused', 'DKB02', 'an income with a rate is refused') from pg_temp.book('biller', 'interest', null, 'rate') r;
select matches(pg_temp.book('biller', 'interest', null, 'rate') ->> 'message', 'needs an invoice', 'the sentence names the invoice');
-- A session plans a statement once and keeps the plan. Without the plans of the costs above this income is the first
-- thing the session books, as on a new connection.
discard plans;
select is(pg_temp.book('biller', 'interest') ->> 'status', 'matched', 'interest is booked as income');
select is(pg_temp.line('interest') #>> '{entries,0,kind}', 'income', 'the movement says so');
select is(pg_temp.code('biller', 'interest', x.q), 'DKB01', x.says) from (values
  (format('select public.match_bank_line_v1(@, %L, ''exact'')', pg_temp.v('inv_C')), 'the match of the last release refuses'),
  (format('select public.take_bank_line_payment_v1(@, %L, gen_random_uuid())', pg_temp.v('m5')), 'nobody''s payment is recorded from it'),
  ('select public.attach_bank_line_payment_v1(@, gen_random_uuid(), gen_random_uuid())', 'no declared payment is attached'),
  ('select public.link_bank_line_payout_v1(@, gen_random_uuid(), gen_random_uuid())', 'it is no payout''s arrival'),
  ('select public.unmatch_bank_line_in_v1(@, ''x'', gen_random_uuid())', 'the undoing of the last release refuses'),
  (format('select public.unallocate_bank_line_v1(@, %L, ''x'', gen_random_uuid())', pg_temp.v('inv_C')), 'no part is undone'),
  ('select public.set_aside_bank_line_v1(@, ''private'', '''', gen_random_uuid())', 'set aside refuses')) x(q, says);
select is(pg_temp.give('interest', 'C') ->> 'refused', 'DKB01', 'it is given to no invoice');
select is(pg_temp.code('owner', 'interest', 'select public.match_bank_line_supplier_credit_v1(@, gen_random_uuid(), gen_random_uuid())'), 'DKB01', 'it is no refund of a supplier');
select is(pg_temp.code('owner', 'back', format('select public.pair_bank_lines_v1(@, %L, gen_random_uuid())', pg_temp.v('line_interest'))) is not null, true, 'it is not paired');
select is(pg_temp.book('payer', 'clar', 'cat') ->> 'status', 'reconciled', 'a cost of 7.00');
select is(pg_temp.code('owner', 'clar', format('select public.return_bank_line_out_v1(@, %L, ''x'', gen_random_uuid())', pg_temp.v('line_returned'))), 'DKB01', 'a booked cost did not come back');
select is(pg_temp.unbook('payer', 'clar') ->> 'status', 'open', 'undone');
select is(pg_temp.unbook('biller', 'interest') ->> 'status', 'open', 'the income is undone');

-- ── the fee the bank kept ──
select is(pg_temp.book('biller', 'fee', 'cat', null, 24501) ->> 'refused', 'DKB02', 'a fee is at most what arrived');
select is(pg_temp.book('biller', 'fee', 'cat', null, 0) ->> 'refused', 'DKB02', 'a fee of nothing is none');
select is(pg_temp.book('biller', 'fee', 'cat', null, 500) - '{id,entry_id,entries}'::text[], '{"left_cents": 25000, "status": "open", "replayed": false}'::jsonb, 'with a fee of 5.00 the 245.00 can pay 250.00');
select is(pg_temp.give('fee', 'A,B,C') ->> 'status', 'matched', 'invoices of three, 250.00 together, are paid');
select is(pg_temp.unbook('biller', 'fee') ->> 'refused', 'DKB04', 'the payments need the fee');
select is(pg_temp.line('fee') #>> '{entries,0,kind}', 'fee', 'the fee stands beside them');
select is(pg_temp.ask('biller', format('select public.unallocate_bank_line_v1(%L, %L, ''x'', gen_random_uuid())', pg_temp.v('line_fee'), pg_temp.v('inv_C'))) ->> 'left_on_line_cents', '1000', 'the part undone is free on the movement');
select is(pg_temp.unbook('biller', 'fee') ->> 'left_cents', '500', 'then the fee can be undone');
select is(pg_temp.book('biller', 'fee2', 'cat', null, 500) ->> 'left_cents', '25000', 'the same for one customer');
select is(pg_temp.give('fee2', 'E') ->> 'status', 'matched', 'one invoice of 250.00 is paid by 245.00 and the fee');
select is((select le.amount_cents from public.ledger_entries le join public.bank_statement_lines l on l.payment_ledger_id = le.id where l.id = pg_temp.v('line_fee2')::uuid), 25000, 'the customer paid 250.00');
select is(pg_temp.give('whole', 'D') ->> 'status', 'matched', 'a movement without an entry is recorded whole as ever');

-- ── to clarify ──
select is(pg_temp.ask('biller', format('select public.set_aside_bank_line_v1(%L, ''to_clarify'', ''ask Ada'', gen_random_uuid())', pg_temp.v('line_clar2'))) ->> 'status', 'open', 'a movement to clarify stays open');
select is(pg_temp.line('clar2') #>> '{to_clarify,note}', 'ask Ada', 'it says why');
select is((select (x ->> 'open')::int from jsonb_array_elements(pg_temp.ask('owner', format('select public.bank_statements_v1(%L)', pg_temp.v('ws')))) x),
  (select count(*)::int from public.bank_statement_lines l where public.bank_line_status(l) in ('open', 'review') or (l.payment_ledger_id is not null and public.bank_line_left_cents(l) > 0)), 'it counts as to do');
select is(pg_temp.ask('biller', format('select public.reopen_bank_line_v1(%L, ''clear'', gen_random_uuid())', pg_temp.v('line_clar2'))) ->> 'status', 'open', 'the note is taken away');
select is(pg_temp.line('clar2') -> 'to_clarify', 'null'::jsonb, 'and gone');
select is(pg_temp.ask('biller', format('select public.set_aside_bank_line_v1(%L, ''to_clarify'', ''again'', gen_random_uuid())', pg_temp.v('line_clar2'))) ->> 'status', 'open', 'marked again');
select is(pg_temp.book('biller', 'clar2') ->> 'status', 'matched', 'every end still works on it');
select is(pg_temp.line('clar2') -> 'to_clarify', 'null'::jsonb, 'then it waits for nothing');
select is((select count(*)::int from public.bank_line_closures where line_id = pg_temp.v('line_clar2')::uuid), 2, 'the notes stay as history');

-- ── as last time ──
select is(pg_temp.book('payer', 'charge', 'cat') ->> 'status', 'reconciled', 'the charge is booked again');
select is(pg_temp.book('payer', 'vat', 'cat') ->> 'status', 'reconciled', 'and the terminal');
create or replace function pg_temp.last(p_line text) returns jsonb language sql as $l$
  select x from jsonb_array_elements(pg_temp.ask('reader', format('select public.bank_line_last_time_v1(%L)', pg_temp.v('st')))) x where x ->> 'line_id' = pg_temp.v('line_' || p_line)
$l$;
select is((select jsonb_build_array(x -> 'ended_as', x -> 'category_code', x -> 'reason', x -> 'day') from pg_temp.last('iban') x),
  jsonb_build_array('cost', 'bank_charges', 'iban', pg_temp.v('day')), 'the same account proposes bank charges');
select is((select jsonb_build_array(x -> 'ended_as', x -> 'reason') from pg_temp.last('text') x), '["cost", "text"]'::jsonb, 'the same text without its digits too');
select is(pg_temp.last('none'), null, 'a movement like no other proposes nothing');
select is(pg_temp.ask('stranger', format('select public.bank_line_last_time_v1(%L)', pg_temp.v('st'))) ->> 'refused', '42501', 'another business reads nothing');
select is((select count(*)::int from public.bank_line_entries_of(pg_temp.v('line_iban')::uuid)), 0, 'nothing is booked by reading');

-- ── the books and the return ──
-- What the entries of a kind come to in the postings of the day: "role debit/credit" per line, the undoings included.
create or replace function pg_temp.posted(p_kind text) returns text language sql as $p$
  select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.v('owner'), 'role', 'authenticated')::text, true);
  select coalesce(string_agg(x.role || ' ' || x.d || '/' || x.c, ', ' order by x.role), 'nothing') from (
    select split_part(l ->> 'role', ':', 1) as role, sum((l ->> 'debit_cents')::bigint) as d, sum((l ->> 'credit_cents')::bigint) as c
      from jsonb_array_elements(coalesce(public.compute_postings(pg_temp.v('ws')::uuid, pg_temp.v('site')::uuid, pg_temp.v('day')::date, pg_temp.v('day')::date) -> 'postings',
             public.compute_postings(pg_temp.v('ws')::uuid, pg_temp.v('site')::uuid, pg_temp.v('day')::date, pg_temp.v('day')::date))) p, jsonb_array_elements(p -> 'lines') l
     where p ->> 'kind' = p_kind group by 1) x
$p$;
select is(pg_temp.unbook('payer', 'charge') ->> 'status', 'open', 'the books start clean');
select is(pg_temp.unbook('payer', 'vat') ->> 'status', 'open', 'of what stood before');
create or replace function pg_temp.map(p_role text, p_type text) returns void language sql as $m$
  with a as (insert into public.book_accounts (workspace_id, issuer_site_id, code, name, account_type)
    values (pg_temp.v('ws')::uuid, pg_temp.v('site')::uuid, 'T' || upper(left(md5(p_role), 5)), p_role, p_type) returning id)
  insert into public.book_mappings (workspace_id, issuer_site_id, role, account_id, effective_from)
  select pg_temp.v('ws')::uuid, pg_temp.v('site')::uuid, p_role, a.id, '2020-01-01' from a
$m$;
do $map$ begin
  perform pg_temp.map('bank', 'asset'), pg_temp.map('expenses', 'expense'), pg_temp.map('vat_input', 'asset'), pg_temp.map('revenue', 'income');
end $map$;
delete from public.bank_line_entries where undoes_entry_id is not null and workspace_id = pg_temp.v('ws')::uuid;
delete from public.bank_line_entries where workspace_id = pg_temp.v('ws')::uuid;
select is(pg_temp.posted('bank_cost'), 'nothing', 'nothing is posted');
select is(pg_temp.book('payer', 'charge', 'cat') ->> 'status', 'reconciled', '18.90 booked');
select is(pg_temp.posted('bank_cost'), 'bank 0/1890, expenses 1890/0', '18.90 are in the postings of their day');
select is(pg_temp.unbook('payer', 'charge') ->> 'status', 'open', 'undone');
select is(pg_temp.posted('bank_cost'), 'bank 1890/1890, expenses 1890/1890', 'the undoing posts the reverse on the same day');
select is((select count(distinct p ->> 'document_number') || ' for ' || count(*) from jsonb_array_elements(public.compute_postings(pg_temp.v('ws')::uuid, pg_temp.v('site')::uuid, pg_temp.v('day')::date, pg_temp.v('day')::date) -> 'postings') p
            where p ->> 'kind' = 'bank_cost' and p ->> 'document_number' <> ''), '1 for 2', 'both carry one number, for the bank gave none');
select is(pg_temp.book('payer', 'vat', 'cat', 'rate') ->> 'status', 'reconciled', '108.10 with their tax');
select is(pg_temp.posted('bank_cost'), 'bank 1890/12700, expenses 11890/1890, vat_input 810/0', 'the tax is apart from the cost');
select is((select row(count(*), sum(gross_cents), sum(net_cents))::text from public.vat_input_amounts(pg_temp.v('ws')::uuid, pg_temp.v('day')::date, pg_temp.v('day')::date)), '(1,10810,10000)', 'the return counts the tax');
select is(pg_temp.unbook('payer', 'vat') ->> 'status', 'open', 'undone');
select is((select row(sum(gross_cents), sum(net_cents))::text from public.vat_input_amounts(pg_temp.v('ws')::uuid, pg_temp.v('day')::date, pg_temp.v('day')::date)), '(0,0)', 'the return counts nothing');
select is(pg_temp.book('biller', 'interest') ->> 'status', 'matched', 'interest booked');
select is(pg_temp.posted('bank_income'), 'bank 1240/0, revenue 0/1240', 'interest is an income of its day');
do $map$ begin
  perform pg_temp.map('fees:bank', 'expense'), pg_temp.map('other_income', 'income');
end $map$;
select is(pg_temp.posted('bank_income'), 'bank 1240/0, other_income 0/1240', 'other income has its own account where the book maps it');
select is(pg_temp.posted('bank_cost'), 'bank 12700/12700, fees 11890/11890, vat_input 810/810', 'and so have bank charges');

-- ── an entry taken back after its period was filed ──
select is(pg_temp.book('payer', 'vat', 'cat', 'rate') ->> 'status', 'reconciled', 'the cost with tax again');
create or replace function pg_temp.next_return() returns text language sql as $r$
  select coalesce(string_agg(x.correction || ' ' || x.g || '/' || x.n, ', '), 'nothing') from (
    select correction, sum(gross_cents) as g, sum(net_cents) as n
      from public.vat_return_lines(pg_temp.v('ws')::uuid, pg_temp.v('day')::date + 1, pg_temp.v('day')::date + 30) where direction = 'input' group by 1) x
$r$;
do $filed$
declare d uuid;
begin
  set local session_replication_role = replica;
  insert into public.vat_declarations (workspace_id, company_id, period_start, period_end, status, lines, total_net_cents, total_vat_cents, currency, invoice_count, submitted_at)
  select pg_temp.v('ws')::uuid, s.company_id, pg_temp.v('day')::date - 5, pg_temp.v('day')::date, 'filed', '[]', 0, 0, 'CHF', 0, now() from public.sites s where s.id = pg_temp.v('site')::uuid returning id into d;
  insert into public.vat_return_entries (workspace_id, company_id, declaration_id, direction, invoice_id, tax_point, percent, category, gross_cents, net_cents)
  select pg_temp.v('ws')::uuid, (select company_id from public.vat_declarations where id = d), d, 'input', a.expense_id, a.tax_point, a.percent, a.category, sum(a.gross_cents), sum(a.net_cents)
    from public.vat_input_amounts(pg_temp.v('ws')::uuid, pg_temp.v('day')::date - 5, pg_temp.v('day')::date) a group by a.expense_id, a.tax_point, a.percent, a.category;
  set local session_replication_role = origin;
end
$filed$;
select is(pg_temp.next_return(), 'nothing', 'a filed period asks for no correction');
select is(pg_temp.unbook('payer', 'vat') ->> 'status', 'open', 'undone after the filing');
select is(pg_temp.next_return(), 'true -10810/-10000', 'the next return corrects the filed one');

-- ── the cost figures ──
-- The operating costs of the months from the day on, as the cost figure says them and as the allocation says them.
create or replace function pg_temp.costs() returns text language sql as $c$
  select (pg_temp.ask('owner', format('select public.kpi_costs_summary(%L, %L, %L)', pg_temp.v('ws'), m.a, m.b)) ->> 'operating_costs_minor') || ' '
         || (pg_temp.ask('owner', format('select public.kpi_cost_allocation(%L, %L, %L)', pg_temp.v('ws'), m.a, m.b)) ->> 'operating_costs_minor')
    from (select to_char(pg_temp.v('day')::date, 'YYYY-MM') as a, to_char(public.workspace_today(pg_temp.v('ws')::uuid), 'YYYY-MM') as b) m
$c$;
-- The shares of the site as the allocation lists them.
create or replace function pg_temp.site_lines() returns jsonb language sql as $l$
  select pg_temp.ask('owner', format('select public.kpi_cost_allocation_lines(%L, %L, %L, %L, %L)', pg_temp.v('ws'), to_char(pg_temp.v('day')::date, 'YYYY-MM'),
    to_char(public.workspace_today(pg_temp.v('ws')::uuid), 'YYYY-MM'), 'desk', pg_temp.v('desk')))
$l$;
do $desk$ declare lv uuid; o uuid; k uuid; begin
  insert into public.levels (workspace_id, name) values (pg_temp.v('ws')::uuid, 'Ground') returning id into lv;
  insert into public.offices (workspace_id, level_id, name, x, y, w, h) values (pg_temp.v('ws')::uuid, lv, 'Room', 0, 0, 9, 9) returning id into o;
  insert into public.desks (workspace_id, office_id, x, y, w, h) values (pg_temp.v('ws')::uuid, o, 1, 1, 1, 1) returning id into k;
  perform pg_temp.keep('desk', k::text);
end $desk$;
select is(pg_temp.costs(), '0 0', 'entries taken back and an income are no cost');
select is(pg_temp.book('payer', 'charge', 'cat') ->> 'status', 'reconciled', '18.90 booked');
select is(pg_temp.costs(), '1890 1890', '18.90 are in the cost figure of their month, and in the allocation');
select is(pg_temp.book('payer', 'vat', 'cat', 'rate') ->> 'status', 'reconciled', '108.10 with 8.10 of tax');
select is(pg_temp.costs(), '11890 11890', 'the tax that comes back is no cost');
update public.bank_line_entries set deductible_cents = 300 where line_id = pg_temp.v('line_vat')::uuid;
select is(pg_temp.costs(), '12400 12400', 'the tax that does not come back is one');
select isnt(pg_temp.ask('owner', format('select public.save_cost_allocation_rule_v1(%L, null, 0, %L, gen_random_uuid())', pg_temp.v('ws'),
  jsonb_build_object('category', 'bank_charges', 'effective_from', '2020-01-01', 'basis', 'All to one desk',
    'weights', jsonb_build_array(jsonb_build_object('resource_kind', 'desk', 'resource_id', pg_temp.v('desk'), 'weight', 1))))) ->> 'rule_id', null, 'bank charges go to one desk');
select is((select sum((x ->> 'share_minor')::int)::text || ' in ' || count(*) from jsonb_array_elements(pg_temp.site_lines() -> 'lines') x), '12400 in 2', 'the desk names both entries');
select is((select count(*)::int from jsonb_array_elements(pg_temp.site_lines() -> 'lines') x
            where x ->> 'purchase_line_id' <> '' and x ->> 'purchase_id' <> '' and x ->> 'line_no' = '1' and x ->> 'description' = 'note'
              and x ->> 'bank_line_id' in (pg_temp.v('line_charge'), pg_temp.v('line_vat'))), 2, 'each names its movement, in the fields the apps read');
select is(pg_temp.unbook('payer', 'charge') ->> 'status', 'open', 'one is taken back');
select is(pg_temp.costs(), '10510 10510', 'and counts to zero');

-- ── a second own account, a movement to review, and a payment the customer declared ──
-- They stand on a statement of their own, after every figure above.
do $more$
declare ws uuid := pg_temp.v('ws')::uuid; a uuid; b uuid; st uuid; r uuid; k record; d date := pg_temp.v('day')::date;
begin
  select id into a from public.bank_accounts where workspace_id = ws;
  insert into public.bank_accounts (workspace_id, name, iban, currency) values (ws, 'Savings', 'CH5604835012345678009', 'CHF') returning id into b;
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (ws, 'camt053', 'CH9300762011623852957', 'CHF', repeat('f', 64), d - 30, d + 30) returning id into st;
  for k in select * from (values (1, 'moved', -4100, a), (2, 'arrived', 4100, b), (3, 'resembles', -350, a), (4, 'declared', 10000, a), (5, 'alone', 10000, a))
      x(n, key, cents, account) loop
    insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date, amount_cents, currency,
                                             transaction_id, reference, line_hash, bank_account_id, state, resembles_line_id)
    values (st, ws, 'CH9300762011623852957', k.n, d, d, k.cents, 'CHF', 'BF' || k.n, '', lpad(k.n::text, 64, '6'), k.account,
            case when k.key = 'resembles' then 'review' else 'open' end, case when k.key = 'resembles' then pg_temp.v('line_charge')::uuid end)
    returning id into r;
    perform pg_temp.keep('line_' || k.key, r::text);
  end loop;
  for k in select * from (values ('F', 500, 6), ('G', 4000, 5)) x(number, cents, n) loop
    insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name,
                                 issuer_name, signature, period, kind, source, service_date, due_on)
    select ws, m.id, (select id from public.members where workspace_id = ws and is_owner), k.number, k.number, '[]'::jsonb, k.cents, 'CHF', 'Customer ' || k.n,
           'Bank entries', 'Owner', 'sig', null, 'full', 'standalone', d, d + 30
      from public.members m where m.workspace_id = ws and m.user_id = ('00000000-0000-4000-8000-0000137800a' || k.n)::uuid
    returning id into r;
    perform pg_temp.keep('inv_' || k.number, r::text);
  end loop;
  -- What the acceptance of a declared payment leaves: a confirmed event and the customer's credit.
  foreach k.number in array array['declared', 'alone'] loop
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status, decided_at)
    values (ws, 'payment', 'created', pg_temp.v('m5')::uuid, pg_temp.v('m5')::uuid, '{"amount_cents": 10000}', 'confirmed', now()) returning id into r;
    insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, allocation_mode, event_id)
    values (ws, pg_temp.v('m5')::uuid, 'credit', 'payment', 10000, 'declared', to_char(d, 'YYYY-MM'), d, 'explicit', r) returning id into r;
    perform pg_temp.keep('credit_' || k.number, r::text);
  end loop;
end
$more$;
-- Attaches the movement p_line to the payment its customer declared.
create or replace function pg_temp.attach(p_line text) returns jsonb language sql as $a$
  select pg_temp.ask('biller', format('select public.attach_bank_line_payment_v1(%L, %L, gen_random_uuid())', pg_temp.v('line_' || p_line), pg_temp.v('credit_' || p_line)))
$a$;
-- Detaches it again, the way every app undoes a match.
create or replace function pg_temp.detach(p_line text) returns jsonb language sql as $a$
  select pg_temp.ask('biller', format('select public.unmatch_bank_line_in_v1(%L, ''wrong'', gen_random_uuid())', pg_temp.v('line_' || p_line)))
$a$;
-- The movement as it is stored: its payment is the declared one or none, how many payments stand beside it, its entries, what is left.
create or replace function pg_temp.stands(p_line text) returns text language sql as $a$
  select concat_ws(' ', case when l.payment_ledger_id is null then 'none' when l.payment_ledger_id = pg_temp.v('credit_' || p_line)::uuid then 'declared' else 'other' end,
    (select count(*) from public.bank_line_receipts r where r.line_id = l.id), (select count(*) from public.bank_line_entries_of(l.id)), public.bank_line_left_cents(l))
    from public.bank_statement_lines l where l.id = pg_temp.v('line_' || p_line)::uuid
$a$;

select is(pg_temp.book('payer', 'moved', 'cat') ->> 'status', 'reconciled', '41.00 that left for another own account are booked as a cost');
select is(pg_temp.code('owner', 'moved', format('select public.pair_bank_lines_v1(@, %L, gen_random_uuid())', pg_temp.v('line_arrived'))), 'DKB01', 'a movement with an entry is no transfer between own accounts');
select is(pg_temp.code('owner', 'arrived', format('select public.pair_bank_lines_v1(@, %L, gen_random_uuid())', pg_temp.v('line_moved'))), 'DKB01', 'nor from its other side');
select is(pg_temp.unbook('payer', 'moved') ->> 'status', 'open', 'the entry is undone');
-- A fee leaves the movement open: that it carries an entry is all that tells it from an untouched one.
select is(pg_temp.book('biller', 'arrived', 'cat', null, 500) ->> 'status', 'open', 'a movement with the fee the bank kept is still open');
select is(pg_temp.code(x.who, 'arrived', x.q), 'DKB01', x.says) from (values
  ('biller', 'select public.set_aside_bank_line_v1(@, ''private'', '''', gen_random_uuid())', 'and is not set aside'),
  ('owner', format('select public.pair_bank_lines_v1(@, %L, gen_random_uuid())', pg_temp.v('line_moved')), 'nor a transfer between own accounts'),
  ('biller', 'select public.link_bank_line_payout_v1(@, gen_random_uuid(), gen_random_uuid())', 'nor a payout''s arrival')) x(who, q, says);
select is(pg_temp.unbook('biller', 'arrived') ->> 'left_cents', '4100', 'the fee is undone');
select is(pg_temp.ask('owner', format('select public.pair_bank_lines_v1(%L, %L, gen_random_uuid())', pg_temp.v('line_moved'), pg_temp.v('line_arrived'))) ->> 'status', 'set_aside', 'then the two are one transfer');
select is(pg_temp.book('payer', 'moved', 'cat') ->> 'refused', 'DKB01', 'and nothing is booked from it');

select is(pg_temp.book('payer', 'resembles', 'cat') ->> 'refused', 'DKB02', 'a movement to review is booked by nobody');
select is(pg_temp.ask('biller', format('select public.review_bank_line_v1(%L, false)', pg_temp.v('line_resembles'))) ->> 'status', 'open', 'reviewed as one of its own');
select is(pg_temp.book('payer', 'resembles', 'cat') ->> 'status', 'reconciled', 'it is booked');
select is(pg_temp.code('biller', 'resembles', 'select public.review_bank_line_v1(@, true)'), 'DKB01', 'and is no duplicate afterwards');

select is(pg_temp.attach('declared') ->> 'replayed', 'false', 'a movement of 100.00 is the payment its customer declared');
select is(pg_temp.book('biller', 'declared', 'cat', null, 500) ->> 'left_cents', '500', 'the bank kept 5.00 of it');
select is(pg_temp.give('declared', 'G') ->> 'refused', null, 'the declared payment pays an invoice of its customer');
select is(pg_temp.ask('biller', format('select public.unallocate_bank_line_v1(%L, %L, ''x'', gen_random_uuid())', pg_temp.v('line_declared'), pg_temp.v('inv_G'))) ->> 'refused', null, 'which is undone');
select is(pg_temp.stands('declared'), 'declared 0 1 500', 'the declared payment stays on the movement, for the customer made it');
select is((select count(*)::int from public.ledger_entries where member_id = pg_temp.v('m5')::uuid and category = 'refund' and amount_cents = 10000), 0, 'and is not taken from the customer');
select is(pg_temp.give('declared', 'F') ->> 'refused', null, 'the 5.00 the fee freed pay another customer''s invoice');
select is(pg_temp.stands('declared'), 'declared 1 1 0', 'beside the declared payment');
select is(pg_temp.detach('declared') ->> 'refused', 'DKB04', 'with that payment beside it the declared one is not detached');
select is(pg_temp.stands('declared'), 'declared 1 1 0', 'and nothing is half undone');
select is(pg_temp.ask('biller', format('select public.unallocate_bank_line_v1(%L, %L, ''x'', gen_random_uuid())', pg_temp.v('line_declared'), pg_temp.v('inv_F'))) ->> 'refused', null, 'the other customer''s part is undone');
select is(pg_temp.stands('declared'), 'declared 0 1 500', 'its payment left the movement');
select is(pg_temp.detach('declared') ->> 'status', 'open', 'then the declared payment is detached');
select is(pg_temp.stands('declared'), 'none 0 1 10500', 'the fee stays: the bank kept it of the money that arrived, whoever paid it');
select is(pg_temp.unbook('biller', 'declared') ->> 'left_cents', '10000', 'and is undone by itself');

select * from finish();
rollback;
