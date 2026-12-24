-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Money a supplier pays back: A matched to one or several credits; B a credit used by a bill and by money; C what is
-- refused; D the same request again, the undo and the closed period; E the books and the return; F what the page offers.
-- NOT RUN here: a bill and money that use one credit at once (scripts/supplier_refund_race.sh).
begin;
select plan(60);
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select ('00000000-0000-4000-8000-0000005442a'||s)::uuid,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',s||'@refund.test','',now(),now(),now()
  from generate_series(1, 3) s;
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,feature_flags,invoice_legal,vat_regime) values
 ('00000000-0000-4000-8000-0000005442b1','Numa','FR','EUR','Europe/Paris','00000000-0000-4000-8000-0000005442a1','prod',
  '{"moneyTab":true,"invoicing":true,"accountingBook":true,"purchases":true,"supplyExpenses":true,"inputVat":true,"vatManagement":true,"vatDeclarations":true,"foreignCurrencyPurchases":true,"bankImport":true}',
  '{"vat_tax_point":"invoice","vat_exigibility":"invoice"}','vat_registered');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 ('00000000-0000-4000-8000-0000005442c1','00000000-0000-4000-8000-0000005442b1','00000000-0000-4000-8000-0000005442a1',true,true,'active'),
 ('00000000-0000-4000-8000-0000005442c2','00000000-0000-4000-8000-0000005442b1','00000000-0000-4000-8000-0000005442a2',false,false,'active');
insert into public.sites(id,workspace_id,name,legal_id,country_code,is_default) values
 ('00000000-0000-4000-8000-0000005442d1','00000000-0000-4000-8000-0000005442b1','Atelier','111','FR',true);
insert into public.suppliers(id,workspace_id,supplier_number,name,status,country_code) values
 ('00000000-0000-4000-8000-0000005442f1','00000000-0000-4000-8000-0000005442b1','1','Atelier Plume','active','FR'),
 ('00000000-0000-4000-8000-0000005442f2','00000000-0000-4000-8000-0000005442b1','2','Bern AG','active','CH');

create function pg_temp.w() returns uuid language sql as $$ select '00000000-0000-4000-8000-0000005442b1'::uuid $$;
create function pg_temp.me(n int) returns void language sql as $$
  select set_config('request.jwt.claims', format('{"sub":"00000000-0000-4000-8000-0000005442a%s","role":"authenticated"}', n), true);
$$;
create temp table kept (k text primary key, v uuid);
create function pg_temp.k(p text) returns uuid language sql as $$ select v from kept where k = p $$;
-- the refusal of a command: its code, field and reason
create function pg_temp.err(p_sql text) returns text language plpgsql as $$
declare v_text text; v_detail jsonb;
begin
  execute p_sql;
  return 'none';
exception when others then
  get stacked diagnostics v_text = pg_exception_detail;
  v_detail := case when v_text like '{%' then v_text::jsonb end;
  return concat_ws(' ', sqlstate, v_detail ->> 'field', v_detail ->> 'reason');
end $$;
-- an approved document of one line, kept under its number
create function pg_temp.doc(ref text, kind text, gross int, tax int, bill text default null, cur text default 'EUR', sup text default 'f1',
                            st text default 'approved') returns uuid language plpgsql as $$
declare v uuid;
begin
  insert into public.purchase_documents (workspace_id, kind, currency, supplier_id, original_reference, original_date, submitter_member_id, payer_kind, original_document_id)
  values (pg_temp.w(), kind, cur, ('00000000-0000-4000-8000-0000005442' || sup)::uuid, ref, '2026-03-10', '00000000-0000-4000-8000-0000005442c1', 'unpaid', pg_temp.k(bill)) returning id into v;
  perform public.purchase_write_lines(pg_temp.w(), v, jsonb_build_array(jsonb_build_object('gross_cents', gross, 'net_cents', gross - tax, 'tax_cents', tax,
    'tax_rate_percent', case when tax > 0 then 5.5 end, 'recoverable_tax_cents', tax, 'recognition_kind', 'operating')));
  insert into kept values (ref, v);
  if cur <> 'EUR' then
    insert into public.document_exchange_rates (workspace_id, document_kind, document_id, currency, functional_currency, rate, rate_date, source)
    values (pg_temp.w(), 'purchase', v, cur, 'EUR', 0.9, '2026-03-10', 'manual');
  end if;
  if st = 'draft' then return v; end if;
  update public.purchase_documents set state = 'pending' where id = v;
  if st = 'pending' then return v; end if;
  update public.purchase_documents set state = 'approved', decided_by_member_id = '00000000-0000-4000-8000-0000005442c1', decided_at = '2026-03-11 10:00+01' where id = v;
  if kind = 'bill' then
    insert into public.purchase_obligations (workspace_id, purchase_id, creditor_kind, creditor_supplier_id, amount_cents, currency)
    values (pg_temp.w(), v, 'supplier', ('00000000-0000-4000-8000-0000005442' || sup)::uuid, gross, cur);
  end if;
  return v;
