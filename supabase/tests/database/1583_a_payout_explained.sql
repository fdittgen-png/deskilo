-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What an online payment service pays out explains itself: two customers of Lyon paid 78.20 and 60.00 on its page, both were
-- recorded by hand, and days later 135.63 arrives. The fee of 2.57 is in the books once, whichever way it got there, and
-- the payments stay as they were recorded.
begin;
select plan(58);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select pg_temp.u(n),'00000000-0000-0000-0000-000000000000','authenticated','authenticated',n || '@payout.test','',now(),now(),now() from generate_series(1, 3) n;
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,feature_flags) values
 (pg_temp.u(101),'Lyon','FR','EUR','Europe/Paris',pg_temp.u(1),'prod','{"moneyTab":true,"services":true,"invoicing":true,"standaloneInvoicing":true,"purchases":true,"bankImport":true,"expenses":true,"accountingBook":true,"accountingConnectors":true}');
delete from public.validation_policies where workspace_id = pg_temp.u(101);
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 (pg_temp.u(201),pg_temp.u(101),pg_temp.u(1),true,true,'active'), (pg_temp.u(202),pg_temp.u(101),pg_temp.u(2),false,false,'active'), (pg_temp.u(203),pg_temp.u(101),pg_temp.u(3),false,false,'active');
delete from public.sites where workspace_id = pg_temp.u(101);
insert into public.sites(id,workspace_id,name,country_code,is_default) values (pg_temp.u(301),pg_temp.u(101),'Centre','FR',true);
insert into public.book_accounts(id, workspace_id, issuer_site_id, code, name, account_type, is_posting)
select pg_temp.u(n), pg_temp.u(101), pg_temp.u(301), code, code, kind, true
  from (values (701,'512000','asset'),(702,'411000','asset'),(703,'706000','income'),(704,'445710','liability'),(705,'627000','expense'),
               (706,'401000','liability'),(707,'530000','asset'),(708,'445660','asset')) a(n, code, kind);
insert into public.book_mappings(workspace_id, issuer_site_id, role, account_id, effective_from)
select pg_temp.u(101), pg_temp.u(301), role, pg_temp.u(n), '2020-01-01'
  from (values ('bank',701),('customers',702),('revenue',703),('vat_output',704),('expenses',705),('suppliers',706),('cash',707),('vat_input',708)) m(role, n);
insert into public.bank_statements(id, workspace_id, format, account, currency, source_sha256, period_from, period_to)
values (pg_temp.u(900), pg_temp.u(101), 'camt053', 'FR76', 'EUR', repeat('e', 64), '2026-02-01', '2026-02-28');
create function pg_temp.line(p_id int, p_day date, p_cents bigint, p_currency text default 'EUR') returns void language sql as $$
  insert into public.bank_statement_lines(id, statement_id, workspace_id, account, position, booking_date, value_date, amount_cents, currency, transaction_id, reference, line_hash, state)
  values (pg_temp.u(p_id), pg_temp.u(900), pg_temp.u(101), 'FR76', p_id, p_day, p_day, p_cents, p_currency, 'T' || p_id, 'REF' || p_id, lpad(p_id::text, 64, '7'), 'open') $$;
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);

-- what a call answers: its result, or the reason or sentence of its refusal
create function pg_temp.told(p_sql text) returns text language plpgsql as $$
declare v text; d text;
begin
  execute p_sql into v;
  return v;
exception when others then
  get stacked diagnostics d = pg_exception_detail;
  return sqlstate || ' ' || coalesce(case when d like '{%' then d::jsonb ->> 'reason' end, sqlerrm);
end $$;
-- an invoice of a customer, paid by hand on a day the way p_method says
create function pg_temp.paid(p_id int, p_member int, p_cents int, p_day date, p_method text) returns void language plpgsql as $$
begin
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, period, issued_at, kind, source, service_date, due_on)
  values (pg_temp.u(p_id), pg_temp.u(101), pg_temp.u(p_member), pg_temp.u(201), 'F' || p_id, 'F', '[]', p_cents, 'EUR', 'Customer', 'Lyon', 'Owner',
          'sig', null, p_day - 5, 'full', 'standalone', p_day - 5, p_day + 20);
  perform public.take_invoice_payment_v1(pg_temp.u(101), pg_temp.u(p_id), p_cents, p_method, p_day, '', pg_temp.u(p_id + 1000));
end $$;
create function pg_temp.credit(p_id int) returns uuid language sql as $$
  select p.payment_ledger_id from public.invoice_match_payments p where p.invoice_id = pg_temp.u(p_id) $$;
