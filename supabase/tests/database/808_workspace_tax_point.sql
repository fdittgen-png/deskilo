-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5296 (1223): the period tax point of an invoice is the least of the period's last day and the WORKSPACE's day, not
-- the database's. Two Canadian sellers issue at the same instant (one transaction, one now()): one at UTC+13
-- (Pacific/Tongatapu), one at UTC-10 (Pacific/Honolulu), each for the month of its own day, which has not ended
-- there. The instant is the run's own, so each day is read through workspace_today: the two days differ by one,
-- except in the hour the two zones share a date. A version of a split begins on the eastern seller's day: its invoice
-- reads the new split, though the database may still be on the day before. Another version begins on the day after
-- the western seller's day: its invoice keeps the split in force, though the database may already be on that next
-- day. A period that has ended is taxed on its last day, in both forms. Rolled back.
begin;
select plan(10);

create or replace function pg_temp.seller(tag text, tz text, pct numeric) returns uuid language plpgsql as $seed$
declare
  uo uuid := gen_random_uuid();
  ws uuid;
begin
  insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
   values (uo,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',
           'owner-' || tag || '@taxpoint5296.test','',now(),now(),now());
  insert into public.workspaces(name,country_code,currency_code,timezone,created_by,street,city,postal_code,
                                vat_regime,vat_id,legal_id,feature_flags,invoice_legal)
   values ('Tax point 5296 ' || tag, 'CA', 'CAD', tz, uo, '100 Main St', 'Montreal', 'H2X 1Y4',
           'vat_registered', '123456789 RT0001', '1234567890 TQ0001', '{"invoicing":true}', '{"subdivision": "ON"}')
   returning id into ws;
  -- its first invoice waits for no answer about VAT
  update public.workspaces set vat_regime_confirmed_at = now()
   where id = ws;
  insert into public.members(workspace_id,user_id,is_owner,is_admin,joined_at) values (ws,uo,true,true,'2020-01-01');
  insert into public.vat_rates(workspace_id,label,percent,is_default,valid_from) values (ws,'Sales tax',pct,true,'2000-01-01');
  return ws;
end;
$seed$;

-- a customer of the seller, charged CAD 1 000.00 net at the percent for the period
create or replace function pg_temp.customer(ws uuid, tag text, period text, pct numeric) returns uuid
language plpgsql as $seed$
declare
  um uuid := gen_random_uuid();
  mm uuid;
begin
  insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
   values (um,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',
           'member-' || tag || '@taxpoint5296.test','',now(),now(),now());
  insert into public.members(workspace_id,user_id,subscription_pct,joined_at,customer_capacity)
   values (ws,um,0,'2020-01-01','business') returning id into mm;
  update public.profiles set first_name = 'Synthetic', last_name = 'Customer', company = 'Customer Ltd',
         country_code='CA', street = '200 King St', city = 'Toronto', postal_code='M5H 1J9'
   where id = um;
  insert into public.ledger_entries(workspace_id,member_id,kind,category,amount_cents,description,period,vat_percent)
   values (ws,mm,'charge','adjustment',(100000 * (1 + pct / 100))::bigint,'Desk licence',period,pct);
  return mm;
end;
$seed$;

-- '' when the period's invoice is issued by the seller's owner, else the refusal's message and detail
create or replace function pg_temp.issue(mm uuid, period text) returns text language plpgsql as $q$
declare
  ws uuid := (select workspace_id from public.members where id = mm);
  d text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub',
    (select user_id from public.members where workspace_id = ws and is_owner), 'role', 'authenticated')::text, true);
  perform public.create_invoice(ws, mm, period);
  return '';
exception when others then
  get stacked diagnostics d = pg_exception_detail;
  return coalesce(sqlerrm, '') || ' ' || coalesce(d, '');
end;
$q$;

-- the components of the member's invoice, scheme:tax in order
create or replace function pg_temp.split(mm uuid) returns text language sql as $q$
  select string_agg(c ->> 'scheme' || ':' || (c ->> 'tax_cents'), ' ' order by o)
    from public.invoices i
    cross join lateral jsonb_array_elements(i.vat_totals -> 0 -> 'components') with ordinality t(c, o)
   where i.member_id = mm;
$q$;

-- the last day of a period
create or replace function pg_temp.last_day(period text) returns date language sql as $q$
  select (to_date(period || '-01', 'YYYY-MM-DD') + make_interval(months => 1))::date - 1;
$q$;

do $d$
declare
  east uuid := pg_temp.seller('east', 'Pacific/Tongatapu', 14.975);
  west uuid := pg_temp.seller('west', 'Pacific/Honolulu', 13);
