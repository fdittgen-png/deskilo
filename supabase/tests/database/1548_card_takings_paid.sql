-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What the bank pays for card sales closes the card takings of those days: Utrecht sells by card on a weekend and the bank
-- pays on Monday less its charge. Nothing is counted twice, and everything can be taken back.
begin;
select plan(55);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
values (pg_temp.u(1),'00000000-0000-0000-0000-000000000000','authenticated','authenticated','1@cardspaid.test','',now(),now(),now());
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
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
-- sets a moment the stamp of the system columns would put to now
create function pg_temp.at(p_table text, p_id int, p_at timestamptz) returns void language plpgsql as $$
begin
  execute format('alter table public.%I disable trigger user', p_table);
  execute format('update public.%I set created_datetime = %L, modified_datetime = greatest(modified_datetime, %L) where id = %L', p_table, p_at, p_at, pg_temp.u(p_id));
  execute format('alter table public.%I enable trigger user', p_table);
end $$;


insert into public.book_accounts(id, workspace_id, issuer_site_id, code, name, account_type, is_posting)
values (pg_temp.u(711), pg_temp.u(101), pg_temp.u(301), '1200', '1200', 'asset', true), (pg_temp.u(712), pg_temp.u(101), pg_temp.u(301), '1000c', '1000c', 'asset', true);
insert into public.book_mappings(workspace_id, issuer_site_id, role, account_id, effective_from)
values (pg_temp.u(101), pg_temp.u(301), 'bank', pg_temp.u(711), '2020-01-01'), (pg_temp.u(101), pg_temp.u(301), 'cash', pg_temp.u(712), '2020-01-01');
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
values (pg_temp.u(2),'00000000-0000-0000-0000-000000000000','authenticated','authenticated','2@cardspaid.test','',now(),now(),now());
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values (pg_temp.u(202),pg_temp.u(101),pg_temp.u(2),false,false,'active');
insert into public.bank_statements(id, workspace_id, format, account, currency, source_sha256, period_from, period_to)
values (pg_temp.u(900), pg_temp.u(101), 'camt053', 'NL91', 'EUR', repeat('e', 64), '2026-10-01', '2026-12-31');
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

-- the open days as the page reads them: day, till, what is left
create function pg_temp.open() returns text language sql as $$
  select string_agg(concat_ws(' ', d->>'day', nullif(d->>'till', ''), d->>'left_cents'), ' | ' order by n)
    from jsonb_array_elements(public.till_cards_open(pg_temp.u(101))) with ordinality x(d, n) $$;
-- the chosen days as the app sends them, with what is open now
create function pg_temp.days(variadic p_days date[]) returns jsonb language sql as $$
  select jsonb_agg(d order by n desc) from jsonb_array_elements(public.till_cards_open(pg_temp.u(101))) with ordinality x(d, n) where (d->>'day')::date = any (p_days) $$;
create function pg_temp.pay(p_line int, p_days jsonb, p_fee bigint, p_rest boolean, p_request int) returns text language sql as $$
  select pg_temp.told(format('select concat(r->>''status'', '' '', r->>''left_cents'', case when (r->>''replayed'')::boolean then '' again'' end) from public.match_bank_line_till_cards_v1(%L, %L, %L, %L, %L) r',
    pg_temp.u(p_line), p_days, p_fee, p_rest, pg_temp.u(p_request))) $$;
create function pg_temp.back(p_line int, p_request int) returns text language sql as $$
  select pg_temp.told(format('select concat(r->>''status'', '' '', r->>''left_cents'') from public.unmatch_bank_line_till_cards_v1(%L, ''wrong one'', %L) r', pg_temp.u(p_line), pg_temp.u(p_request))) $$;
-- what one account of the books holds after a period, debit above zero
create function pg_temp.holds(p_role text, p_qualifier text default null) returns bigint language sql as $$
  select coalesce(sum((l->>'debit_cents')::bigint - (l->>'credit_cents')::bigint), 0)::bigint
    from jsonb_array_elements(public.compute_postings(pg_temp.u(101), pg_temp.u(301), '2026-10-01', '2026-12-31')->'postings') p, jsonb_array_elements(p->'lines') l
   where l->>'role' = p_role and l->>'qualifier' is not distinct from p_qualifier $$;
