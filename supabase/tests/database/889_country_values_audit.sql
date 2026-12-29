-- SPDX-License-Identifier: AGPL-3.0-or-later
-- How many stored countries are outside the one country rule, by table and column, and where the rule is validated.
--   * The audit names a table, a column and a count, never a value (an address is personal data): a site stored as
--     `Atlantis` is counted, its name is not returned.
--   * The installation's operator and the service role may ask; a person of a business may not, an anonymous caller
--     cannot.
--   * Every column the rule holds is counted, read from the catalogue.
--   * The checks of the columns whose earlier rule was already the code are validated, and so is the feature
--     registry's (1259); those of the sites and the billing customers stay not valid, and every validated column
--     counts nothing.
--   * The feature registry's rows are written only by migrations: on a database built from them the audit counts none
--     outside the rule, so every row the repository writes meets it. The one list the chain writes outside the
--     earlier check, the EU group of the recapitulative statement, is kept as it is.
--   * normalized_country_codes() repairs any registry list by one rule: a code in any case, an alias or a country's
--     name becomes its code, `@eu` stays, anything else is dropped, and a list left empty is every country (null).
--   * The repair, end to end: with the check set aside, rows holding such lists are written, repaired by the
--     migration's own repair, and the check is put back and validated. A stored list that names no known country is
--     never widened to every country: the repair refuses and names the feature.
-- Rolled back.
begin;
select plan(25);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005099' || lpad(n::text, 4, '0'))::uuid;
$$;
-- [p_sql] as the user [n]; the SQLSTATE of its refusal, or 'written' when it was not refused
create function pg_temp.door(n int, p_sql text) returns text language plpgsql as $f$
declare v text := 'written';
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql;
  exception when others then
    v := sqlstate;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
-- the audit as the service role asks it
create function pg_temp.audit_rows() returns table (table_name text, column_name text, non_conforming bigint)
language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', '{"role": "service_role"}', true);
  return query select a.table_name, a.column_name, a.non_conforming from public.country_values_audit() a;
  perform set_config('request.jwt.claims', '', true);
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at) values
  (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'owner5099@example.test', '', now(), now(), now()),
  (pg_temp.u(3), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'operator5099@example.test', '', now(), now(), now());
