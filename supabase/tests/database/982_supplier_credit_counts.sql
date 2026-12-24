-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The supplier's credit note counts: A in the books and in the return, for a held, a paid and a partly paid bill;
-- B for bought services whose tax waits for the money; C used for a later bill and taken back; D against the hold.
-- NOT RUN here: two sessions that use one credit at once (the trigger locks its row).
begin;
select plan(28);
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select ('00000000-0000-4000-8000-0000005441'||s)::uuid,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',s||'@billvat.test','',now(),now(),now()
  from unnest(array['a1','a2','a3','a4']) s;
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,feature_flags,invoice_legal,vat_regime) values
 ('00000000-0000-4000-8000-0000005441b1','Numa','FR','EUR','Europe/Paris','00000000-0000-4000-8000-0000005441a1','prod',
  '{"moneyTab":true,"invoicing":true,"accountingBook":true,"purchases":true,"supplyExpenses":true,"inputVat":true,"vatManagement":true,"vatDeclarations":true,"foreignCurrencyPurchases":true}',
  '{"vat_tax_point":"invoice","vat_exigibility":"invoice"}','vat_registered'),
 ('00000000-0000-4000-8000-0000005441b2','Other','FR','EUR','Europe/Paris','00000000-0000-4000-8000-0000005441a4','prod','{"moneyTab":true,"purchases":true}','{}','vat_registered');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 ('00000000-0000-4000-8000-0000005441c1','00000000-0000-4000-8000-0000005441b1','00000000-0000-4000-8000-0000005441a1',true,true,'active'),
 ('00000000-0000-4000-8000-0000005441c2','00000000-0000-4000-8000-0000005441b1','00000000-0000-4000-8000-0000005441a2',false,false,'active'),
 ('00000000-0000-4000-8000-0000005441c3','00000000-0000-4000-8000-0000005441b1','00000000-0000-4000-8000-0000005441a3',false,true,'active'),
 ('00000000-0000-4000-8000-0000005441c4','00000000-0000-4000-8000-0000005441b2','00000000-0000-4000-8000-0000005441a4',true,true,'active');
insert into public.sites(id,workspace_id,name,legal_id,country_code,is_default) values
 ('00000000-0000-4000-8000-0000005441d1','00000000-0000-4000-8000-0000005441b1','Atelier','111','FR',true);
insert into public.suppliers(id,workspace_id,supplier_number,name,status,country_code) values
 ('00000000-0000-4000-8000-0000005441f1','00000000-0000-4000-8000-0000005441b1','1','Atelier Plume','active','FR'),
 ('00000000-0000-4000-8000-0000005441f2','00000000-0000-4000-8000-0000005441b1','2','Bern AG','active','CH');

create function pg_temp.w() returns uuid language sql as $$ select '00000000-0000-4000-8000-0000005441b1'::uuid $$;
create function pg_temp.me(n int) returns void language sql as $$
  select set_config('request.jwt.claims', format('{"sub":"00000000-0000-4000-8000-0000005441a%s","role":"authenticated"}', n), true);
$$;
create function pg_temp.err(p_sql text) returns text language plpgsql as $$
declare v_text text; v_detail jsonb;
begin
  execute p_sql;
  return 'none';
exception when others then
  get stacked diagnostics v_text = pg_exception_detail;
  v_detail := case when v_text like '{%' then v_text::jsonb end;
  return sqlstate || ' ' || coalesce(v_detail ->> 'field', '') || ' ' || coalesce(v_detail ->> 'reason', '');
end $$;
create function pg_temp.map(role text, code text, kind text) returns void language sql as $$
  select public.save_book_mapping(pg_temp.w(), '00000000-0000-4000-8000-0000005441d1', role,
    (public.save_book_account(pg_temp.w(), '00000000-0000-4000-8000-0000005441d1', null, code, code, kind, true, 'manual', 0) ->> 'id')::uuid, '2020-01-01', 0);
$$;
-- a line: amount, tax, rate, deductible, service
create function pg_temp.l(g int, t int, r numeric, rec int, svc boolean default false) returns jsonb language sql as $$
  select jsonb_build_object('gross_cents', g, 'net_cents', g - t, 'tax_cents', t, 'tax_rate_percent', r,
                            'recoverable_tax_cents', rec, 'is_service', svc, 'recognition_kind', 'operating');
$$;
-- an approved bill or credit note, as the decision leaves it
create function pg_temp.bill(ref text, day date, lines jsonb, kind text default 'bill', cur text default 'EUR', rate numeric default null,
                             sup text default 'f1', decided timestamptz default '2026-06-15 10:00+02') returns uuid language plpgsql as $$
