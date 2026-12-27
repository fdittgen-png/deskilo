-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- What a member reads on the statement is what the invoice lines charge, in every month, with a deal, a discount or a
-- package (1453). Every amount is written "statement = invoice lines".
begin;
select plan(35);
create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('00000000-0000-4000-8000-00001451' || lpad(n::text, 4, '0'))::uuid; $$;
grant execute on function pg_temp.u(int) to authenticated;
create function pg_temp.act(n int) returns void language sql as $$ select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role','authenticated')::text, true) $$;
create function pg_temp.p() returns text language sql as $$ select to_char(public.workspace_today(pg_temp.u(100)),'YYYY-MM') $$;
-- the total of the statement and the total of the invoice lines of a month
create function pg_temp.both(m int, per text) returns text language sql as $$
  select -(public.member_statement(pg_temp.u(m), per)->>'balance_cents')::int || ' = ' ||
    (select coalesce(sum((l->>'amount_cents')::int), 0) from jsonb_array_elements(public.invoice_lines_for(pg_temp.u(m), per)) l) $$;
-- the month [n] months from this one
create function pg_temp.m(n int) returns text language sql as $$
  select to_char((pg_temp.p()||'-01')::date + make_interval(months => n), 'YYYY-MM') $$;
-- one figure of a statement
create function pg_temp.f(m int, per text, k text) returns text language sql as $$
  select public.member_statement(pg_temp.u(m), per)->>k $$;
-- [n] half-days of the member's month beyond the plan, one morning of three hours a day
create function pg_temp.over(m int, n int) returns void language plpgsql as $f$
declare v_plan int := (public.member_month_units(pg_temp.u(m), pg_temp.p())).included_units;
begin
  set local session_replication_role = replica;
  insert into public.reservations(workspace_id,company_id,member_id,seat_id,starts_at,ends_at,status)
   select pg_temp.u(100),pg_temp.u(100),pg_temp.u(m),pg_temp.u(404),(d+interval '8 hours') at time zone 'Europe/Paris',(d+interval '11 hours') at time zone 'Europe/Paris','completed'
     from (select (pg_temp.p()||'-01')::date + g as d from generate_series(0, v_plan + n - 1) g) x;
  set local session_replication_role = origin;
end $f$;
-- a person buys the package in the app, as themselves
create function pg_temp.buys(n int) returns void language plpgsql as $f$
begin
  perform pg_temp.act(n);
  perform public.buy_package(pg_temp.u(100), pg_temp.u(302));
  perform pg_temp.act(1);
end $f$;
-- the owner proposes a deal, and it is confirmed
create function pg_temp.deal(m int, fee int, since date, pct int default null) returns void language plpgsql as $f$
begin
  perform public.propose_price_negotiation(p_member_id => pg_temp.u(m), p_fee_cents => fee, p_valid_from => since, p_subscription_pct => pct);
  update public.events set status='confirmed'
   where id in (select event_id from public.price_negotiations where member_id=pg_temp.u(m) and status='pending');
end $f$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000','authenticated','authenticated','terms'||n||'@example.test','',now(),now(),now() from generate_series(1,16) n;
insert into public.workspaces (id,name,country_code,currency_code,timezone,created_by,booking_rules,feature_flags,accessory_supplements_since)
values (pg_temp.u(100),'Terms','FR','EUR','Europe/Paris',pg_temp.u(1),'{"open_weekdays":[1,2,3,4,5,6,7],"work_start_minutes":0,"work_end_minutes":1440}',
 '{"moneyTab":true,"invoicing":true,"priceNegotiations":true,"accessorySupplements":true,"useCatalogue":false}','2000-01-01');
