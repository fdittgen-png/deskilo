-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The bank pays a bill in full although a credit note had lowered it. A: the movement is offered the bill, pays it, and the supplier owes
-- the note, the books the same as when it is done in three steps by hand. B: a bill a note settled whole. C: a movement that pays a part
-- of the note only, and the note taken back afterwards. D: what is refused, and the same press twice. E: a credit used for a later bill.
begin;
select plan(31);
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select ('00000000-0000-4000-8000-0000159200a'||s)::uuid,'00000000-0000-0000-0000-000000000000','authenticated','authenticated','cross'||s||'@crossing.test','',now(),now(),now()
  from generate_series(1,4) s;
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,feature_flags,vat_regime) values
 ('00000000-0000-4000-8000-0000159200b1','Numa','FR','EUR','Europe/Paris','00000000-0000-4000-8000-0000159200a1','prod',
  '{"moneyTab":true,"invoicing":true,"accountingBook":true,"bankImport":true,"purchases":true,"supplyExpenses":true,"inputVat":true,"vatManagement":true}','vat_registered'),
 ('00000000-0000-4000-8000-0000159200b2','Other','FR','EUR','Europe/Paris','00000000-0000-4000-8000-0000159200a4','prod','{"moneyTab":true,"bankImport":true,"purchases":true}','vat_registered');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 ('00000000-0000-4000-8000-0000159200c1','00000000-0000-4000-8000-0000159200b1','00000000-0000-4000-8000-0000159200a1',true,true,'active'),
 ('00000000-0000-4000-8000-0000159200c2','00000000-0000-4000-8000-0000159200b1','00000000-0000-4000-8000-0000159200a2',false,false,'active'),
 ('00000000-0000-4000-8000-0000159200c3','00000000-0000-4000-8000-0000159200b1','00000000-0000-4000-8000-0000159200a3',false,true,'active'),
 ('00000000-0000-4000-8000-0000159200c4','00000000-0000-4000-8000-0000159200b2','00000000-0000-4000-8000-0000159200a4',true,true,'active');
insert into public.sites(id,workspace_id,name,legal_id,country_code,is_default) values
 ('00000000-0000-4000-8000-0000159200d1','00000000-0000-4000-8000-0000159200b1','Atelier','111','FR',true);
insert into public.suppliers(id,workspace_id,supplier_number,name,status,country_code) values
 ('00000000-0000-4000-8000-0000159200f1','00000000-0000-4000-8000-0000159200b1','1','Atelier Plume','active','FR'),
 ('00000000-0000-4000-8000-0000159200f2','00000000-0000-4000-8000-0000159200b1','2','Moulin Vert','active','FR');

create function pg_temp.w() returns uuid language sql as $$ select '00000000-0000-4000-8000-0000159200b1'::uuid $$;
create function pg_temp.me(n int) returns void language sql as $$
  select set_config('request.jwt.claims', format('{"sub":"00000000-0000-4000-8000-0000159200a%s","role":"authenticated"}', n), true);
$$;
create temp table kept (k text primary key, v uuid);
create function pg_temp.k(p text) returns uuid language sql as $$ select v from kept where k = p $$;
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
create function pg_temp.map(role text, code text, kind text) returns void language sql as $$
  select public.save_book_mapping(pg_temp.w(), '00000000-0000-4000-8000-0000159200d1', role,
    (public.save_book_account(pg_temp.w(), '00000000-0000-4000-8000-0000159200d1', null, code, code, kind, true, 'manual', 0) ->> 'id')::uuid, '2020-01-01', 0);
$$;
select pg_temp.me(1);
do $s$ begin
  perform pg_temp.map('bank','512','asset'), pg_temp.map('expenses','606','expense'), pg_temp.map('suppliers','401','liability'), pg_temp.map('vat_input','44566','asset');
end $s$;