create function pg_temp.of_line(p_line int, p_key text) returns jsonb language sql as $$
  select l->p_key from jsonb_array_elements(public.bank_statement_lines_v1(pg_temp.u(900))) l where l->>'id' = pg_temp.u(p_line)::text $$;
create function pg_temp.check_says() returns text language sql as $$
  select string_agg(concat_ws(' ', k->>'day', k->>'last_day', k->>'count', k->>'days', k->>'total_cents'), ' | ')
    from jsonb_array_elements(public.period_check_v1(pg_temp.u(101), pg_temp.u(301), '2026-11-01', '2026-11-30')->'postings'->'known') k where k->>'reason' = 'till_cards_unpaid' $$;

-- ── a weekend by card, paid on Monday less the charge ──
select pg_temp.session(501, 401, 801, '2026-11-14', 0, 0), pg_temp.session(502, 401, 802, '2026-11-15', 0, 0);
select pg_temp.receipt(601, 'sale', '2026-11-14 11:00+01', 501, null, '[[21,34711,7289,"goods"]]', '[["card",42000,"T-1"]]');
select pg_temp.receipt(602, 'sale', '2026-11-15 11:00+01', 502, null, '[[21,25620,5380,"goods"]]', '[["card",31000,"T-2"]]');
-- cash and a voucher of the same day are no money of the terminal
select pg_temp.receipt(603, 'sale', '2026-11-15 12:00+01', 502, null, '[[21,1000,210,"goods"]]', '[["cash",1000,null],["other",210,null]]');
select pg_temp.line(1001, '2026-11-16', 72563), pg_temp.line(1002, '2026-11-16', 72563), pg_temp.line(1003, '2026-11-16', -500), pg_temp.line(1004, '2026-11-16', 100, 'USD'),
       pg_temp.line(1005, '2026-11-16', 90000);
create temp table before as select pg_temp.holds('revenue_goods') as sold, pg_temp.holds('bank') as bank;
select is(pg_temp.open(), '2026-11-14 Front 42000 | 2026-11-15 Front 31000', 'both days are open, the oldest first, cards alone');
select is(pg_temp.of_line(1001, 'till_card_candidates'), public.till_cards_open(pg_temp.u(101)), 'the movement is offered them');
select is(pg_temp.of_line(1001, 'till_deposit_candidates'), '[]'::jsonb, 'an app that knows cash alone reads no card day as cash');
select is(pg_temp.of_line(1003, 'till_card_candidates'), '[]'::jsonb, 'money out is offered none');
select is(pg_temp.of_line(1004, 'till_card_candidates'), '[]'::jsonb, 'nor another currency');
select is(pg_temp.check_says(), '2026-11-14 2026-11-15 2 10 73000', 'the check of the month names what the bank has not paid after ten days');
select is(pg_temp.pay(1001, pg_temp.days('2026-11-14', '2026-11-15'), null, false, 1), 'DKB02 difference', 'a difference nobody chose is refused');
select is((select count(*) from public.till_card_matches), 0::bigint, 'and nothing is written');
select is(pg_temp.pay(1001, pg_temp.days('2026-11-14', '2026-11-15'), 400, false, 2), 'DKB02 difference', 'nor is a charge that does not explain all of it taken');
select is((select count(*) from public.bank_line_entries), 0::bigint, 'and no charge is left behind');
select is(pg_temp.pay(1001, pg_temp.days('2026-11-14', '2026-11-15'), 437, false, 3), 'matched 0', 'the movement pays both days, the difference is the charge');
select is(pg_temp.open(), null, 'no day is open any more');
select is(pg_temp.holds('card_receipts'), 0::bigint, 'the card receipts are at zero');
select is(pg_temp.holds('card_receipts', 'other'), 210::bigint, 'the voucher stays where it was');
select is(pg_temp.holds('bank') - (select bank from before), 72563::bigint, 'the bank holds what arrived, once');
select is(pg_temp.holds('expenses'), 437::bigint, 'the charge is a cost, once');
select is(pg_temp.holds('revenue_goods'), (select sold from before), 'the sales are unchanged');
select is((select concat_ws(' ', e.direction, e.amount_cents, c.code) from public.bank_line_entries e join public.expense_categories c on c.id = e.category_id), 'cost 437 bank_charges', 'booked as bank charges');
select is((select string_agg(concat_ws(' ', x->>'day', x->>'till', x->>'amount_cents'), ' | ') from jsonb_array_elements(pg_temp.of_line(1001, 'till_cards')) x), '2026-11-14 Front 42000 | 2026-11-15 Front 31000', 'the movement names its days');
select is((select s.status || ' ' || s.left_cents from public.bank_lines_standing(pg_temp.u(101), '2026-11-01', '2026-11-30') s where s.line_id = pg_temp.u(1001)), 'matched 0', 'the list of the month says the same');
select is(pg_temp.check_says(), null, 'the check of the month is silent');
select is(pg_temp.pay(1001, '[{"till_id": null, "day": "2026-11-14", "left_cents": 1}]', 437, false, 3), 'DKG30 request_changed', 'the same request for something else is refused');
select is((select count(*) from public.till_card_matches), 2::bigint, 'one match for each day');
select ok(pg_temp.told(format('select public.unbook_bank_line_v1(%L, ''no'', %L)', pg_temp.u(1001), pg_temp.u(4))) like 'DKB04%', 'the charge alone is not taken back');
select ok(pg_temp.told(format('update public.till_card_matches set amount_cents = 1 where line_id = %L', pg_temp.u(1001))) like 'DKD01%', 'a match is never edited');

