-- SPDX-License-Identifier: AGPL-3.0-or-later
-- member_statement prices its accessory supplement on the WORKSPACE's tax point, the day create_invoice taxes on, not
-- the database's day (UTC); invoice_lines_for copies that rate into its accessories line. Two sellers at the same
-- instant (one transaction, one now()): one at UTC+13 (Pacific/Tongatapu), one at UTC-10 (Pacific/Honolulu). Each has
-- an accessory whose rate has two versions: 8 % until a day, 4 % from it. For the eastern seller the 4 % version begins
-- on its own day; for the western one on the day after its own day. A member booked the seat with the accessory on the
-- seller's day, so the eastern accessories line reads 4 % and the western one 8 %, whatever the database's day. The
-- instant is the run's own: at any UTC hour but one, one of the two sellers is on another day than the database, so
-- the database's day fails one of the two. Rolled back.
begin;
select plan(8);

-- a VAT-registered seller in the zone with accessory supplements on since long ago, one seat carrying one accessory of
-- 3.00 per half day, the accessory's rate at 8 % until p_switch and at 4 % from it; the default rate is one 20 % version
create or replace function pg_temp.seller(tag text, tz text, p_switch date) returns uuid language plpgsql as $seed$
declare
  uo uuid := gen_random_uuid();
  ws uuid;
  old_rate uuid;
  lv uuid := gen_random_uuid();
  ofc uuid := gen_random_uuid();
  dk uuid := gen_random_uuid();
  st uuid := gen_random_uuid();
  acc uuid := gen_random_uuid();
begin
  insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
   values (uo,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',
           'owner-' || tag || '@statementday.test','',now(),now(),now());
  insert into public.workspaces(name,country_code,currency_code,timezone,created_by,street,city,postal_code,
                                vat_regime,vat_id,legal_id,feature_flags,invoice_legal,accessory_supplements_since)
   values ('Statement day ' || tag, 'CA', 'CAD', tz, uo, '100 Main St', 'Montreal', 'H2X 1Y4',
           'vat_registered', '123456789 RT0001', '1234567890 TQ0001',
           '{"invoicing":true,"accessorySupplements":true}', '{"subdivision": "ON"}', '2000-01-01')
   returning id into ws;
  insert into public.members(workspace_id,user_id,is_owner,is_admin,joined_at) values (ws,uo,true,true,'2020-01-01');
  insert into public.vat_rates(workspace_id,label,percent,is_default,valid_from)
   values (ws,'Sales tax',20,true,'2000-01-01');
  insert into public.vat_rates(workspace_id,label,percent,is_default,valid_from,valid_to)
   values (ws,'Accessory tax',8,false,'2000-01-01',p_switch) returning id into old_rate;
  -- the next version supersedes it; the accessory keeps the first row, whose family carries both
  insert into public.vat_rates(workspace_id,label,percent,is_default,valid_from,supersedes_id)
   values (ws,'Accessory tax',4,false,p_switch,old_rate);
  -- The layout is written past the triggers: the editor's guards are not what this file reads, and the seat
  -- accessory's workspace is the one its trigger would derive.
  set local session_replication_role = replica;
  insert into public.levels(id,workspace_id,company_id,name) values (lv,ws,ws,'L');
  insert into public.offices(id,workspace_id,company_id,level_id,name,x,y,w,h) values (ofc,ws,ws,lv,'O',0,0,10,10);
  insert into public.desks(id,workspace_id,company_id,office_id,x,y,w,h) values (dk,ws,ws,ofc,1,1,4,2);
  insert into public.seats(id,workspace_id,company_id,desk_id,x,y) values (st,ws,ws,dk,1,1);
  insert into public.accessories(id,workspace_id,company_id,name,supplement_cents,vat_rate_id)
   values (acc,ws,ws,'Monitor',300,old_rate);
  insert into public.seat_accessories(workspace_id,company_id,seat_id,accessory_id) values (ws,ws,st,acc);
  set local session_replication_role = origin;
  perform set_config('t.seat_' || tag, st::text, true);
  perform set_config('t.rate_' || tag, old_rate::text, true);
  return ws;
end;
$seed$;

-- a customer of the seller who booked the seat on the day from 09:00 to 11:00 there (one morning half day)
create or replace function pg_temp.customer(ws uuid, tag text, p_day date) returns uuid language plpgsql as $seed$
declare
  um uuid := gen_random_uuid();
  mm uuid;
  tz text := (select timezone from public.workspaces where id = ws);