declare v uuid;
begin
  insert into public.purchase_documents (workspace_id, kind, currency, supplier_id, original_reference, original_date, submitter_member_id, payer_kind)
  values (pg_temp.w(), kind, cur, ('00000000-0000-4000-8000-0000005441' || sup)::uuid, ref, day, '00000000-0000-4000-8000-0000005441c1', 'unpaid') returning id into v;
  perform public.purchase_write_lines(pg_temp.w(), v, lines);
  if rate is not null then
    insert into public.document_exchange_rates (workspace_id, document_kind, document_id, currency, functional_currency, rate, rate_date, source)
    values (pg_temp.w(), 'purchase', v, cur, 'EUR', rate, day, 'manual');
  end if;
  update public.purchase_documents set state = 'pending' where id = v;
  update public.purchase_documents set state = 'approved', decided_by_member_id = '00000000-0000-4000-8000-0000005441c3', decided_at = decided,
    supplier_snapshot = (select jsonb_build_object('name', s.name, 'country_code', s.country_code) from public.suppliers s where s.id = supplier_id) where id = v;
  if kind = 'bill' then
    insert into public.purchase_obligations (workspace_id, purchase_id, creditor_kind, creditor_supplier_id, amount_cents, currency)
    select pg_temp.w(), v, 'supplier', ('00000000-0000-4000-8000-0000005441' || sup)::uuid, sum(l.gross_cents), cur
      from public.purchase_lines l where l.purchase_id = v;
  end if;
  return v;
end $$;
-- a payment of [cents] reported for [day], recorded at [at]; with [credit] a credit note set against the bill at that moment
create function pg_temp.pay(bill uuid, cents bigint, day date, at timestamptz, credit uuid default null) returns uuid language plpgsql as $$
declare v uuid; a uuid;
begin
  if credit is null then
    insert into public.outgoing_payments (workspace_id, payee_kind, payee_supplier_id, currency, amount_cents, method, reported_paid_on, state, actor_member_id, request_id)
    values (pg_temp.w(), 'supplier', '00000000-0000-4000-8000-0000005441f1', 'EUR', cents, 'bank_transfer', day, 'reported', '00000000-0000-4000-8000-0000005441c1', gen_random_uuid()) returning id into v;
  end if;
  insert into public.purchase_settlement_allocations (workspace_id, obligation_id, payment_id, credit_document_id, kind, amount_cents, request_id, actor_member_id)
  select pg_temp.w(), o.id, v, credit, case when credit is null then 'payment' else 'credit' end, cents, gen_random_uuid(), '00000000-0000-4000-8000-0000005441c1'
    from public.purchase_obligations o where o.purchase_id = bill returning id into a;
  -- the moment it was recorded is given by the case, not by the clock
  set local session_replication_role = replica;
  update public.purchase_settlement_allocations set created_datetime = at where id = a;
  set local session_replication_role = origin;
  return a;
end $$;
create function pg_temp.vat(a date, b date) returns bigint language sql as $$
  select coalesce(sum(gross_cents - net_cents), 0)::bigint from public.vat_input_amounts(pg_temp.w(), a, b) where category <> 'acquisition';
$$;
create function pg_temp.books(a date, b date, r text default 'vat_input') returns bigint language sql as $$
  select coalesce(sum((l ->> 'debit_cents')::bigint - (l ->> 'credit_cents')::bigint), 0)::bigint
    from jsonb_array_elements(public.compute_postings(pg_temp.w(), '00000000-0000-4000-8000-0000005441d1', a, b) -> 'postings') p, jsonb_array_elements(p -> 'lines') l
   where l ->> 'role' = r;
$$;
-- the return and the books of a period, side by side
create function pg_temp.both(a date, b date) returns text language sql as $$ select pg_temp.vat(a, b) || ' ' || pg_temp.books(a, b) $$;
create function pg_temp.entries(ref text, k text) returns text language sql as $$
  select string_agg(concat_ws(' ', p ->> 'date', p ->> 'part', (select string_agg((l ->> 'role') || coalesce(':' || (l ->> 'qualifier'), '') || ' '
           || ((l ->> 'debit_cents')::bigint - (l ->> 'credit_cents')::bigint), ' ' order by n) from jsonb_array_elements(p -> 'lines') with ordinality z(l, n))), '; ' order by m)
    from jsonb_array_elements(public.compute_postings(pg_temp.w(), '00000000-0000-4000-8000-0000005441d1', '2020-01-01', '2026-12-31') -> 'postings') with ordinality x(p, m)
   where p ->> 'document_number' = ref and p ->> 'kind' = k;
