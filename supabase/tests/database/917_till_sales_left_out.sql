-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What the books, the VAT return and the sales report leave out of the till, by the business's own days.
--   Utrecht (101): two sites, a till on each and a receipt without a till. December 2026 holds, at the default site, sales of
--   100.00 and 29.70 and a correction of 9.70; at the second site a sale of 50.00; without a till a sale of 5.00.
--   Outside it, or never in it: a sale at 00:30 on 1 January in Utrecht (still December in UTC), a sale at 23:30 on
--   30 November in UTC (already December in Utrecht, so inside), a draft, and an invoice paid at the till.
--   Leiden (102): sales before and after the business changed its currency. Delft (103): no till.
begin;
select plan(20);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select pg_temp.u(s),'00000000-0000-0000-0000-000000000000','authenticated','authenticated',s||'@tillout.test','',now(),now(),now()
  from generate_series(1, 4) s;
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,feature_flags) values
 (pg_temp.u(101),'Utrecht','NL','EUR','Europe/Amsterdam',pg_temp.u(1),'prod','{"moneyTab":true,"counterReceipts":true}'),
 (pg_temp.u(102),'Leiden','NL','EUR','Europe/Amsterdam',pg_temp.u(1),'prod','{"moneyTab":true}'),
 (pg_temp.u(103),'Delft','NL','EUR','Europe/Amsterdam',pg_temp.u(1),'prod','{"moneyTab":true}');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 (pg_temp.u(201),pg_temp.u(101),pg_temp.u(1),true,true,'active'),
 (pg_temp.u(202),pg_temp.u(102),pg_temp.u(1),true,true,'active'),
 (pg_temp.u(203),pg_temp.u(103),pg_temp.u(1),true,true,'active'),
 (pg_temp.u(204),pg_temp.u(101),pg_temp.u(2),false,false,'active'),
 (pg_temp.u(205),pg_temp.u(101),pg_temp.u(3),true,true,'exited');
delete from public.sites where workspace_id in (pg_temp.u(101), pg_temp.u(102));
insert into public.sites(id,workspace_id,name,country_code,is_default) values
 (pg_temp.u(301),pg_temp.u(101),'Centrum','NL',true),
 (pg_temp.u(302),pg_temp.u(101),'Haven','NL',false),
 (pg_temp.u(303),pg_temp.u(102),'Leiden','NL',true);
insert into public.counter_tills(id,workspace_id,site_id,name) values
 (pg_temp.u(401),pg_temp.u(101),pg_temp.u(301),'Front'),
 (pg_temp.u(402),pg_temp.u(101),pg_temp.u(302),'Hill'),
 (pg_temp.u(403),pg_temp.u(101),null,'Fair');
insert into public.counter_till_sessions(id,workspace_id,till_id,float_minor) values
 (pg_temp.u(501),pg_temp.u(101),pg_temp.u(401),0),
 (pg_temp.u(502),pg_temp.u(101),pg_temp.u(402),0),
 (pg_temp.u(503),pg_temp.u(101),pg_temp.u(403),0);

-- a receipt as the till leaves it: finalized at a moment, in a session or in none, a correction naming its sale
create function pg_temp.receipt(p_id int, p_ws int, p_kind text, p_minor bigint, p_at timestamptz, p_session int default null,
                                p_corrects int default null, p_currency text default 'EUR') returns void language sql as $$
  insert into public.counter_receipts(id, workspace_id, state, kind, currency, corrects_receipt_id, number, frozen, total_minor, tax_minor,
                                      operation_id, finalized_at, till_session_id)
  values (pg_temp.u(p_id), pg_temp.u(p_ws), 'finalized', p_kind, p_currency, pg_temp.u(p_corrects), 'R' || p_id, '{}', p_minor, 0,
          (select o.id from public.counter_country_operations o order by o.id limit 1), p_at, pg_temp.u(p_session)) $$;
select pg_temp.receipt(601, 101, 'sale', 10000, '2026-12-12 10:00+01', 501);
select pg_temp.receipt(602, 101, 'sale', 2970, '2026-12-12 11:00+01', 501);
select pg_temp.receipt(603, 101, 'correction', 970, '2026-12-13 10:00+01', null, 602);
select pg_temp.receipt(604, 101, 'sale', 5000, '2026-12-12 12:00+01', 502);
select pg_temp.receipt(605, 101, 'sale', 500, '2026-12-12 13:00+01');
select pg_temp.receipt(606, 101, 'sale', 700, '2027-01-01 00:30+01', 501);
select pg_temp.receipt(607, 101, 'sale', 300, '2026-11-30 23:30+00', 503);
select pg_temp.receipt(608, 101, 'correction', 100, '2027-01-02 10:00+01', null, 601);
select pg_temp.receipt(609, 101, 'payment', 4000, '2026-12-12 14:00+01', 501);
insert into public.counter_receipts(id, workspace_id, currency, total_minor, tax_minor) values (pg_temp.u(610), pg_temp.u(101), 'EUR', 9900, 0);
select pg_temp.receipt(611, 102, 'sale', 1200, '2026-12-05 10:00+01', null, null, 'NLG');
select pg_temp.receipt(612, 102, 'sale', 800, '2026-12-20 10:00+01');