create function pg_temp.pay(p_line int, p_invoices int[], p_fee bigint, p_bill int, p_request int) returns text language sql as $$
  select pg_temp.told(format('select concat(r->>''status'', '' '', r->>''left_cents'', case when (r->>''replayed'')::boolean then '' again'' end) from public.match_bank_line_recorded_v1(%L, %L, %L, %L, %L) r',
    pg_temp.u(p_line), array(select pg_temp.credit(n) from unnest(p_invoices) n), p_fee, pg_temp.u(p_bill), pg_temp.u(p_request))) $$;
create function pg_temp.back(p_line int, p_request int, p_reason text default 'wrong one') returns text language sql as $$
  select pg_temp.told(format('select concat(r->>''status'', '' '', r->>''left_cents'', case when (r->>''replayed'')::boolean then '' again'' end) from public.unmatch_bank_line_recorded_v1(%L, %L, %L) r', pg_temp.u(p_line), p_reason, pg_temp.u(p_request))) $$;
-- what one account of the books holds over February, debit above zero
create function pg_temp.holds(p_role text) returns bigint language sql as $$
  select coalesce(sum((l->>'debit_cents')::bigint - (l->>'credit_cents')::bigint), 0)::bigint
    from jsonb_array_elements(public.compute_postings(pg_temp.u(101), pg_temp.u(301), '2026-02-01', '2026-02-28')->'postings') p, jsonb_array_elements(p->'lines') l
   where l->>'role' = p_role $$;
create function pg_temp.of_line(p_line int, p_key text) returns jsonb language sql as $$
  select l->p_key from jsonb_array_elements(public.bank_statement_lines_v1(pg_temp.u(900))) l where l->>'id' = pg_temp.u(p_line)::text $$;
-- the payments a movement names under a key: invoice, way, amount
create function pg_temp.names(p_line int, p_key text) returns text language sql as $$
  select string_agg(concat_ws(' ', x->'invoice_numbers'->>0, x->>'method', x->>'amount_cents'), ' | ' order by n)
    from jsonb_array_elements(pg_temp.of_line(p_line, p_key)) with ordinality e(x, n) $$;
create function pg_temp.stands(p_line int) returns text language sql as $$
  select s.status || ' ' || s.left_cents from public.bank_lines_standing(pg_temp.u(101), '2026-02-01', '2026-02-28') s where s.line_id = pg_temp.u(p_line) $$;

-- ── two payments recorded by hand, one payout ──
select pg_temp.paid(1, 202, 7820, '2026-02-12', 'card'), pg_temp.paid(2, 203, 6000, '2026-02-13', 'card'), pg_temp.paid(3, 203, 900, '2026-02-13', 'cash');
select pg_temp.line(1001, '2026-02-16', 13563), pg_temp.line(1002, '2026-02-16', -500), pg_temp.line(1003, '2026-02-16', 13563, 'USD'), pg_temp.line(1004, '2026-02-10', 13563),
       pg_temp.line(1005, '2026-02-17', 20000), pg_temp.line(1006, '2026-02-17', 5850);
create temp table before as select pg_temp.holds('bank') as bank, pg_temp.holds('expenses') as cost, pg_temp.holds('customers') as owed;
create temp table ledger as select * from public.ledger_entries where workspace_id = pg_temp.u(101);
create temp table paid as select * from public.invoice_match_payments where workspace_id = pg_temp.u(101);
select is(pg_temp.names(1001, 'recorded_payment_candidates'), 'F1 card 7820 | F2 card 6000', 'the payout is offered the payments recorded by hand, cash is none');
select is(pg_temp.of_line(1001, 'payout_fee_percent'), '10'::jsonb, 'and says up to which fee the business proposes them');
select is(pg_temp.names(1002, 'recorded_payment_candidates'), null, 'money out is offered none');
select is(pg_temp.names(1003, 'recorded_payment_candidates'), null, 'nor another currency');
select is(pg_temp.names(1004, 'recorded_payment_candidates'), null, 'nor a movement before the customers paid');
select is(pg_temp.pay(1001, array[1, 2], null, null, 1), 'DKB02 difference', 'a difference nobody explained is refused');
select is(pg_temp.pay(1001, array[1, 2], 200, null, 2), 'DKB02 difference', 'so is a fee that is not the difference');
select is((select count(*) from public.bank_line_entries) + (select count(*) from public.bank_line_recorded_parts), 0::bigint, 'and nothing is written');
select is(pg_temp.pay(1001, array[1, 2], 257, null, 3), 'matched 0', 'chosen together with the fee of 2.57 the movement is explained');
select is(pg_temp.stands(1001), 'matched 0', 'the list of the month says the same');
select is(pg_temp.names(1001, 'recorded_payments'), 'F1 card 7820 | F2 card 6000', 'the movement names its payments');
select is(pg_temp.names(1001, 'recorded_payment_candidates'), null, 'and is offered none any more');
select is((select concat_ws(' ', e.direction, e.amount_cents, c.code) from public.bank_line_entries e join public.expense_categories c on c.id = e.category_id), 'cost 257 bank_charges', 'the fee is booked as bank charges');
select is(pg_temp.holds('expenses') - (select cost from before), 257::bigint, 'the books hold the fee once');
select is(pg_temp.holds('bank') - (select bank from before), -257::bigint, 'the bank in the books is lower by the fee: what arrived');
select is(pg_temp.holds('customers'), (select owed from before), 'the accounts of the customers are unchanged');
select is((select count(*) from (select * from public.ledger_entries where workspace_id = pg_temp.u(101) except select * from ledger) x), 0::bigint, 'the payments stay as they were recorded');
select is((select count(*) from (select * from public.invoice_match_payments where workspace_id = pg_temp.u(101) except select * from paid) x), 0::bigint, 'and pay what they paid');
select is(pg_temp.pay(1001, array[1, 2], 257, null, 3), 'matched 0 again', 'the same request again changes nothing');
select is((select count(*) from public.bank_line_recorded_parts), 2::bigint, 'one row for each payment');
select is(pg_temp.pay(1001, array[1], 257, null, 3), 'DKG30 request_changed', 'the same request for something else is refused');
select ok(pg_temp.told(format('select public.unbook_bank_line_v1(%L, ''no'', %L)', pg_temp.u(1001), pg_temp.u(4))) like 'DKB04%', 'the fee alone is not taken back');
select ok(pg_temp.told(format('update public.bank_line_recorded_parts set amount_cents = 1 where line_id = %L', pg_temp.u(1001))) like 'DKD01%', 'what a payout holds is never edited');

