-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5295 (1224): an issued invoice's legal snapshot names the dated tax rules its issue read -- the issuing gate row on
-- the issue day in the workspace's zone, the rate component row on the tax point -- and a later refresh of the
-- reference changes none of it. A Canadian seller at UTC-10 (Pacific/Honolulu) invoices a month that has ended, so
-- its tax point is that month's last day at every hour of the run; the issue day is read through workspace_today.
-- The refresh closes the component row on the tax point and puts a new row in force from it (another id, another
-- split), as a re-import does: the invoice keeps the row it named and the split it froze, and the next invoice names the new row.
-- Rolled back.
begin;
select plan(13);

create or replace function pg_temp.seller() returns uuid language plpgsql as $seed$
declare
  uo uuid := gen_random_uuid();
  ws uuid;
begin
  insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
   values (uo,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',
           'owner@taxrules5295.test','',now(),now(),now());
  insert into public.workspaces(name,country_code,currency_code,timezone,created_by,street,city,postal_code,
                                vat_regime,vat_id,legal_id,feature_flags,invoice_legal)
   values ('Tax rules 5295', 'CA', 'CAD', 'Pacific/Honolulu', uo, '100 Main St', 'Montreal', 'H2X 1Y4',
           'vat_registered', '123456789 RT0001', '1234567890 TQ0001', '{"invoicing":true}', '{"subdivision": "ON"}')
   returning id into ws;
  -- its first invoice waits for no answer about VAT
  update public.workspaces set vat_regime_confirmed_at = now()
   where id = ws;
  insert into public.members(workspace_id,user_id,is_owner,is_admin,joined_at) values (ws,uo,true,true,'2020-01-01');
  insert into public.vat_rates(workspace_id,label,percent,is_default,valid_from)
   values (ws,'Sales tax',14.975,true,'2000-01-01');
  return ws;
end;
$seed$;

-- a customer of the seller, charged CAD 1 000.00 net at 14.975 % for the period
create or replace function pg_temp.customer(ws uuid, tag text, period text) returns uuid
language plpgsql as $seed$
declare
  um uuid := gen_random_uuid();
  mm uuid;
begin
  insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
   values (um,'00000000-0000-0000-0000-000000000000','authenticated','authenticated',
           'member-' || tag || '@taxrules5295.test','',now(),now(),now());
  insert into public.members(workspace_id,user_id,subscription_pct,joined_at,customer_capacity)
   values (ws,um,0,'2020-01-01','business') returning id into mm;
  update public.profiles set first_name = 'Synthetic', last_name = 'Customer', company = 'Customer Ltd',
         country_code='CA', street = '200 King St', city = 'Toronto', postal_code='M5H 1J9'
   where id = um;
  insert into public.ledger_entries(workspace_id,member_id,kind,category,amount_cents,description,period,vat_percent)
   values (ws,mm,'charge','adjustment',114975,'Desk licence',period,14.975);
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

-- the member's invoice's legal snapshot
create or replace function pg_temp.snap(mm uuid) returns jsonb language sql as $q$
  select i.legal_snapshot from public.invoices i where i.member_id = mm;
$q$;

-- the id of the reference row of a domain in force on a day for Canada (and 14.975 % for a component)
create or replace function pg_temp.row_on(p_domain text, p_on date) returns text language sql as $q$
  select t.id::text from public.tax_reference t
   where t.domain = p_domain and t.country = 'CA'
     and (p_domain <> 'rate_component' or (t.value ->> 'percent')::numeric = 14.975)
     and t.valid_from <= p_on and (t.valid_to is null or t.valid_to > p_on)
   order by t.valid_from desc limit 1;
$q$;

do $d$
declare
  ws uuid := pg_temp.seller();
  -- the month before the seller's own month: ended at every hour, taxed on its last day
  period text := to_char(public.workspace_today(ws) - make_interval(months => 1), 'YYYY-MM');