$$;
create temp table kept (k text primary key, v uuid);
create function pg_temp.k(p text) returns uuid language sql as $$ select v from kept where k = p $$;
select pg_temp.me(1);
do $s$ begin
  perform pg_temp.map('customers','411','asset'), pg_temp.map('bank','512','asset'), pg_temp.map('revenue','706','income'),
    pg_temp.map('vat_output','44571','liability'), pg_temp.map('expenses','606','expense'), pg_temp.map('suppliers','401','liability'),
    pg_temp.map('vat_input','44566','asset'), pg_temp.map('vat_pending','44586','liability');
end $s$;

-- a note of [bill] captured by the owner and applied by the admin: what the server answers
create function pg_temp.note(ref text, bill uuid, lines jsonb, day date default '2026-03-10') returns jsonb language plpgsql as $$
declare v uuid;
begin
  insert into public.purchase_documents (workspace_id, kind, currency, supplier_id, original_reference, original_date, submitter_member_id, payer_kind, original_document_id)
  select pg_temp.w(), 'credit_note', b.currency, b.supplier_id, ref, day, '00000000-0000-4000-8000-0000005441c1', 'unpaid', b.id
    from public.purchase_documents b where b.id = bill returning id into v;
  perform public.purchase_write_lines(pg_temp.w(), v, lines);
  insert into kept values (lower(ref), v);
  perform pg_temp.me(3);
  return public.apply_supplier_credit_note_v1(pg_temp.w(), v, 1, gen_random_uuid());
end $$;
create function pg_temp.ob(bill uuid) returns public.purchase_obligations language sql as $$
  select o from public.purchase_obligations o where o.purchase_id = bill;
$$;
create function pg_temp.left_of(p text) returns text language sql as $$
  select concat_ws('/', j ->> 'applied_cents', j ->> 'owed_cents', j ->> 'left_cents') from public.purchase_credit_note_json(pg_temp.k(p)) j;
$$;
create function pg_temp.credit(p text) returns uuid language sql as $$
  select c.id from public.purchase_supplier_credits c where c.credit_document_id = pg_temp.k(p);
$$;
-- the command that uses the credit of note [p] for [bill]
create function pg_temp.use(p text, bill uuid, cents bigint, rev int default null, rq uuid default gen_random_uuid()) returns text language sql as $$
  select format('select public.use_supplier_credit_v1(%L, %L, %L, %s, %s, %L)', pg_temp.w(), pg_temp.credit(p), (pg_temp.ob(bill)).id,
                coalesce(rev, (pg_temp.ob(bill)).revision), cents, rq);
$$;
create function pg_temp.run(p_sql text) returns jsonb language plpgsql as $$ declare v jsonb; begin execute p_sql into v; return v; end $$;
create function pg_temp.ordered(p_order uuid, p_number int, p_cents bigint) returns void language plpgsql as $$
begin
  insert into public.purchase_orders (id, workspace_id, year, number, supplier_id, state, currency, created_by_member_id)
  values (p_order, pg_temp.w(), 2026, p_number, '00000000-0000-4000-8000-0000005441f1', 'draft', 'EUR', '00000000-0000-4000-8000-0000005441c1');
  insert into public.purchase_order_lines (workspace_id, order_id, line_no, description, quantity, unit_price_cents, received_quantity)
  values (pg_temp.w(), p_order, 1, 'Coffee', 1, p_cents, 1);
end $$;
-- a bill of an order, approved, with the hold the approval sets
create function pg_temp.of_order(p text, p_order uuid, net int, tax int) returns void language plpgsql as $$
declare v uuid;
begin
  v := pg_temp.bill(p, '2026-03-01', jsonb_build_array(pg_temp.l(net + tax, tax, 20, tax)));
  set local session_replication_role = replica;
  update public.purchase_documents set purchase_order_id = p_order where id = v;
  set local session_replication_role = origin;
  insert into kept values (lower(p), v);
  perform public.purchase_variance_hold((pg_temp.ob(v)).id);
end $$;