begin
  perform set_config('t.east', east::text, true);
  perform set_config('t.west', west::text, true);
  -- each seller's own day at this one instant, and the month of it
  perform set_config('t.e_day', public.workspace_today(east)::text, true);
  perform set_config('t.w_day', public.workspace_today(west)::text, true);
  perform set_config('t.e_period', to_char(public.workspace_today(east), 'YYYY-MM'), true);
  perform set_config('t.w_period', to_char(public.workspace_today(west), 'YYYY-MM'), true);
  -- the month before the western seller's: ended for both
  perform set_config('t.past', to_char(public.workspace_today(west) - make_interval(months => 1), 'YYYY-MM'), true);
end
$d$;

-- ── 1. the tax point of a period is the workspace's day ─────────────────
select is(public.workspace_vat_tax_point(current_setting('t.east')::uuid, current_setting('t.e_period')),
          current_setting('t.e_day')::date, 'at UTC+13 the month not ended yet is taxed on the workspace''s own day');
select is(public.workspace_vat_tax_point(current_setting('t.west')::uuid, current_setting('t.w_period')),
          current_setting('t.w_day')::date, 'at UTC-10, at the same instant, on its own day too');
select is(public.workspace_vat_tax_point(current_setting('t.east')::uuid, current_setting('t.past'))
          || ' / ' || public.workspace_vat_tax_point(current_setting('t.west')::uuid, current_setting('t.past')),
          pg_temp.last_day(current_setting('t.past')) || ' / ' || pg_temp.last_day(current_setting('t.past')),
          'a period ended in both zones is taxed on its last day in both');
select is(public.vat_tax_point(current_setting('t.past')), pg_temp.last_day(current_setting('t.past')),
          'the one-argument form keeps its meaning for its other callers');

-- ── 2. east of UTC: a version beginning on the workspace's day applies ──
update public.tax_reference set valid_to = current_setting('t.e_day')::date
 where domain = 'rate_component' and country = 'CA' and (value ->> 'percent')::numeric = 14.975 and valid_to is null;
insert into public.tax_reference (domain, country, key, valid_from, valid_to, value, source, confirmed)
select 'rate_component', 'CA', t.key, current_setting('t.e_day')::date, null,
       '{"percent":14.975,"components":[{"scheme":"GST","authority":"CA","percent":6},{"scheme":"QST","authority":"CA-QC","percent":8.975}]}',
       'synthetic version of #5296: the same total, another split from the eastern seller''s day', true
  from public.tax_reference t
 where t.domain = 'rate_component' and t.country = 'CA' and (t.value ->> 'percent')::numeric = 14.975
   and t.valid_to = current_setting('t.e_day')::date;

-- ── 3. west of UTC: a version beginning the day after the workspace's day does not ──
update public.tax_reference set valid_to = current_setting('t.w_day')::date + 1
 where domain = 'rate_component' and country = 'CA' and (value ->> 'percent')::numeric = 13 and valid_to is null;
insert into public.tax_reference (domain, country, key, valid_from, valid_to, value, source, confirmed)
select 'rate_component', 'CA', t.key, current_setting('t.w_day')::date + 1, null,
       '{"percent":13,"components":[{"scheme":"GST","authority":"CA","percent":5},{"scheme":"HST","authority":"CA-ON","percent":8}]}',
       'synthetic version of #5296: the same total, another split from the day after the western seller''s day', true
  from public.tax_reference t
 where t.domain = 'rate_component' and t.country = 'CA' and (t.value ->> 'percent')::numeric = 13
   and t.valid_to = current_setting('t.w_day')::date + 1;

select set_config('t.e_member', pg_temp.customer(current_setting('t.east')::uuid, 'east',
                  current_setting('t.e_period'), 14.975)::text, true);
select set_config('t.w_member', pg_temp.customer(current_setting('t.west')::uuid, 'west',
                  current_setting('t.w_period'), 13)::text, true);

select is(pg_temp.issue(current_setting('t.e_member')::uuid, current_setting('t.e_period')), '',
          'the seller at UTC+13 issues its month');
select is(pg_temp.split(current_setting('t.e_member')::uuid), 'GST:6000 QST:8975',
          'its tax is split by the version that begins on its own day, whatever the database''s day');
select is(pg_temp.issue(current_setting('t.w_member')::uuid, current_setting('t.w_period')), '',
          'the seller at UTC-10 issues its month at the same instant');
select is(pg_temp.split(current_setting('t.w_member')::uuid), 'HST:13000',
          'its tax keeps the version in force on its own day, not the one beginning the day after');
select is((select count(distinct issued_at)::int from public.invoices
            where member_id in (current_setting('t.e_member')::uuid, current_setting('t.w_member')::uuid)), 1,
          'both invoices were issued at the same instant');
select is((select count(*)::int from public.invoices
            where member_id in (current_setting('t.e_member')::uuid, current_setting('t.w_member')::uuid)), 2,
          'and each seller has its own invoice');

select * from finish();
rollback;