insert into public.members (id,workspace_id,user_id,is_owner,is_admin,joined_at) values (pg_temp.u(201),pg_temp.u(100),pg_temp.u(1),true,true,'2020-01-01');
insert into public.members (id,workspace_id,user_id,subscription_pct,overage_policy,joined_at)
select pg_temp.u(200+n),pg_temp.u(100),pg_temp.u(n),5,'package','2020-01-01' from generate_series(2,16) n;
delete from public.fee_bands where workspace_id=pg_temp.u(100);
insert into public.fee_bands (workspace_id,from_pct,to_pct,fee_cents,overage_fee_cents) values (pg_temp.u(100),0,100,20000,800);
insert into public.packages (id,workspace_id,name,days,price_cents,active) values (pg_temp.u(302),pg_temp.u(100),'Five days',5,4000,true);
set local session_replication_role = replica;
insert into public.levels(id,workspace_id,company_id,name) values (pg_temp.u(401),pg_temp.u(100),pg_temp.u(100),'L');
insert into public.offices(id,workspace_id,company_id,level_id,name,x,y,w,h) values (pg_temp.u(402),pg_temp.u(100),pg_temp.u(100),pg_temp.u(401),'O',0,0,10,10);
insert into public.desks(id,workspace_id,company_id,office_id,x,y,w,h) values (pg_temp.u(403),pg_temp.u(100),pg_temp.u(100),pg_temp.u(402),1,1,4,2);
insert into public.seats(id,workspace_id,company_id,desk_id,x,y) values (pg_temp.u(404),pg_temp.u(100),pg_temp.u(100),pg_temp.u(403),1,1),(pg_temp.u(405),pg_temp.u(100),pg_temp.u(100),pg_temp.u(403),2,1);
insert into public.accessories(id,workspace_id,company_id,name,supplement_cents) values (pg_temp.u(406),pg_temp.u(100),pg_temp.u(100),'Screen',500);
insert into public.seat_accessories(workspace_id,company_id,seat_id,accessory_id) values (pg_temp.u(100),pg_temp.u(100),pg_temp.u(405),pg_temp.u(406));
-- member 203: one booking on the seat with the screen, a deal of 160.00 and 20 % off the extras
insert into public.reservations(workspace_id,company_id,member_id,seat_id,starts_at,ends_at,status)
 select pg_temp.u(100),pg_temp.u(100),pg_temp.u(203),pg_temp.u(405),((pg_temp.p()||'-05')::date+interval '8 hours') at time zone 'Europe/Paris',((pg_temp.p()||'-05')::date+interval '11 hours') at time zone 'Europe/Paris','completed';
set local session_replication_role = origin;
insert into public.price_negotiations (workspace_id,member_id,fee_cents,discount_percent,valid_from,status) values (pg_temp.u(100),pg_temp.u(203),16000,20,'2020-01-01','active');
insert into public.price_negotiations (workspace_id,member_id,fee_cents,valid_from,status) values (pg_temp.u(100),pg_temp.u(204),16000,'2020-01-01','active'),(pg_temp.u(100),pg_temp.u(205),16000,'2020-01-01','active');

do $$ begin perform pg_temp.act(1); end $$;

-- 1. a deal with 20 % off, a place with a screen for 5.00
select is(pg_temp.both(203,pg_temp.p()), '16400 = 16400', 'a discount: the screen costs 4.00 on both');
select is(pg_temp.f(203,pg_temp.p(),'accessory_supplement_cents'), '400', 'a discount: the supplement of the statement');

-- 2. a package bought and used up, old and new catalogue, half days and hours
do $$ begin perform pg_temp.buys(2); perform pg_temp.over(202, 6); end $$;
select is(pg_temp.both(202,pg_temp.p()), '24000 = 24000', 'a package: the fee and the package, its units not again');
select is(pg_temp.f(202,pg_temp.p(),'extra_half_days'), '0', 'a package: no unit is left to charge');
do $$ begin perform pg_temp.over(207, 13); perform pg_temp.buys(7); end $$;
select is(pg_temp.both(207,pg_temp.p()), '26400 = 26400', 'a package of ten, thirteen beyond the plan: three are charged');
select is((select extra_half_days from public.member_months_extra_half_days(pg_temp.u(100), array[pg_temp.u(207)], array[pg_temp.p()])), 3,
  'the reading of many months counts the same units');
update public.workspaces set feature_flags = feature_flags || '{"useCatalogue":true}' where id=pg_temp.u(100);
do $$ begin perform pg_temp.buys(6); perform pg_temp.over(206, 6); end $$;
select is(pg_temp.both(206,pg_temp.p()), '24000 = 24000', 'a package with the new catalogue');
update public.workspaces set feature_flags = feature_flags || '{"useCatalogue":false}' where id=pg_temp.u(100);
update public.workspaces set booking_rules = booking_rules || '{"granularity":"hours","half_day_hours":4}' where id=pg_temp.u(100);
select is(pg_temp.both(202,pg_temp.p()), '24000 = 24000', 'a package, booked by the hour');
select is(pg_temp.both(203,pg_temp.p()), '16400 = 16400', 'a discount, booked by the hour');
update public.workspaces set booking_rules = booking_rules - 'granularity' - 'half_day_hours' where id=pg_temp.u(100);