end $$;
-- a credit note of [bill], all of it owed by the supplier
create function pg_temp.credit(ref text, gross int, tax int default 0, cur text default 'EUR', sup text default 'f1', bill text default 'PAID') returns void language sql as $$
  insert into public.purchase_supplier_credits (workspace_id, supplier_id, credit_document_id, currency, amount_cents)
  values (pg_temp.w(), ('00000000-0000-4000-8000-0000005442' || sup)::uuid, pg_temp.doc(ref, 'credit_note', gross, tax, bill, cur, sup), cur, gross);
$$;
create function pg_temp.c(ref text) returns uuid language sql as $$
  select c.id from public.purchase_supplier_credits c where c.credit_document_id = pg_temp.k(ref);
$$;
create function pg_temp.left_of(ref text) returns bigint language sql as $$ select public.purchase_supplier_credit_left(pg_temp.c(ref)) $$;
-- a movement of the statement, kept under its name
create function pg_temp.line(name text, cents bigint, payer text default '', day date default '2026-04-02', cur text default 'EUR') returns void language sql as $$
  with l as (insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date, amount_cents, currency,
                                                      transaction_id, reference, counterparty_name, line_hash)
    select '00000000-0000-4000-8000-0000005442e1', pg_temp.w(), 'FR7630006000011234567890189', n, day, day, cents, cur, 'T' || n, 'R' || n, payer, lpad(n::text, 64, '5')
      from (select count(*)::int + 1 as n from public.bank_statement_lines where workspace_id = pg_temp.w()) x returning id)
  insert into kept select name, id from l;
$$;
create function pg_temp.match(line text, ref text, rq uuid default gen_random_uuid()) returns jsonb language sql as $$
  select public.match_bank_line_supplier_credit_v1(pg_temp.k(line), pg_temp.c(ref), rq);
$$;
create function pg_temp.undo(line text, why text default 'wrong line', rq uuid default gen_random_uuid()) returns jsonb language sql as $$
  select public.unmatch_bank_line_supplier_credit_v1(pg_temp.k(line), why, rq);
$$;
-- the status of a movement and what is left of it, as the command answers
create function pg_temp.said(j jsonb) returns text language sql as $$ select concat_ws('/', j ->> 'status', j ->> 'remaining_cents') $$;
create function pg_temp.map(role text, code text, kind text) returns void language sql as $$
  select public.save_book_mapping(pg_temp.w(), '00000000-0000-4000-8000-0000005442d1', role,
    (public.save_book_account(pg_temp.w(), '00000000-0000-4000-8000-0000005442d1', null, code, code, kind, true, 'manual', 0) ->> 'id')::uuid, '2020-01-01', 0);
$$;
create function pg_temp.books(r text) returns bigint language sql as $$
  select coalesce(sum((l ->> 'debit_cents')::bigint - (l ->> 'credit_cents')::bigint), 0)::bigint
    from jsonb_array_elements(public.compute_postings(pg_temp.w(), '00000000-0000-4000-8000-0000005442d1', '2026-01-01', '2026-12-31') -> 'postings') p, jsonb_array_elements(p -> 'lines') l
   where l ->> 'role' = r;
