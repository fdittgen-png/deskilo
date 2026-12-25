-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5440 / 1331: the VAT of a supplier's bill. Each case has a quarter of its own, so a sum of the return is the case:
-- A two bills by the commands, 444.00 + 256.00; B 20.00 against 68.00; C a share of 50 %; D a credit note on goods;
-- E a service paid in two parts; F a bill approved after its quarter was filed; G what an expense carries; H the date;
-- I the tax stated later; J what is left out; K another currency; L the numbers of the parts; M credit notes on services;
-- Q a bill and a credit note typed without a rate; R an invoice a linked business delivered, taken over with its lines.
-- After each case the books and the return hold the same deductible tax.
begin;
select plan(90);

insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select ('00000000-0000-4000-8000-000000544'||s)::uuid,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',s||'@billvat.test','',now(),now(),now()
  from unnest(array['0a1','0a2','0a3','0a4']) s;
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,feature_flags,invoice_legal,vat_regime) values
 ('00000000-0000-4000-8000-0000005440b1','Numa','FR','EUR','Europe/Paris','00000000-0000-4000-8000-0000005440a1','prod',
  '{"moneyTab":true,"invoicing":true,"accountingBook":true,"purchases":true,"supplyExpenses":true,"inputVat":true,"vatManagement":true,"vatDeclarations":true,"foreignCurrencyPurchases":true}',
  '{"vat_tax_point":"invoice","vat_exigibility":"invoice"}','vat_registered'),
 ('00000000-0000-4000-8000-0000005440b2','Other','FR','EUR','Europe/Paris','00000000-0000-4000-8000-0000005440a4','prod','{"moneyTab":true,"purchases":true}','{}','vat_registered');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 ('00000000-0000-4000-8000-0000005440c1','00000000-0000-4000-8000-0000005440b1','00000000-0000-4000-8000-0000005440a1',true,true,'active'),
 ('00000000-0000-4000-8000-0000005440c2','00000000-0000-4000-8000-0000005440b1','00000000-0000-4000-8000-0000005440a2',false,false,'active'),
 ('00000000-0000-4000-8000-0000005440c3','00000000-0000-4000-8000-0000005440b1','00000000-0000-4000-8000-0000005440a3',false,true,'active'),
 ('00000000-0000-4000-8000-0000005440c4','00000000-0000-4000-8000-0000005440b2','00000000-0000-4000-8000-0000005440a4',true,true,'active');
insert into public.sites(id,workspace_id,name,legal_id,country_code,is_default) values
 ('00000000-0000-4000-8000-0000005440d1','00000000-0000-4000-8000-0000005440b1','Atelier','111','FR',true);
insert into public.suppliers(id,workspace_id,supplier_number,name,status,country_code) values
 ('00000000-0000-4000-8000-0000005440f1','00000000-0000-4000-8000-0000005440b1','1','Atelier Plume','active','FR'),
 ('00000000-0000-4000-8000-0000005440f2','00000000-0000-4000-8000-0000005440b1','2','Bern AG','active','CH');

create function pg_temp.w() returns uuid language sql as $$ select '00000000-0000-4000-8000-0000005440b1'::uuid $$;
create function pg_temp.me(n int) returns void language sql as $$
  select set_config('request.jwt.claims', format('{"sub":"00000000-0000-4000-8000-0000005440a%s","role":"authenticated"}', n), true);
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
  select public.save_book_mapping(pg_temp.w(), '00000000-0000-4000-8000-0000005440d1', role,
    (public.save_book_account(pg_temp.w(), '00000000-0000-4000-8000-0000005440d1', null, code, code, kind, true, 'manual', 0) ->> 'id')::uuid, '2020-01-01', 0);
$$;
-- a line: amount, tax, rate, deductible, service
create function pg_temp.l(g int, t int, r numeric, rec int, svc boolean default false) returns jsonb language sql as $$
  select jsonb_build_object('gross_cents', g, 'net_cents', g - t, 'tax_cents', t, 'tax_rate_percent', r,
                            'recoverable_tax_cents', rec, 'is_service', svc, 'recognition_kind', 'operating');
$$;
-- an approved bill or credit note, as the decision leaves it
create function pg_temp.bill(ref text, day date, lines jsonb, kind text default 'bill', cur text default 'EUR', rate numeric default null,
                             sup text default '0f1', decided timestamptz default '2026-06-15 10:00+02') returns uuid language plpgsql as $$
declare v uuid;
begin
  insert into public.purchase_documents (workspace_id, kind, currency, supplier_id, original_reference, original_date, submitter_member_id, payer_kind)
  values (pg_temp.w(), kind, cur, ('00000000-0000-4000-8000-000000544' || sup)::uuid, ref, day, '00000000-0000-4000-8000-0000005440c1', 'unpaid') returning id into v;
  perform public.purchase_write_lines(pg_temp.w(), v, lines);
  if rate is not null then
    insert into public.document_exchange_rates (workspace_id, document_kind, document_id, currency, functional_currency, rate, rate_date, source)
    values (pg_temp.w(), 'purchase', v, cur, 'EUR', rate, day, 'manual');
  end if;
  update public.purchase_documents set state = 'pending' where id = v;
  update public.purchase_documents set state = 'approved', decided_by_member_id = '00000000-0000-4000-8000-0000005440c3', decided_at = decided,
    supplier_snapshot = (select jsonb_build_object('name', s.name, 'country_code', s.country_code) from public.suppliers s where s.id = supplier_id) where id = v;
  if kind = 'bill' then
    insert into public.purchase_obligations (workspace_id, purchase_id, creditor_kind, creditor_supplier_id, amount_cents, currency)
    select pg_temp.w(), v, 'supplier', ('00000000-0000-4000-8000-000000544' || sup)::uuid, sum(l.gross_cents), cur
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
    values (pg_temp.w(), 'supplier', '00000000-0000-4000-8000-0000005440f1', 'EUR', cents, 'bank_transfer', day, 'reported', '00000000-0000-4000-8000-0000005440c1', gen_random_uuid()) returning id into v;
  end if;
  insert into public.purchase_settlement_allocations (workspace_id, obligation_id, payment_id, credit_document_id, kind, amount_cents, request_id, actor_member_id)
  select pg_temp.w(), o.id, v, credit, case when credit is null then 'payment' else 'credit' end, cents, gen_random_uuid(), '00000000-0000-4000-8000-0000005440c1'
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
    from jsonb_array_elements(public.compute_postings(pg_temp.w(), '00000000-0000-4000-8000-0000005440d1', a, b) -> 'postings') p, jsonb_array_elements(p -> 'lines') l
   where l ->> 'role' = r;