-- 3. a deal is running, a new one is confirmed for next month
select is(pg_temp.both(204,pg_temp.p()), '16000 = 16000', 'the running deal, before the next one');
do $$ begin perform pg_temp.deal(204, 17500, (pg_temp.m(1)||'-01')::date); end $$;
select is(pg_temp.both(204,pg_temp.p()), '16000 = 16000', 'the running deal holds until the end of this month');
select is(pg_temp.both(204,pg_temp.m(1)), '17500 = 17500', 'the next deal holds from its month');
select is((select (d->'active'->>'fee_cents')||' '||(d->'active'->>'status')||', next '||(d->'next'->>'fee_cents')
             from public.member_price_negotiation(pg_temp.u(204)) d), '16000 active, next 17500', 'the terms name the deal of this month and the next one');

-- 4. a new deal from this month, last month not invoiced yet
do $$ begin perform pg_temp.deal(205, 17500, null); end $$;
select is(pg_temp.both(205,pg_temp.m(-1)), '16000 = 16000', 'last month keeps the deal it had');
select is(pg_temp.both(205,pg_temp.p()), '17500 = 17500', 'this month has the new deal');

-- a deal that begins within a month holds from the next first day
do $$ begin perform pg_temp.deal(208, 15000, (pg_temp.p()||'-02')::date); end $$;
select is(pg_temp.both(208,pg_temp.p())||', '||pg_temp.both(208,pg_temp.m(1)), '20000 = 20000, 15000 = 15000', 'one month has one deal: the one of its first day');

-- the share of a deal begins with the deal
do $$ begin perform pg_temp.deal(209, 15000, (pg_temp.m(2)||'-01')::date, 50); end $$;
select is((select subscription_pct from public.members where id=pg_temp.u(209)), 5, 'the share waits for the day of its deal');
select is(pg_temp.f(209,pg_temp.m(1),'subscription_pct')||' '||pg_temp.f(209,pg_temp.m(2),'subscription_pct'), '5 50', 'the month before it has the old share, its own the new one');
do $$ begin perform pg_temp.deal(209, 14000, (pg_temp.m(1)||'-01')::date); end $$;
select is(pg_temp.f(209,pg_temp.m(2),'subscription_pct')||' '||pg_temp.f(209,pg_temp.m(2),'fee_cents'), '5 14000', 'a deal decided later and begun before it takes its place, its share too');
do $$ begin perform pg_temp.deal(210, 15000, null, 40); end $$;
select is((select subscription_pct from public.members where id=pg_temp.u(210)), 40, 'a deal from this month brings its share at once');
do $$ begin perform pg_temp.deal(211, 15000, (pg_temp.m(-1)||'-01')::date, 30); end $$;
select is(pg_temp.f(211,pg_temp.m(-2),'subscription_pct')||' '||pg_temp.f(211,pg_temp.m(-1),'subscription_pct')||' '||pg_temp.f(211,pg_temp.p(),'subscription_pct'), '5 30 30', 'a deal from last month brings its share to last month');

-- a package sold at the till, a guest pass, an extension that somebody only approved
set local session_replication_role = replica;
insert into public.quota_extensions(workspace_id,company_id,member_id,period,half_days,counter_line_id) values (pg_temp.u(100),pg_temp.u(100),pg_temp.u(212),pg_temp.p(),10,pg_temp.u(900));
set local session_replication_role = origin;
do $$ begin perform pg_temp.over(212, 6); end $$;
select is(pg_temp.both(212,pg_temp.p()), '20000 = 20000', 'a package paid at the till: only the fee');
update public.members set origin='guest', subscription_pct=0, overage_policy='blocked' where id=pg_temp.u(213);
insert into public.quota_extensions(workspace_id,member_id,period,half_days) values (pg_temp.u(100),pg_temp.u(213),pg_temp.p(),2);
do $$ begin perform pg_temp.over(213, 2); end $$;
select is(pg_temp.both(213,pg_temp.p())||', '||pg_temp.f(213,pg_temp.p(),'extra_half_days'), '0 = 0, 0', 'a guest pass: its days are paid');
insert into public.events(id,workspace_id,type,action,actor_member_id,subject_member_id,payload,status) values
 (pg_temp.u(901),pg_temp.u(100),'quota','submitted',pg_temp.u(214),pg_temp.u(214),'{}','confirmed');
