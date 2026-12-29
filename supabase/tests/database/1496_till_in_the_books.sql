-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The till in the books. Utrecht has two sites with a till on each; its default site keeps the accounts.
--   12 December: a service of 100.00 and goods of 10.00 net, 90.00 in cash and 39.70 by card, 2.00 missing when counted.
--   31 January: goods and a service at one rate, corrected and given back on 1 February without a sale; and a sale at
--   23:59 in a session closed at 00:05. 5 February: a day at the second site that is not closed.
begin;
select plan(55);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
values (pg_temp.u(1),'00000000-0000-0000-0000-000000000000','authenticated','authenticated','1@tillbooks.test','',now(),now(),now());
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,feature_flags) values
 (pg_temp.u(101),'Utrecht','DE','EUR','Europe/Amsterdam',pg_temp.u(1),'prod','{"moneyTab":true,"services":true,"invoicing":true,"standaloneInvoicing":true,"counterReceipts":true,"counterTillSessions":true}');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values (pg_temp.u(201),pg_temp.u(101),pg_temp.u(1),true,true,'active');
delete from public.sites where workspace_id = pg_temp.u(101);
insert into public.sites(id,workspace_id,name,country_code,is_default) values
 (pg_temp.u(301),pg_temp.u(101),'Centrum','DE',true), (pg_temp.u(302),pg_temp.u(101),'Haven','DE',false);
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

select is(pg_temp.books('2026-12-01', '2026-12-31'), null, 'a business without a sale at the till has no entry of it');

select pg_temp.session(501, 401, 801, '2026-12-12', -200, 0);
select pg_temp.receipt(601, 'sale', '2026-12-12 10:00+01', 501, null, '[[19, 10000, 1900, "service"]]', '[["cash", 9000], ["other", 2900]]');
select pg_temp.receipt(602, 'sale', '2026-12-12 11:00+01', 501, null, '[[7, 1000, 70, "goods"]]', '[["other", 1070]]');
select is(pg_temp.blocks('2026-12-01', '2026-12-31'), 'unmappedRole:cash', 'without an account for cash the export is refused and names it');
select pg_temp.map_cash();
select is(pg_temp.blocks('2026-12-01', '2026-12-31'), null, 'with the account nothing blocks');
select is(pg_temp.books('2026-12-01', '2026-12-31'),
  '2026-12-12 till_day Z801 cash9000 card_receipts:other3970 revenue:standard-10000 vat_output:standard-1900 revenue_goods:reduced-1000 vat_output:reduced-70 cash_difference200 cash-200',
  'the day of the table: goods and services on their own accounts, the missing money on its own');
select is(pg_temp.books('2026-12-01', '2026-12-31'), pg_temp.books('2026-12-12', '2026-12-12'), 'read again, the same');
select is((select p->'receipts' from jsonb_array_elements(public.compute_postings(pg_temp.u(101), pg_temp.u(301), '2026-12-01', '2026-12-31')->'postings') p),
  '{"first": "R601", "last": "R602", "count": 2}'::jsonb, 'the entry names the first and the last receipt and their number');

select pg_temp.session(511, 401, 811, '2027-01-31', 0, 5000);
select pg_temp.receipt(611, 'sale', '2027-01-31 12:00+01', 511, null, '[[19, 2000, 380, "goods"], [19, 3000, 570, "service"]]', '[["other", 5950]]');
select pg_temp.session(512, 401, 812, '2027-02-01', 100, 0);
select pg_temp.receipt(612, 'sale', '2027-01-31 23:59+01', 512, null, '[[19, 100, 19, "service"]]', '[["cash", 119]]');
select pg_temp.receipt(613, 'sale', '2027-02-01 00:03+01', 512, null, '[[7, 100, 7, "service"]]', '[["cash", 107]]');
create temp table january as select pg_temp.books('2027-01-01', '2027-01-31') as told;
select is((select told from january),
  '2027-01-31 till_day Z811 card_receipts:other5950 revenue:standard-3000 vat_output:standard-570 revenue_goods:standard-2000 vat_output:standard-380 clearing:cash_deposit5000 cash-5000'
  || ' | 2027-01-31 till_day Z812 cash119 revenue:standard-100 vat_output:standard-19',
  'a sale at 23:59 is revenue of January though its session closed on 1 February');
