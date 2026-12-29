-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The money of the till is matched: money brought to the bank with the movement it arrived with, and a bill paid from the
-- drawer with the payment that settles it. Utrecht keeps one till here; the entries of its days stay as they are.
begin;
select plan(98);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
values (pg_temp.u(1),'00000000-0000-0000-0000-000000000000','authenticated','authenticated','1@tillbooks.test','',now(),now(),now());
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,feature_flags) values
 (pg_temp.u(101),'Utrecht','NL','EUR','Europe/Amsterdam',pg_temp.u(1),'prod','{"moneyTab":true,"services":true,"invoicing":true,"standaloneInvoicing":true,"counterReceipts":true,"counterTillSessions":true,"purchases":true,"bankImport":true,"expenses":true,"accountingBook":true,"accountingConnectors":true}');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values (pg_temp.u(201),pg_temp.u(101),pg_temp.u(1),true,true,'active');
delete from public.sites where workspace_id = pg_temp.u(101);
insert into public.sites(id,workspace_id,name,country_code,is_default) values
 (pg_temp.u(301),pg_temp.u(101),'Centrum','NL',true), (pg_temp.u(302),pg_temp.u(101),'Haven','NL',false);
insert into public.counter_tills(id,workspace_id,site_id,name) values
 (pg_temp.u(401),pg_temp.u(101),pg_temp.u(301),'Front'), (pg_temp.u(402),pg_temp.u(101),pg_temp.u(302),'Hill');
insert into public.book_accounts(id, workspace_id, issuer_site_id, code, name, account_type, is_posting)
select pg_temp.u(n), pg_temp.u(101), pg_temp.u(301), code, code, kind, true
  from (values (701,'1000','asset'),(702,'1361','asset'),(703,'1360','asset'),(704,'1400','asset'),(705,'8400','income'),
               (706,'8300','income'),(707,'1776','liability'),(708,'2020','expense'),(709,'4900','expense'),(710,'1600','liability')) a(n, code, kind);
insert into public.book_mappings(workspace_id, issuer_site_id, role, account_id, effective_from)
select pg_temp.u(101), pg_temp.u(301), role, pg_temp.u(n), '2020-01-01'
  from (values ('card_receipts',702),('clearing',703),('customers',704),('revenue',705),('revenue_goods',706),
               ('vat_output',707),('cash_difference',708),('expenses',709),('suppliers',710)) m(role, n);

-- a session, closed or open, and the close of its day
create function pg_temp.session(p_id int, p_till int, p_close int, p_day date, p_diff bigint, p_banked bigint) returns void language plpgsql as $$
begin
  if p_close is not null then
    insert into public.counter_day_closes(id, workspace_id, site_key, business_date, number, report)
    values (pg_temp.u(p_close), pg_temp.u(101), p_close::text, p_day, 'Z' || p_close, '{}');
  end if;
  insert into public.counter_till_sessions(id, workspace_id, till_id, float_minor, day_close_id, difference_minor, banked_minor, state, closed_at, counted_minor, expected_minor)
  values (pg_temp.u(p_id), pg_temp.u(101), pg_temp.u(p_till), 0, pg_temp.u(p_close), p_diff, p_banked,
          case when p_close is null then 'open' else 'closed' end, case when p_close is not null then p_day + time '20:00' end,
          case when p_close is not null then 10000 + p_diff end, case when p_close is not null then 10000 end);
end $$;
-- a receipt with its lines (percent, net, tax, supply, category) and its tenders (kind, amount, reference of the card payment)
create function pg_temp.receipt(p_id int, p_kind text, p_at timestamptz, p_session int, p_corrects int, p_lines jsonb, p_tenders jsonb) returns void language plpgsql as $$
begin
  insert into public.counter_receipts(id, workspace_id, state, kind, currency, corrects_receipt_id, number, frozen, total_minor, tax_minor,
                                      operation_id, finalized_at, till_session_id)
  select pg_temp.u(p_id), pg_temp.u(101), 'finalized', p_kind, 'EUR', pg_temp.u(p_corrects), 'R' || p_id,
         jsonb_build_object('tax_breakdown', (select jsonb_agg(jsonb_build_object('percent', l->0, 'category', coalesce(l->>4, 'S'), 'net_minor', l->1, 'tax_minor', l->2,
           'gross_minor', (l->>1)::bigint + (l->>2)::bigint)) from jsonb_array_elements(p_lines) l)),
         sum((l->>1)::bigint + (l->>2)::bigint), sum((l->>2)::bigint),
         (select o.id from public.counter_country_operations o order by o.id limit 1), p_at, pg_temp.u(p_session)
    from jsonb_array_elements(p_lines) l;
  insert into public.counter_receipt_lines(workspace_id, receipt_id, line_no, quantity, frozen, net_minor, tax_minor, gross_minor)
  select pg_temp.u(101), pg_temp.u(p_id), n, 1,
         jsonb_build_object('vat_percent', l->0, 'vat_category', coalesce(l->>4, 'S'), 'supply', l->>3, 'commercial', jsonb_build_object('supply', l->>3)),
         (l->>1)::bigint, (l->>2)::bigint, (l->>1)::bigint + (l->>2)::bigint
    from jsonb_array_elements(p_lines) with ordinality x(l, n);
  insert into public.counter_tenders(workspace_id, receipt_id, part, kind, amount_minor, provider_key, state, request_id)
  select pg_temp.u(101), pg_temp.u(p_id), n, t->>0, (t->>1)::bigint, t->>2, 'accepted', gen_random_uuid()
    from jsonb_array_elements(p_tenders) with ordinality x(t, n);