$$;
-- the return and the books of a period, side by side
create function pg_temp.both(a date, b date) returns text language sql as $$ select pg_temp.vat(a, b) || ' ' || pg_temp.books(a, b) $$;
create function pg_temp.entries(ref text, k text) returns text language sql as $$
  select string_agg(concat_ws(' ', p ->> 'date', p ->> 'part', (select string_agg((l ->> 'role') || coalesce(':' || (l ->> 'qualifier'), '') || ' '
           || ((l ->> 'debit_cents')::bigint - (l ->> 'credit_cents')::bigint), ' ' order by n) from jsonb_array_elements(p -> 'lines') with ordinality z(l, n))), '; ' order by m)
    from jsonb_array_elements(public.compute_postings(pg_temp.w(), '00000000-0000-4000-8000-0000005440d1', '2020-01-01', '2026-12-31') -> 'postings') with ordinality x(p, m)
   where p ->> 'document_number' = ref and p ->> 'kind' = k;
$$;
create function pg_temp.out(a date, b date) returns text language sql as $$
  select string_agg(concat_ws(' ', number, reason, day, tax_cents, currency), '; ' order by number) from public.vat_input_left_out_v1(pg_temp.w(), a, b);
$$;
create temp table kept (k text primary key, v uuid);
create function pg_temp.k(p text) returns uuid language sql as $$ select v from kept where k = p $$;
create function pg_temp.qualify(p_bill uuid, p_lines jsonb, p_day date default null, p_rq uuid default gen_random_uuid(), p_ws uuid default pg_temp.w()) returns text language sql as $$
  select format('select public.qualify_purchase_tax_v1(%L, %L, %L, %L, %L)', p_ws, p_rq, p_bill, p_lines, p_day);
$$;

select pg_temp.me(1);
do $s$ begin
  perform pg_temp.map('customers','411','asset'), pg_temp.map('bank','512','asset'), pg_temp.map('revenue','706','income'),
    pg_temp.map('vat_output','44571','liability'), pg_temp.map('expenses','606','expense'), pg_temp.map('suppliers','401','liability'),
    pg_temp.map('vat_input','44566','asset'), pg_temp.map('vat_pending','44586','liability');
end $s$;

-- A. By the commands: drafted, sent, approved by a second person.
create function pg_temp.sent(ref text, p_day date, g int, t int) returns uuid language plpgsql as $$
declare v uuid;
begin
  perform pg_temp.me(1);
  v := (public.save_purchase_draft_v1(pg_temp.w(), gen_random_uuid(), 0, jsonb_build_object('kind', 'bill', 'supplier_id', '00000000-0000-4000-8000-0000005440f1',
    'original_reference', ref, 'original_date', p_day, 'lines', jsonb_build_array(pg_temp.l(g, t, 20, t)))) ->> 'purchase_id')::uuid;
  perform public.submit_purchase_v1(pg_temp.w(), v, 1, gen_random_uuid());
  perform pg_temp.me(3);
  perform public.decide_purchase_v1(pg_temp.w(), v, 1, true, '', gen_random_uuid());
  perform pg_temp.me(1);
  return v;
end $$;
insert into kept values ('a1', pg_temp.sent('A1', '2026-10-05', 266400, 44400)), ('a2', pg_temp.sent('A2', '2026-11-20', 153600, 25600));
select is((select sum(vat_cents)::bigint from public.compute_vat_return(pg_temp.w(), '2026-10-01', '2026-12-31') where direction = 'input'), 70000::bigint,
  'A: bills of 2,664.00 (VAT 444.00) and 1,536.00 (VAT 256.00) give 700.00 deductible in their quarter');
select is(pg_temp.both('2026-10-01', '2026-12-31'), '70000 70000', 'A: the books hold the same');
select is(pg_temp.entries('A1', 'supplier_bill'), '2026-10-05 expenses 222000 vat_input:standard 44400 suppliers -266400', 'A: the entry of a bill is as it was');

-- B. 68.00 due, 20.00 deductible.
insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name, issuer_name, signature, issued_at, site_id, vat_totals)
values (pg_temp.w(), '00000000-0000-4000-8000-0000005440c2', '00000000-0000-4000-8000-0000005440c1', 'INV-1', 'T', '[{"kind":"subscription","label":"s","amount_cents":40800,"vat_percent":20}]',
  40800, 'EUR', 'Ana', 'w', 'Flo', 'sig', '2026-02-05 10:00+00', '00000000-0000-4000-8000-0000005440d1', '[{"percent":20,"category":"S","gross_cents":40800,"net_cents":34000,"vat_cents":6800}]');
insert into kept values ('b', pg_temp.bill('B', '2026-02-10', jsonb_build_array(pg_temp.l(12000, 2000, 20, 2000))));
select is((select sum(case direction when 'output' then vat_cents else -vat_cents end)::bigint from public.compute_vat_return(pg_temp.w(), '2026-01-01', '2026-03-31')), 4800::bigint,
  'B: 20.00 against 68.00 leaves 48.00');
select is(pg_temp.both('2026-01-01', '2026-03-31'), '2000 2000', 'B: the books agree');

-- C. Half the tax is deductible.
insert into kept values ('c', pg_temp.bill('C', '2025-05-10', jsonb_build_array(pg_temp.l(12000, 2000, 20, 1000))));
select is(pg_temp.both('2025-04-01', '2025-06-30'), '1000 1000', 'C: a share of 50 % deducts half the tax, in the return and in the books');

-- D. A credit note on goods is negative on its own day.
insert into kept values ('d', pg_temp.bill('D', '2025-02-10', jsonb_build_array(pg_temp.l(12000, 2000, 20, 2000)))),
  ('dc', pg_temp.bill('DC', '2025-03-10', jsonb_build_array(pg_temp.l(6000, 1000, 20, 1000)), 'credit_note'));
do $s$ begin perform pg_temp.pay(pg_temp.k('d'), 6000, null, '2025-03-12 10:00+01', pg_temp.k('dc')); end $s$;
select is(pg_temp.both('2025-01-01', '2025-03-31'), '1000 1000', 'D: a credit note of 60.00 takes 10.00 back from the 20.00 of its bill');
select is(pg_temp.entries('DC', 'supplier_credit_note'), '2025-03-10 expenses -5000 vat_input:standard -1000 suppliers 6000', 'D: and is booked the other way round');

