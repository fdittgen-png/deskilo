-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5114 (1217): a dated rule is read on the day of the business event it governs. The rate components are read on
-- the tax point, the issuing gate on the issue day in the workspace's zone. A Quebec seller (America/Toronto) issues
-- late, for the month two months back: two adjacent versions of the 14.975 % split, with the same total and another
-- split, change on the first day of last month, so the period's tax point reads the old split although the new one
-- is in force today. Issued again after that reference refresh, an invoice of the same period takes the same split,
-- and the first invoice keeps its own. Then the gate changes on the issue day: the period's tax point is long past,
-- yet the issue is refused, because the gate governs the act of issuing. Rolled back.
begin;
select plan(15);

create or replace function pg_temp.seller(tag text) returns uuid language plpgsql as $seed$
declare
  uo uuid := gen_random_uuid();
  ws uuid;
begin
  insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
   values (uo,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',
           'owner-' || tag || '@dated5114.test','',now(),now(),now());
  insert into public.workspaces(name,country_code,currency_code,timezone,created_by,street,city,postal_code,
                                vat_regime,vat_id,legal_id,feature_flags,invoice_legal)
   values ('Dated 5114 ' || tag, 'CA', 'CAD', 'America/Toronto', uo, '100 Main St', 'Montreal', 'H2X 1Y4',
           'vat_registered', '123456789 RT0001', '1234567890 TQ0001', '{"invoicing":true}', '{"subdivision": "ON"}')
   returning id into ws;
  -- its first invoice waits for no answer about VAT
  update public.workspaces set vat_regime_confirmed_at = now()
   where id = ws;
  insert into public.members(workspace_id,user_id,is_owner,is_admin,joined_at) values (ws,uo,true,true,'2020-01-01');
  insert into public.vat_rates(workspace_id,label,percent,is_default,valid_from) values (ws,'GST+QST',14.975,true,'2000-01-01');
  perform set_config('request.jwt.claims', json_build_object('sub',uo,'role','authenticated')::text, true);
  return ws;
end;
$seed$;

-- a customer of the seller, charged CAD 1 000.00 net at 14.975 % for the period
create or replace function pg_temp.customer(ws uuid, tag text) returns uuid language plpgsql as $seed$
declare
  um uuid := gen_random_uuid();
  mm uuid;
begin
  insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
   values (um,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',
           'member-' || tag || '@dated5114.test','',now(),now(),now());
  insert into public.members(workspace_id,user_id,subscription_pct,joined_at,customer_capacity)
   values (ws,um,0,'2020-01-01','business') returning id into mm;
  update public.profiles set first_name = 'Synthetic', last_name = 'Customer', company = 'Customer Ltd',
         country_code='CA', street = '200 King St', city = 'Toronto', postal_code='M5H 1J9'
   where id = um;
  insert into public.ledger_entries(workspace_id,member_id,kind,category,amount_cents,description,period,vat_percent)
   values (ws,mm,'charge','adjustment',114975,'Desk licence',current_setting('t.period'),14.975);
  return mm;
end;
$seed$;

-- '' when the period's invoice is issued, else the refusal's message and detail
create or replace function pg_temp.issue(mm uuid) returns text language plpgsql as $q$
declare d text;
begin
  perform public.create_invoice((select workspace_id from public.members where id = mm), mm, current_setting('t.period'));
  return '';
exception when others then
  get stacked diagnostics d = pg_exception_detail;
  return coalesce(sqlerrm, '') || ' ' || coalesce(d, '');
end;
$q$;

-- the components of the period's invoice, scheme:tax in order
create or replace function pg_temp.split(mm uuid) returns text language sql as $q$
  select string_agg(c ->> 'scheme' || ':' || (c ->> 'tax_cents'), ' ' order by o)
    from public.invoices i
    cross join lateral jsonb_array_elements(i.vat_totals -> 0 -> 'components') with ordinality t(c, o)
   where i.member_id = mm and i.period = current_setting('t.period');
$q$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $d$
declare ws uuid := pg_temp.seller('qc');
begin
  perform set_config('t.ws', ws::text, true);
  -- the workspace's own day, and the month two months back: a late invoice
  perform set_config('t.today', public.workspace_today(ws)::text, true);
  perform set_config('t.period', to_char(public.workspace_today(ws) - interval '2 months', 'YYYY-MM'), true);
  -- the first day of last month: the new split begins there, after the period's tax point
  perform set_config('t.change', (date_trunc('month', public.workspace_today(ws)) - interval '1 month')::date::text, true);