end $$;
-- the entries of the till between two days, one line each: date, kind, number, then role, debit or credit
create function pg_temp.books(p_from date, p_to date, p_site int default 301) returns text language sql as $$
  select string_agg(concat_ws(' ', p->>'date', p->>'kind', p->>'document_number',
           (select string_agg(concat(l->>'role', coalesce(':' || (l->>'qualifier'), ''), (l->>'debit_cents')::bigint - (l->>'credit_cents')::bigint), ' ' order by n)
              from jsonb_array_elements(p->'lines') with ordinality x(l, n))), ' | ' order by i)
    from jsonb_array_elements(public.compute_postings(pg_temp.u(101), pg_temp.u(p_site), p_from, p_to)->'postings') with ordinality q(p, i) $$;
create function pg_temp.blocks(p_from date, p_to date) returns text language sql as $$
  select string_agg(concat(b->>'block', ':', b->>'subject'), ' ' order by b->>'subject' collate "C")
    from jsonb_array_elements(public.compute_postings(pg_temp.u(101), pg_temp.u(301), p_from, p_to)->'blockers') b $$;
create function pg_temp.map_cash() returns void language sql as $$
  insert into public.book_mappings(workspace_id, issuer_site_id, role, account_id, effective_from)
  values (pg_temp.u(101), pg_temp.u(301), 'cash', pg_temp.u(701), '2020-01-01') $$;
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);

-- sets a moment the stamp of the system columns would put to now
create function pg_temp.at(p_table text, p_id int, p_at timestamptz) returns void language plpgsql as $$
begin
  execute format('alter table public.%I disable trigger user', p_table);
  execute format('update public.%I set created_datetime = %L, modified_datetime = greatest(modified_datetime, %L) where id = %L', p_table, p_at, p_at, pg_temp.u(p_id));
  execute format('alter table public.%I enable trigger user', p_table);
end $$;


select pg_temp.map_cash();
insert into public.book_accounts(id, workspace_id, issuer_site_id, code, name, account_type, is_posting) values (pg_temp.u(711), pg_temp.u(101), pg_temp.u(301), '1200', '1200', 'asset', true);
insert into public.book_mappings(workspace_id, issuer_site_id, role, account_id, effective_from) values (pg_temp.u(101), pg_temp.u(301), 'bank', pg_temp.u(711), '2020-01-01');
-- a second person without any right over money, and another business with a till of its own
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
values (pg_temp.u(2),'00000000-0000-0000-0000-000000000000','authenticated','authenticated','2@tillbooks.test','',now(),now(),now());
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values (pg_temp.u(202),pg_temp.u(101),pg_temp.u(2),false,false,'active');
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,feature_flags) values
 (pg_temp.u(102),'Arnhem','NL','EUR','Europe/Amsterdam',pg_temp.u(2),'prod','{"moneyTab":true}');
insert into public.counter_tills(id,workspace_id,name) values (pg_temp.u(403),pg_temp.u(102),'Theirs');
insert into public.counter_till_sessions(id, workspace_id, till_id, float_minor, banked_minor, state, closed_at, counted_minor, expected_minor, difference_minor)
values (pg_temp.u(599), pg_temp.u(102), pg_temp.u(403), 0, 5000, 'closed', now(), 5000, 5000, 0);

insert into public.bank_statements(id, workspace_id, format, account, currency, source_sha256, period_from, period_to)
values (pg_temp.u(900), pg_temp.u(101), 'camt053', 'NL91', 'EUR', repeat('e', 64), '2026-12-01', '2027-03-31');
create function pg_temp.line(p_id int, p_day date, p_cents bigint, p_currency text default 'EUR') returns void language sql as $$
  insert into public.bank_statement_lines(id, statement_id, workspace_id, account, position, booking_date, value_date, amount_cents, currency, transaction_id, reference, line_hash, state)
  values (pg_temp.u(p_id), pg_temp.u(900), pg_temp.u(101), 'NL91', p_id, p_day, p_day, p_cents, p_currency, 'T' || p_id, 'REF' || p_id, lpad(p_id::text, 64, '7'), 'open') $$;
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
create function pg_temp.match(p_line int, p_session int, p_request int) returns text language sql as $$
  select pg_temp.told(format('select concat(r->>''status'', '' '', r->>''left_cents'', case when (r->>''replayed'')::boolean then '' again'' end) from public.match_bank_line_till_deposit_v1(%L, %L, %L) r',
    pg_temp.u(p_line), pg_temp.u(p_session), pg_temp.u(p_request))) $$;
