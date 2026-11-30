-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- #4533 (1038) -- who files a VAT return is kept per business and country, dated, and frozen on each return. A French business keeps a
-- profile from 1 January; its first quarter is prepared (the return records the business and the profile in force on 31 March) and
-- filed. A change of the profile dated after that quarter, a change dated inside it and a change of the business's own name leave the
-- filed return's filer byte-identical; the second quarter, prepared and prepared again, takes the profile in force on its own last day.
-- An Italian profile keeps its declarant beside the French one. Facts a country does not file, a malformed fiscal code, a row changed or
-- deleted directly, another business, a plain member and the feature off are refused. Rolled back.
begin;
select plan(26);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
-- the refusal a statement meets, as 'SQLSTATE detail', or 'ok'
create or replace function pg_temp.refusal(p_sql text) returns text language plpgsql as $f$
declare v_state text; v_detail text;
begin
  execute p_sql;
  return 'ok';
exception when others then
  get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
  return v_state || ' ' || coalesce(v_detail, '');
end
$f$;
create or replace function pg_temp.as_user(p_user uuid) returns void language sql as $f$
  select set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated')::text, true)
$f$;
-- the profile rows of the business a user reads, through the table's policies
create or replace function pg_temp.seen(p_user uuid) returns int language plpgsql as $f$
declare v int;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  set local role authenticated;
  select count(*) into v from public.vat_filing_profiles where workspace_id = '00000000-0000-4000-8000-000000006320';
  reset role;
  return v;
end
$f$;
create or replace function pg_temp.save(p_ws uuid, p_profile jsonb) returns jsonb language sql as $f$
  select public.vat_filing_profile_save_v1(p_ws, gen_random_uuid(), p_profile)
$f$;
create or replace function pg_temp.filer(p_ws uuid, p_start date) returns jsonb language sql stable as $f$
  select filer from public.vat_declarations where workspace_id = p_ws and period_start = p_start
$f$;
-- the tax office of the profile row a return names
create or replace function pg_temp.office(p_ws uuid, p_start date) returns text language sql stable as $f$
  select p.tax_office from public.vat_filing_profiles p where p.id = (pg_temp.filer(p_ws, p_start) -> 'profile' ->> 'id')::uuid
$f$;

grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', format('filer-%s@deskilo.test', n), '', now(), now(), now()
  from generate_series(6321, 6323) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, street, postal_code, city, vat_id, legal_id, feature_flags) values
  (pg_temp.u(6320), 'Atelier Filer', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(6321), 'vat_registered', '1 rue de la Paix', '75002', 'Paris',
   'FR12345678901', '123456789',
   '{"moneyTab": true, "invoicing": true, "vatManagement": true, "vatDeclarations": true, "vatFilingProfiles": true}'),
  (pg_temp.u(6330), 'Other Filer', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(6323), 'vat_registered', '', '', '', '', '',
   '{"moneyTab": true, "invoicing": true, "vatManagement": true, "vatDeclarations": true, "vatFilingProfiles": true}');
insert into public.members (workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(6320), pg_temp.u(6321), true, true, 'active'),
  (pg_temp.u(6320), pg_temp.u(6322), false, false, 'active'),
  (pg_temp.u(6330), pg_temp.u(6323), true, true, 'active')
on conflict do nothing;

-- the owner keeps a profile from 1 January and prepares the first quarter
select pg_temp.as_user(pg_temp.u(6321));
select pg_temp.save(pg_temp.u(6320), '{"country_code": "FR", "valid_from": "2026-01-01", "tax_office": "SIE Paris 2e", "tax_office_code": "75102", "tax_number": "", "period": "quarter"}');
select public.save_vat_declaration(pg_temp.u(6320), '2026-01-01', '2026-03-31');
select is(pg_temp.office(pg_temp.u(6320), '2026-01-01'), 'SIE Paris 2e',
  'a prepared return records the profile in force on the period''s last day');