-- an approved bill of p_gross with a fifth of its net as tax, and its payable
create function pg_temp.bill(p_ref text, p_gross int, p_supplier text default 'f1') returns void language plpgsql as $$
declare v uuid;
begin
  insert into public.purchase_documents (workspace_id, kind, currency, supplier_id, original_reference, original_date, submitter_member_id, payer_kind)
  values (pg_temp.w(), 'bill', 'EUR', ('00000000-0000-4000-8000-0000159200' || p_supplier)::uuid, p_ref, '2026-03-01', '00000000-0000-4000-8000-0000159200c1', 'unpaid') returning id into v;
  perform public.purchase_write_lines(pg_temp.w(), v, jsonb_build_array(jsonb_build_object('gross_cents', p_gross, 'net_cents', p_gross / 6 * 5, 'tax_cents', p_gross / 6,
    'tax_rate_percent', 20, 'recoverable_tax_cents', p_gross / 6, 'recognition_kind', 'operating')));
  update public.purchase_documents set state = 'pending' where id = v;
  update public.purchase_documents set state = 'approved', decided_by_member_id = '00000000-0000-4000-8000-0000159200c3', decided_at = '2026-03-02 10:00+01' where id = v;
  insert into public.purchase_obligations (workspace_id, purchase_id, creditor_kind, creditor_supplier_id, amount_cents, currency)
  values (pg_temp.w(), v, 'supplier', ('00000000-0000-4000-8000-0000159200' || p_supplier)::uuid, p_gross, 'EUR');
  insert into kept values (p_ref, v);
end $$;
create function pg_temp.ob(p text) returns public.purchase_obligations language sql as $$
  select o from public.purchase_obligations o where o.purchase_id = pg_temp.k(p);
$$;
-- a credit note of that bill, captured by the owner and applied by the admin
create function pg_temp.note(p_ref text, p_bill text, p_gross int) returns void language plpgsql as $$
declare v uuid;
begin
  insert into public.purchase_documents (workspace_id, kind, currency, supplier_id, original_reference, original_date, submitter_member_id, payer_kind, original_document_id)
  select pg_temp.w(), 'credit_note', b.currency, b.supplier_id, p_ref, '2026-03-10', '00000000-0000-4000-8000-0000159200c1', 'unpaid', b.id
    from public.purchase_documents b where b.id = pg_temp.k(p_bill) returning id into v;
  perform public.purchase_write_lines(pg_temp.w(), v, jsonb_build_array(jsonb_build_object('gross_cents', p_gross, 'net_cents', p_gross / 6 * 5, 'tax_cents', p_gross / 6,
    'tax_rate_percent', 20, 'recoverable_tax_cents', p_gross / 6, 'recognition_kind', 'operating')));
  insert into kept values (p_ref, v);
  perform pg_temp.me(3);
  perform public.apply_supplier_credit_note_v1(pg_temp.w(), v, 1, gen_random_uuid());
  perform pg_temp.me(1);
end $$;

-- the movements: 1 and 2 of 120.00, 3 of 60.00, 4 of 100.00 named by the supplier, 5 of 100.00 by nobody we know, 6 of 48.00
insert into public.bank_statements (id, workspace_id, format, account, currency, source_sha256, period_from, period_to)
values ('00000000-0000-4000-8000-0000159200e0', pg_temp.w(), 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('c', 64), '2026-03-01', '2026-03-31');
insert into public.bank_statement_lines (id, statement_id, workspace_id, account, position, booking_date, value_date, amount_cents, currency, transaction_id, reference, counterparty_name, line_hash)
select ('00000000-0000-4000-8000-0000159200e' || n)::uuid, '00000000-0000-4000-8000-0000159200e0', pg_temp.w(), 'FR7630006000011234567890189', n, '2026-03-12', '2026-03-12',
       cents, 'EUR', 'T' || n, 'R' || n, who, lpad(n::text, 64, '5')
  from (values (1, -12000, 'ATELIER PLUME'), (2, -12000, 'x'), (3, -6000, 'x'), (4, -10000, 'Atelier Plume'), (5, -10000, 'x'), (6, -4800, 'x'), (7, 3600, 'Atelier Plume')) v(n, cents, who);
create function pg_temp.line(n int) returns uuid language sql as $$ select ('00000000-0000-4000-8000-0000159200e' || n)::uuid $$;

-- what a movement is offered of bills a note lowered: reference, amount, remaining, taken off
create function pg_temp.offered(n int) returns text language sql as $$
  select coalesce(string_agg(concat_ws('/', b ->> 'reference', b ->> 'amount_cents', b ->> 'remaining_cents', b ->> 'credited_cents'), ' ' order by b ->> 'reference'), 'none')
    from jsonb_array_elements(public.bank_statement_lines_v1('00000000-0000-4000-8000-0000159200e0')) l, jsonb_array_elements(l -> 'crossed_bills') b
   where (l ->> 'id')::uuid = pg_temp.line(n);