-- ── somebody else chose the same days ──
select is(pg_temp.pay(1002, format('[{"till_id": "%s", "day": "2026-11-14", "left_cents": 42000}]', pg_temp.u(401))::jsonb, null, true, 5), 'DKB02 changed', 'the second person is refused');
select is((select count(*) from public.till_card_matches), 2::bigint, 'and gets no match');

-- ── taken back ──
select is(pg_temp.back(1001, 6), 'open 72563', 'the match and the charge go back together');
select is(pg_temp.open(), '2026-11-14 Front 42000 | 2026-11-15 Front 31000', 'both days are open again');
select is(pg_temp.holds('card_receipts') + pg_temp.holds('expenses'), 73000::bigint, 'and so are the books');
select is(pg_temp.back(1001, 7), 'DKB01 no_card_days', 'there is nothing left to take back');

-- ── more than the days hold ──
select is(pg_temp.pay(1005, pg_temp.days('2026-11-14', '2026-11-15'), null, true, 8), 'DKB02 too_much', 'more money than the days hold is refused');
select is(pg_temp.pay(1003, pg_temp.days('2026-11-14'), null, true, 9), 'DKB02 money_out', 'money out pays no day');
select is(pg_temp.pay(1004, pg_temp.days('2026-11-14'), null, true, 10), 'DKB02 not_the_tills', 'nor does another currency');
select is(pg_temp.pay(1005, '[]', null, true, 11), 'DKB02 required', 'nor no day at all');

-- ── one day in two movements ──
select pg_temp.line(1011, '2026-11-16', 20000), pg_temp.line(1012, '2026-11-17', 21900);
select is(pg_temp.pay(1011, pg_temp.days('2026-11-14'), null, true, 21), 'matched 0', 'a movement pays a part of a day');
select is(pg_temp.open(), '2026-11-14 Front 22000 | 2026-11-15 Front 31000', 'the rest stays open with its amount');
select is(pg_temp.pay(1012, pg_temp.days('2026-11-14'), 100, false, 22), 'matched 0', 'the next one pays the rest less a charge');
select is(pg_temp.open(), '2026-11-15 Front 31000', 'the day is closed');

-- ── given back by card on the day after ──
insert into public.counter_receipts(id, workspace_id, state, kind, currency, corrects_receipt_id, number, total_minor, tax_minor, finalized_at, operation_id, frozen)
values (pg_temp.u(621), pg_temp.u(101), 'finalized', 'correction', 'EUR', pg_temp.u(602), 'R621', 5000, 868, '2026-11-16 10:00+01', (select o.id from public.counter_country_operations o order by o.id limit 1), '{}');
insert into public.counter_refunds(id, workspace_id, receipt_id, part, kind, amount_minor, request_id)
values (pg_temp.u(631), pg_temp.u(101), pg_temp.u(621), 1, 'other', 5000, gen_random_uuid());
select pg_temp.at('counter_refunds', 631, '2026-11-16 10:05+01');
select is(pg_temp.open(), '2026-11-15 Front 31000 | 2026-11-16 Front -5000', 'the day of the refund stands with its minus');
select pg_temp.line(1021, '2026-11-17', 26000);
select is(pg_temp.pay(1021, pg_temp.days('2026-11-16'), null, true, 31), 'DKB02 too_much', 'a day below zero is paid by nothing alone');
select is(pg_temp.pay(1021, pg_temp.days('2026-11-15', '2026-11-16'), null, false, 32), 'matched 0', 'and is part of the sum of the days');
select is(pg_temp.open(), null, 'both are closed');
select is(pg_temp.holds('card_receipts'), 0::bigint, 'the card receipts are at zero again');