select is(pg_temp.books('2027-02-01', '2027-02-01'),
  '2027-02-01 till_day Z812 cash107 revenue:reduced-100 vat_output:reduced-7 cash_difference-100 cash100',
  'the rest of that session stands on 1 February, and the surplus once');
select is((select sum((l->>'debit_cents')::bigint - (l->>'credit_cents')::bigint)::bigint
             from jsonb_array_elements(public.compute_postings(pg_temp.u(101), pg_temp.u(301), '2027-01-31', '2027-02-01')->'postings') p, jsonb_array_elements(p->'lines') l
            where p->>'document_number' = 'Z812' and l->>'role' = 'cash'), 326::bigint, 'both days together give the cash of the session');

select pg_temp.receipt(621, 'correction', '2027-02-01 10:00+01', null, 611, '[[19, 2000, 380, "goods"]]', '[]');
insert into public.counter_refunds(id, workspace_id, receipt_id, part, kind, amount_minor, request_id)
values (pg_temp.u(631), pg_temp.u(101), pg_temp.u(621), 1, 'other', 2380, gen_random_uuid());
select pg_temp.at('counter_refunds', 631, '2027-02-01 10:05+01');
select is(pg_temp.books('2027-01-01', '2027-01-31'), (select told from january), 'a correction in February leaves January as it was');
select is((select string_agg(p, ' | ' order by p) from regexp_split_to_table(pg_temp.books('2027-02-01', '2027-02-01'), ' \| ') p where p !~ 'till_day'),
  '2027-02-01 till_correction R621 revenue_goods:standard2000 vat_output:standard380 customers-2380'
  || ' | 2027-02-01 till_refund R621 customers2380 card_receipts:other-2380', 'one revenue and tax adjustment, one movement of the card');