begin
  insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
   values (um,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',
           'member-' || tag || '@statementday.test','',now(),now(),now());
  insert into public.members(workspace_id,user_id,subscription_pct,joined_at,customer_capacity)
   values (ws,um,0,'2020-01-01','business') returning id into mm;
  -- written past the booking guards: the day may already have begun there, and the statement reads any booking
  set local session_replication_role = replica;
  insert into public.reservations(workspace_id,company_id,member_id,seat_id,starts_at,ends_at,status)
   values (ws, ws, mm, current_setting('t.seat_' || tag)::uuid,
           (p_day + time '09:00') at time zone tz, (p_day + time '11:00') at time zone tz, 'reserved');
  set local session_replication_role = origin;
  return mm;
end;
$seed$;

-- the member's statement, read by the seller's owner (member_statement answers only someone who may view the
-- member's finances)
create or replace function pg_temp.statement(mm uuid, period text) returns jsonb language plpgsql as $q$
declare
  ws uuid := (select workspace_id from public.members where id = mm);
begin
  perform set_config('request.jwt.claims', json_build_object('sub',
    (select user_id from public.members where workspace_id = ws and is_owner), 'role', 'authenticated')::text, true);
  return public.member_statement(mm, period);
end;
$q$;

-- the rate percent of the member's accessories line, read by the seller's owner
create or replace function pg_temp.accessory_line_percent(mm uuid, period text) returns numeric language plpgsql as $q$
declare
  ws uuid := (select workspace_id from public.members where id = mm);
begin
  perform set_config('request.jwt.claims', json_build_object('sub',
    (select user_id from public.members where workspace_id = ws and is_owner), 'role', 'authenticated')::text, true);
  return (select (l ->> 'vat_percent')::numeric from jsonb_array_elements(public.invoice_lines_for(mm, period)) l
           where l ->> 'kind' = 'accessories');
end;
$q$;

do $d$
declare
  east_day date;
  west_day date;
  east uuid;
  west uuid;
begin
  -- each seller's own day at this one instant, read before the seller exists through a zone conversion of now()
  east_day := (now() at time zone 'Pacific/Tongatapu')::date;
  west_day := (now() at time zone 'Pacific/Honolulu')::date;
  east := pg_temp.seller('east', 'Pacific/Tongatapu', east_day);
  west := pg_temp.seller('west', 'Pacific/Honolulu', west_day + 1);
  perform set_config('t.east', east::text, true);
  perform set_config('t.west', west::text, true);
  perform set_config('t.e_day', east_day::text, true);
  perform set_config('t.w_day', west_day::text, true);
  perform set_config('t.e_period', to_char(east_day, 'YYYY-MM'), true);
  perform set_config('t.w_period', to_char(west_day, 'YYYY-MM'), true);
  perform set_config('t.e_member', pg_temp.customer(east, 'east', east_day)::text, true);
  perform set_config('t.w_member', pg_temp.customer(west, 'west', west_day)::text, true);
end;
$d$;

-- ── the fixture reads the same day as the workspace ─────────────────────
select is(public.workspace_vat_tax_point(current_setting('t.east')::uuid, current_setting('t.e_period')),
          current_setting('t.e_day')::date, 'the eastern seller''s month is taxed on the day its rate version begins');
select is((pg_temp.statement(current_setting('t.e_member')::uuid, current_setting('t.e_period'))
            ->> 'accessory_supplement_cents')::int, 300,
          'the booked half day carries the accessory''s supplement');

-- ── east of UTC: the version beginning on the workspace's day applies ───
select is((pg_temp.statement(current_setting('t.e_member')::uuid, current_setting('t.e_period'))
            -> 'accessory_supplement_by_rate' -> 0 ->> 'percent')::numeric, 4::numeric,
          'at UTC+13 the statement prices the supplement at the version beginning on the workspace''s day');
select is(pg_temp.accessory_line_percent(current_setting('t.e_member')::uuid, current_setting('t.e_period')),
          4::numeric, 'and the invoice''s accessories line carries it');
select is(public.vat_rate_percent_at(current_setting('t.rate_east')::uuid,
            public.workspace_vat_tax_point(current_setting('t.east')::uuid, current_setting('t.e_period'))),
          pg_temp.accessory_line_percent(current_setting('t.e_member')::uuid, current_setting('t.e_period')),
          'the line shows the accessory rate in force on the day create_invoice taxes on');

-- ── west of UTC: the version beginning the day after does not ───────────
select is(public.workspace_vat_tax_point(current_setting('t.west')::uuid, current_setting('t.w_period')),
          current_setting('t.w_day')::date, 'the western seller''s month is taxed on its own day');
select is((pg_temp.statement(current_setting('t.w_member')::uuid, current_setting('t.w_period'))
            -> 'accessory_supplement_by_rate' -> 0 ->> 'percent')::numeric, 8::numeric,
          'at UTC-10, at the same instant, the statement keeps the version in force on the workspace''s day');
select is(pg_temp.accessory_line_percent(current_setting('t.w_member')::uuid, current_setting('t.w_period')),
          8::numeric, 'and so does the invoice''s accessories line');

select * from finish();
rollback;