$$;
create function pg_temp.pays(n int, p_bill text, p_rev int default null, p_request uuid default gen_random_uuid()) returns text language sql as $$
  select format('select public.pay_credited_bill_from_bank_line_v1(%L, %L, %s, %L)', pg_temp.line(n), (pg_temp.ob(p_bill)).id, coalesce(p_rev, (pg_temp.ob(p_bill)).revision), p_request);
$$;
create function pg_temp.run(p_sql text) returns jsonb language plpgsql as $$ declare v jsonb; begin execute p_sql into v; return v; end $$;
-- settled of the bill, owed by the supplier, left of that
create function pg_temp.left_of(p text) returns text language sql as $$
  select concat_ws('/', j ->> 'applied_cents', j ->> 'owed_cents', j ->> 'left_cents') from public.purchase_credit_note_json(pg_temp.k(p)) j;
$$;
create function pg_temp.remains(p text) returns bigint language sql as $$
  select (public.purchase_obligation_json(pg_temp.ob(p)) ->> 'remaining_cents')::bigint;
$$;
-- each account of the books over the whole time
create function pg_temp.books() returns text language sql as $$
  select string_agg(role || ' ' || cents, ', ' order by role) from (
    select l ->> 'role' as role, sum((l ->> 'debit_cents')::bigint - (l ->> 'credit_cents')::bigint) as cents
      from jsonb_array_elements(public.compute_postings(pg_temp.w(), '00000000-0000-4000-8000-0000159200d1', '2020-01-01', '2030-12-31') -> 'postings') p, jsonb_array_elements(p -> 'lines') l
     group by 1) x;
$$;