-- ── a payment another payout holds ──
select is(pg_temp.names(1006, 'recorded_payment_candidates'), null, 'a payment one payout holds is not offered to another');
select is(pg_temp.pay(1006, array[2], 150, null, 11), 'DKB02 changed', 'nor taken by it');
select pg_temp.line(1007, '2026-02-17', 6000);
select is(pg_temp.of_line(1007, 'declared_candidates'), '[]'::jsonb, 'nor is a movement of its amount offered it');
select ok(pg_temp.told(format('select public.attach_bank_line_payment_v1(%L, %L, %L)', pg_temp.u(1007), pg_temp.credit(2), pg_temp.u(12))) like 'DKB01%', 'nor attached to it');

-- ── taken back ──
select is(pg_temp.back(1001, 20, ' '), 'DKB02 required', 'taking back needs a reason');
select is(pg_temp.back(1001, 21), 'open 13563', 'the match and the fee go back together');
select is(pg_temp.back(1001, 21), 'open 13563 again', 'the same request again changes nothing');
select is(pg_temp.stands(1001), 'open 13563', 'the list of the month says so');
select is(pg_temp.names(1001, 'recorded_payment_candidates'), 'F1 card 7820 | F2 card 6000', 'the payments can be chosen anew');
select is(pg_temp.holds('expenses') - (select cost from before), 0::bigint, 'the fee is no cost any more');
select is(pg_temp.back(1001, 22), 'DKB01 no_recorded_payments', 'there is nothing left to take back');

-- ── one payment, or too few ──
select is(pg_temp.pay(1005, array[1, 2], null, null, 31), 'DKB02 too_much', 'a payout larger than the payments is refused');
select is(pg_temp.pay(1006, array[2], 150, null, 32), 'matched 0', 'a payout of one payment is explained like one of several');
select is(pg_temp.pay(1006, array[1], 150, null, 33), 'DKB01 not_open', 'once');
select is(pg_temp.back(1006, 34), 'open 5850', 'and is taken back');
select is(pg_temp.pay(1002, array[1], null, null, 35), 'DKB02 money_out', 'money out is no payout');
select is(pg_temp.pay(1003, array[1, 2], 257, null, 36), 'DKB02 not_the_business', 'nor is another currency');
select is(pg_temp.pay(1001, '{}', null, null, 37), 'DKB02 required', 'nor a payout of nothing');
select is(pg_temp.pay(1001, array[1, 3], null, null, 38), 'DKB02 changed', 'cash is paid out by no service');