begin
  perform set_config('t.ws', ws::text, true);
  perform set_config('t.period', period, true);
  perform set_config('t.day', public.workspace_today(ws)::text, true);
  perform set_config('t.tp', ((to_date(period || '-01', 'YYYY-MM-DD') + make_interval(months => 1))::date - 1)::text, true);
  perform set_config('t.first', pg_temp.customer(ws, 'first', period)::text, true);
  perform set_config('t.second', pg_temp.customer(ws, 'second', period)::text, true);
end
$d$;

-- ── 1. the issue names the rows it read and the days that chose them ─────
select is(pg_temp.issue(current_setting('t.first')::uuid, current_setting('t.period')), '',
          'the seller issues the month that has ended');
select is(pg_temp.snap(current_setting('t.first')::uuid) #>> '{tax_rules,gate,on}', current_setting('t.day'),
          'the gate is read on the issue day, in the workspace''s zone');
select is(pg_temp.snap(current_setting('t.first')::uuid) #>> '{tax_rules,gate,rule,id}',
          pg_temp.row_on('issuing_gate', current_setting('t.day')::date),
          'the snapshot names the gate row in force that day');
select is(pg_temp.snap(current_setting('t.first')::uuid) #>> '{tax_rules,components,on}', current_setting('t.tp'),
          'the components are read on the tax point, the last day of the month');
select is(pg_temp.snap(current_setting('t.first')::uuid) #>> '{tax_rules,components,rules,0,id}',
          pg_temp.row_on('rate_component', current_setting('t.tp')::date),
          'the snapshot names the component row in force on the tax point');
select is(jsonb_array_length(pg_temp.snap(current_setting('t.first')::uuid) #> '{tax_rules,components,rules}'), 1,
          'one rate, one component row');
select is(pg_temp.snap(current_setting('t.first')::uuid) ->> 'fingerprint',
          encode(extensions.digest(convert_to((pg_temp.snap(current_setting('t.first')::uuid) - 'fingerprint')::text,
                 'UTF8'), 'sha256'), 'hex'),
          'the fingerprint covers the named rules');
select ok(not (public.invoice_legal_snapshot(current_setting('t.ws')::uuid, current_setting('t.first')::uuid, '{}'::jsonb)
               ? 'tax_rules'),
          'the snapshot function alone is unchanged: only an issued invoice carries the rules');

do $d$
begin
  perform set_config('t.frozen', pg_temp.snap(current_setting('t.first')::uuid)::text, true);
  perform set_config('t.totals', (select vat_totals::text from public.invoices
                                    where member_id = current_setting('t.first')::uuid), true);
  perform set_config('t.old_row', pg_temp.row_on('rate_component', current_setting('t.tp')::date), true);
end
$d$;

-- ── 2. a refresh of the reference: a new row in force on the tax point ──
update public.tax_reference set valid_to = current_setting('t.tp')::date
 where id = current_setting('t.old_row')::uuid;
insert into public.tax_reference (domain, country, key, valid_from, valid_to, value, source, confirmed)
values ('rate_component', 'CA', 'refresh_5295', current_setting('t.tp')::date, null,
        '{"percent":14.975,"components":[{"scheme":"GST","authority":"CA","percent":6},{"scheme":"QST","authority":"CA-QC","percent":8.975}]}',
        'synthetic refresh of #5295: a new row in force from the tax point', true);

select isnt(pg_temp.row_on('rate_component', current_setting('t.tp')::date), current_setting('t.old_row'),
            'the refresh put another row in force on the tax point');
select is(pg_temp.snap(current_setting('t.first')::uuid)::text, current_setting('t.frozen'),
          'the issued invoice keeps its snapshot to the byte, the row it named included');
select is((select vat_totals::text from public.invoices where member_id = current_setting('t.first')::uuid),
          current_setting('t.totals'), 'and the split it froze');

-- ── 3. the next issue names the refreshed row ──────────────────────────
select is(pg_temp.issue(current_setting('t.second')::uuid, current_setting('t.period')), '',
          'the seller issues the same month to another customer after the refresh');
select is(pg_temp.snap(current_setting('t.second')::uuid) #>> '{tax_rules,components,rules,0,id}',
          pg_temp.row_on('rate_component', current_setting('t.tp')::date),
          'its snapshot names the row in force after the refresh');

select * from finish();
rollback;