create function pg_temp.who(p_user int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated')::text, true) $$;
-- the answer in one line for each currency: sales, their total, corrections, their total
create function pg_temp.told(p_ws int, p_from date, p_to date, p_site int default null) returns text language sql as $$
  select string_agg(concat_ws(' ', t.currency, t.sale_count, t.sale_minor, t.correction_count, t.correction_minor), ' | ' order by t.currency)
    from public.till_sales_not_in_documents_v1(pg_temp.u(p_ws), p_from, p_to, pg_temp.u(p_site)) t $$;

select pg_temp.who(1);
select is(pg_temp.told(101, '2026-12-01', '2026-12-31'), 'EUR 5 18770 1 970', 'the sales and the correction of December, the whole business');
select is(pg_temp.told(101, '2026-12-12', '2026-12-12'), 'EUR 4 18470 0 0', 'one day: the sales of that day, no correction');
select is(pg_temp.told(101, '2026-12-13', '2026-12-13'), 'EUR 0 0 1 970', 'a correction counts on the day it was made, also without a sale');
select is(pg_temp.told(101, '2026-12-01', '2026-12-01'), 'EUR 1 300 0 0', 'the first day begins at midnight of the business, not of UTC');
select is(pg_temp.told(101, '2027-01-01', '2027-01-31'), 'EUR 1 700 1 100', 'half past midnight on 1 January is January');
select is(pg_temp.told(101, '2026-10-01', '2026-10-31'), null, 'a period without a sale has no row');
select is(pg_temp.told(101, '2026-12-01', '2026-12-31', 301), 'EUR 4 13770 1 970', 'the default site: its tills, a till without a site and a sale without a till');
select is(pg_temp.told(101, '2026-12-01', '2026-12-31', 302), 'EUR 1 5000 0 0', 'the second site: its till alone, and a correction stays with the site of its sale');
select is(pg_temp.told(102, '2026-12-01', '2026-12-31'), 'EUR 1 800 0 0 | NLG 1 1200 0 0', 'two currencies are two rows');
select is(pg_temp.told(103, '2026-12-01', '2026-12-31'), null, 'a business without a till has no row');
select is((select w.feature_flags ? 'counterReceipts' from public.workspaces w where w.id = pg_temp.u(102)), false, 'the till is off in the business that still has its sales told');

select throws_ok($$ select * from public.till_sales_left_out_v1(pg_temp.u(101), '2026-12-31', '2026-12-01') $$, 'DKN02', null, 'a period that ends before it begins');
select throws_ok($$ select * from public.till_sales_left_out_v1(pg_temp.u(101), null, '2026-12-01') $$, 'DKN02', null, 'a period without a first day');
select throws_ok($$ select * from public.till_sales_left_out_v1(pg_temp.u(101), '2026-12-01', '2026-12-31', pg_temp.u(303)) $$, 'DKA03', null, 'a site of another business is no issuer here');

select pg_temp.who(2);
select throws_ok($$ select * from public.till_sales_left_out_v1(pg_temp.u(101), '2026-12-01', '2026-12-31') $$, 'DKN01', null, 'a member without the finances may not read it');
update public.workspaces set role_permissions = coalesce(role_permissions, '{}'::jsonb) || '{"member": ["exportData"]}' where id = pg_temp.u(101);
select is(pg_temp.told(101, '2026-12-01', '2026-12-31'), 'EUR 5 18770 1 970', 'who may only take the figures out reads it too');
select pg_temp.who(3);
select throws_ok($$ select * from public.till_sales_left_out_v1(pg_temp.u(101), '2026-12-01', '2026-12-31') $$, 'DKN01', null, 'nor may who has left');
select pg_temp.who(4);
select throws_ok($$ select * from public.till_sales_left_out_v1(pg_temp.u(101), '2026-12-01', '2026-12-31') $$, 'DKN01', null, 'nor may a stranger');
select set_config('request.jwt.claims', '', true);
select throws_ok($$ select * from public.till_sales_left_out_v1(pg_temp.u(101), '2026-12-01', '2026-12-31') $$, 'DKN01', null, 'nor may nobody');
select ok(not has_function_privilege('anon', 'public.till_sales_left_out_v1(uuid, date, date, uuid)', 'execute')
          and has_function_privilege('authenticated', 'public.till_sales_left_out_v1(uuid, date, date, uuid)', 'execute'), 'only signed-in people call it');

select * from finish();
rollback;