-- A. The note of 97.59 (92.50 and 5.09 of tax) is booked once, on its own day: on a held, a paid and a partly paid bill.
insert into kept select k, pg_temp.bill(k, '2026-03-01', jsonb_build_array(pg_temp.l(79343, 4136, 5.5, 4136))) from unnest(array['held', 'paid', 'part']) k;
update public.purchase_obligations set state = 'held', hold_reason = 'dispute' where purchase_id = pg_temp.k('held');
select pg_temp.pay(pg_temp.k('paid'), 79343, '2026-03-05', '2026-03-05 10:00+01'), pg_temp.pay(pg_temp.k('part'), 75000, '2026-03-05', '2026-03-05 10:00+01');
create temp table answers as
  select k, pg_temp.note('N-' || k, pg_temp.k(k), jsonb_build_array(pg_temp.l(9759, 509, 5.5, 509))) as j from unnest(array['held', 'paid', 'part']) k;
select is((select concat_ws('/', j #>> '{obligation,state}', j #>> '{obligation,remaining_cents}', j ->> 'hold_ended') from answers where k = 'held'), 'held/69584/false',
  'A: a bill held for another reason keeps its hold, and the note counts');
select is(pg_temp.left_of('n-held') || ' ' || pg_temp.left_of('n-paid') || ' ' || pg_temp.left_of('n-part'), '9759/0/0 0/9759/9759 4343/5416/5416', 'A: what each note settled, what is owed, what is left');
select is(pg_temp.entries('N-held', 'supplier_credit_note'), '2026-03-10 expenses -9250 vat_input:reduced -509 suppliers 9759', 'A: booked for the held bill');
select is(pg_temp.entries('N-paid', 'supplier_credit_note'), '2026-03-10 expenses -9250 vat_input:reduced -509 suppliers 9759', 'A: the same for the paid one, without an allocation');
select is(pg_temp.entries('N-part', 'supplier_credit_note'), '2026-03-10 expenses -9250 vat_input:reduced -509 suppliers 9759', 'A: and once for the partly paid one');
select is(pg_temp.both('2026-03-10', '2026-03-10'), '-1527 -1527', 'A: the return and the books take 5.09 back for each');

-- B. Bought services, the tax due with the money: what the supplier owes takes its tax back at once, the later use does not again.
insert into kept values ('s1', pg_temp.bill('S1', '2026-04-01', jsonb_build_array(pg_temp.l(120000, 20000, 20, 20000, true)))),
                        ('s2', pg_temp.bill('S2', '2026-04-02', jsonb_build_array(pg_temp.l(60000, 10000, 20, 10000, true))));
select pg_temp.pay(pg_temp.k('s1'), 120000, '2026-04-05', '2026-04-05 10:00+02');
create function pg_temp.now_both() returns text language sql as $$ select pg_temp.both(public.workspace_today(pg_temp.w()), public.workspace_today(pg_temp.w())) $$;
select pg_temp.note('SN', pg_temp.k('s1'), jsonb_build_array(pg_temp.l(12000, 2000, 20, 2000, true)));
select pg_temp.me(1);
select is(pg_temp.now_both(), '-2000 -2000', 'B: the 20.00 of the note count on the day it is applied');
select is(pg_temp.run(pg_temp.use('sn', pg_temp.k('s2'), 12000)) #>> '{obligation,remaining_cents}', '48000', 'B: used for a later bill, 480.00 of it remains');
select is(pg_temp.now_both(), '0 0', 'B: the later bill counts its share of 20.00, the note nothing more');
select is(pg_temp.left_of('sn'), '0/12000/0', 'B: nothing is left of the credit');
select is(pg_temp.run(format('select public.reverse_purchase_allocation_v1(%L, %L, %s, ''wrong bill'', gen_random_uuid())', pg_temp.w(),
    (select a.id from public.purchase_settlement_allocations a where a.supplier_credit_id = pg_temp.credit('sn')), (pg_temp.ob(pg_temp.k('s2'))).revision)) #>> '{obligation,remaining_cents}', '60000',
  'B: taken back, the later bill is owed in full again');
select is(pg_temp.now_both() || ' ' || pg_temp.left_of('sn'), '-2000 -2000 0/12000/12000', 'B: and the credit is there again');

-- C. Using a credit: refusals, then in parts.
insert into kept values ('bern', pg_temp.bill('Bern', '2026-05-01', jsonb_build_array(pg_temp.l(12000, 2000, 20, 2000)), sup => 'f2')),
                        ('late', pg_temp.bill('Late', '2026-05-02', jsonb_build_array(pg_temp.l(6000, 1000, 20, 1000))));
select is(pg_temp.err(pg_temp.use('n-paid', pg_temp.k('bern'), 100)), 'DKG11 obligation another_supplier', 'C: not for another supplier''s bill');
select is(pg_temp.err(pg_temp.use('n-paid', pg_temp.k('s2'), 9760)), 'DKG11 amount above_credit', 'C: not more than is left of the credit');
select is(pg_temp.err(pg_temp.use('n-paid', pg_temp.k('late'), 6001)), 'DKG11 amount above_remaining', 'C: not more than remains of the bill');
select is(pg_temp.err(pg_temp.use('n-paid', pg_temp.k('late'), 0)), 'DKG11 amount not_positive', 'C: not nothing');
select is(pg_temp.err(pg_temp.use('n-paid', pg_temp.k('held'), 100)), 'DKX10  ', 'C: not for a bill on hold');
select is(pg_temp.err(pg_temp.use('n-paid', pg_temp.k('late'), 100, 9)), 'DK409  ', 'C: not on a stale revision');
select pg_temp.me(2);
select isnt(pg_temp.err(pg_temp.use('n-paid', pg_temp.k('late'), 100)), 'none', 'C: a plain member uses no credit');
select throws_ok(format('select public.supplier_credits_v1(%L)', pg_temp.w()), 'DKN01', null, 'C: nor reads what suppliers owe');
select pg_temp.me(1);
create temp table twice as select pg_temp.use('n-paid', pg_temp.k('late'), 6000, null, '00000000-0000-4000-8000-0000005441e1') as q;
select is((select pg_temp.run(q) from twice), (select pg_temp.run(q) from twice), 'C: the same request answers the same');
select is(pg_temp.left_of('n-paid'), '0/9759/3759', 'C: and is counted once');
select is((select concat_ws('/', r ->> 'supplier_name', r ->> 'reference', r ->> 'owed_cents', r ->> 'left_cents', r #>> '{uses,0,reference}', r #>> '{uses,0,amount_cents}')
             from jsonb_array_elements(public.supplier_credits_v1(pg_temp.w()) -> 'rows') r where r ->> 'reference' = 'N-paid'), 'Atelier Plume/N-paid/9759/3759/Late/6000',
  'C: the list says who owes, for which note, how much is left and where it was used');
select is(public.purchase_detail_v1(pg_temp.w(), pg_temp.k('n-paid')) #>> '{credit,left_cents}', '3759', 'C: the page of the note says it too');
select is((public.supplier_balances_v1(pg_temp.w()) #>> '{rows,0,remaining_cents}')::bigint, 69584 + 60000::bigint, 'C: what is owed to the supplier is not lowered by what is left');
select throws_like(format('insert into public.purchase_settlement_allocations (workspace_id, obligation_id, kind, amount_cents, credit_document_id, supplier_credit_id, request_id, actor_member_id)
  values (%L, %L, ''credit'', 3760, %L, %L, gen_random_uuid(), %L)', pg_temp.w(), (pg_temp.ob(pg_temp.k('s2'))).id, pg_temp.k('n-paid'), pg_temp.credit('n-paid'), '00000000-0000-4000-8000-0000005441c1'),
  '%never more than its amount%', 'C: the table itself holds the limit');

-- D. The hold is compared with what was billed less the notes.
select pg_temp.ordered('00000000-0000-4000-8000-0000005441b8', 8, 65957), pg_temp.ordered('00000000-0000-4000-8000-0000005441b9', 9, 100000);
select pg_temp.of_order('C1', '00000000-0000-4000-8000-0000005441b8', 75207, 15041);
select is((select concat_ws('/', j ->> 'hold_ended', j #>> '{obligation,state}', j #>> '{obligation,hold_expected_cents}', j #>> '{credit,applied_cents}')
             from pg_temp.note('CN', pg_temp.k('c1'), jsonb_build_array(pg_temp.l(6000, 1000, 20, 1000))) j), 'false/held/65957/6000', 'D: a note that does not make them agree leaves the hold, and counts');
select pg_temp.of_order('O1', '00000000-0000-4000-8000-0000005441b9', 60000, 12000);
select pg_temp.note('ON', pg_temp.k('o1'), jsonb_build_array(pg_temp.l(12000, 2000, 20, 2000)));
select pg_temp.of_order('O2', '00000000-0000-4000-8000-0000005441b9', 50000, 10000);
select is((select concat_ws('/', agrees, expected_cents) from public.purchase_variance(pg_temp.k('o2'))) || '/' || (pg_temp.ob(pg_temp.k('o2'))).state, 't/50000/open',
  'D: the next bill of the order counts the first one less its note');

select * from finish();
rollback;