-- E. A service paid in two parts over two quarters: 1,000.00 with 166.67.
insert into kept values ('e', pg_temp.bill('E', '2024-09-01', jsonb_build_array(pg_temp.l(100000, 16667, 20, 16667, true))));
select is(pg_temp.both('2024-07-01', '2024-12-31'), '0 0', 'E: a service not paid yet deducts nothing');
select is(pg_temp.entries('E', 'supplier_bill'), '2024-09-01 expenses 83333 vat_pending 16667 suppliers -100000', 'E: its tax waits');
insert into kept values ('e1', pg_temp.pay(pg_temp.k('e'), 33333, '2024-09-20', '2024-09-21 10:00+02')), ('e2', pg_temp.pay(pg_temp.k('e'), 66667, '2024-11-10', '2024-11-11 10:00+01'));
select is(pg_temp.both('2024-07-01', '2024-09-30') || ' | ' || pg_temp.both('2024-10-01', '2024-12-31'), '5556 5556 | 11111 11111',
  'E: each payment deducts its share in its own quarter, the whole tax in sum');
select is(pg_temp.entries('E', 'vat_release'), '2024-09-20 vat_input:standard 5556 vat_pending -5556; 2024-11-10 2 vat_input:standard 11111 vat_pending -11111',
  'E: the books release it on the same days, the second with its number');
select is(pg_temp.books('2024-07-01', '2024-12-31', 'vat_pending'), 0::bigint, 'E: nothing waits once it is paid');
insert into public.purchase_settlement_allocations (workspace_id, obligation_id, payment_id, kind, amount_cents, original_allocation_id, request_id, actor_member_id)
select workspace_id, obligation_id, payment_id, 'reversal', -amount_cents, id, gen_random_uuid(), actor_member_id from public.purchase_settlement_allocations where id = pg_temp.k('e2');
select is(pg_temp.both('2024-07-01', '2024-12-31'), '5556 5556', 'E: a payment reversed deducts nothing any more');
-- the supplier's country decides: in Switzerland the tax of a service is due with the bill
insert into kept values ('ech', pg_temp.bill('ECH', '2024-05-02', jsonb_build_array(pg_temp.l(10810, 810, 8.1, 810, true)), sup => '0f2'));
select is(pg_temp.both('2024-04-01', '2024-06-30'), '810 810', 'E: a service of a country without that rule counts on the day of the bill');

-- F. A bill approved after its quarter was filed.
do $s$ declare v uuid; begin
  perform public.save_vat_declaration(pg_temp.w(), '2023-01-01', '2023-03-31');
  select id into v from public.vat_declarations where workspace_id = pg_temp.w() and period_start = '2023-01-01';
  perform public.mark_vat_declaration_submitted(v, 'manual', 'F-1');
end $s$;
insert into kept values ('f', pg_temp.bill('F', '2023-03-15', jsonb_build_array(pg_temp.l(12000, 2000, 20, 2000))));
select is((select string_agg(concat_ws(' ', direction, correction, vat_cents), ',') from public.compute_vat_return(pg_temp.w(), '2023-04-01', '2023-06-30')), 'input t 2000',
  'F: a late bill is a correction in the next return');

-- G. What a confirmed expense carries is counted with the expense, once.
insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status, decided_at, created_at) values
 ('00000000-0000-4000-8000-0000005440e1', pg_temp.w(), 'expense', 'submitted', '00000000-0000-4000-8000-0000005440c2', '00000000-0000-4000-8000-0000005440c2',
  '{"amount_cents": 6000, "category": "coffee", "note": "Coffee", "vat": {"percent": 20, "deductible_pct": 100}}', 'confirmed', '2022-08-11 10:00+00', '2022-08-10 10:00+00');
insert into kept values ('g', pg_temp.bill('G', '2022-08-11', jsonb_build_array(pg_temp.l(6000, 1000, 20, 1000))));
insert into public.purchase_sources (workspace_id, purchase_id, source_kind, source_id, role)
values (pg_temp.w(), pg_temp.k('g'), 'expense_event', gen_random_uuid(), 'origin');
select is((select string_agg(expense_id::text || ' ' || (gross_cents - net_cents), ',') from public.vat_input_amounts(pg_temp.w(), '2022-07-01', '2022-09-30')), '00000000-0000-4000-8000-0000005440e1 1000',
  'G: neither a receipt nor a bill that came from an expense is counted beside it');

-- H. A bill is sent with its date.
insert into kept select 'h', (public.save_purchase_draft_v1(pg_temp.w(), gen_random_uuid(), 0, jsonb_build_object('kind', 'bill', 'supplier_id', '00000000-0000-4000-8000-0000005440f1',
  'original_reference', 'H', 'received_on', '2026-10-05', 'lines', jsonb_build_array(pg_temp.l(1200, 200, 20, 200)))) ->> 'purchase_id')::uuid;
select is(pg_temp.err(format('select public.submit_purchase_v1(%L, %L, 1, %L)', pg_temp.w(), pg_temp.k('h'), gen_random_uuid())), 'DKG11 original_date missing', 'H: without a date it is refused, the field named');
select is((select state from public.purchase_documents where id = pg_temp.k('h')), 'draft', 'H: and stays a draft');
select is(pg_temp.err(format('select public.save_purchase_draft_v1(%L, %L, 0, %L)', pg_temp.w(), gen_random_uuid(), jsonb_build_object('kind', 'bill', 'supplier_id', '00000000-0000-4000-8000-0000005440f1',
  'lines', jsonb_build_array(pg_temp.l(1200, 200, 20, 200, true) || '{"recognition_kind":"stock"}')))), 'DKG11 lines[0].is_service not_operating', 'H: goods are no service');
select is((select bool_or(l.is_service) from public.purchase_lines l where l.purchase_id = pg_temp.k('h')), false, 'H: a line that does not say so is no service');
insert into kept values ('hu', pg_temp.bill('HU', null, jsonb_build_array(pg_temp.l(1200, 200, 20, 200)), decided => '2022-03-31 23:30+02'));
select is(pg_temp.both('2022-03-31', '2022-03-31'), '200 200', 'H: an older one without a date counts on the local day of its approval');
select is(pg_temp.out('2022-01-01', '2022-03-31'), 'HU no_date 2022-03-31 200 EUR', 'H: and is named');

