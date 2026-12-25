-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- A cost or an income without a bill (book_bank_line_v1): a bank charge of 18.90 and interest of 12.40 are booked from the
-- movement and taken back by a second row; with a rate the tax is split; the fee a bank kept lets 245.00 pay invoices of
-- 250.00. The limit of the business for one person, the same request twice, rights, another business's category, every
-- function that writes on a movement on one that carries an entry, a movement to clarify, and what happened last time.
begin;
select plan(80);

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
    '{"moneyTab": true, "invoicing": true, "bankImport": true, "customRoles": true, "standaloneInvoicing": true, "inputVat": true, "vatDeclarations": true, "vatManagement": true, "expenses": true, "purchases": true}'::jsonb) returning id into ws;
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
    (18, 'review', -300)) x(n, key, cents) loop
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

-- ── income ──
select is(r ->> 'refused', 'DKB02', 'an income with a rate is refused') from pg_temp.book('biller', 'interest', null, 'rate') r;
select matches(pg_temp.book('biller', 'interest', null, 'rate') ->> 'message', 'needs an invoice', 'the sentence names the invoice');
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

select * from finish();
rollback;