-- A. 120.00 billed, 36.00 credited, 120.00 paid.
select pg_temp.bill('A', 12000), pg_temp.note('NA', 'A', 3600);
select is(pg_temp.remains('A'), 8400::bigint, 'A: after its note 84.00 of the bill remain');
select is(pg_temp.offered(1), 'A/12000/8400/3600', 'A: the movement of 120.00 is offered the bill with the 36.00 the note took off');
select is(pg_temp.offered(2), 'A/12000/8400/3600', 'A: so is one that names nobody, because it is the whole bill');
select is(pg_temp.offered(4), 'A/12000/8400/3600', 'A: and one of 100.00 that names the supplier');
select is(pg_temp.offered(5), 'none', 'A: one of 100.00 that names nobody is not');
select is(pg_temp.offered(6), 'none', 'A: nor one the bill takes as it stands');
create temp table paid as select pg_temp.pays(1, 'A', null, '00000000-0000-4000-8000-000015920001') as q;
create temp table said as select pg_temp.run(q) as j from paid;
select is((select concat_ws('/', j ->> 'status', j ->> 'remaining_cents', j #>> '{obligation,remaining_cents}', j ->> 'replayed') from said), 'reconciled/0/0/false', 'A: the movement is used up and the bill is settled');
select is(pg_temp.left_of('NA'), '0/3600/3600', 'A: the supplier owes the 36.00');
select is(pg_temp.offered(2), 'none', 'A: a bill paid in full is offered to no other movement');
select is((select concat_ws('/', r ->> 'reference', r ->> 'left_cents') from jsonb_array_elements(public.supplier_credits_v1(pg_temp.w()) -> 'rows') r), 'NA/3600', 'A: the list of what suppliers owe says it');
select is((select pg_temp.run(q) from paid) ->> 'replayed', 'true', 'A: the same press again is answered');
select is(pg_temp.left_of('NA') || ' ' || pg_temp.remains('A'), '0/3600/3600 0', 'A: and changes nothing');
create temp table one as select pg_temp.books() as b;
select is((select b from one), 'bank -12000, expenses 7000, suppliers 3600, vat_input 1400', 'A: the books: 120.00 paid, cost and tax less the note, 36.00 owed by the supplier');
-- the same by hand: the note taken back, the payment matched, the note recorded again
select pg_temp.bill('H', 12000), pg_temp.note('NH', 'H', 3600);
select pg_temp.me(3);
select public.take_back_supplier_credit_note_v1(pg_temp.w(), pg_temp.k('NH'), (select revision from public.purchase_documents where id = pg_temp.k('NH')), 'the payment crossed it', gen_random_uuid());
select pg_temp.me(1);
select public.pay_bill_from_bank_line_v1(pg_temp.line(2), (pg_temp.ob('H')).id, (pg_temp.ob('H')).revision, gen_random_uuid());
select pg_temp.note('NH2', 'H', 3600);
select is(pg_temp.books(), 'bank -24000, expenses 14000, suppliers 7200, vat_input 2800', 'A: done by hand in three steps the books say the same once more');
select is(pg_temp.left_of('NH2'), pg_temp.left_of('NA'), 'A: and the supplier owes the same');
select is(public.match_bank_line_supplier_credit_v1(pg_temp.line(7), (select id from public.purchase_supplier_credits where credit_document_id = pg_temp.k('NA')), gen_random_uuid()) #>> '{credits,0,left_cents}',
  '0', 'A: paid back by the supplier, the 36.00 are matched');

-- B. a note over the whole bill
select pg_temp.bill('B', 6000, 'f2'), pg_temp.note('NB', 'B', 6000);
select is(pg_temp.offered(3), 'B/6000/0/6000', 'B: a bill of which nothing remains is offered to the movement of its amount');
select is(pg_temp.run(pg_temp.pays(3, 'B')) ->> 'status', 'reconciled', 'B: and is paid');
select is(pg_temp.remains('B') || ' ' || pg_temp.left_of('NB'), '0 0/6000/6000', 'B: the supplier owes the whole note');

-- C. 100.00 paid of 120.00 with a note of 36.00: 16.00 above what remained
select pg_temp.bill('C', 12000), pg_temp.note('NC', 'C', 3600);
select is(pg_temp.run(pg_temp.pays(4, 'C')) ->> 'status', 'reconciled', 'C: the movement is used up');
select is(pg_temp.remains('C') || ' ' || pg_temp.left_of('NC'), '0 2000/1600/1600', 'C: 20.00 of the note still settle the bill, 16.00 the supplier owes');
select pg_temp.me(3);
select is(pg_temp.err(format('select public.take_back_supplier_credit_note_v1(%L, %L, %s, ''a mistake'', gen_random_uuid())', pg_temp.w(), pg_temp.k('NC'),
  (select revision from public.purchase_documents where id = pg_temp.k('NC')))), 'none', 'C: the note can still be taken back');
select pg_temp.me(1);
select is(pg_temp.remains('C'), 2000::bigint, 'C: then the bill owes the 20.00 it settled');

-- D. what is refused
select pg_temp.bill('D', 10200), pg_temp.note('ND', 'D', 2400);
select is(pg_temp.err(pg_temp.pays(5, 'D', 77)), 'DK409', 'D: a bill somebody changed meanwhile');
select pg_temp.me(2);
select is(pg_temp.err(pg_temp.pays(5, 'D')), '42501', 'D: a member who records no payments');
select pg_temp.me(4);
select is(pg_temp.err(pg_temp.pays(5, 'D')), '42501', 'D: somebody of another business');
select pg_temp.me(1);
update public.purchase_obligations set state = 'held', hold_reason = 'dispute' where purchase_id = pg_temp.k('D');
select is(pg_temp.err(pg_temp.pays(5, 'D')), 'DKX10', 'D: a bill on hold');
select is(pg_temp.left_of('ND'), '2400/0/0', 'D: and each time the note stays where it was');

-- E. a bill settled partly by what the supplier owed from before
select pg_temp.bill('E', 4800, 'f2');
select public.use_supplier_credit_v1(pg_temp.w(), (select id from public.purchase_supplier_credits where credit_document_id = pg_temp.k('NB')), (pg_temp.ob('E')).id, (pg_temp.ob('E')).revision, 4800, gen_random_uuid());
select is(pg_temp.offered(6) || ' ' || pg_temp.left_of('NB'), 'E/4800/0/4800 0/6000/1200', 'E: the later bill is offered with the credit that settled it');
select is(pg_temp.run(pg_temp.pays(6, 'E')) ->> 'status', 'reconciled', 'E: it is paid');
select is(pg_temp.remains('E') || ' ' || pg_temp.left_of('NB'), '0 0/6000/6000', 'E: and the credit is there again in full');

select * from finish();
rollback;