-- I. The tax of an approved bill is stated later.
insert into kept values ('i', pg_temp.bill('I', null, '[{"gross_cents":266400,"net_cents":222000,"tax_cents":44400}]', decided => '2021-05-05 10:00+02'));
select is(pg_temp.both('2021-01-01', '2021-12-31'), '0 0', 'I: without rate and share it is in neither');
select is(pg_temp.out('2021-01-01', '2021-12-31'), 'I no_rate 2021-05-05 44400 EUR', 'I: and is named');
select pg_temp.me(2);
select is(pg_temp.err(pg_temp.qualify(pg_temp.k('i'), '[{"line_no":1,"tax_rate_percent":20,"tax_cents":44400,"recoverable_tax_cents":44400}]')), 'DKN01  ', 'I: a member without the right is refused');
select pg_temp.me(4);
select is(pg_temp.err(pg_temp.qualify(pg_temp.k('i'), '[{"line_no":1,"tax_rate_percent":20,"tax_cents":44400,"recoverable_tax_cents":44400}]')), 'DKN01  ', 'I: so is somebody of another workspace');
select is(pg_temp.err(pg_temp.qualify(pg_temp.k('i'), '[{"line_no":1,"tax_rate_percent":20,"tax_cents":44400,"recoverable_tax_cents":44400}]', p_ws => '00000000-0000-4000-8000-0000005440b2')),
  'DKG11 purchase unknown', 'I: who finds no such bill in their own');