create function pg_temp.back(p_line int, p_request int) returns text language sql as $$
  select pg_temp.told(format('select concat(r->>''status'', '' '', r->>''left_cents'') from public.unmatch_bank_line_till_deposit_v1(%L, ''wrong one'', %L) r', pg_temp.u(p_line), pg_temp.u(p_request))) $$;
-- what the account for money in transit holds of one qualifier up to a day
create function pg_temp.transit(p_qualifier text, p_to date) returns bigint language sql as $$
  select coalesce(sum((l->>'debit_cents')::bigint - (l->>'credit_cents')::bigint), 0)::bigint
    from jsonb_array_elements(public.compute_postings(pg_temp.u(101), pg_temp.u(301), '2026-12-01', p_to)->'postings') p, jsonb_array_elements(p->'lines') l
   where l->>'role' = 'clearing' and l->>'qualifier' = p_qualifier $$;
create function pg_temp.waits(p_qualifier text, p_to date) returns bigint language sql as $$
  select (k->>'total_cents')::bigint from jsonb_array_elements(public.period_check_till('{"known": [], "differences": []}'::jsonb, pg_temp.u(101), pg_temp.u(301), '2026-12-01', p_to, 'Europe/Amsterdam')->'known') k
   where k->>'reason' = 'till_in_transit' and k->>'waiting' = p_qualifier $$;

-- ── money brought to the bank ──
select pg_temp.session(501, 401, 801, '2026-12-10', 0, 10000);
select pg_temp.session(502, 401, 802, '2026-12-11', 0, 20000);
select pg_temp.session(503, 401, 803, '2026-12-12', 0, 30000);
select pg_temp.session(504, 401, null, '2026-12-13', 0, 0);
create temp table days as select pg_temp.books('2026-12-10', '2026-12-12') as told;
select pg_temp.line(1001, '2026-12-14', 10000), pg_temp.line(1002, '2026-12-14', 50000), pg_temp.line(1003, '2026-12-15', 30500),
       pg_temp.line(1004, '2026-12-15', -500), pg_temp.line(1005, '2026-12-15', 100, 'USD'), pg_temp.line(1006, '2026-12-09', 20000);
create function pg_temp.offer(p_line int) returns text language sql as $$
  select string_agg(concat(c->>'day', ' ', c->>'amount_cents', case when (c->>'suggested')::boolean then ' suggested' end), ', ' order by n)
    from jsonb_array_elements(public.bank_statement_lines_v1(pg_temp.u(900))) l, jsonb_array_elements(l->'till_deposit_candidates') with ordinality x(c, n) where l->>'id' = pg_temp.u(p_line)::text $$;
select is(pg_temp.offer(1001), '2026-12-10 10000 suggested, 2026-12-12 10000, 2026-12-11 10000', 'the one deposit of the amount is suggested, the others are offered');
select is(pg_temp.offer(1006), '2026-12-11 20000, 2026-12-12 20000, 2026-12-10 10000', 'a deposit of a later day is offered and not suggested');
select is(pg_temp.offer(1004), null, 'money out is offered no deposit');
select is(pg_temp.match(1001, 501, 1), 'matched 0', 'one deposit and one movement');
select is(pg_temp.match(1001, 501, 1), 'matched 0 again', 'the same request again changes nothing');
select is(pg_temp.match(1002, 501, 2), 'DKB02 nothing_left', 'a deposit that arrived is answered once');
select is(pg_temp.match(1004, 502, 3), 'DKB02 money_out', 'money out answers no deposit');
select is(pg_temp.match(1005, 502, 4), 'DKB02 not_the_tills', 'another currency is refused');
select is(pg_temp.match(1002, 504, 5), 'DKB02 day_not_closed', 'a day that is not closed is not final');
select is(pg_temp.match(1002, 599, 6), 'DKB02 unknown', 'a session of another business is unknown');
select is(pg_temp.match(1002, 502, 7) || ', ' || pg_temp.match(1002, 503, 8), 'open 30000, matched 0', 'two deposits brought together with one movement');
select is(pg_temp.back(1002, 9), 'open 50000', 'taken back, the movement is open with all of it');
select is(pg_temp.back(1002, 10), 'DKB01 no_deposit', 'there is nothing to take back twice');
select is(pg_temp.match(1003, 503, 11), 'open 500', 'a rest of the movement stays open');
select is(pg_temp.match(1006, 502, 12), 'matched 0', 'the bank may have the money before the day is closed');
select is(pg_temp.told(format('select r->>''status'' from public.book_bank_line_v1(%L, null, null, ''interest'', %L) r', pg_temp.u(1003), pg_temp.u(13))), 'matched', 'the rest is booked with the way that exists');
select is(pg_temp.books('2026-12-10', '2026-12-12'), (select told from days), 'the entries of the days did not change');
select is(pg_temp.transit('cash_deposit', '2026-12-31'), 0::bigint, 'nothing of the three deposits stays in transit');
select is(pg_temp.waits('cash_deposit', '2026-12-31'), null, 'and the check of the period names none');
select is(pg_temp.books('2026-12-14', '2026-12-14'), '2026-12-14 till_deposit Z801 bank10000 clearing:cash_deposit-10000 | 2026-12-14 till_deposit Z802 bank20000 clearing:cash_deposit-20000'
  || ' | 2026-12-14 till_deposit Z802 bank-20000 clearing:cash_deposit20000 | 2026-12-14 till_deposit Z803 bank30000 clearing:cash_deposit-30000 | 2026-12-14 till_deposit Z803 bank-30000 clearing:cash_deposit30000',
  'on the value day bank against money in transit, and its taking-back');
