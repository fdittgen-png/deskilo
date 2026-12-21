-- SPDX-License-Identifier: AGPL-3.0-or-later
-- How many stored countries are outside the one country rule, by table and column, and where the rule is validated.
--   * The audit names a table, a column and a count, never a value (an address is personal data): a site stored as
--     `Atlantis` is counted, its name is not returned.
--   * The installation's operator and the service role may ask; a person of a business may not, an anonymous caller
--     cannot.
--   * Every column the rule holds is counted, read from the catalogue.
--   * The checks of the columns whose earlier rule was already the code are validated; those of the sites, the billing
--     customers and the feature registry stay not valid, and every validated column counts nothing.
-- Rolled back.
begin;
select plan(9);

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
  array['billing_parties.country_code', 'counter_country_operations.country_code', 'counter_evidence.country_code',
        'counter_evidence_kinds.country_code', 'counter_exemptions.country_code', 'feature_registry_entries.countries',
        'national_channel_acceptances.country_code', 'profiles.country_code', 'sites.country_code',
        'suppliers.country_code', 'vat_filing_profiles.country_code', 'workspaces.country_code'],
  'every column the rule holds is counted');

-- ── what is validated ──
select is(
  (select array_agg(r.relname::text order by r.relname) from pg_constraint k
     join pg_class r on r.oid = k.conrelid
     join pg_namespace n on n.oid = r.relnamespace and n.nspname = 'public'
    where k.contype = 'c' and not k.convalidated
      and pg_get_constraintdef(k.oid) ~ '\mcountry_codes?_ok\('),
  array['billing_parties', 'feature_registry_entries', 'sites'],
  'the rule is validated wherever the earlier rule was already the code; only three columns stay not valid');
select is(
  (select count(*) from audit_after
    where table_name not in ('billing_parties', 'feature_registry_entries', 'sites') and non_conforming > 0),
  0::bigint, 'and no validated column holds a value outside it');

select * from finish();
rollback;