insert into public.quota_extensions(workspace_id,member_id,period,half_days,event_id) values (pg_temp.u(100),pg_temp.u(214),pg_temp.p(),10,pg_temp.u(901));
do $$ begin perform pg_temp.over(214, 6); end $$;
select is(pg_temp.both(214,pg_temp.p()), '24800 = 24800', 'an extension approved without a payment is charged as use');

-- a month already invoiced stays as it is, whatever is bought or agreed after it
update public.workspaces set vat_regime='vat_registered', vat_id='FR40303265045', legal_id='30326504500014', street='4 avenue de Castelnau',
  city='Pézenas', postal_code='34120', address='4 avenue de Castelnau, 34120 Pézenas', vat_regime_confirmed_at=now() where id=pg_temp.u(100);
insert into public.vat_rates (workspace_id, label, percent, is_default) values (pg_temp.u(100), 'Standard', 20, true);
update public.profiles set display_name='Ana Martin', first_name='Ana', last_name='Martin', street='1 rue X', postal_code='75001', city='Paris',
  country_code='FR' where id=pg_temp.u(15);
update public.members set customer_capacity='consumer' where id=pg_temp.u(215);
do $$ begin
  perform pg_temp.over(215, 6);
  perform public.create_invoice(pg_temp.u(100), pg_temp.u(215), pg_temp.p(), null, false, 'full', false);
end $$;
select is((select total_cents from public.invoices where member_id=pg_temp.u(215)), 24800, 'the invoice of the month: fee and six units');
insert into public.quota_extensions(workspace_id,member_id,period,half_days) values (pg_temp.u(100),pg_temp.u(215),pg_temp.p(),10);
do $$ begin perform pg_temp.deal(215, 9000, null); end $$;
select is(pg_temp.both(215,pg_temp.p()), '24800 = 24800', 'the invoiced month keeps its fee and the units it charged');
select is(pg_temp.both(215,pg_temp.m(1)), '9000 = 9000', 'the next month has the new deal');

-- a pause: no fee and no plan, the use at the rate of the deal
insert into public.member_term_changes(workspace_id,member_id,kind,to_status,from_status,due_on,applied_on,state,source)
 values (pg_temp.u(100),pg_temp.u(216),'status','paused','active',(pg_temp.p()||'-01')::date,(pg_temp.p()||'-01')::date,'applied','immediate');
insert into public.price_negotiations (workspace_id,member_id,fee_cents,overage_fee_cents,valid_from,status) values (pg_temp.u(100),pg_temp.u(216),16000,500,'2020-01-01','active');
do $$ begin perform pg_temp.over(216, 6); end $$;
select is(pg_temp.both(216,pg_temp.p()), '3000 = 3000', 'a pause: six units at the rate of the deal, no fee');
do $$ begin perform pg_temp.buys(16); end $$;
select is(pg_temp.both(216,pg_temp.p()), '4000 = 4000', 'a pause and a package: the package only');

-- the prices of single things follow the deal of the month too
update public.price_negotiations set items = jsonb_build_object('packages', jsonb_build_object(pg_temp.u(302), 3000)) where member_id=pg_temp.u(204) and fee_cents=16000;
select is(public.negotiated_item_price(pg_temp.u(204),'packages',pg_temp.u(302)), 3000, 'the agreed price of the running deal holds until the next deal begins');

-- price negotiations switched off: the deal is kept and not applied
update public.workspaces set feature_flags = feature_flags || '{"priceNegotiations":false}' where id=pg_temp.u(100);
select is(pg_temp.both(203,pg_temp.p()), '20500 = 20500', 'switched off: the list fee and the full supplement on both');
select is(pg_temp.both(204,pg_temp.p()), '20000 = 20000', 'switched off: the list fee');
select is(pg_temp.both(202,pg_temp.p()), '24000 = 24000', 'switched off: a package is still paid once');

-- nobody reads the deal of another person through the new functions
select ok(not has_function_privilege('authenticated','public.member_deal_in(uuid, date)','execute'), 'the deal of a month is internal');
select ok(not has_function_privilege('authenticated','public.member_units_charged(uuid, text, integer)','execute'), 'the units charged are internal');
select * from finish();
rollback;