-- ── a till still open, and selling without a till ──
select pg_temp.session(503, 401, null, '2026-11-18', 0, 0);
select pg_temp.receipt(604, 'sale', '2026-11-18 11:00+01', 503, null, '[[21,1000,210,"goods"]]', '[["card",1210,"T-4"]]');
select pg_temp.receipt(605, 'sale', '2026-11-18 11:00+01', null, null, '[[21,2000,420,"goods"]]', '[["card",2420,"T-5"]]');
select is(pg_temp.open(), '2026-11-18 2420', 'a day that is not closed is not offered; without a till the day closes at midnight');
select pg_temp.line(1031, '2026-11-19', 2420);
select is(pg_temp.pay(1031, pg_temp.days('2026-11-18'), null, false, 41), 'matched 0', 'and is paid like the others');

-- ── a day three years back, never paid ──
select pg_temp.session(506, 401, 806, '2023-11-14', 0, 0);
select pg_temp.receipt(608, 'sale', '2023-11-14 11:00+01', 506, null, '[[21,1000,210,"goods"]]', '[["card",1210,"T-8"]]');
select pg_temp.line(1036, '2026-11-19', 1210);
select is(pg_temp.of_line(1036, 'till_card_candidates'), '[]'::jsonb, 'card sales of three years back are not offered to a movement of today');

-- ── how far back the days are offered is a setting ──
select pg_temp.session(505, 401, 805, '2026-08-11', 0, 0);
select pg_temp.receipt(607, 'sale', '2026-08-11 11:00+02', 505, null, '[[21,1000,210,"goods"]]', '[["card",1210,"T-7"]]');
select pg_temp.line(1035, '2026-11-19', 1210);
select is(pg_temp.of_line(1035, 'till_card_candidates'), '[]'::jsonb, 'a day 100 days before the movement is not offered');
insert into public.setting_values(scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'bank.card_days_offered', '120');
select is(pg_temp.of_line(1035, 'till_card_candidates') -> 0 ->> 'day', '2026-08-11', 'and is once the setting says 120');
insert into public.book_periods(workspace_id, period_from, period_to, closed_by_member_id, reason, till_left_out) values (pg_temp.u(101), '2026-08-01', '2026-08-31', pg_temp.u(201), 'owner', true);
select is(pg_temp.of_line(1035, 'till_card_candidates'), '[]'::jsonb, 'nor is a day the books hold without the till');

-- ── closed periods ──
select pg_temp.session(504, 401, 804, '2026-10-20', 0, 0);
select pg_temp.receipt(606, 'sale', '2026-10-20 11:00+02', 504, null, '[[21,1000,210,"goods"]]', '[["card",1210,"T-6"]]');
select pg_temp.line(1041, '2026-10-22', 1210), pg_temp.line(1042, '2026-11-02', 1210);
insert into public.book_periods(workspace_id, period_from, period_to, closed_by_member_id, reason) values (pg_temp.u(101), '2026-10-01', '2026-10-31', pg_temp.u(201), 'owner');
select ok(pg_temp.pay(1041, pg_temp.days('2026-10-20'), null, false, 51) like 'DKB08%', 'a movement inside a closed period is not matched');
select is(pg_temp.pay(1042, pg_temp.days('2026-10-20'), null, false, 52), 'matched 0', 'a day of a closed period is paid by a later movement');
insert into public.book_periods(workspace_id, period_from, period_to, closed_by_member_id, reason) values (pg_temp.u(101), '2026-11-01', '2026-11-30', pg_temp.u(201), 'owner');
select ok(pg_temp.back(1042, 53) like 'DKB06%', 'and nothing is taken back inside a closed one');

-- ── rights ──
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(2), 'role', 'authenticated')::text, true);
select is(split_part(pg_temp.pay(1005, '[]', null, true, 61), ' ', 1), '42501', 'a person without the right matches nothing');
select is(split_part(pg_temp.back(1031, 62), ' ', 1), '42501', 'and takes nothing back');
select * from finish();
rollback;