-- ── the fee is in the books already: a bill for bank charges, paid, that no movement paid ──
create function pg_temp.bill(p_id int, p_cents bigint, p_category text, p_paid boolean) returns void language plpgsql as $$
begin
  insert into public.purchase_documents (id, workspace_id, kind, state, currency, supplier_id, submitter_member_id, payer_kind, decided_by_member_id, original_reference, original_date, category_id)
  values (pg_temp.u(p_id), pg_temp.u(101), 'bill', 'draft', 'EUR', pg_temp.u(351), pg_temp.u(201), 'unpaid', null, 'B' || p_id, '2026-02-16',
          (select c.id from public.expense_categories c where c.workspace_id = pg_temp.u(101) and c.code = p_category));
  insert into public.purchase_lines (workspace_id, purchase_id, line_no, description, net_cents, tax_cents, gross_cents)
  values (pg_temp.u(101), pg_temp.u(p_id), 1, 'Fee', p_cents, 0, p_cents);
  update public.purchase_documents set state = 'approved', decided_by_member_id = pg_temp.u(201) where id = pg_temp.u(p_id);
  insert into public.purchase_obligations (id, workspace_id, purchase_id, creditor_kind, creditor_supplier_id, amount_cents, currency, state)
  values (pg_temp.u(p_id + 100), pg_temp.u(101), pg_temp.u(p_id), 'supplier', pg_temp.u(351), p_cents, 'EUR', 'open');
  if p_paid then
    insert into public.outgoing_payments (id, workspace_id, payee_kind, payee_supplier_id, currency, amount_cents, method, reported_paid_on, state, actor_member_id, request_id)
    values (pg_temp.u(p_id + 200), pg_temp.u(101), 'supplier', pg_temp.u(351), 'EUR', p_cents, 'bank_transfer', '2026-02-16', 'reported', pg_temp.u(201), gen_random_uuid());
    insert into public.purchase_settlement_allocations (workspace_id, obligation_id, kind, payment_id, amount_cents, actor_member_id, request_id)
    values (pg_temp.u(101), pg_temp.u(p_id + 100), 'payment', pg_temp.u(p_id + 200), p_cents, pg_temp.u(201), gen_random_uuid());
  end if;
end $$;
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(351), pg_temp.u(101), '1', 'Pay Service');
select pg_temp.bill(1101, 257, 'bank_charges', true), pg_temp.bill(1102, 257, 'bank_charges', false), pg_temp.bill(1103, 257, 'telecom', true);
select is(pg_temp.holds('bank') - (select bank from before), -514::bigint, 'the longer way: the paid bills take their amount off the bank');
select is((select string_agg(concat_ws(' ', x->>'supplier', x->>'reference', x->>'left_cents'), ' | ') from jsonb_array_elements(pg_temp.of_line(1001, 'recorded_fee_bill_candidates')) x),
  'Pay Service B1101 257', 'the paid bill for bank charges is named, the one still to pay and the one for something else are not');
create temp table with_bill as select pg_temp.holds('bank') as bank, pg_temp.holds('expenses') as cost;
select is(pg_temp.pay(1001, array[1, 2], null, 1102, 41), 'DKB02 bill_changed', 'a bill still to pay explains no fee');
select is(pg_temp.pay(1001, array[1, 2], 257, 1101, 42), 'DKB02 difference', 'the fee is booked or in a bill, never both');
select is(pg_temp.pay(1001, array[1, 2], null, 1101, 43), 'matched 0', 'the payout is explained with the fee of the bill');
select is(pg_temp.stands(1001), 'matched 0', 'the list of the month says the same');
select is(pg_temp.of_line(1001, 'recorded_fee_bill') ->> 'reference', 'B1101', 'the movement names the bill');
select is((select count(*) from public.bank_line_entries_of(pg_temp.u(1001))), 0::bigint, 'no second fee is booked');
select is((select (pg_temp.holds('bank') - bank) + (pg_temp.holds('expenses') - cost) from with_bill), 0::bigint, 'and the books are as they were');
select is(pg_temp.pay(1006, array[2], null, 1101, 44), 'DKB02 changed', 'another payout takes none of it');
select is(pg_temp.back(1001, 45), 'open 13563', 'taken back');
select is((select d.state || ' ' || (select sum(a.amount_cents) from public.purchase_settlement_allocations a where a.obligation_id = pg_temp.u(1201)) from public.purchase_documents d where d.id = pg_temp.u(1101)),
  'approved 257', 'the bill and its payment are left alone');

-- ── a closed period ──
select is(pg_temp.pay(1001, array[1, 2], 257, null, 51), 'matched 0', 'explained once more');
insert into public.book_periods(workspace_id, period_from, period_to, closed_by_member_id, reason) values (pg_temp.u(101), '2026-02-01', '2026-02-28', pg_temp.u(201), 'owner');
select ok(pg_temp.back(1001, 52) like 'DKB06%', 'nothing is taken back inside a closed period');

-- ── rights ──
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(2), 'role', 'authenticated')::text, true);
select is(split_part(pg_temp.pay(1006, array[2], 150, null, 61), ' ', 1), '42501', 'a person without the right matches nothing');
select is(split_part(pg_temp.back(1001, 62), ' ', 1), '42501', 'and takes nothing back');
select * from finish();
rollback;
