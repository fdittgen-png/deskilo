-- SPDX-License-Identifier: AGPL-3.0-or-later
-- utc-date-file: the assertions hold with the business's day one day ahead of and one day behind the database's (workspace_today forced to current_date +/- 1 on the dev project, #4384)
-- #1916: an invoice is not issued while its essentials are unknown. The
-- checks run on the parties the invoice is about to freeze; create_invoice
-- refuses (SQLSTATE DKI01, the missing keys in DETAIL) BEFORE a number is
-- taken, so a refused invoice leaves no row and no gap. A consumer is not
-- asked for a postal address; a stated business capacity is.
begin;
select plan(31);

insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select ('00000000-0000-4000-8000-0000001917'||suffix)::uuid,'00000000-0000-0000-0000-000000000000',
 'authenticated','authenticated',suffix||'@essentials.test','',now(),now(),now()
  from unnest(array['a1','a2']) suffix;
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,feature_flags,invoice_legal) values
 ('00000000-0000-4000-8000-0000001917b1','Essentials','FR','EUR','Europe/Paris','00000000-0000-4000-8000-0000001917a1','dev',
  '{"invoicing":true}', '{}');
-- the regime is confirmed, so that each check below names only its own fact
update public.workspaces set vat_regime_confirmed_at = now() where id = '00000000-0000-4000-8000-0000001917b1';
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status,customer_capacity) values
 ('00000000-0000-4000-8000-0000001917c1','00000000-0000-4000-8000-0000001917b1','00000000-0000-4000-8000-0000001917a1',true,true,'active',null),
 ('00000000-0000-4000-8000-0000001917c2','00000000-0000-4000-8000-0000001917b1','00000000-0000-4000-8000-0000001917a2',false,false,'active',null);

create or replace function pg_temp.missing(p_parties jsonb, p_totals jsonb default '[]') returns text[] language sql as $$
  select public.invoice_essentials_missing('00000000-0000-4000-8000-0000001917b1',
    '00000000-0000-4000-8000-0000001917c2', p_parties, p_totals);
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

select is(pg_temp.missing('{"seller":{"street":"","city":""},"buyer":{"name":"B"}}'),
  array['seller_address'], 'no street and no city: the seller address is missing');
select is(pg_temp.missing('{"seller":{"street":"s","vat_regime":"vat_registered","vat_id":""},"buyer":{"name":"B"}}'),
  array['seller_vat_id','vat_rate_unresolved'],
  'a VAT-registered seller needs its identifier — and, with no default rate, a rate (#1917)');
select is(pg_temp.missing('{"seller":{"city":"c","vat_regime":"exempt","legal_id":"123456789","tax_exemption_reason":""},"buyer":{"name":"B"}}',
  '[{"category":"E"}]'), array[]::text[], 'the seller''s own exemption needs no stated basis: the statutory mention prints by default (0409)');
select is(pg_temp.missing('{"seller":{"city":"c","vat_regime":"exempt","legal_id":"123456789","tax_exemption_reason":"art. 261"},"buyer":{"name":"B"}}',
  '[{"category":"E"}]'), array[]::text[], 'the seller''s own exemption is a reviewed regime, with or without a free-text basis (0409)');
select is(pg_temp.missing('{"seller":{"city":"c","vat_regime":"exempt","legal_id":"123456789"},"buyer":{"name":"B","vat_treatment":"exempt","tax_exemption_reason":"art. 261"}}',
  '[{"category":"E"}]'), array['vat_treatment_unreviewed'], 'a buyer''s exemption on a free-text basis alone cannot qualify');
select is(pg_temp.missing('{"seller":{"city":"c"},"buyer":{"name":"B","vat_id":""}}', '[{"category":"AE"}]'),
  array['buyer_vat_id','vat_treatment_unreviewed'], 'reverse charge needs more than the buyer''s VAT identifier');
select is(pg_temp.missing('{"seller":{"city":"c"},"buyer":{"name":"","company":""}}'),
  array['buyer_name'], 'a document needs someone to address it to');
select is(pg_temp.missing('{"seller":{"city":"c"},"buyer":{"name":"B","street":"","city":""}}'),
  array[]::text[], 'a customer whose capacity is not stated is not asked for an address');