select pg_temp.me(3);
select is(pg_temp.err(pg_temp.qualify(pg_temp.k('i'), '[{"line_no":1,"tax_rate_percent":20,"tax_cents":40000,"recoverable_tax_cents":40000}]')), 'DKG11 lines[0].tax_cents not_the_rate', 'I: a tax that does not follow from the rate is refused');
select is(pg_temp.err(pg_temp.qualify(pg_temp.k('i'), '[{"line_no":2,"tax_rate_percent":20,"tax_cents":1,"recoverable_tax_cents":1}]')), 'DKG11 lines[0].line_no unknown', 'I: so is a line it does not have');
select is(pg_temp.err(pg_temp.qualify(pg_temp.k('h'), '[{"line_no":1,"tax_rate_percent":20,"tax_cents":200,"recoverable_tax_cents":200}]')), 'DKD01  ', 'I: a draft is edited, not stated here');
select is(pg_temp.err(pg_temp.qualify(pg_temp.k('i'), '[]', (public.workspace_today(pg_temp.w()) + 1))), 'DKG11 original_date in_future', 'I: a date after today is refused');
select pg_temp.me(1);
select is(left(pg_temp.err(pg_temp.qualify(pg_temp.k('i'), '[{"line_no":1,"tax_rate_percent":20,"tax_cents":44400,"recoverable_tax_cents":44400}]')), 5), 'DKX11', 'I: who typed the bill leaves its tax to the second person');
select pg_temp.me(3);
create temp table asked as select pg_temp.qualify(pg_temp.k('i'), '[{"line_no":1,"tax_rate_percent":20,"tax_cents":44400,"recoverable_tax_cents":22200}]', '2021-04-30', '00000000-0000-4000-8000-0000005440aa') as q;
create temp table answers (n int, v jsonb);
create function pg_temp.ask(n int) returns void language plpgsql as $$ declare v jsonb; begin execute (select q from asked) into v; insert into answers values (n, v); end $$;
do $s$ begin perform pg_temp.ask(1); perform pg_temp.ask(2); end $s$;
select is((select count(distinct v)::int from answers), 1, 'I: the same request twice answers the same');
select is(pg_temp.err(pg_temp.qualify(pg_temp.k('i'), '[{"line_no":1,"tax_rate_percent":20,"tax_cents":44400,"recoverable_tax_cents":44400}]', '2021-04-30', '00000000-0000-4000-8000-0000005440aa')), 'DKG30  request_changed', 'I: its id serves no other request');
select is((select jsonb_agg(jsonb_build_array(payload #>> '{before,lines,0,tax_rate_percent}', payload #>> '{after,lines,0,recoverable_tax_cents}', payload #>> '{before,original_date}', payload #>> '{after,original_date}'))
             from public.events where workspace_id = pg_temp.w() and type = 'purchase_tax_qualified'), '[[null, "22200", null, "2021-04-30"]]'::jsonb, 'I: one event keeps before and after');
select is((select concat_ws(' ', gross_cents, net_cents, tax_cents, recoverable_tax_cents, nonrecoverable_tax_cents) from public.purchase_lines where purchase_id = pg_temp.k('i')), '266400 222000 44400 22200 22200', 'I: the amount is unchanged');
select is(pg_temp.both('2021-04-30', '2021-04-30'), '22200 22200', 'I: the bill is in the return and in the books, on its date');
select is(pg_temp.out('2021-01-01', '2021-12-31'), null, 'I: and no longer named');
select is(pg_temp.err(pg_temp.qualify(pg_temp.k('i'), '[]', '2021-05-01')), 'DKG11 original_date already_stated', 'I: a date once stated does not change');
select throws_like(format('update public.purchase_lines set recoverable_tax_cents = 0, nonrecoverable_tax_cents = 44400 where purchase_id = %L', pg_temp.k('i')), '%frozen%', 'I: outside the command the lines are frozen');
do $s$ begin perform set_config('deskilo.purchase_tax', pg_temp.k('i')::text, true); end $s$;
select throws_like(format('update public.purchase_lines set description = ''x'' where purchase_id = %L', pg_temp.k('i')), '%frozen%', 'I: the pass lets no other column through');
select throws_like(format('update public.purchase_lines set gross_cents = 266401, net_cents = 222001 where purchase_id = %L', pg_temp.k('i')), '%frozen%', 'I: nor the amount');
select throws_like(format('delete from public.purchase_lines where purchase_id = %L', pg_temp.k('i')), '%frozen%', 'I: nor a removal');
select throws_like(format('update public.purchase_lines set is_service = true where purchase_id = %L', pg_temp.k('a1')), '%frozen%', 'I: nor the line of another bill');
select throws_like(format('update public.purchase_documents set original_reference = ''x'' where id = %L', pg_temp.k('i')), '%frozen%', 'I: nor the document');
do $s$ begin perform set_config('deskilo.purchase_tax', '', true); end $s$;

-- J, K. What is left out, and another currency: 1,200.00 at 0.9.
insert into kept values
 ('j1', pg_temp.bill('J1', '2020-02-01', jsonb_build_array(pg_temp.l(1200, 200, null, 200)))),
 ('j2', pg_temp.bill('J2', '2020-02-02', jsonb_build_array(pg_temp.l(1200, 200, 20, null), pg_temp.l(2400, 400, 20, 400)))),
 ('j3', pg_temp.bill('J3', '2020-02-03', jsonb_build_array(pg_temp.l(1200, 200, 20, 200)), cur => 'CHF', rate => 0.9)),
 ('k', pg_temp.bill('K', '2020-05-03', jsonb_build_array(pg_temp.l(120000, 20000, 20, 20000), pg_temp.l(7, 1, 20, 1)), cur => 'CHF', rate => 0.9)),
 ('ks', pg_temp.bill('KS', '2020-08-03', jsonb_build_array(pg_temp.l(10001, 1667, 20, 1667, true)), cur => 'CHF', rate => 0.9));
delete from public.document_exchange_rates where document_id = pg_temp.k('j3');
select is(pg_temp.out('2020-01-01', '2020-03-31'), 'J1 no_rate 2020-02-01 200 EUR; J2 no_share 2020-02-02 600 EUR; J3 no_exchange_rate 2020-02-03 200 CHF', 'J: each bill left out is named with its reason, the whole of it where one line has no share');
select is(pg_temp.vat('2020-01-01', '2020-03-31'), 0::bigint, 'J: and none of it is in the return');
select is(pg_temp.both('2020-04-01', '2020-06-30'), '18001 18001', 'K: the tax counts in the currency of the business, at the rate of the document');
do $s$ begin
  perform pg_temp.pay(pg_temp.k('ks'), 3333, '2020-08-10', '2020-08-10 10:00+02'), pg_temp.pay(pg_temp.k('ks'), 3333, '2020-08-11', '2020-08-11 10:00+02'), pg_temp.pay(pg_temp.k('ks'), 3335, '2020-08-12', '2020-08-12 10:00+02');
end $s$;
select is(pg_temp.both('2020-07-01', '2020-09-30') || ' ' || pg_temp.books('2020-07-01', '2020-09-30', 'vat_pending'), '1500 1500 0', 'K: a service paid in three parts gives exactly its tax, and nothing waits');
select is(pg_temp.entries('KS', 'vat_release'), '2020-08-10 vat_input:standard 500 vat_pending -500; 2020-08-11 2 vat_input:standard 500 vat_pending -500; 2020-08-12 3 vat_input:standard 500 vat_pending -500', 'K: in parts of the converted tax');
select pg_temp.me(2);
select is(pg_temp.err($$select public.vat_input_left_out_v1(pg_temp.w(), '2020-01-01', '2020-03-31')$$), 'DKN01  ', 'J: who does not read the money does not read the list');
select pg_temp.me(1);
update public.workspaces set feature_flags = feature_flags || '{"inputVat": false}' where id = pg_temp.w();
select is(pg_temp.out('2025-04-01', '2025-06-30'), 'C input_vat_off 2025-05-10 2000 EUR', 'J: with the deduction switched off every taxed bill is named');
update public.workspaces set feature_flags = feature_flags || '{"inputVat": true}' where id = pg_temp.w();
-- a bill without a rate in a quarter already filed is named in the next one, which would correct it
insert into kept values ('j4', pg_temp.bill('J4', '2023-02-01', jsonb_build_array(pg_temp.l(1200, 200, null, null))));
select is(pg_temp.out('2023-04-01', '2023-06-30'), 'J4 no_rate 2023-02-01 200 EUR', 'J: a bill of a filed quarter is named in the return that would correct it');

-- in a month closed in the books, as the approval itself; the return already filed is corrected by the next
insert into public.book_periods (workspace_id, period_from, period_to, reason) values (pg_temp.w(), '2023-02-01', '2023-02-28', 'owner');
select pg_temp.me(3);
select is(pg_temp.err(pg_temp.qualify(pg_temp.k('j4'), '[{"line_no":1,"tax_rate_percent":20,"tax_cents":200,"recoverable_tax_cents":200}]')), 'none', 'J: a closed month does not stop the statement of a tax');
select is((select string_agg(concat_ws(' ', direction, correction, tax_point, vat_cents), ', ' order by tax_point) from public.compute_vat_return(pg_temp.w(), '2023-04-01', '2023-06-30')),
  'input t 2023-02-01 200, input t 2023-03-15 2000', 'J: which corrects the filed quarter in the next return');
-- the only person with the right states it alone, and that is recorded
update public.members set is_admin = false where id = '00000000-0000-4000-8000-0000005440c3';
select pg_temp.me(1);
select is(pg_temp.err(pg_temp.qualify(pg_temp.k('j1'), '[{"line_no":1,"tax_rate_percent":20,"tax_cents":200,"recoverable_tax_cents":200}]')), 'none', 'J: the only person who can states the tax of a bill they typed');
select is((select string_agg(concat_ws(' ', payload ->> 'what', payload ->> 'reference', payload ->> 'amount_cents'), ',') from public.events where workspace_id = pg_temp.w() and type = 'sole_decision'),
  'bill_tax_stated J1 1200', 'J: and it is recorded as decided alone');
update public.members set is_admin = true where id = '00000000-0000-4000-8000-0000005440c3';

-- O. A supplier rounds in a way of its own: one cent a line passes, two do not.
create function pg_temp.draft(ref text, t int, kind text default 'bill', original uuid default null) returns uuid language sql as $$
  select (public.save_purchase_draft_v1(pg_temp.w(), gen_random_uuid(), 0, jsonb_build_object('kind', kind, 'supplier_id', '00000000-0000-4000-8000-0000005440f1', 'original_document_id', original,
    'original_reference', ref, 'original_date', '2019-02-01', 'lines', jsonb_build_array(pg_temp.l(1200, 200, 20, 200), pg_temp.l(1000, t, 20, t)))) ->> 'purchase_id')::uuid;
$$;
insert into kept values ('o1', pg_temp.draft('O1', 168)), ('o2', pg_temp.draft('O2', 169));
select is(pg_temp.err(format('select public.submit_purchase_v1(%L, %L, 1, %L)', pg_temp.w(), pg_temp.k('o1'), gen_random_uuid())), 'none', 'O: a bill with a line one cent off is sent');
select is(pg_temp.err(format('select public.submit_purchase_v1(%L, %L, 1, %L)', pg_temp.w(), pg_temp.k('o2'), gen_random_uuid())), 'DKG11 lines[1].tax_cents not_the_rate', 'O: two cents off is refused, the line named');
select pg_temp.me(3);
do $s$ begin perform public.decide_purchase_v1(pg_temp.w(), pg_temp.k('o1'), 1, true, '', gen_random_uuid()); end $s$;
select pg_temp.me(1);
insert into kept values ('oc', pg_temp.draft('OC', 169, 'credit_note', pg_temp.k('o1')));
select pg_temp.me(3);
select is(pg_temp.err(format('select public.apply_supplier_credit_note_v1(%L, %L, 1, %L)', pg_temp.w(), pg_temp.k('oc'), gen_random_uuid())), 'DKG11 lines[1].tax_cents not_the_rate', 'O: so is a credit note set against its bill');
insert into kept values ('o3', pg_temp.bill('O3', '2020-12-01', jsonb_build_array(pg_temp.l(12000, 2002, 20, 2002))));
select is(pg_temp.err(pg_temp.qualify(pg_temp.k('o3'), '[{"line_no":1,"tax_rate_percent":20,"tax_cents":1998,"recoverable_tax_cents":1998}]')), 'DKG11 lines[0].tax_cents not_the_rate', 'O: nor is it stated later');
select is(pg_temp.both('2020-10-01', '2020-12-31') || ' ' || pg_temp.out('2020-10-01', '2020-12-31'), '0 0 O3 tax_not_rate 2020-12-01 2002 EUR', 'O: an older bill further off is in neither and is named');
select is(pg_temp.err(pg_temp.qualify(pg_temp.k('o3'), '[{"line_no":1,"tax_rate_percent":20,"tax_cents":2001,"recoverable_tax_cents":2001}]')), 'none', 'O: stated within a cent it is taken');
select is(pg_temp.both('2020-10-01', '2020-12-31'), '2001 2001', 'O: and counts');
select pg_temp.me(1);

-- Q. A bill typed with its VAT and without a rate, as the form of the app sends it: it is sent, approved and credited like
-- any other, and the return names it until its tax is stated. Only a rate that is there is compared with the tax.
create function pg_temp.typed(ref text, lines jsonb, kind text default 'bill', original uuid default null) returns uuid language sql as $$
  select (public.save_purchase_draft_v1(pg_temp.w(), gen_random_uuid(), 0, jsonb_build_object('kind', kind, 'supplier_id', '00000000-0000-4000-8000-0000005440f1', 'original_document_id', original,
    'original_reference', ref, 'original_date', '2018-02-01', 'lines', lines)) ->> 'purchase_id')::uuid;
$$;
create function pg_temp.send(p_bill uuid) returns text language sql as $$
  select pg_temp.err(format('select public.submit_purchase_v1(%L, %L, 1, %L)', pg_temp.w(), p_bill, gen_random_uuid()));
$$;
insert into kept values ('q1', pg_temp.typed('Q1', '[{"gross_cents": 12000, "net_cents": 10000, "tax_cents": 2000, "recognition_kind": "operating"}]')),
  ('q2', pg_temp.typed('Q2', jsonb_build_array('{"gross_cents": 12000, "net_cents": 10000, "tax_cents": 2000}'::jsonb, pg_temp.l(1000, 169, 20, 169)))),
  ('q3', pg_temp.typed('Q3', jsonb_build_array(pg_temp.l(12000, 2000, 0, 0))));
select is(pg_temp.send(pg_temp.k('q1')), 'none', 'Q: a bill with VAT and without a rate is sent');
select is(pg_temp.send(pg_temp.k('q2')), 'DKG11 lines[1].tax_cents not_the_rate', 'Q: beside such a line a wrong rate is still refused, its own line named');
select is(pg_temp.send(pg_temp.k('q3')), 'DKG11 lines[0].tax_cents not_the_rate', 'Q: a rate of 0 with a tax contradicts itself and is refused');
select pg_temp.me(3);
select is(pg_temp.err(format('select public.decide_purchase_v1(%L, %L, 1, true, '''', %L)', pg_temp.w(), pg_temp.k('q1'), gen_random_uuid())), 'none', 'Q: the bill without a rate is approved');
select is((select d.state || ' ' || o.amount_cents from public.purchase_documents d join public.purchase_obligations o on o.purchase_id = d.id where d.id = pg_temp.k('q1')), 'approved 12000', 'Q: and owed');
select pg_temp.me(1);
insert into kept values ('qc', pg_temp.typed('QC', '[{"gross_cents": 6000, "net_cents": 5000, "tax_cents": 1000, "recognition_kind": "operating"}]', 'credit_note', pg_temp.k('q1')));
select pg_temp.me(3);
select is(pg_temp.err(format('select public.apply_supplier_credit_note_v1(%L, %L, 1, %L)', pg_temp.w(), pg_temp.k('qc'), gen_random_uuid())), 'none', 'Q: a credit note without a rate is set against its bill');
select is(pg_temp.both('2018-01-01', '2018-03-31') || ' ' || pg_temp.out('2018-01-01', '2018-03-31'), '0 0 Q1 no_rate 2018-02-01 2000 EUR; QC no_rate 2018-02-01 -1000 EUR', 'Q: nothing is deducted for either, and the return names both');
select pg_temp.me(1);

-- L. Two parts, then a third recorded later with an earlier day: the first two keep their numbers and their amounts.
insert into kept values ('l', pg_temp.bill('L', '2021-07-01', jsonb_build_array(pg_temp.l(12000, 2000, 20, 2000, true))));
do $s$ begin perform pg_temp.pay(pg_temp.k('l'), 3000, '2021-07-10', '2021-07-10 10:00+02'), pg_temp.pay(pg_temp.k('l'), 3000, '2021-07-20', '2021-07-20 10:00+02'); end $s$;
select is(pg_temp.entries('L', 'vat_release'), '2021-07-10 vat_input:standard 500 vat_pending -500; 2021-07-20 2 vat_input:standard 500 vat_pending -500', 'L: a purchase, two parts');
do $s$ begin perform pg_temp.pay(pg_temp.k('l'), 6000, '2021-07-05', '2021-07-30 10:00+02'); end $s$;
select is(pg_temp.entries('L', 'vat_release'), '2021-07-05 3 vat_input:standard 1000 vat_pending -1000; 2021-07-10 vat_input:standard 500 vat_pending -500; 2021-07-20 2 vat_input:standard 500 vat_pending -500',
  'L: a third recorded later with an earlier day has number 3, the others keep theirs');
update public.workspaces set invoice_legal = '{}' where id = pg_temp.w();
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name, issuer_name, signature, issued_at, site_id, vat_totals)
values ('00000000-0000-4000-8000-0000005440e2', pg_temp.w(), '00000000-0000-4000-8000-0000005440c2', '00000000-0000-4000-8000-0000005440c1', 'CN-1', 'T', '[{"kind":"adjustment","label":"s","amount_cents":-12000,"vat_percent":20}]',
  -12000, 'EUR', 'Ana', 'w', 'Flo', 'sig', '2021-10-05 10:00+00', '00000000-0000-4000-8000-0000005440d1', '[{"percent":20,"category":"S","gross_cents":-12000,"net_cents":-10000,"vat_cents":-2000}]');
insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, matched_at) values (pg_temp.w(), '00000000-0000-4000-8000-0000005440e2', 6000, 'refunded', '2021-10-20 10:00+00');
create function pg_temp.back(cents int, day timestamptz, at timestamptz) returns void language plpgsql as $$
declare v uuid;
begin
  insert into public.credit_note_refunds (workspace_id, invoice_id, member_id, amount_cents, paid_at, status, way, by_name)
  values (pg_temp.w(), '00000000-0000-4000-8000-0000005440e2', '00000000-0000-4000-8000-0000005440c2', cents, day, 'confirmed', 'transfer', 'Owner') returning id into v;
  set local session_replication_role = replica;
  update public.credit_note_refunds set created_datetime = at where id = v;
  set local session_replication_role = origin;
end
$$;
do $s$ begin perform pg_temp.back(3000, '2021-10-10 10:00+00', '2021-10-10 10:00+00'), pg_temp.back(3000, '2021-10-20 10:00+00', '2021-10-20 10:00+00'); end $s$;
select is(pg_temp.entries('CN-1', 'vat_release'), '2021-10-10 vat_pending -500 vat_output:standard 500; 2021-10-20 2 vat_pending -500 vat_output:standard 500', 'L: a credit note paid back in two parts');
update public.invoice_matches set paid_cents = 12000 where invoice_id = '00000000-0000-4000-8000-0000005440e2';
do $s$ begin perform pg_temp.back(6000, '2021-10-07 10:00+00', '2021-10-30 10:00+00'); end $s$;
select is(pg_temp.entries('CN-1', 'vat_release'), '2021-10-07 3 vat_pending -1000 vat_output:standard 1000; 2021-10-10 vat_pending -500 vat_output:standard 500; 2021-10-20 2 vat_pending -500 vat_output:standard 500',
  'L: a third part with an earlier day leaves the first two their numbers');

-- M. A credit note on a service that is not paid: it settles a part of the bill, and gives that part back.
insert into kept values ('m', pg_temp.bill('M', '2022-10-01', jsonb_build_array(pg_temp.l(12000, 2000, 20, 2000, true)))),
  ('mc', pg_temp.bill('MC', '2022-10-15', jsonb_build_array(pg_temp.l(6000, 1000, 20, 1000, true)), 'credit_note'));
do $s$ begin perform pg_temp.pay(pg_temp.k('m'), 6000, null, '2022-10-20 10:00+02', pg_temp.k('mc')); end $s$;
select is(pg_temp.both('2022-10-01', '2022-12-31') || ' ' || pg_temp.books('2022-10-01', '2022-12-31', 'vat_pending'), '0 0 1000', 'M: set against an unpaid bill it gives zero in sum; the rest of the tax waits');
select is(pg_temp.entries('MC', 'vat_release'), '2022-10-20 vat_input:standard -1000 vat_pending 1000', 'M: its own release is negative, on the day it was set against the bill');
do $s$ begin perform pg_temp.pay(pg_temp.k('m'), 6000, '2022-12-01', '2022-12-01 10:00+01'); end $s$;
select is(pg_temp.both('2022-10-01', '2022-12-31') || ' ' || pg_temp.books('2022-10-01', '2022-12-31', 'vat_pending'), '1000 1000 0', 'M: the rest paid, the tax of what was paid is deducted');

-- P. Money that came before the bill: it counts with the bill, not before it.
insert into kept values ('p', pg_temp.bill('P', '2024-03-20', jsonb_build_array(pg_temp.l(12000, 2000, 20, 2000, true))));
do $s$ begin perform pg_temp.pay(pg_temp.k('p'), 5000, '2024-03-10', '2024-03-10 10:00+01'); end $s$;
select is(pg_temp.both('2024-03-01', '2024-03-19') || ' | ' || pg_temp.both('2024-03-20', '2024-03-20'), '0 0 | 833 833', 'P: a payment before the bill deducts on the day of the bill');
do $s$ begin perform pg_temp.pay(pg_temp.k('p'), 3000, '2024-03-20', '2024-03-20 10:00+01'); perform pg_temp.pay(pg_temp.k('p'), 4000, '2024-03-25', '2024-03-25 10:00+01'); end $s$;
select is(pg_temp.entries('P', 'vat_release'), '2024-03-20 vat_input:standard 1333 vat_pending -1333; 2024-03-25 3 vat_input:standard 667 vat_pending -667',
  'P: with one of that day it is one entry; the third keeps its number');

-- Q. What the app reads of a purchase, and the books of an export, follow the same day.
select is((select concat_ws(' ', x ->> 'booked_on', x ->> 'service_tax_waits', x ->> 'credit_applied', x -> 'settlements') from public.purchase_detail_v1(pg_temp.w(), pg_temp.k('p')) x),
  '2024-03-20 true false [{"day": "2024-03-10", "amount_cents": 5000}, {"day": "2024-03-20", "amount_cents": 3000}, {"day": "2024-03-25", "amount_cents": 4000}]',
  'Q: the reading of a bill says its day, that its tax waits and what settled it, as recorded');
select is((select concat_ws(' ', x ->> 'credit_applied', x -> 'settlements') from public.purchase_detail_v1(pg_temp.w(), pg_temp.k('mc')) x),
  'true [{"day": "2022-10-20", "amount_cents": 6000}]', 'Q: that of a credit note, when it was set against its bill');
select is((select string_agg(p ->> 'original_reference' || ' ' || (p ->> 'booked_on'), ', ' order by p ->> 'original_reference')
             from jsonb_array_elements(public.accounting_source_snapshot_v1(pg_temp.w(), '2022-03-31', '2022-03-31') -> 'purchases') p),
  'HU 2022-03-31', 'Q: an undated bill is in the books of an export on the day of its approval');
select is((select string_agg(p ->> 'id', ',' order by p ->> 'id')
             from jsonb_array_elements(public.accounting_source_snapshot_v1(pg_temp.w(), '2022-01-01', '2022-12-31') -> 'purchases') p),
  (select string_agg(p ->> 'document_id', ',' order by p ->> 'document_id')
     from jsonb_array_elements(public.compute_postings(pg_temp.w(), '00000000-0000-4000-8000-0000005440d1', '2022-01-01', '2022-12-31') -> 'postings') p
    where p ->> 'kind' in ('supplier_bill', 'supplier_credit_note', 'member_receipt')), 'Q: the ledger and the books of an export name the same documents');

-- R. Goods of 2,664.00 with VAT 444.00 are invoiced by a linked business, taken over with the lines as delivered, and approved.
do $r$ declare v_entry jsonb; v jsonb; begin
  update public.workspaces set feature_flags = '{"moneyTab":true,"invoicing":true,"billingCustomers":true}' where id = '00000000-0000-4000-8000-0000005440b2';
  insert into public.members (id, workspace_id, status) values ('00000000-0000-4000-8000-0000005440c9', '00000000-0000-4000-8000-0000005440b2', 'customer');
  insert into public.billing_party_links (workspace_id, member_id, target_workspace_id, state, request_id, requested_by, decided_at)
  values ('00000000-0000-4000-8000-0000005440b2', '00000000-0000-4000-8000-0000005440c9', pg_temp.w(), 'confirmed', gen_random_uuid(), '00000000-0000-4000-8000-0000005440c4', now());
  insert into public.party_links (workspace_id, subject_kind, supplier_id, target_workspace_id, state, request_id, requested_by, decided_at)
  values (pg_temp.w(), 'supplier', '00000000-0000-4000-8000-0000005440f1', '00000000-0000-4000-8000-0000005440b2', 'confirmed', gen_random_uuid(), '00000000-0000-4000-8000-0000005440c1', now());
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name, issuer_name, signature,
                               kind, period, issued_at, due_on, service_date, vat_totals, parties, source)
  values ('00000000-0000-4000-8000-0000005440e9', '00000000-0000-4000-8000-0000005440b2', '00000000-0000-4000-8000-0000005440c9', '00000000-0000-4000-8000-0000005440c4', 'R1', 't',
          '[{"kind": "service", "label": "Desks", "quantity": 1, "amount_cents": 266400, "vat_percent": 20, "supply": "goods"}]', 266400, 'EUR', 'Numa', 'Other', 'O', 'sig', 'full', null, '2025-11-05 12:00+01', '2025-12-05', '2025-11-05',
          '[{"percent": 20, "gross_cents": 266400, "net_cents": 222000, "vat_cents": 44400}]', '{"seller": {"name": "Other", "country": "FR"}}', 'standalone');
  perform pg_temp.me(4), public.deliver_linked_invoice_v1('00000000-0000-4000-8000-0000005440e9', gen_random_uuid());
  perform pg_temp.me(1);
  v_entry := public.einvoice_inbox_entry_v1((select i.id from public.einvoice_inbox i where i.workspace_id = pg_temp.w() and i.invoice_number = 'R1'));
  v := public.take_over_einvoice_v1(pg_temp.w(), (v_entry ->> 'id')::uuid, jsonb_build_object('original_reference', v_entry ->> 'invoice_number', 'original_date', v_entry ->> 'issue_date',
    'lines', (select jsonb_agg(jsonb_build_object('description', l ->> 'text', 'gross_cents', (l ->> 'net_cents')::int + (l ->> 'tax_cents')::int, 'net_cents', l -> 'net_cents',
      'tax_cents', l -> 'tax_cents', 'tax_rate_percent', l -> 'vat_percent', 'recoverable_tax_cents', l -> 'tax_cents', 'is_service', l ->> 'supply' = 'service', 'recognition_kind', 'operating'))
      from jsonb_array_elements(v_entry -> 'lines') l)), gen_random_uuid());
  insert into kept values ('r', (v ->> 'purchase_id')::uuid);
  perform public.submit_purchase_v1(pg_temp.w(), pg_temp.k('r'), 1, gen_random_uuid());
end $r$;
select set_config('t.r', (select sum(vat_cents) from public.compute_vat_return(pg_temp.w(), '2025-10-01', '2025-12-31') where direction = 'input')::text, true);
select is(pg_temp.both('2025-10-01', '2025-12-31'), '0 0', 'R: a delivered invoice that is a draft or waits for approval gives nothing yet');
do $r$ begin perform pg_temp.me(3), public.decide_purchase_v1(pg_temp.w(), pg_temp.k('r'), 1, true, '', gen_random_uuid()); perform pg_temp.me(1); end $r$;
select is((select sum(vat_cents)::bigint from public.compute_vat_return(pg_temp.w(), '2025-10-01', '2025-12-31') where direction = 'input') - current_setting('t.r')::bigint, 44400::bigint,
  'R: with the approval the return has 444.00 more to deduct');
select is(pg_temp.both('2025-10-01', '2025-12-31'), '44400 44400', 'R: the books hold the same');

-- N. The internal readings answer nobody directly.
select is((select count(*)::int from unnest(array['purchase_settlements', 'purchase_tax_country', 'purchase_tax_lines', 'purchase_tax_points', 'invoice_payment_numbers', 'purchase_tax_off_rate', 'purchase_check_rates', 'vat_input_amounts']) n
            join pg_proc p on p.proname = n and p.pronamespace = 'public'::regnamespace where has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('anon', p.oid, 'execute')), 0,
  'N: no signed-in person calls an internal reading');
select ok(not has_function_privilege('anon', 'public.qualify_purchase_tax_v1(uuid, uuid, uuid, jsonb, date)', 'execute') and not has_function_privilege('anon', 'public.vat_input_left_out_v1(uuid, date, date)', 'execute'), 'N: nor does anybody signed out call the two commands');

select * from finish();
rollback;