select is(pg_temp.filer(pg_temp.u(6320), '2026-01-01') ->> 'name', 'Atelier Filer', 'and the business''s name as it stands');
select is(pg_temp.filer(pg_temp.u(6320), '2026-01-01') ->> 'vat_id', 'FR12345678901', 'and its VAT identifier');
select is((select array_agg(k order by k) from jsonb_object_keys(pg_temp.filer(pg_temp.u(6320), '2026-01-01') -> 'profile') k), array['id', 'valid_from'],
  'the return names the profile row by its id and day only: the facts stay behind the profiles'' own right');
select public.mark_vat_declaration_submitted(
  (select id from public.vat_declarations where workspace_id = pg_temp.u(6320) and period_start = '2026-01-01'), 'manual', 'DGFIP-1');
select set_config('t.filed', pg_temp.filer(pg_temp.u(6320), '2026-01-01')::text, true);

-- changes after the quarter was filed: a profile dated after it, one dated inside it, the business's own name
select pg_temp.save(pg_temp.u(6320), '{"country_code": "FR", "valid_from": "2026-04-01", "tax_office": "SIE Lyon 3e", "period": "quarter"}');
select pg_temp.save(pg_temp.u(6320), '{"country_code": "FR", "valid_from": "2026-02-01", "tax_office": "SIE Paris 9e", "period": "quarter"}');
update public.workspaces set name = 'Atelier Filer SAS' where id = pg_temp.u(6320);
select is(pg_temp.filer(pg_temp.u(6320), '2026-01-01')::text, current_setting('t.filed'),
  'a filed return keeps its filer byte-identical: a later profile, one dated inside its period and a new name move nothing');
select is(pg_temp.refusal($$ update public.vat_declarations set filer = '{}' where workspace_id = '00000000-0000-4000-8000-000000006320' and period_start = '2026-01-01' $$),
  'DKV04 {"reason": "return_guarded"}', 'the filer of a filed return is not changed directly');

-- the second quarter takes the profile in force on its own last day, and again when prepared again
select public.save_vat_declaration(pg_temp.u(6320), '2026-04-01', '2026-06-30');
select is(pg_temp.office(pg_temp.u(6320), '2026-04-01'), 'SIE Lyon 3e', 'the next quarter takes the profile in force on 30 June');
select is(pg_temp.filer(pg_temp.u(6320), '2026-04-01') ->> 'name', 'Atelier Filer SAS', 'and the business as it stands now');
select pg_temp.save(pg_temp.u(6320), '{"country_code": "FR", "valid_from": "2026-05-01", "tax_office": "SIE Nice", "period": "quarter"}');
select public.save_vat_declaration(pg_temp.u(6320), '2026-04-01', '2026-06-30');
select is(pg_temp.office(pg_temp.u(6320), '2026-04-01'), 'SIE Nice', 'a return prepared again takes the newer profile');
select is(pg_temp.refusal($$ update public.vat_declarations set filer = '{}' where workspace_id = '00000000-0000-4000-8000-000000006320' and period_start = '2026-04-01' $$),
  'DKV04 {"reason": "return_guarded"}', 'the filer of a prepared return comes only from its preparation');

-- two countries keep their own; the Italian declarant is kept once
select pg_temp.save(pg_temp.u(6320), '{"country_code": "IT", "valid_from": "2026-01-01", "tax_office": "Milano 1", "facts": {"declarant_fiscal_code": "RSSMRA80A01F205X", "declarant_role": "1"}}');
select is((public.vat_filing_profile_at(pg_temp.u(6320), 'IT', '2026-06-30')).facts ->> 'declarant_fiscal_code', 'RSSMRA80A01F205X', 'the Italian profile keeps its declarant');
select is((public.vat_filing_profile_at(pg_temp.u(6320), 'FR', '2026-06-30')).tax_office, 'SIE Nice', 'the French profile is its own');
select is((public.vat_filing_profile_at(pg_temp.u(6320), 'FR', '2025-12-31')).id, null, 'before the first profile applies, none is in force');