end
$d$;

-- ── 1. the lookups read the day they are given ─────────────────────────
update public.tax_reference set valid_to = current_setting('t.change')::date
 where domain = 'rate_component' and country = 'CA' and (value ->> 'percent')::numeric = 14.975 and valid_to is null;
insert into public.tax_reference (domain, country, key, valid_from, valid_to, value, source, confirmed)
select 'rate_component', 'CA', t.key, current_setting('t.change')::date, null,
       '{"percent":14.975,"components":[{"scheme":"GST","authority":"CA","percent":6},{"scheme":"QST","authority":"CA-QC","percent":8.975}]}',
       'synthetic version of #5114: the same total, another split', true
  from public.tax_reference t
 where t.domain = 'rate_component' and t.country = 'CA' and (t.value ->> 'percent')::numeric = 14.975
   and t.valid_to = current_setting('t.change')::date;

select is(public.vat_percent_components_on('CA', 14.975, current_setting('t.change')::date - 1) -> 1 ->> 'percent', '9.975',
          'the day before the change reads the split that ends there');
select is(public.vat_percent_components_on('CA', 14.975, current_setting('t.change')::date) -> 1 ->> 'percent', '8.975',
          'the first day of the new version reads the new split: the interval is half open');
select is(public.vat_components_entry('CA', 14.975, 100000, 14975), public.vat_components_entry('CA', 14.975, 100000, 14975, current_setting('t.today')::date),
          'an entry without a date reads the version in force today, as before');
select is(public.vat_components_entry('CA', 14.975, 100000, 14975, current_setting('t.change')::date - 1) -> 'components' -> 0 ->> 'tax_cents',
          '5000', 'an entry on a date is split by that date''s version');

-- ── 2. a late invoice reads the components of its tax point ────────────
select set_config('t.first', pg_temp.customer(current_setting('t.ws')::uuid, 'first')::text, true);
select is(pg_temp.issue(current_setting('t.first')::uuid), '', 'the late invoice is issued');
select is(pg_temp.split(current_setting('t.first')::uuid), 'GST:5000 QST:9975',
          'its tax is split by the version in force at the period''s tax point, not today''s');
select is(public.vat_tax_point(current_setting('t.period')) < current_setting('t.change')::date, true,
          'positive control: the period''s tax point lies before the change');

-- ── 3. after a reference refresh the same business event takes the same decision ──
update public.tax_reference set source = source || ' (refreshed)'
 where domain = 'rate_component' and country = 'CA' and (value ->> 'percent')::numeric = 14.975;
select set_config('t.second', pg_temp.customer(current_setting('t.ws')::uuid, 'second')::text, true);
select is(pg_temp.issue(current_setting('t.second')::uuid), '', 'an invoice of the same period issued after the refresh');
select is(pg_temp.split(current_setting('t.second')::uuid), 'GST:5000 QST:9975', 'takes the same split as the first');
select is(pg_temp.split(current_setting('t.first')::uuid), 'GST:5000 QST:9975', 'and the first keeps its own');

-- ── 4. the gate is read on the issue day ───────────────────────────────
update public.tax_reference set valid_to = current_setting('t.today')::date
 where domain = 'issuing_gate' and country = 'CA' and key = 'gate' and valid_to is null;
insert into public.tax_reference (domain, country, key, valid_from, valid_to, value, source, confirmed)
values ('issuing_gate', 'CA', 'gate', current_setting('t.today')::date, null,
        '{"supported":false,"requires_tax_number":false,"national_channel_required":false,"currency":"CAD"}',
        'synthetic version of #5114: issuing withdrawn from the workspace''s today', true);
select is((public.issuing_gate_on('CA', current_setting('t.today')::date - 1) ->> 'supported')::boolean, true,
          'the gate of yesterday allowed issuing');
select is((public.issuing_gate_on('CA', current_setting('t.today')::date) ->> 'supported')::boolean, false,
          'the gate of the issue day does not');
select ok(public.issuing_gate_on('CA', null) is null, 'without a day the dated gate reads no rule');
select set_config('t.third', pg_temp.customer(current_setting('t.ws')::uuid, 'third')::text, true);
select ok(pg_temp.issue(current_setting('t.third')::uuid) like '%seller_country_unsupported%',
          'refused: the gate of the issue day governs, though the gate at the period''s tax point allowed it');
select is((select count(*)::int from public.invoices where member_id = current_setting('t.third')::uuid), 0,
          'and no invoice and no number were taken');

select * from finish();
rollback;