insert into public.platform_admins (user_id) values (pg_temp.u(3));
insert into public.workspaces (id, name, country_code, currency_code, timezone, default_locale, created_by, environment, feature_flags) values
  (pg_temp.u(101), 'Audit 5099', 'FR', 'EUR', 'Europe/Paris', 'fr', pg_temp.u(1), 'dev', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01');

create temp table audit_before as select * from pg_temp.audit_rows();
-- a site stored before the rule with a value no code stands for: its check set aside and no trigger run, then the
-- check put back as the rule added it
alter table public.sites drop constraint sites_country_code_check;
set local session_replication_role = replica;
insert into public.sites (id, workspace_id, company_id, name, country_code) values (pg_temp.u(601), pg_temp.u(101), pg_temp.u(101), 'Nowhere', 'Atlantis');
set local session_replication_role = origin;
alter table public.sites add constraint sites_country_code_check
  check (public.country_code_ok(country_code, true)) not valid;
create temp table audit_after as select * from pg_temp.audit_rows();

-- ── the audit ──
select is(pg_temp.door(1, 'select count(*) from public.country_values_audit()'), 'DKN01',
  'a person of a business does not read the audit');
select is(pg_temp.door(3, 'select count(*) from public.country_values_audit()'), 'written',
  'the installation''s operator does');
select is(has_function_privilege('anon', 'public.country_values_audit()', 'execute'), false, 'an anonymous caller cannot ask');
select is((select proargnames from pg_proc where oid = 'public.country_values_audit()'::regprocedure),
  array['table_name', 'column_name', 'non_conforming'], 'the audit answers a table, a column and a count');
select is((select count(*) from audit_after a where a::text ilike '%atlantis%'), 0::bigint,
  'never a stored value');
select is((select non_conforming - (select non_conforming from audit_before b where b.table_name = 'sites' and b.column_name = 'country_code')
             from audit_after where table_name = 'sites' and column_name = 'country_code'),
  1::bigint, 'a stored value outside the rule is counted where it is');
select is((select array_agg(table_name || '.' || column_name order by table_name, column_name) from audit_after),
  array['billing_parties.country_code', 'business_departures.to_country', 'business_places.country', 'counter_country_operations.country_code', 'counter_evidence.country_code',
        'counter_evidence_kinds.country_code', 'counter_exemptions.country_code', 'customer_addresses.country_code', 'customer_vat_numbers.country',
        'feature_registry_entries.countries', 'freelance_projects.place_country', 'national_channel_acceptances.country_code',
        'national_channel_authorisations.country_code', 'profiles.country_code', 'remote_business_links.peer_country', 'sites.country_code',
        'suppliers.country_code', 'vat_filing_profiles.country_code', 'workspaces.country_code'],
  'every column the rule holds is counted');

-- ── what is validated ──
select is(
  (select array_agg(r.relname::text order by r.relname) from pg_constraint k
     join pg_class r on r.oid = k.conrelid
     join pg_namespace n on n.oid = r.relnamespace and n.nspname = 'public'
    where k.contype = 'c' and not k.convalidated
      and pg_get_constraintdef(k.oid) ~ '\mcountry_codes?_ok\('),
  array['billing_parties', 'sites'],
  'validated where the earlier rule was the code, and on the feature registry; two columns stay not valid');
select is(
  (select count(*) from audit_after
    where table_name not in ('billing_parties', 'sites') and non_conforming > 0),
  0::bigint, 'and no validated column holds a value outside it');
select is(
  (select non_conforming from audit_before where table_name = 'feature_registry_entries' and column_name = 'countries'),
  0::bigint, 'every feature registry row the migrations write names its countries as codes or the EU group');
select is((select countries from public.feature_registry_entries where feature_key = 'recapitulativeStatement'),
  array['@eu'], 'the recapitulative statement is still offered in every EU member state');

-- ── the repair rule ──
select is(public.normalized_country_codes(array['fr']), array['FR'], 'a lower-case code becomes the code');
select is(public.normalized_country_codes(array['el']), array['GR'],
  'an alias the tax reference names becomes the country it stands for');
select is(public.normalized_country_codes(array['Allemagne']), array['DE'], 'a country''s name becomes its code');
select is(public.normalized_country_codes(array['ZZ']), null::text[], 'an unknown code is dropped');
select is(public.normalized_country_codes(array[' de ', 'ZZ', 'fr', 'DE', '@EU', '']), array['DE', 'FR', '@eu'],
  'a mixed list keeps each country once, where it first stood, and drops what stands for none');
select is(public.normalized_country_codes(array['ZZ', 'Atlantis', '@xx']), null::text[],
  'the rule alone reads a list left with no country as every country');
select is(public.normalized_country_codes(array['DE', '@eu']), array['DE', '@eu'], 'a list within the rule is kept');
select is(public.normalized_country_codes(null), null::text[], 'every country stays every country');

-- ── the check ──
select throws_ok($$insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries)
                   values ('audit5366c', null, false, false, array['fr'])$$, '23514', null,
  'the check refuses a lower-case code');
select throws_ok($$insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries)
                   values ('audit5366d', null, false, false, array['@xx'])$$, '23514', null,
  'the check refuses a group it does not know');

-- ── the repair, end to end ──
-- the check set aside as an installation may have held lists before it; a row naming no known country refuses the
-- migration's repair, and once it is fixed by hand the repair runs over the rest
do $repair$
declare v_def text;
begin
  select pg_get_constraintdef(k.oid) into v_def from pg_constraint k
   where k.conrelid = 'public.feature_registry_entries'::regclass and k.conname = 'feature_registry_entries_countries_check';
  perform set_config('t.countries_check', v_def, true);
  alter table public.feature_registry_entries drop constraint feature_registry_entries_countries_check;
  insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
    ('audit5366a', null, false, false, array['fr', 'ZZ', 'el', 'FR']),
    ('audit5366b', null, false, false, array['Atlantis', '']);
end;
$repair$;
select throws_like('select public.feature_registry_countries_repair()',
  '%no known country: audit5366b %',
  'a stored list naming no known country is never widened to every country: the repair refuses and names the feature');
select is((select countries from public.feature_registry_entries where feature_key = 'audit5366a'),
  array['fr', 'ZZ', 'el', 'FR'], 'and writes nothing');
do $fixed$
begin
  -- the operator's own fix of the refused row
  update public.feature_registry_entries set countries = array['DE'] where feature_key = 'audit5366b';
  perform public.feature_registry_countries_repair();
  execute format('alter table public.feature_registry_entries add constraint feature_registry_entries_countries_check %s not valid',
    current_setting('t.countries_check'));
end;
$fixed$;
select is((select countries from public.feature_registry_entries where feature_key = 'audit5366a'), array['FR', 'GR'],
  'a stored list is repaired to the countries it named');
select lives_ok('alter table public.feature_registry_entries validate constraint feature_registry_entries_countries_check',
  'after the repair the check is validated over every row');

select * from finish();
rollback;