-- the same country and day saved again: one active row, the earlier one retired
select pg_temp.save(pg_temp.u(6320), '{"country_code": "FR", "valid_from": "2026-05-01", "tax_office": "SIE Nice Est", "period": "quarter"}');
select is((select count(*)::int from public.vat_filing_profiles where workspace_id = pg_temp.u(6320) and country_code = 'FR' and valid_from = '2026-05-01' and retired_at is null),
  1, 'saving again for the same day keeps one active row');
select is((public.vat_filing_profile_at(pg_temp.u(6320), 'FR', '2026-06-30')).tax_office, 'SIE Nice Est', 'and it is the one in force');

-- refusals
select is(pg_temp.refusal($$ select pg_temp.save('00000000-0000-4000-8000-000000006320', '{"country_code": "FR", "valid_from": "2026-07-01", "facts": {"siret_hint": "x"}}') $$),
  'DKV03 facts_malformed', 'a fact no VAT file states is refused');
select is(pg_temp.refusal($$ select pg_temp.save('00000000-0000-4000-8000-000000006320', '{"country_code": "IT", "valid_from": "2026-07-01", "facts": {"declarant_fiscal_code": "ABC"}}') $$),
  'DKV03 facts_malformed', 'a malformed Italian fiscal code is refused');
select is(pg_temp.refusal($$ update public.vat_filing_profiles set tax_office = 'x' where workspace_id = '00000000-0000-4000-8000-000000006320' $$),
  'DKV03 profile_fixed', 'a profile row never changes');
select is(pg_temp.refusal($$ delete from public.vat_filing_profiles where workspace_id = '00000000-0000-4000-8000-000000006320' $$),
  'DKV03 profile_fixed', 'a profile row is never deleted');
select ok(pg_temp.refusal($$ select pg_temp.save('00000000-0000-4000-8000-000000006330', '{"country_code": "FR", "valid_from": "2026-07-01"}') $$) <> 'ok',
  'the owner of one business keeps no profile in another');
select pg_temp.as_user(pg_temp.u(6322));
select ok(pg_temp.refusal($$ select pg_temp.save('00000000-0000-4000-8000-000000006320', '{"country_code": "FR", "valid_from": "2026-07-01"}') $$) <> 'ok',
  'a member without the settings right keeps no profile');
select is(pg_temp.seen(pg_temp.u(6322)), 0, 'a member without the settings right reads no profile row');
select ok(pg_temp.seen(pg_temp.u(6321)) > 0, 'the owner reads them');
-- the business's export: the profiles go with it only for whoever reads them (workspaceSettings), not for exportData alone
update public.workspaces set role_permissions = coalesce(role_permissions, '{}'::jsonb) || '{"member": ["exportData"]}' where id = pg_temp.u(6320);
select pg_temp.as_user(pg_temp.u(6322));
select ok(not exists (select 1 from jsonb_array_elements(public.export_workspace_records(pg_temp.u(6320))) t
                     where t ->> 'table' in ('vat_filing_profiles', 'retention_policies', 'privacy_data_stores')),
  'a member who may export the business but not read its settings gets no filing profile, retention policy or data store');
select pg_temp.as_user(pg_temp.u(6321));
select ok(exists (select 1 from jsonb_array_elements(public.export_workspace_records(pg_temp.u(6320))) t where t ->> 'table' = 'vat_filing_profiles'),
  'the owner''s export carries them');
select pg_temp.as_user(pg_temp.u(6321));
update public.workspaces set feature_flags = feature_flags || '{"vatFilingProfiles": false}' where id = pg_temp.u(6320);
select ok(pg_temp.refusal($$ select pg_temp.save('00000000-0000-4000-8000-000000006320', '{"country_code": "FR", "valid_from": "2026-07-01"}') $$) <> 'ok',
  'with the feature off no profile is kept');

select * from finish();
rollback;
