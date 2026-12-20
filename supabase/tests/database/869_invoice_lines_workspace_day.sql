-- SPDX-License-Identifier: AGPL-3.0-or-later
-- invoice_lines_for picks the rate of a line on the WORKSPACE's tax point, the day create_invoice taxes on, not the
-- database's day (UTC). Two sellers at the same instant (one transaction, one now()): one at UTC+13
-- (Pacific/Tongatapu), one at UTC-10 (Pacific/Honolulu). Each default rate has two versions: 20 % until a day, 10 %
-- from it. For the eastern seller the 10 % version begins on its own day; for the western one on the day after its
-- own day. A charge booked without a rate shows the default at the tax point, so the eastern line reads 10 % and the
-- western line 20 %, whatever the database's day. The instant is the run's own: at any UTC hour but one, one of the two
-- sellers is on another day than the database, so the database's day fails one of the two. Rolled back.
begin;
select plan(8);

-- a VAT-registered seller in the zone, its default rate at 20 % until p_switch and at 10 % from it
create or replace function pg_temp.seller(tag text, tz text, p_switch date) returns uuid language plpgsql as $seed$
declare
  uo uuid := gen_random_uuid();
  ws uuid;
  old_rate uuid;
begin
  insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
   values (uo,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',
           'owner-' || tag || '@linesday.test','',now(),now(),now());
  insert into public.workspaces(name,country_code,currency_code,timezone,created_by,street,city,postal_code,
                                vat_regime,vat_id,legal_id,feature_flags,invoice_legal)
   values ('Lines day ' || tag, 'CA', 'CAD', tz, uo, '100 Main St', 'Montreal', 'H2X 1Y4',
           'vat_registered', '123456789 RT0001', '1234567890 TQ0001', '{"invoicing":true}', '{"subdivision": "ON"}')
   returning id into ws;
  insert into public.members(workspace_id,user_id,is_owner,is_admin,joined_at) values (ws,uo,true,true,'2020-01-01');
  insert into public.vat_rates(workspace_id,label,percent,is_default,valid_from,valid_to)
   values (ws,'Sales tax',20,true,'2000-01-01',p_switch) returning id into old_rate;
  -- the next version supersedes it; the default stays the first row, whose family carries both
  insert into public.vat_rates(workspace_id,label,percent,is_default,valid_from,supersedes_id)
   values (ws,'Sales tax',10,false,p_switch,old_rate);
  return ws;
end;
$seed$;

-- a customer of the seller with one charge of the period booked without a rate
create or replace function pg_temp.customer(ws uuid, tag text, period text) returns uuid language plpgsql as $seed$
declare
  um uuid := gen_random_uuid();
  mm uuid;
begin
  insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
   values (um,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',
           'member-' || tag || '@linesday.test','',now(),now(),now());
  insert into public.members(workspace_id,user_id,subscription_pct,joined_at,customer_capacity)
   values (ws,um,0,'2020-01-01','business') returning id into mm;
  insert into public.ledger_entries(workspace_id,member_id,kind,category,amount_cents,description,period,vat_percent)
   values (ws,mm,'charge','adjustment',10000,'Desk licence',period,null);
  return mm;
end;
$seed$;

-- the rate percent of the member's line of a category, in the form named ('' for the two-argument form), read by the
-- seller's owner (member_statement answers only someone who may view the member's finances)
create or replace function pg_temp.line_percent(mm uuid, period text, kind text, category text default 'adjustment')
returns numeric language plpgsql as $q$
declare
  ws uuid := (select workspace_id from public.members where id = mm);
  lines jsonb;
begin
  perform set_config('request.jwt.claims', json_build_object('sub',
    (select user_id from public.members where workspace_id = ws and is_owner), 'role', 'authenticated')::text, true);
  lines := case when kind = '' then public.invoice_lines_for(mm, period)
                else public.invoice_lines_for(mm, period, kind) end;
  return (select (l ->> 'vat_percent')::numeric from jsonb_array_elements(lines) l where l ->> 'kind' = category);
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
  perform set_config('t.e_member', pg_temp.customer(east, 'east', to_char(east_day, 'YYYY-MM'))::text, true);
  perform set_config('t.w_member', pg_temp.customer(west, 'west', to_char(west_day, 'YYYY-MM'))::text, true);
end;
$d$;

-- ── the fixture reads the same day as the workspace ─────────────────────
select is(public.workspace_today(current_setting('t.east')::uuid), current_setting('t.e_day')::date,
          'the eastern seller''s day is the day its rate version begins');
select is(public.workspace_vat_tax_point(current_setting('t.west')::uuid, current_setting('t.w_period')),
          current_setting('t.w_day')::date, 'the western seller''s month is taxed on its own day');

-- ── east of UTC: the version beginning on the workspace's day applies ───
select is(pg_temp.line_percent(current_setting('t.e_member')::uuid, current_setting('t.e_period'), ''), 10::numeric,
          'at UTC+13 a line without a rate shows the version beginning on the workspace''s day');
select is(pg_temp.line_percent(current_setting('t.e_member')::uuid, current_setting('t.e_period'), 'usage'),
          10::numeric, 'and so does the usage half the invoice is built from');
select is(public.workspace_default_vat_percent(current_setting('t.east')::uuid,
            public.workspace_vat_tax_point(current_setting('t.east')::uuid, current_setting('t.e_period'))),
          pg_temp.line_percent(current_setting('t.e_member')::uuid, current_setting('t.e_period'), ''),
          'the line shows the rate in force on the day create_invoice taxes on');

-- ── west of UTC: the version beginning the day after does not ───────────
select is(pg_temp.line_percent(current_setting('t.w_member')::uuid, current_setting('t.w_period'), ''), 20::numeric,
          'at UTC-10, at the same instant, the line keeps the version in force on the workspace''s day');
select is(pg_temp.line_percent(current_setting('t.w_member')::uuid, current_setting('t.w_period'), 'full'),
          20::numeric, 'and so does the full form');

-- ── a booked rate is kept ───────────────────────────────────────────────
insert into public.ledger_entries(workspace_id,member_id,kind,category,amount_cents,description,period,vat_percent)
values (current_setting('t.east')::uuid, current_setting('t.e_member')::uuid, 'charge', 'service', 5000, 'Coffee',
        current_setting('t.e_period'), 5.5);
select is(pg_temp.line_percent(current_setting('t.e_member')::uuid, current_setting('t.e_period'), '', 'service'),
          5.5::numeric,
          'a charge booked with its rate keeps it, whatever the tax point');

select * from finish();
rollback;