select is((select p->>'bank_reference' || ' ' || (p->>'value_date') from jsonb_array_elements(public.compute_postings(pg_temp.u(101), pg_temp.u(301), '2026-12-15', '2026-12-15')->'postings') p
            where p->>'kind' = 'till_deposit'), 'REF1003 2026-12-15', 'the entry names the movement');

select pg_temp.session(505, 401, 805, '2026-12-16', 0, 9000);
select pg_temp.line(1011, '2026-12-17', 4000), pg_temp.line(1012, '2026-12-18', 4000), pg_temp.line(1013, '2027-01-04', 1000);
select is(pg_temp.match(1011, 505, 21) || ', ' || pg_temp.match(1012, 505, 22), 'matched 0, matched 0', 'one deposit in two movements');
select is(pg_temp.waits('cash_deposit', '2026-12-31'), 1000::bigint, 'the rest of the deposit is still named');
select is(pg_temp.match(1013, 505, 23), 'matched 0', 'the rest arrives in January');
select is(pg_temp.waits('cash_deposit', '2026-12-31'), 1000::bigint, 'at the end of December it was still open');
select is(pg_temp.waits('cash_deposit', '2027-01-31'), null, 'at the end of January it is not');

-- the other decisions on such a movement
create function pg_temp.kept(p_sql text) returns boolean language sql as $$ select pg_temp.told(p_sql) ~ '^(DK|42501)' $$;
select ok(pg_temp.told(format('select public.unmatch_bank_line_in_v1(%L, ''x'', %L)', pg_temp.u(1011), pg_temp.u(31))) like 'DKB01 this movement carries money brought%', 'the undoing of an older app is refused with a sentence');
select is(left(pg_temp.told(format('select public.match_bank_line_v1(%L, %L, ''full'')', pg_temp.u(1011), pg_temp.u(1))), 44), 'DKB01 this movement carries money brought to', 'no invoice is matched to it');
select ok(pg_temp.kept(format('select public.set_aside_bank_line_v1(%L, ''other'', ''x'', %L)', pg_temp.u(1011), pg_temp.u(33))), 'it is not set aside');
select ok(pg_temp.kept(format('select public.match_bank_line_supplier_credit_v1(%L, %L, %L)', pg_temp.u(1011), pg_temp.u(1), pg_temp.u(34))), 'no refund of a supplier is matched to it');
select is((select concat(x.status, x.left_cents) from public.bank_lines_standing(pg_temp.u(101), '2026-12-17', '2026-12-17') x), 'matched0', 'the sums of the statements say the same');
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(2), 'role', 'authenticated')::text, true);
select is(pg_temp.match(1012, 505, 41), '42501 you may not do this for the bank statements', 'a person without the right matches nothing');
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);

-- ── bills paid from the drawer ──
insert into public.suppliers(id, workspace_id, supplier_number, name) values (pg_temp.u(351), pg_temp.u(101), '1', 'Bakery');
create function pg_temp.bill(p_id int, p_cents bigint, p_state text default 'open', p_currency text default 'EUR', p_decided int default 202) returns void language plpgsql as $$
begin
  insert into public.purchase_documents(id, workspace_id, kind, state, currency, supplier_id, submitter_member_id, payer_kind, decided_by_member_id, original_reference, original_date)
  values (pg_temp.u(p_id), pg_temp.u(101), 'bill', case when p_state = 'draft' then 'draft' else 'approved' end, p_currency, pg_temp.u(351), pg_temp.u(202), 'unpaid',
          case when p_state <> 'draft' then pg_temp.u(p_decided) end, 'B' || p_id, '2026-12-01');
  if p_state <> 'draft' then
    insert into public.purchase_obligations(id, workspace_id, purchase_id, creditor_kind, creditor_supplier_id, amount_cents, currency, state, hold_reason)
    values (pg_temp.u(p_id + 100), pg_temp.u(101), pg_temp.u(p_id), 'supplier', pg_temp.u(351), p_cents, p_currency, p_state, case when p_state = 'held' then 'variance' else '' end);
  end if;