update public.members set customer_capacity = 'business' where id = '00000000-0000-4000-8000-0000001917c2';
select is(pg_temp.missing('{"seller":{"city":"c"},"buyer":{"name":"B","street":"","city":""}}'),
  array['buyer_address'], 'a stated business customer needs a postal address');
update public.members set customer_capacity = 'consumer' where id = '00000000-0000-4000-8000-0000001917c2';
select is(pg_temp.missing('{"seller":{"city":"c"},"buyer":{"name":"B","street":"","city":""}}'),
  array[]::text[], 'a consumer does not');

-- #1917: a default rate in force resolves; an unsupported seller country refuses.
insert into public.vat_rates(workspace_id,label,percent,is_default)
  values ('00000000-0000-4000-8000-0000001917b1','Standard',20,true);
select is(pg_temp.missing('{"seller":{"street":"s","vat_regime":"vat_registered","vat_id":"FR1"},"buyer":{"name":"B"}}'),
  array[]::text[], 'a resolvable default rate is not missing');
update public.vat_rates set active = false where workspace_id = '00000000-0000-4000-8000-0000001917b1';
select is(pg_temp.missing('{"seller":{"street":"s","vat_regime":"vat_registered","vat_id":"FR1"},"buyer":{"name":"B"}}'),
  array['vat_rate_unresolved'], 'an inactive default rate never falls back to 0 %');
-- a business held in a country the app does not offer (written before 1041, which refuses it at every door)
alter table public.workspaces disable trigger master_references_known;
update public.workspaces set country_code = 'JP' where id = '00000000-0000-4000-8000-0000001917b1';
alter table public.workspaces enable trigger master_references_known;
select is(pg_temp.missing('{"seller":{"city":"c"},"buyer":{"name":"B"}}'),
  array['seller_country_unsupported'], 'a country the clauses were not reviewed for refuses issuing');
select is(pg_temp.missing('{"seller":{"city":"c","country":"DE"},"buyer":{"name":"B"}}'),
  array[]::text[], 'the seller country stated on the party (DE) is reviewed');
update public.workspaces set country_code = 'FR' where id = '00000000-0000-4000-8000-0000001917b1';

-- #1917 (0393): an expired default no longer resolves with its own percent;
-- a 0 % charge with nothing explaining it, and VAT billed by a seller that
-- does not charge VAT, both refuse issuing. A 0 % credit does not.
update public.vat_rates set active = true, valid_from = '2000-01-01', valid_to = '2001-01-01'
 where workspace_id = '00000000-0000-4000-8000-0000001917b1';
select is(pg_temp.missing('{"seller":{"street":"s","vat_regime":"vat_registered","vat_id":"FR1"},"buyer":{"name":"B"}}'),
  array['vat_rate_unresolved'], 'an expired default rate is not in force');
update public.vat_rates set valid_to = null where workspace_id = '00000000-0000-4000-8000-0000001917b1';
select is(pg_temp.missing('{"seller":{"street":"s","vat_regime":"vat_registered","vat_id":"FR1"},"buyer":{"name":"B"}}',
  '[{"percent":0,"category":"O","gross_cents":1000}]'),
  array['vat_line_zero_unexplained'], 'a charge at 0 % with nothing explaining it refuses issuing');
select is(pg_temp.missing('{"seller":{"street":"s","vat_regime":"vat_registered","vat_id":"FR1"},"buyer":{"name":"B"}}',
  '[{"percent":0,"category":"O","gross_cents":-500}]'),
  array[]::text[], 'a credit at 0 % is money returned, not a supply');
select is(pg_temp.missing('{"seller":{"street":"s","vat_regime":"not_subject"},"buyer":{"name":"B"}}',
  '[{"percent":20,"category":"S","gross_cents":1200}]'),
  array['vat_charged_not_registered'], 'a seller that does not charge VAT never issues VAT');
select is(pg_temp.missing('{"seller":{"street":"s","vat_regime":"not_subject"},"buyer":{"name":"B"}}',
  '[{"percent":0,"category":"O","gross_cents":1000}]'),
  array[]::text[], 'and its 0 % lines are what they should be');