$$;
create function pg_temp.entries(ref text) returns text language sql as $$
  select string_agg(concat_ws(' ', p ->> 'date', p ->> 'bank_reference', (select string_agg((l ->> 'role') || ' '
           || ((l ->> 'debit_cents')::bigint - (l ->> 'credit_cents')::bigint), ' ' order by n) from jsonb_array_elements(p -> 'lines') with ordinality z(l, n))), '; '
           order by (p #>> '{lines,0,debit_cents}')::bigint desc)
    from jsonb_array_elements(public.compute_postings(pg_temp.w(), '00000000-0000-4000-8000-0000005442d1', '2026-01-01', '2026-12-31') -> 'postings') with ordinality x(p, m)
   where p ->> 'document_number' = ref and p ->> 'kind' = 'supplier_refund';
$$;
create function pg_temp.vat() returns text language sql as $$
  select string_agg(v::text, ' ' order by v::text) from public.vat_input_amounts(pg_temp.w(), '2026-01-01', '2026-12-31') v;
$$;

select pg_temp.me(1);
do $s$ begin
  perform pg_temp.map('customers','411','asset'), pg_temp.map('bank','512','asset'), pg_temp.map('revenue','706','income'),
    pg_temp.map('vat_output','44571','liability'), pg_temp.map('expenses','606','expense'), pg_temp.map('suppliers','401','liability'),
    pg_temp.map('vat_input','44566','asset'), pg_temp.map('vat_pending','44586','liability');
  insert into public.bank_statements (id, workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values ('00000000-0000-4000-8000-0000005442e1', pg_temp.w(), 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('5', 64), '2026-04-01', '2026-04-30');
  perform pg_temp.doc('PAID', 'bill', 79343, 4136), pg_temp.doc('LATER', 'bill', 6000, 0), pg_temp.doc('BERN', 'bill', 50000, 0, null, 'EUR', 'f2');
  perform pg_temp.credit('N1', 9759, 509), pg_temp.credit('N2', 3000), pg_temp.credit('N3', 2000), pg_temp.credit('N4', 10000),
    pg_temp.credit('N5', 4000), pg_temp.credit('B1', 700, 0, 'EUR', 'f2', 'BERN'), pg_temp.credit('U1', 800, 0, 'USD');
  perform pg_temp.line('whole', 9759, 'ATELIER PLUME '), pg_temp.line('two', 5000), pg_temp.line('larger', 6000), pg_temp.line('after bill', 10000),
    pg_temp.line('out', -9759), pg_temp.line('aside', 700), pg_temp.line('dollar', 800, '', '2026-04-02', 'USD'), pg_temp.line('spare', 500);
end $s$;
create temp table before as select pg_temp.vat() as vat, pg_temp.books('vat_input') as tax, pg_temp.books('expenses') as cost,
  pg_temp.books('bank') as bank, pg_temp.books('suppliers') as owed;

-- ── A: one credit, two credits, a movement larger than the credit ──
select is(pg_temp.said(pg_temp.match('whole', 'N1', '00000000-0000-4000-8000-000000544201')), 'matched/0', 'a credit of 97.59 is refunded whole by 97.59');
select is(pg_temp.left_of('N1'), 0::bigint, 'nothing is left of it');
select is(public.purchase_credit_note_json(pg_temp.k('N1')) #>> '{refunds,0,amount_cents}', '9759', 'the note names the refund beside its uses');
select is(pg_temp.said(pg_temp.match('two', 'N2')), 'open/2000', 'the first credit of a movement leaves it open with the rest');
select is(pg_temp.said(pg_temp.match('two', 'N3')), 'matched/0', 'a second credit of the same supplier takes the rest');
select is(pg_temp.said(pg_temp.match('larger', 'N5')), 'open/2000', 'a movement larger than the credit stays open with the rest');

-- ── B: a bill and money use one credit together, never above its amount ──
select is(public.use_supplier_credit_v1(pg_temp.w(), pg_temp.c('N4'), o.id, o.revision, 6000, gen_random_uuid()) #>> '{credit,left_cents}', '4000',
          'a bill uses 60.00 of 100.00') from public.purchase_obligations o where o.purchase_id = pg_temp.k('LATER');
select is(pg_temp.said(pg_temp.match('after bill', 'N4')), 'open/6000', 'money takes the 40.00 that are left');
select is(pg_temp.left_of('N4'), 0::bigint, 'the two together use the credit once');
select is(pg_temp.err($$select public.use_supplier_credit_v1(pg_temp.w(), pg_temp.c('N5'), o.id, o.revision, 1, gen_random_uuid())
                          from public.purchase_obligations o where o.purchase_id = pg_temp.k('PAID')$$), 'DKG11 amount above_credit', 'a bill cannot use what was paid back');
select is(pg_temp.err($$insert into public.purchase_supplier_refunds (workspace_id, supplier_credit_id, line_id, amount_cents, received_on, request_id, actor_member_id)
                        values (pg_temp.w(), pg_temp.c('N4'), pg_temp.k('spare'), 1, '2026-04-02', gen_random_uuid(), '00000000-0000-4000-8000-0000005442c1')$$),
          'DKD01', 'no row takes more than is left');
select is(pg_temp.err('update public.purchase_supplier_refunds set amount_cents = 1'), 'DKD01', 'a refund is never edited');

-- ── C: what is refused ──
select is(pg_temp.err($$select pg_temp.match('larger', 'B1')$$), 'DKB02 credit another_supplier', 'a movement carries the credits of one supplier');
select is(pg_temp.err($$select pg_temp.match('spare', 'U1')$$), 'DKB02 currency not_the_credits', 'a credit in another currency is refused');
select is(pg_temp.err($$select pg_temp.match('out', 'B1')$$), 'DKB02 line money_out', 'money out is no refund');
select is(pg_temp.err($$select pg_temp.match('spare', 'N1')$$), 'DKB02 credit nothing_left', 'a credit used whole is refused');
select is(pg_temp.err($$select public.match_bank_line_supplier_credit_v1(pg_temp.k('spare'), gen_random_uuid(), gen_random_uuid())$$), 'DKB02 credit unknown', 'an unknown credit is refused');
select is(pg_temp.err($$select pg_temp.match('whole', 'B1')$$), 'DKB01 line not_open', 'a movement matched whole takes nothing more');
do $s$ begin perform public.set_aside_bank_line_v1(pg_temp.k('aside'), 'other', 'private', gen_random_uuid()); end $s$;
select is(pg_temp.err($$select pg_temp.match('aside', 'B1')$$), 'DKB01 line not_open', 'a movement set aside is refused');
-- the other commands leave a movement alone that carries a refund and is still open
select is(pg_temp.err($$select public.set_aside_bank_line_v1(pg_temp.k('larger'), 'other', 'private', gen_random_uuid())$$), 'DKB01', 'it is not set aside');
select is(pg_temp.err($$select public.take_bank_line_payment_v1(pg_temp.k('larger'), '00000000-0000-4000-8000-0000005442c2', gen_random_uuid())$$), 'DKB01', 'it is no customer''s payment');
select is(pg_temp.err($$select public.attach_bank_line_payment_v1(pg_temp.k('larger'), gen_random_uuid(), gen_random_uuid())$$), 'DKB01', 'it holds no declared payment');
select is(pg_temp.err($$select public.match_bank_line_v1(pg_temp.k('larger'), gen_random_uuid(), 'exact')$$), 'DKB01', 'it settles no invoice');
select is(pg_temp.err($$select public.allocate_bank_line_v1(pg_temp.k('larger'), '[{"invoice_id":"00000000-0000-4000-8000-000000000001","amount_cents":1,"due_cents":1}]', '', gen_random_uuid())$$),
          'DKB01', 'it is not shared between invoices');
select is(public.bank_line_pairable(l), false, 'it is no transfer between own accounts and no returned payment') from public.bank_statement_lines l where l.id = pg_temp.k('larger');
do $s$ begin perform pg_temp.me(2); end $s$;
select is(pg_temp.err($$select pg_temp.match('spare', 'B1')$$), '42501', 'a member without the right is refused');
do $s$ begin perform pg_temp.me(3); end $s$;
select is(pg_temp.err($$select pg_temp.match('spare', 'B1')$$), '42501', 'a stranger is refused');
do $s$ begin perform pg_temp.me(1); update public.workspaces set feature_flags = feature_flags || '{"purchases": false}' where id = pg_temp.w(); end $s$;
select is(pg_temp.err($$select pg_temp.match('spare', 'B1')$$), 'DKN01', 'with the purchases switched off it is refused');
do $s$ begin update public.workspaces set feature_flags = feature_flags || '{"purchases": true}' where id = pg_temp.w(); end $s$;

-- ── E: the books and the return ──
select is(pg_temp.entries('N1'), '2026-04-02 R1 bank 9759 suppliers -9759', 'the refund is booked on its value day: bank against the supplier');
select is((select pg_temp.vat() = b.vat and pg_temp.books('vat_input') = b.tax and pg_temp.books('expenses') = b.cost from before b), true,
          'neither the return nor cost and tax in the books change');

-- ── D: the same request again, and the undo ──
select is(pg_temp.match('whole', 'N1', '00000000-0000-4000-8000-000000544201') ->> 'replayed', 'true', 'the same request again answers and takes nothing');
select is((select count(*) from public.purchase_supplier_refunds r where r.line_id = pg_temp.k('whole')), 1::bigint, 'one refund stands');
select is(pg_temp.err($$select pg_temp.match('spare', 'B1', '00000000-0000-4000-8000-000000544201')$$), 'DKG30 request_changed', 'its id is not used for something else');
select is(pg_temp.err($$select pg_temp.undo('two', ' ')$$), 'DKB02 reason required', 'an undo states its reason');
select is(pg_temp.err($$select pg_temp.undo('spare')$$), 'DKB01 line no_refund', 'a movement without a refund has nothing to undo');
select is(pg_temp.said(pg_temp.undo('two', 'wrong line', '00000000-0000-4000-8000-000000544202')), 'open/5000', 'the undo opens the movement again');
select is(pg_temp.undo('two', 'wrong line', '00000000-0000-4000-8000-000000544202') ->> 'replayed', 'true', 'the undo sent again changes nothing');
select is(pg_temp.left_of('N2') || '/' || pg_temp.left_of('N3'), '3000/2000', 'both credits are owed again');
select is((select string_agg(r.reason, ',') from public.purchase_supplier_refunds r where r.line_id = pg_temp.k('two') and r.original_refund_id is not null),
          'wrong line,wrong line', 'the taking-back is a row of its own with its reason');
select is(pg_temp.entries('N2'), '2026-04-02 R2 bank 3000 suppliers -3000; 2026-04-02 R2 bank -3000 suppliers 3000', 'refund and undo balance in the books');
select is(pg_temp.said(pg_temp.match('two', 'N2')), 'open/2000', 'a credit taken back is matched again');
-- ── F: what the page offers ──
-- a list of a movement as the page reads it: the fields [f] of its rows
create function pg_temp.offers(line text, list text, variadic f text[]) returns text language sql as $$
  select string_agg((select string_agg(r ->> x, '/' order by n) from unnest(f) with ordinality u(x, n)), ', ' order by m)
    from jsonb_array_elements(public.bank_statement_lines_v1('00000000-0000-4000-8000-0000005442e1')) l, jsonb_array_elements(l -> list) with ordinality z(r, m)
   where l ->> 'id' = pg_temp.k(line)::text;
$$;
do $s$ begin
  perform pg_temp.credit('P1', 1500), pg_temp.credit('P2', 1200), pg_temp.credit('B2', 1200, 0, 'EUR', 'f2', 'BERN');
  perform pg_temp.line('from plume', 1200, 'atelier plume'), pg_temp.line('equal', 1500, 'Somebody'), pg_temp.line('no one', 77, 'Somebody'),
    pg_temp.line('held', -79343, 'Atelier Plume'), pg_temp.line('waits', -4400, 'ATELIER PLUME'), pg_temp.line('drafted', -4500, 'Atelier Plume'),
    pg_temp.line('other payee', -4400, 'Bern AG'), pg_temp.line('other amount', -4401, 'Atelier Plume');
  update public.purchase_obligations set state = 'held', hold_reason = 'variance', hold_expected_cents = 69584 where purchase_id = pg_temp.k('PAID');
  perform pg_temp.doc('WAITS', 'bill', 4400, 0, null, 'EUR', 'f1', 'pending'), pg_temp.doc('SKETCH', 'bill', 4500, 0, null, 'EUR', 'f1', 'draft');
end $s$;
select is(split_part(pg_temp.offers('from plume', 'supplier_credit_candidates', 'supplier', 'reference', 'amount_cents', 'payer'), ', ', 1),
          'Atelier Plume/P2/1200/true', 'the payer''s credit of the same amount comes first');
select matches(pg_temp.offers('from plume', 'supplier_credit_candidates', 'reference', 'payer'), '^P2/true, (P1/true, N3/true|N3/true, P1/true), B2/false$', 'then the payer''s others, then another supplier''s of that amount');
select is(pg_temp.offers('equal', 'supplier_credit_candidates', 'reference', 'payer'), 'P1/false', 'a credit of the amount is offered for an unknown payer');
select is(pg_temp.offers('no one', 'supplier_credit_candidates', 'reference'), null, 'an unknown payer and amount get no offer');
select is(pg_temp.offers('whole', 'supplier_credit_candidates', 'reference'), null, 'a movement matched whole gets none');
select is(pg_temp.offers('whole', 'supplier_refunds', 'supplier', 'reference', 'amount_cents'), 'Atelier Plume/N1/9759', 'it says what it is');
select unalike(pg_temp.offers('larger', 'supplier_credit_candidates', 'supplier'), '%Bern AG%', 'a movement with a rest is offered further credits of its supplier only');
select is(pg_temp.offers('held', 'waiting_bills', 'supplier', 'reference', 'amount_cents', 'state', 'hold_reason'), 'Atelier Plume/PAID/79343/held/variance',
          'money out names the held bill of its payee and amount, with the reason');
select is(pg_temp.offers('waits', 'waiting_bills', 'reference', 'state'), 'WAITS/pending', 'and the bill that waits for approval');
select is(pg_temp.offers('drafted', 'waiting_bills', 'reference', 'state'), 'SKETCH/draft', 'and the bill that is a draft');
select is(pg_temp.offers('other payee', 'waiting_bills', 'reference'), null, 'not for another payee');
select is(pg_temp.offers('other amount', 'waiting_bills', 'reference'), null, 'not for another amount');

-- a person who pays bills but may not open them learns nothing of a bill that waits; the credits stay on offer
do $s$ begin
  update public.workspaces set role_permissions = '{"member": ["issueInvoices", "recordOutgoingPayments"]}' where id = pg_temp.w();
  perform pg_temp.me(2);
end $s$;
select is((select l ->> 'waiting_bills' from jsonb_array_elements(public.bank_statement_lines_v1('00000000-0000-4000-8000-0000005442e1')) l
            where l ->> 'id' = pg_temp.k('held')::text), '[]', 'who may not open a held bill reads neither its number nor why it is held');
select is(pg_temp.offers('equal', 'supplier_credit_candidates', 'reference'), 'P1', 'the credit to match is offered');
do $s$ begin update public.workspaces set role_permissions = '{"member": ["issueInvoices", "recordOutgoingPayments", "viewFinances"]}' where id = pg_temp.w(); end $s$;
select is(pg_temp.offers('held', 'waiting_bills', 'reference', 'hold_reason'), 'PAID/variance', 'who reads the finances is told of the held bill');
do $s$ begin update public.workspaces set role_permissions = '{"member": ["issueInvoices", "recordOutgoingPayments", "managePurchases"]}' where id = pg_temp.w(); end $s$;
select is(pg_temp.offers('held', 'waiting_bills', 'reference', 'hold_reason'), 'PAID/variance', 'and so is who manages the purchases');
do $s$ begin perform pg_temp.me(1); end $s$;

-- ── the closed period ──
insert into public.book_periods (workspace_id, period_from, period_to, reason) values (pg_temp.w(), '2026-04-01', '2026-04-30', 'owner');
select is(left(pg_temp.err($$select pg_temp.undo('two')$$), 5), 'DKB06', 'an undo inside a closed period is refused');
select is(left(pg_temp.err($$select pg_temp.match('spare', 'B1')$$), 5), 'DKB08', 'and so is a refund dated in it');

do $s$ begin perform pg_temp.doc('DRAFT', 'credit_note', 100, 0, 'PAID', 'EUR', 'f1', 'draft'); end $s$;
select is(public.purchase_detail_v1(pg_temp.w(), pg_temp.k('DRAFT')) ->> 'original_document_id',
          pg_temp.k('PAID')::text, 'a draft of a credit note names its bill');
select * from finish();
rollback;