end $$;
-- a paid-out of the open session for a bill, on a day; answers what became of the bill
create function pg_temp.pays(p_bill int, p_cents bigint, p_request int) returns text language sql as $$
  select pg_temp.told(format('select concat(r#>>''{bill,settled}'', '' '', r#>>''{bill,amount_cents}'', r#>>''{bill,reason}'') from public.counter_cash_entry_v1(%L, %L, %L, ''paid_out'', %s, ''expense'', %L) r',
    pg_temp.u(101), pg_temp.u(p_request), pg_temp.u(504), p_cents, pg_temp.u(p_bill))) $$;
create function pg_temp.entry(p_request int) returns uuid language sql as $$ select id from public.counter_cash_entries where request_id = pg_temp.u(p_request) $$;
create function pg_temp.settle(p_paid int, p_request int) returns text language sql as $$
  select pg_temp.told(format('select concat(r->>''amount_cents'', '' '', r->>''left_cents'') from public.till_bill_settle_v1(%L, %L) r', pg_temp.entry(p_paid), pg_temp.u(p_request))) $$;
create function pg_temp.waiting() returns text language sql as $$
  select string_agg(concat(w->>'reference', ' ', w->>'left_cents', ' ' || (w->>'block'), case when jsonb_array_length(w->'payments') > 0 then ' recorded' end), ', ' order by w->>'reference')
    from jsonb_array_elements(public.till_bills_waiting_v1(pg_temp.u(101))) w $$;
create function pg_temp.reverse(p_paid int, p_request int) returns void language sql as $$
  select public.reverse_purchase_allocation_v1(a.workspace_id, a.id, o.revision, 'wrong', pg_temp.u(p_request))
    from public.till_bill_payments b join public.purchase_settlement_allocations a on a.payment_id = b.outgoing_payment_id and a.kind = 'payment'
    join public.purchase_obligations o on o.id = a.obligation_id join public.outgoing_payments p on p.id = a.payment_id
   where b.cash_entry_id = pg_temp.entry(p_paid) and p.state <> 'reversed' $$;
select pg_temp.bill(1101, 3500), pg_temp.bill(1102, 5000), pg_temp.bill(1103, 2000, 'held'), pg_temp.bill(1104, 1000, 'draft'), pg_temp.bill(1105, 800, 'open', 'USD'), pg_temp.bill(1106, 700);
select is(pg_temp.pays(1101, 3500, 51), 'true 3500', 'a bill paid at the drawer is settled in the same act');
select is(pg_temp.pays(1101, 3500, 51), 'true 3500', 'the same request again answers the same');
select is(pg_temp.pays(1102, 6000, 52), 'true 5000', 'more than remains settles what remains');
select is(pg_temp.pays(1103, 2000, 53), 'false held', 'a held bill is not settled, the paid-out stands');
select is(pg_temp.pays(1104, 1000, 54), 'false not_approved', 'nor one that is not approved');
select is(pg_temp.pays(1105, 800, 55), 'false currency', 'nor one in another currency');
select is((select count(*) from public.counter_cash_entries where session_id = pg_temp.u(504)), 5::bigint, 'every one of them is recorded in the drawer');
select is(pg_temp.waiting(), 'B1102 1000 paid, B1103 2000 held, B1104 1000 not_approved, B1105 800 currency', 'what was not settled waits with its reason');
select is(pg_temp.settle(53, 61), 'DKX10 held', 'settling keeps the rule of the held bill');
update public.purchase_obligations set state = 'open', hold_reason = '' where id = pg_temp.u(1203);
select is(pg_temp.settle(53, 62), '2000 0', 'released, it is settled');
select is(pg_temp.settle(53, 63), 'DKD01 already_recorded', 'and not twice');
select pg_temp.reverse(53, 64);
select ok(pg_temp.waiting() like '%B1103 2000,%', 'its payment reversed, the paid-out waits again');
select is(pg_temp.settle(53, 65), '2000 0', 'and is settled again');

-- a payment recorded by hand before
create temp table hand as select (public.record_supplier_payment_v1(pg_temp.u(101), pg_temp.u(1206), 700, o.revision, pg_temp.u(71), public.workspace_today(pg_temp.u(101)), 'cash') ->> 'payment_id')::uuid as id
  from public.purchase_obligations o where o.id = pg_temp.u(1206);
select is(pg_temp.pays(1106, 700, 72), 'false paid', 'a bill that is paid already is not paid again');
select ok(pg_temp.waiting() like '%B1106 700 paid recorded', 'the payment recorded by hand is offered');
select is(pg_temp.told(format('select r->>''left_cents'' from public.till_bill_link_v1(%L, (select id from hand), %L) r', pg_temp.entry(53), pg_temp.u(73))), 'DKG11 not_this_money', 'the payment of another bill is refused');
select is(pg_temp.told(format('select r->>''left_cents'' from public.till_bill_link_v1(%L, (select id from hand), %L) r', pg_temp.entry(72), pg_temp.u(74))), '0', 'linked by hand');
select pg_temp.line(1021, public.workspace_today(pg_temp.u(101)), -700);
select ok(pg_temp.told(format('select public.reconcile_bank_line_out_v1(%L, (select id from hand))', pg_temp.u(1021))) like 'DKB02 this bill was paid from the drawer%', 'no movement of the bank answers it');
select is((select jsonb_array_length(l->'outgoing_candidates') from jsonb_array_elements(public.bank_statement_lines_v1(pg_temp.u(900))) l where l->>'id' = pg_temp.u(1021)::text), 0, 'and it is offered to none');
select is(pg_temp.waiting(), 'B1102 1000 paid, B1104 1000 not_approved, B1105 800 currency', 'three still wait');