update public.workspaces set subscription_vat_rate_id =
  (select id from public.vat_rates where workspace_id = '00000000-0000-4000-8000-0000001917b1' limit 1)
 where id = '00000000-0000-4000-8000-0000001917b1';
select is(public.workspace_tariff_vat_percent('00000000-0000-4000-8000-0000001917b1', current_date),
  0::numeric, 'a subscription rate does not apply where the workspace does not charge VAT');

-- The gate itself: the workspace has no postal address. The owner issues.
select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-0000001917a1","role":"authenticated"}',true);
select throws_ok($$select public.create_invoice('00000000-0000-4000-8000-0000001917b1',
    '00000000-0000-4000-8000-0000001917c2', '2020-01', null, false, 'full', true)$$,
  'DKI01', 'invoice_essentials_missing', 'create_invoice refuses before taking a number');
select is((select count(*)::int from public.invoices where workspace_id = '00000000-0000-4000-8000-0000001917b1'),
  0, 'and leaves no invoice behind');

-- #1917: the rate table refuses an explicit NULL percent or category and an
-- omitted percent, so a rate row never carries a missing rate that could be
-- read as 0 %. An omitted category is the documented default S (0072): a rate
-- row says its percent itself.
select throws_ok($$insert into public.vat_rates(workspace_id,label,percent)
    values ('00000000-0000-4000-8000-0000001917b1','No percent',null)$$,
  '23502', null, 'an explicit NULL percent is refused by the table, never read as 0 %');
select throws_ok($$insert into public.vat_rates(workspace_id,label,percent,category)
    values ('00000000-0000-4000-8000-0000001917b1','No category',20,null)$$,
  '23502', null, 'an explicit NULL tax category is refused by the table');
select throws_ok($$insert into public.vat_rates(workspace_id,label)
    values ('00000000-0000-4000-8000-0000001917b1','Percent omitted')$$,
  '23502', null, 'a rate with no percent at all is refused: nothing defaults to 0 %');

-- Nobody has said how the business stands towards VAT: its first invoice asks, a business that already issued one is
-- not stopped, and a seller under a sales tax has no such question.
update public.workspaces set vat_regime_confirmed_at = null, country_code = 'FR'
 where id = '00000000-0000-4000-8000-0000001917b1';
select is(pg_temp.missing('{"seller":{"city":"c"},"buyer":{"name":"B"}}'),
  array['seller_regime_unconfirmed'], 'unconfirmed and new: the first invoice asks for the VAT regime');
select throws_ok($$select public.create_invoice('00000000-0000-4000-8000-0000001917b1',
    '00000000-0000-4000-8000-0000001917c2', '2020-01', null, false, 'full', true)$$,
  'DKI01', 'invoice_essentials_missing', 'and create_invoice refuses it');
update public.workspaces set vat_regime_confirmed_at = now() where id = '00000000-0000-4000-8000-0000001917b1';
select is(pg_temp.missing('{"seller":{"city":"c"},"buyer":{"name":"B"}}'),
  array[]::text[], 'confirmed: nothing is asked any more');
update public.workspaces set vat_regime = 'exempt' where id = '00000000-0000-4000-8000-0000001917b1';
select is(pg_temp.missing('{"seller":{"city":"c","vat_regime":"exempt","legal_id":"123456789"},"buyer":{"name":"B"}}'),
  array['seller_regime_unconfirmed'], 'a regime changed without a confirmation is asked again');
insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                             member_name, workspace_name, issuer_name, signature, period)
values ('00000000-0000-4000-8000-0000001917b1', '00000000-0000-4000-8000-0000001917c2',
        '00000000-0000-4000-8000-0000001917c1', 'OLD-1', 'July', '[]'::jsonb, 5000, 'EUR',
        'B', 'Essentials', 'O', 'sig', '2020-07');
select is(pg_temp.missing('{"seller":{"city":"c","vat_regime":"exempt","legal_id":"123456789"},"buyer":{"name":"B"}}'),
  array[]::text[], 'unconfirmed with an old invoice: not stopped');
select is(pg_temp.missing('{"seller":{"city":"c","vat_regime":"exempt"},"buyer":{"name":"B"}}'),
  array['seller_tax_number'], 'an exempt French seller with neither number is asked for its registration number');

select * from finish();
rollback;