select pg_temp.session(521, 402, null, null, null, null);
select pg_temp.receipt(641, 'sale', '2027-02-05 10:00+01', 521, null, '[[19, 100, 19, "service"]]', '[["cash", 119]]');
select is(pg_temp.books('2027-02-05', '2027-02-05', 302), null, 'a day that is not closed is not posted');
select is((select d - 'currency' from jsonb_array_elements(public.period_check_v1(pg_temp.u(101), pg_temp.u(302), '2027-02-01', '2027-02-28') #> '{postings,differences}') d
            where d->>'reason' = 'till_day_open'),
  '{"reason": "till_day_open", "day": "2027-02-05", "till": "Hill", "count": 1, "total_cents": 119}'::jsonb, 'the check names the day and the till');
select is((select count(*) from jsonb_array_elements(public.period_check_v1(pg_temp.u(101), pg_temp.u(301), '2027-02-01', '2027-02-28') #> '{postings,differences}') d
            where d->>'reason' = 'till_day_open'), 0::bigint, 'the other site hears nothing of it');
select is((select d->>'number' || ' ' || (d->>'day') || ' ' || (d->>'close_day') from jsonb_array_elements(
             public.period_check_v1(pg_temp.u(101), pg_temp.u(301), '2027-01-01', '2027-01-31') #> '{postings,known}') d where d->>'reason' = 'till_day_other_date'),
  'Z812 2027-01-31 2027-02-01', 'the check explains the two dates of the session over midnight');
select is((select sale_count::text || ' ' || sale_minor from public.till_sales_not_in_books_v1(pg_temp.u(101), '2027-02-01', '2027-02-28', pg_temp.u(302))), '1 119',
  'only the open day is still left out of the books');
select is((select count(*) from public.till_sales_not_in_books_v1(pg_temp.u(101), '2026-12-01', '2027-01-31')), 0::bigint, 'the closed days are not');
select is((select sale_count from public.till_sales_not_in_documents_v1(pg_temp.u(101), '2026-12-01', '2027-01-31')), 4::bigint, 'and the files written from the documents hold none of them');

select pg_temp.session(531, 401, 831, '2026-12-20', 0, 0);
insert into public.counter_cash_entries(id, workspace_id, session_id, kind, amount_minor, reason, request_id) values
 (pg_temp.u(632), pg_temp.u(101), pg_temp.u(531), 'paid_in', 700, 'change', gen_random_uuid()),
 (pg_temp.u(633), pg_temp.u(101), pg_temp.u(531), 'paid_out', 300, 'expense', gen_random_uuid());
select pg_temp.at('counter_cash_entries', 632, '2026-12-20 09:00+01'), pg_temp.at('counter_cash_entries', 633, '2026-12-20 10:00+01');
select is(pg_temp.books('2026-12-20', '2026-12-20'),
  '2026-12-20 till_day Z831 clearing:change-700 expenses300 cash400', 'paid in waits on money in transit, an expense is a cost');

select pg_temp.receipt(651, 'sale', '2026-11-03 10:00+01', null, null, '[[19, 100, 19, "service"]]', '[["cash", 119]]');
select pg_temp.receipt(652, 'sale', '2026-11-03 11:00+01', null, null, '[[19, 200, 38, "service"]]', '[["cash", 238]]');
select is(pg_temp.books('2026-11-01', '2026-11-30'),
  '2026-11-03 till_day R651 cash357 revenue:standard-300 vat_output:standard-57', 'a till without sessions is posted once its day is over');
select is((select count(*) from jsonb_array_elements(public.compute_postings(pg_temp.u(101), pg_temp.u(301), '2026-11-01', '2027-02-28')->'postings') p
            where (select sum((l->>'debit_cents')::bigint - (l->>'credit_cents')::bigint) from jsonb_array_elements(p->'lines') l) <> 0), 0::bigint, 'every entry is balanced');

insert into public.book_periods(id, workspace_id, period_from, period_to, closed_at, reason, till_left_out)
values (pg_temp.u(901), pg_temp.u(101), '2026-12-01', '2026-12-31', '2027-01-02', 'owner', true);
select is(pg_temp.books('2026-12-01', '2026-12-31'), null, 'a period closed before the change stays as it was filed');
select is((select sale_count from public.till_sales_not_in_books_v1(pg_temp.u(101), '2026-12-01', '2026-12-31')), 2::bigint, 'and its sales are said to be left out');
update public.book_periods set reopened_at = now(), reopened_by_member_id = pg_temp.u(201) where id = pg_temp.u(901);
select matches(pg_temp.books('2026-12-01', '2026-12-31'), 'till_day Z801', 'reopened, it has the till');

-- October is closed on 2 November; the day of 30 October is closed at the till only on 4 November
insert into public.book_periods(id, workspace_id, period_from, period_to, closed_at, reason)
values (pg_temp.u(902), pg_temp.u(101), '2026-10-01', '2026-10-31', '2026-11-02', 'owner');
select pg_temp.session(541, 401, 841, '2026-10-30', 0, 0);
select pg_temp.at('counter_day_closes', 841, '2026-11-04 09:00+01');
select pg_temp.receipt(661, 'sale', '2026-10-30 10:00+01', 541, null, '[[19, 100, 19, "service"]]', '[["cash", 119]]');
select is(pg_temp.books('2026-10-01', '2026-10-31'), null, 'a closed month takes no entry of a day closed later');
select is(pg_temp.books('2026-11-04', '2026-11-04'), '2026-11-04 till_day Z841 cash119 revenue:standard-100 vat_output:standard-19',
  'it stands on the day it became final');

-- what is paid by card, given back, refused and paid out of the drawer
select pg_temp.session(551, 401, 851, '2027-03-01', 0, 0);
select pg_temp.receipt(671, 'sale', '2027-03-01 10:00+01', 551, null, '[[19, 100, 19, "service"]]', '[["cash", 50], ["card", 69, "AB23CD"]]');
select pg_temp.receipt(672, 'sale', '2027-03-01 11:00+01', 551, null, '[[19, 1000, 190, "service"]]', '[["card", 1000, "EF45GH"], ["card", 190]]');
select is(pg_temp.books('2027-03-01', '2027-03-01'), '2027-03-01 till_day Z851 cash50 card_receipts1259 revenue:standard-1100 vat_output:standard-209',
  'the card payments of a day are one sum: the reference of a single payment names no account');
select pg_temp.session(552, 401, 852, '2027-03-02', 0, 0);
select pg_temp.receipt(673, 'correction', '2027-03-02 10:00+01', null, 671, '[[19, 100, 19, "service"]]', '[]');
select pg_temp.receipt(674, 'correction', '2027-03-02 10:00+01', null, 672, '[[19, 100, 19, "service"]]', '[]');
insert into public.counter_refunds(id, workspace_id, receipt_id, part, kind, amount_minor, till_session_id, request_id)
values (pg_temp.u(634), pg_temp.u(101), pg_temp.u(673), 1, 'cash', 119, pg_temp.u(552), gen_random_uuid()),
       (pg_temp.u(635), pg_temp.u(101), pg_temp.u(674), 1, 'other', 119, null, gen_random_uuid());
select pg_temp.at('counter_refunds', 634, '2027-03-02 10:05+01'), pg_temp.at('counter_refunds', 635, '2027-03-02 10:05+01');
select is((select string_agg(p, ' | ' order by p collate "C") from regexp_split_to_table(pg_temp.books('2027-03-02', '2027-03-02'), ' \| ') p),
  '2027-03-02 till_correction R673 revenue:standard100 vat_output:standard19 customers-119 | 2027-03-02 till_correction R674 revenue:standard100 vat_output:standard19 customers-119'
  || ' | 2027-03-02 till_day Z852 customers119 cash-119 | 2027-03-02 till_refund R674 customers119 card_receipts-119',
  'cash given back leaves the drawer in the entry of its session, a card is given back by itself');
select pg_temp.session(553, 401, 853, '2027-03-03', 0, 0);
insert into public.counter_offline_sales(workspace_id, till_session_id, seq, request_id, digest, occurred_at, offline_since, state, reason, cash_given_minor, change_minor, body)
values (pg_temp.u(101), pg_temp.u(553), 1, gen_random_uuid(), 'x', '2027-03-03 10:00+01', '2027-03-03 09:00+01', 'refused', 'price', 1000, 200, '{}');
select is(pg_temp.books('2027-03-03', '2027-03-03'), '2027-03-03 till_day Z853 clearing:refused_sale-800 cash800', 'the cash of a refused offline sale waits on money in transit');
select pg_temp.session(554, 401, 854, '2027-03-04', 0, 0);
insert into public.purchase_documents(id, workspace_id, kind, currency, original_reference, original_date, submitter_member_id, payer_kind, payer_member_id) values
 (pg_temp.u(636), pg_temp.u(101), 'bill', 'EUR', 'B1', '2027-03-04', pg_temp.u(201), 'unpaid', null),
 (pg_temp.u(637), pg_temp.u(101), 'member_receipt', 'EUR', 'B2', '2027-03-04', pg_temp.u(201), 'member', pg_temp.u(201));
insert into public.counter_cash_entries(id, workspace_id, session_id, kind, amount_minor, reason, purchase_document_id, request_id) values
 (pg_temp.u(638), pg_temp.u(101), pg_temp.u(554), 'paid_out', 500, 'expense', pg_temp.u(636), gen_random_uuid()),
 (pg_temp.u(639), pg_temp.u(101), pg_temp.u(554), 'paid_out', 300, 'other', pg_temp.u(637), gen_random_uuid());
select pg_temp.at('counter_cash_entries', 638, '2027-03-04 09:00+01'), pg_temp.at('counter_cash_entries', 639, '2027-03-04 09:10+01');
select is(pg_temp.books('2027-03-04', '2027-03-04'), '2027-03-04 till_day Z854 clearing:supplier_bill800 cash-800',
  'a bill or a receipt paid from the drawer waits on money in transit: its payment may be recorded as well');
select pg_temp.session(555, 401, 855, '2027-03-05', 0, 0);
select pg_temp.receipt(675, 'sale', '2027-03-05 10:00+01', 555, null, '[[0, 2500, 0, "service", "E"]]', '[["cash", 2500]]');
select is((select string_agg(l->>'role' || ((l->>'debit_cents')::bigint - (l->>'credit_cents')::bigint), ' ' order by n)
             from jsonb_array_elements(public.compute_postings(pg_temp.u(101), pg_temp.u(301), '2027-03-05', '2027-03-05')->'postings') p, jsonb_array_elements(p->'lines') with ordinality x(l, n)),
  'cash2500 revenue-2500', 'a business that states no VAT has revenue and no tax line');

-- A session over midnight, closed at the till itself: the entries of both days together are its report.
select pg_temp.session(556, 401, null, null, null, null);
select pg_temp.receipt(676, 'sale', '2026-08-31 23:10+02', 556, null, '[[19, 1000, 190, "service"], [7, 333, 23, "goods"]]', '[["cash", 1000], ["card", 546, "JK67LM"]]');
select pg_temp.receipt(677, 'sale', '2026-09-01 00:20+02', 556, null, '[[19, 205, 39, "goods"]]', '[["other", 244]]');
select pg_temp.receipt(678, 'sale', '2026-09-01 00:40+02', 556, null, '[[7, 101, 7, "service"], [0, 500, 0, "service", "E"]]', '[["cash", 608]]');
update public.counter_till_sessions set state = 'closed', opened_at = '2026-08-31 18:00+02', closed_at = '2026-09-01 01:00+02', counted_minor = 1600, expected_minor = 1608,
       difference_minor = -8, banked_minor = 1500 where id = pg_temp.u(556);
create temp table over_midnight as
select public.counter_day_close_v1(pg_temp.u(101), gen_random_uuid(), pg_temp.u(301), '2026-09-01') -> 'report' as report;
create temp table night_lines as
select p->>'date' as day, p->>'part' as part, l->>'role' as role, l->>'qualifier' as qualifier, (l->>'debit_cents')::bigint - (l->>'credit_cents')::bigint as amount
  from jsonb_array_elements(public.compute_postings(pg_temp.u(101), pg_temp.u(301), '2026-08-31', '2026-09-01')->'postings') p, jsonb_array_elements(p->'lines') l;
select is((select jsonb_object_agg(g.qualifier, g.sums) from (
             select coalesce(qualifier, 'exempt') as qualifier, jsonb_build_array(-sum(amount) filter (where role like 'revenue%'), coalesce(-sum(amount) filter (where role = 'vat_output'), 0)) as sums
               from night_lines where role like 'revenue%' or role = 'vat_output' group by 1) g),
  (select jsonb_object_agg(case b->>'percent' when '19' then 'standard' when '7' then 'reduced' else coalesce(nullif(public.posting_rate_group('DE', 0, 'E', '2026-09-01'), ''), 'exempt') end,
            jsonb_build_array((b->>'net_minor')::bigint, (b->>'tax_minor')::bigint)) from over_midnight, jsonb_array_elements(report->'sales_by_rate') b),
  'both days together are the report of the session, rate by rate');
select is((select jsonb_build_object('card', sum(amount) filter (where role = 'card_receipts' and qualifier is null), 'other', sum(amount) filter (where qualifier = 'other'),
             'cash', sum(amount) filter (where role in ('cash', 'cash_difference') or qualifier = 'cash_deposit')) from night_lines),
  (select jsonb_object_agg(t.key, t.value::bigint) from over_midnight, jsonb_each_text(report->'sales_by_tender') t), 'and way of paying by way of paying');
select is((select string_agg(distinct concat(day, ' ', part), ', ') from night_lines), '2026-08-31 , 2026-09-01 2', 'two entries, the second one is part 2');
select is((select string_agg(p->>'part', ',') from jsonb_array_elements(public.compute_postings(pg_temp.u(101), pg_temp.u(301), '2026-09-01', '2026-09-30')->'postings') p), '2',
  'and is part 2 as well where only its own month is asked for');

-- two corrections of one sale and two refunds of one of them on one day; the later refund was written first
select pg_temp.session(558, 401, 858, '2027-03-09', 0, 0);
select pg_temp.receipt(681, 'sale', '2027-03-09 10:00+01', 558, null, '[[19, 200, 38, "service"]]', '[["card", 238]]');
select pg_temp.receipt(682, 'correction', '2027-03-10 09:00+01', null, 681, '[[19, 100, 19, "service"]]', '[]');
select pg_temp.receipt(683, 'correction', '2027-03-10 09:00+01', null, 681, '[[19, 100, 19, "service"]]', '[]');
insert into public.counter_refunds(id, workspace_id, receipt_id, part, kind, amount_minor, request_id)
values (pg_temp.u(641), pg_temp.u(101), pg_temp.u(682), 1, 'other', 50, gen_random_uuid()),
       (pg_temp.u(642), pg_temp.u(101), pg_temp.u(682), 2, 'other', 69, gen_random_uuid());
select pg_temp.at('counter_refunds', 641, '2027-03-10 12:00+01'), pg_temp.at('counter_refunds', 642, '2027-03-10 11:00+01');
create function pg_temp.numbered(p_kind text) returns text language sql as $$
  select string_agg(p->>'document_number' || ' ' || coalesce(p->>'part', '1') || ' ' || (p#>>'{lines,0,debit_cents}'), ', ' order by n)
    from jsonb_array_elements(public.compute_postings(pg_temp.u(101), pg_temp.u(301), '2027-03-10', '2027-03-10')->'postings') with ordinality x(p, n)
   where p->>'kind' = p_kind $$;
select is(pg_temp.numbered('till_refund'), 'R682 1 69, R682 2 50', 'two refunds of one correction stand in the order they were given, each a part');
select is(pg_temp.numbered('till_correction'), 'R682 1 100, R683 1 100', 'two corrections of one sale have a number each');

-- the account of a cash reason: an owner's withdrawal is equity
update public.workspaces set feature_flags = feature_flags || '{"accountingBook": true, "counterCashReasons": true}' where id = pg_temp.u(101);
insert into public.book_accounts(id, workspace_id, issuer_site_id, code, name, account_type, is_posting) values
 (pg_temp.u(721), pg_temp.u(101), pg_temp.u(301), '1800', 'Private withdrawals', 'equity', true),
 (pg_temp.u(722), pg_temp.u(101), pg_temp.u(301), '4930', 'Office supplies', 'expense', true);
insert into public.counter_cash_reasons(workspace_id, code, builtin, name, processes, sort_order) values
 (pg_temp.u(101), 'owner_withdrawal', false, 'Owner''s withdrawal', '{paid_in,paid_out}', 100);
create function pg_temp.reason_account(p_reason text, p_account int, p_from date) returns jsonb language sql as $$
  select public.save_book_mapping(pg_temp.u(101), pg_temp.u(301), 'cash_reason:' || p_reason, pg_temp.u(p_account), p_from, 0) $$;
create function pg_temp.drawer(p_id int, p_session int, p_kind text, p_amount bigint, p_reason text, p_at timestamptz) returns void language plpgsql as $$
begin
  insert into public.counter_cash_entries(id, workspace_id, session_id, kind, amount_minor, reason, request_id)
  values (pg_temp.u(p_id), pg_temp.u(101), pg_temp.u(p_session), p_kind, p_amount, p_reason, gen_random_uuid());
  perform pg_temp.at('counter_cash_entries', p_id, p_at);
end $$;
-- what the check of a period names as left on money in transit
create function pg_temp.waiting(p_from date, p_to date) returns text language sql as $$
  select string_agg(concat(coalesce(k->>'cash_reason', k->>'waiting'), ' ', k->>'total_cents', ' ' || (k->>'name')), ', ' order by n)
    from jsonb_array_elements(public.period_check_v1(pg_temp.u(101), pg_temp.u(301), p_from, p_to) #> '{postings,known}') with ordinality x(k, n)
   where k->>'reason' = 'till_in_transit' $$;
select pg_temp.session(559, 401, 859, '2027-03-14', 0, 0), pg_temp.session(560, 401, 860, '2027-03-15', 0, 0);
select pg_temp.drawer(651, 559, 'paid_out', 7000, 'owner_withdrawal', '2027-03-14 10:00+01'), pg_temp.drawer(652, 560, 'paid_out', 30000, 'owner_withdrawal', '2027-03-15 10:00+01'),
       pg_temp.drawer(653, 560, 'paid_out', 500, 'other', '2027-03-15 10:10+01'), pg_temp.drawer(654, 560, 'paid_out', 1200, 'expense', '2027-03-15 10:20+01');
create temp table before_accounts as select pg_temp.waiting('2027-03-01', '2027-03-31') as told;
select is(pg_temp.books('2027-03-15', '2027-03-15'),
  '2027-03-15 till_day Z860 clearing:other500 clearing:owner_withdrawal30000 expenses1200 cash-31700', 'without an account the money of a reason stays on money in transit');
select is((select told ~ 'owner_withdrawal 37000 Owner''s withdrawal' from before_accounts), true, 'and the check of the period names the reason and what waits');
select is(pg_temp.waiting('2027-01-31', '2027-01-31'), 'change -700, cash_deposit 6500', 'money brought to the bank is named as well');
select throws_ok($$ select pg_temp.reason_account('owner_withdrawal', 705, '2027-03-15') $$, 'DKL13',
  'money put into or taken out of the drawer is no sale: a cash reason takes no revenue account', 'a revenue account is refused in plain words');
select throws_ok($$ select pg_temp.reason_account('nobody', 721, '2027-03-15') $$, 'DKL13', 'no such reason in this business', 'an unknown reason takes no account');
select throws_ok($$ select public.save_book_mapping(pg_temp.u(101), pg_temp.u(301), 'cash_reason', pg_temp.u(721), '2027-03-15', 0) $$, '22023', 'unknown role', 'nor do all reasons at once');
select lives_ok($$ select pg_temp.reason_account('owner_withdrawal', 721, '2027-03-15'), pg_temp.reason_account('expense', 722, '2027-03-15') $$, 'an equity account and a cost are taken');
select is(pg_temp.books('2027-03-15', '2027-03-15'),
  '2027-03-15 till_day Z860 clearing:other500 cash_reason:owner_withdrawal30000 cash_reason:expense1200 cash-31700', 'the money goes to the account of its reason');
select is((select string_agg(l->>'account_code', ',' order by n) from jsonb_array_elements(public.compute_postings(pg_temp.u(101), pg_temp.u(301), '2027-03-15', '2027-03-15') #> '{postings,0,lines}') with ordinality x(l, n)),
  '1360,1800,4930,1000', 'the withdrawal stands on equity');
select is(pg_temp.books('2027-03-14', '2027-03-14'), '2027-03-14 till_day Z859 clearing:owner_withdrawal7000 cash-7000', 'the day before the account holds stays as it was');
select is(pg_temp.waiting('2027-03-01', '2027-03-31'), replace((select told from before_accounts), 'owner_withdrawal 37000', 'owner_withdrawal 7000'), 'only what waits is named');
select pg_temp.reason_account('other', 703, '2027-03-15');
select is(pg_temp.books('2027-03-15', '2027-03-15') ~ 'clearing:other500', true, 'a reason that names the account of the money in transit waits there like one without');
insert into public.book_periods(id, workspace_id, period_from, period_to, closed_at, reason)
values (pg_temp.u(921), pg_temp.u(101), '2027-03-01', '2027-03-31', now(), 'owner');
select throws_ok($$ select pg_temp.reason_account('change', 721, '2027-03-31') $$, 'DKL13',
  'the account of a cash reason holds from a day after the closed periods: what was filed does not change', 'a closed period does not change by it');
update public.book_periods set reopened_at = now(), reopened_by_member_id = pg_temp.u(201) where id = pg_temp.u(921);

-- a till that names no site, in a business without a default site
update public.sites set is_default = false where workspace_id = pg_temp.u(101);
insert into public.counter_tills(id, workspace_id, site_id, name) values (pg_temp.u(403), pg_temp.u(101), null, 'Market');
select pg_temp.session(557, 403, 857, '2027-04-01', 0, 0);
select pg_temp.receipt(679, 'sale', '2027-04-01 10:00+02', 557, null, '[[19, 100, 19, "service"]]', '[["cash", 119]]');
select is(pg_temp.books('2027-04-01', '2027-04-30'), null, 'a day at a till nobody answers for is in no issuer''s books');
select is(pg_temp.blocks('2027-04-01', '2027-04-30'), 'documents_without_issuer:Z857', 'and does not vanish: the export is refused and names its close');
-- the suggested charts: a number where the country's sources agree on one, none where they do not
create function pg_temp.chart(p_country text) returns text language sql as $$
  select string_agg((value->>'role') || ' ' || (value->>'account'), ', ' order by key collate "C")
    from public.tax_reference where domain = 'account_map' and country = p_country and key ~ '^coa/3[0-9]-' $$;
select is(pg_temp.chart('DE'), 'cash 1000, card_receipts 1363, cash_difference 2300, clearing:cash_deposit 1364', 'the German chart names the four accounts of the till');
select is(pg_temp.chart('PT') || '; ' || coalesce(pg_temp.chart('IT'), 'none'), 'cash 11; none', 'where no number is agreed on the chart names none');
select is((select string_agg(country || ' ' || (value->>'role') || ' ' || (value->>'account'), ', ' order by country collate "C", key collate "C")
             from public.tax_reference where domain = 'account_map' and key in ('saf_t/cash', 'saf_t/card_receipts', 'saf_t/cash_difference')),
          'AT card_receipts 2885, AT cash 2700, AT cash_difference 7840, LU cash 516, NO card_receipts 1570, NO cash 1900, NO cash_difference 7700, RO card_receipts 5125, RO cash 5311, RO cash_difference 6588',
          'a SAF-T file states the till under the numbers of the official lists; Luxembourg''s has one for the cash alone');
select * from finish();
rollback;