-- the books: the day of the drawer and the payments meet at what still waits
insert into public.counter_day_closes(id, workspace_id, site_key, business_date, number, report) values (pg_temp.u(804), pg_temp.u(101), '804', public.workspace_today(pg_temp.u(101)), 'Z804', '{}');
update public.counter_till_sessions set state = 'closed', closed_at = now(), counted_minor = 0, expected_minor = 0, difference_minor = 0, banked_minor = 0, day_close_id = pg_temp.u(804) where id = pg_temp.u(504);
select is(pg_temp.transit('supplier_bill', public.workspace_today(pg_temp.u(101))), 2800::bigint, 'money in transit holds only what is not settled');
select is(pg_temp.waits('supplier_bill', public.workspace_today(pg_temp.u(101))), 2800::bigint, 'the check of the period says the same');
select ok(not exists (select 1 from jsonb_array_elements(public.compute_postings(pg_temp.u(101), pg_temp.u(301), '2026-12-01', public.workspace_today(pg_temp.u(101)))->'postings') p
            where (select sum((l->>'debit_cents')::bigint - (l->>'credit_cents')::bigint) from jsonb_array_elements(p->'lines') l) <> 0), 'every entry is balanced');

-- ── every other decision on a movement that carries a deposit, with all of it taken or a part ──
insert into public.bank_accounts(id, workspace_id, name, currency) values (pg_temp.u(921), pg_temp.u(101), 'Current', 'EUR'), (pg_temp.u(922), pg_temp.u(101), 'Savings', 'EUR');
insert into public.bank_statements(id, workspace_id, format, account, currency, source_sha256, period_from, period_to)
values (pg_temp.u(910), pg_temp.u(101), 'camt053', 'NL92', 'EUR', repeat('d', 64), '2026-11-01', '2026-11-30');
insert into public.bank_statement_lines(id, statement_id, workspace_id, bank_account_id, account, position, booking_date, value_date, amount_cents, currency, transaction_id, reference, line_hash, state, resembles_line_id)
select pg_temp.u(n), pg_temp.u(910), pg_temp.u(101), pg_temp.u(acc), 'NL92', n, d, d, cents, 'EUR', 'T' || n, 'REF' || n, lpad(n::text, 64, '7'), state, case when state = 'review' then pg_temp.u(1001) end
  from (values (1041, 921, date '2026-11-20', 10000, 'open'), (1042, 921, date '2026-11-20', 5000, 'open'), (1043, 921, date '2026-11-20', -5000, 'open'),
               (1044, 922, date '2026-11-20', -5000, 'open'), (1045, 921, date '2026-11-21', 700, 'review')) x(n, acc, d, cents, state);
select pg_temp.session(511, 401, 811, '2026-11-18', 0, 10000), pg_temp.session(512, 401, 812, '2026-11-19', 0, 3000);
select is(pg_temp.match(1045, 512, 100), 'DKB01 not_open', 'a movement that waits for its review is matched to nothing');
select is(pg_temp.match(1041, 511, 101) || ', ' || pg_temp.match(1042, 512, 102), 'matched 0, open 2000', 'one movement taken whole, one in part');
select is(pg_temp.told(format(q, pg_temp.u(line), pg_temp.u(n * 10 + line))), wanted, name || case line when 1041 then ', all taken' else ', a part taken' end)
  from (values (1041), (1042)) l(line), (values
    (11, 'select public.allocate_bank_line_v1(%L, jsonb_build_array(jsonb_build_object(''invoice_id'', pg_temp.u(1), ''amount_cents'', 1, ''due_cents'', 1)), '''', %L)', 'DKB01 this movement carries money brought to the bank from the till: undo that first', 'not shared out over invoices'),
    (12, 'select public.take_bank_line_payment_v1(%L, pg_temp.u(202), %L)', 'DKB01 this movement carries money brought to the bank from the till: undo that first', 'no payment of a customer'),
    (13, 'select public.attach_bank_line_payment_v1(%L, pg_temp.u(1), %L)', 'DKB01 this movement carries money brought to the bank from the till: undo that first', 'not joined to a recorded payment'),
    (14, 'select public.link_bank_line_payout_v1(%L, pg_temp.u(1), %L)', 'DKB01 this movement is not open', 'not the arrival of a payout'),
    (15, 'select public.set_aside_bank_line_v1(%L, ''other'', ''x'', %L)', 'DKB01 this movement is not open', 'not set aside'),
    (17, 'select public.reopen_bank_line_v1(%L, ''x'', %L)', 'DKB01 this movement is neither set aside nor a payout''s arrival', 'nothing to reopen'),
    (18, 'select public.review_bank_line_v1(%L, true) where %L is not null', 'DKB01 this movement is not waiting for a review', 'nothing to review')
  ) c(n, q, wanted, name) order by line, n;
select is(pg_temp.told(format('select public.pair_bank_lines_v1(%L, %L, %L)', pg_temp.u(1044), pg_temp.u(1042), pg_temp.u(161))), 'DKB01 this movement is not open', 'no transfer between own accounts');
select is(pg_temp.told(format('select public.return_bank_line_out_v1(%L, %L, ''x'', %L)', pg_temp.u(1043), pg_temp.u(1042), pg_temp.u(162))), 'DKB01 this movement is not open', 'no payment that came back');
select is((select concat(c.lines, ' ', c.open) from public.bank_statement_counts(pg_temp.u(101)) c where c.statement_id = pg_temp.u(910)), '5 4', 'the statement counts the one that carries a rest as open');
select is((select concat(a->>'in_minor', ' ', a->>'unexplained_in_minor', ' ', a->>'recorded_in_minor') from jsonb_array_elements(public.kpi_bank_movements(pg_temp.u(101), '2026-11', '2026-11')->'accounts') a where a->>'account' = 'NL92'),
  '15700 2700 0', 'the figures of the bank leave only the rests unexplained');
select is(pg_temp.back(1042, 163) || ', ' || (select concat(c.lines, ' ', c.open) from public.bank_statement_counts(pg_temp.u(101)) c where c.statement_id = pg_temp.u(910)), 'open 5000, 5 4', 'taken back, all of it is open');
select is((select a->>'unexplained_in_minor' from jsonb_array_elements(public.kpi_bank_movements(pg_temp.u(101), '2026-11', '2026-11')->'accounts') a where a->>'account' = 'NL92'), '5700', 'and unexplained again');

-- ── the person who settles, and the money of a member ──
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
values (pg_temp.u(3),'00000000-0000-0000-0000-000000000000','authenticated','authenticated','3@tillbooks.test','',now(),now(),now());
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values (pg_temp.u(203),pg_temp.u(101),pg_temp.u(3),true,true,'active');
insert into public.setting_values(scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'purchase.payment_checker_from_units', '10');
insert into public.counter_till_sessions(id, workspace_id, till_id, float_minor, state) values (pg_temp.u(507), pg_temp.u(101), pg_temp.u(402), 0, 'open');
create or replace function pg_temp.pays(p_bill int, p_cents bigint, p_request int) returns text language sql as $$
  select pg_temp.told(format('select concat(r#>>''{bill,settled}'', '' '', r#>>''{bill,amount_cents}'', r#>>''{bill,reason}'', '' '' || (r#>>''{bill,left_cents}'')) from public.counter_cash_entry_v1(%L, %L, %L, ''paid_out'', %s, ''expense'', %L) r',
    pg_temp.u(101), pg_temp.u(p_request), pg_temp.u(507), p_cents, pg_temp.u(p_bill))) $$;
select pg_temp.bill(1107, 1500, 'open', 'EUR', 201), pg_temp.bill(1108, 6000);
select is(pg_temp.pays(1107, 1500, 171), 'false other_person', 'who approved a bill of this size does not settle it');
select is(pg_temp.settle(171, 172), 'DKG11 other_person', 'and cannot by the list either');
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(3), 'role', 'authenticated')::text, true);
select is(pg_temp.settle(171, 173), '1500 0', 'another person settles it');
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);

-- a bill of 60.00 with 20.00 recorded by hand: the drawer's 60.00 settle 40.00, and the rest is the payment by hand
create temp table hand2 as select (public.record_supplier_payment_v1(pg_temp.u(101), pg_temp.u(1208), 2000, o.revision, pg_temp.u(174), public.workspace_today(pg_temp.u(101)), 'cash') ->> 'payment_id')::uuid as id
  from public.purchase_obligations o where o.id = pg_temp.u(1208);
select is(pg_temp.pays(1108, 6000, 175), 'true 4000 2000', 'more than remains settles what remains and says what is left');
select ok(pg_temp.waiting() like '%B1108 2000 paid recorded%', 'the rest waits, with the payment recorded by hand');
select is(pg_temp.told(format('select concat(r->>''amount_cents'', '' '', r->>''left_cents'') from public.till_bill_link_v1(%L, (select id from hand2), %L) r', pg_temp.entry(175), pg_temp.u(176))), '2000 0', 'one paid-out, two payments');
select ok(pg_temp.waiting() not like '%B1108%', 'nothing of it waits');

-- the receipt of a member, paid back from the drawer
create function pg_temp.claim(p_id int, p_member int, p_cents int) returns void language plpgsql as $$
begin
  insert into public.purchase_documents(id, workspace_id, kind, state, currency, submitter_member_id, payer_kind, payer_member_id, decided_by_member_id, original_reference, original_date)
  values (pg_temp.u(p_id), pg_temp.u(101), 'member_receipt', 'approved', 'EUR', pg_temp.u(p_member), 'member', pg_temp.u(p_member), pg_temp.u(203), 'R' || p_id, '2026-12-01');
  insert into public.ledger_entries(id, workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, vat_percent)
  values (pg_temp.u(p_id + 200), pg_temp.u(101), pg_temp.u(p_member), 'credit', 'expense', p_cents, 'Coffee', '2026-12', '2026-12-01', 0);
  insert into public.purchase_obligations(id, workspace_id, purchase_id, creditor_kind, creditor_member_id, amount_cents, currency, state, legacy_member_credit_id)
  values (pg_temp.u(p_id + 100), pg_temp.u(101), pg_temp.u(p_id), 'member', pg_temp.u(p_member), p_cents, 'EUR', 'open', pg_temp.u(p_id + 200));
end $$;
select pg_temp.claim(1109, 202, 900), pg_temp.claim(1110, 201, 1200);
select is(pg_temp.pays(1109, 900, 181), 'true 900 0', 'the receipt of a member is paid back from the drawer');
select is((select concat(l.kind, ' ', l.category, ' ', l.amount_cents) from public.ledger_entries l where l.workspace_id = pg_temp.u(101) and l.member_id = pg_temp.u(202) and l.category = 'reimbursement'), 'charge reimbursement 900', 'the account of the member says so');
select is(pg_temp.pays(1110, 1200, 182), 'false other_person', 'nobody pays the own claim back');
select ok(pg_temp.settle(182, 183) like 'DKG11 other_person', 'nor by the list');

-- ── what a connection to an accounting system is given ──
insert into public.accounting_connections(id, workspace_id, issuer_site_id, target_id, auth_kind, remote_tenant_id, display_name, status, connected_at)
values (pg_temp.u(961), pg_temp.u(101), pg_temp.u(301), 'pennylane_api', 'token', '812345671', 'Books', 'connected', now());
create function pg_temp.sends(p_signs jsonb, p_kind text, p_number text, p_doc int) returns text language sql as $$
  select pg_temp.told(format('select r->>''outcome'' || '' '' || (r->>''status'') || case when r->>''error'' like ''%%[older_accounting_connect]'' then '' waits'' else '''' end
    from public.record_accounting_delivery(%L, %L, %L, ''2026-12-14'', %L, ''2026-12-01'', ''2026-12-31'', %L, ''generated'', %L, '''', 0) r',
    pg_temp.u(961), p_kind, pg_temp.u(p_doc), p_number, repeat('a', 64), p_signs)) $$;
select is(pg_temp.sends('{}', 'till_deposit', 'Z801', 971), 'in_flight failed waits', 'a version without a sign does not send money brought to the bank: it waits with the reason');
select is(pg_temp.sends('{"payment_accounts": true}', 'till_deposit', 'Z801', 971), 'existing failed waits', 'the version that sends whole entries gets the same delivery');
select is(pg_temp.sends('{"payment_accounts": true}', 'till_deposit', 'Z802', 972), 'created generated', 'and a new one without waiting');
select is(pg_temp.sends('{}', 'supplier_payment', 'B1101', 973) || ', ' || pg_temp.sends('{"payment_accounts": true}', 'supplier_payment', 'B1101', 974), 'created generated, created generated',
  'a bill paid from the drawer is an entry between two named accounts, which every version sends as it is');
select is((select string_agg(distinct concat(l->>'role', ':' || (l->>'qualifier')), ' ' order by concat(l->>'role', ':' || (l->>'qualifier')))
             from jsonb_array_elements(public.compute_postings(pg_temp.u(101), pg_temp.u(301), '2026-12-01', public.workspace_today(pg_temp.u(101)))->'postings') p, jsonb_array_elements(p->'lines') l
            where p->>'kind' in ('supplier_payment', 'reimbursement')), 'clearing:supplier_bill customers suppliers', 'none of these payments names the bank');

-- ── a closed period ──
insert into public.book_periods(workspace_id, period_from, period_to, closed_by_member_id, reason) values (pg_temp.u(101), '2027-01-01', '2027-01-31', pg_temp.u(201), 'owner');
select pg_temp.session(506, 401, 806, '2027-01-10', 0, 100);
select pg_temp.line(1031, '2027-01-11', 100);
select ok(pg_temp.match(1031, 506, 81) like 'DKB08%', 'nothing is matched inside a closed period');
select ok(pg_temp.back(1013, 82) like 'DKB06%', 'nor taken back');

select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(2), 'role', 'authenticated')::text, true);
select is(pg_temp.told(format('select public.till_bills_waiting_v1(%L)', pg_temp.u(101))), 'DKN01 you may not record outgoing payments', 'a person without the right reads no list');
select ok(pg_temp.settle(54, 91) like 'DKN01%', 'and settles nothing');
select is((select public.till_bill_settle_at_drawer(k, pg_temp.u(202), pg_temp.u(92))::text from public.counter_cash_entries k where k.id = pg_temp.entry(54)), '{"reason": "not_allowed", "settled": false}', 'the drawer says that the person may not record it');
select * from finish();
rollback;
