-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Every door that takes a country from a person stores it as its upper-case code and refuses one that no list holds,
-- with one code (DKX08 {"field": <column>, "reason": "country_unknown"}).
--   * Each door is given `fr` (stored FR), ` de ` (stored DE: trimmed too), `ZZ` (refused with the code, nothing
--     written) and empty (accepted exactly where it was before: an address may name no country, a business and a VAT
--     filing profile may not).
--   * A business is based in a country of the operating list; an address names one of the postal list: Andorra is a
--     place a customer lives, not one a business is created in.
-- The doors: creating a business and a house of an organisation, the business's settings, its own row, the settings
-- import, a site, a supplier, a billing customer created and saved, the person's own profile, a VAT filing profile.
-- Rolled back.
begin;
select plan(82);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005096' || lpad(n::text, 4, '0'))::uuid;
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
-- the value [p_sql] reads, as the test's own role
create function pg_temp.read(p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  execute p_sql into v;
  return v;
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'country5096@example.test', '', now(), now(), now());
-- A: the business whose sites, suppliers, customers and VAT filing profiles are written; it heads an organisation.
-- B: the business whose own country is written.
insert into public.workspaces (id, name, country_code, currency_code, timezone, default_locale, created_by, environment, vat_regime, feature_flags) values
  (pg_temp.u(101), 'Country 5096 A', 'FR', 'EUR', 'Europe/Paris', 'fr', pg_temp.u(1), 'prod', 'vat_registered',
   '{"supplyExpenses": true, "moneyTab": true, "invoicing": true, "billingCustomers": true, "vatManagement": true, "vatDeclarations": true, "vatFilingProfiles": true, "multiSite": true}'),
  (pg_temp.u(102), 'Country 5096 B', 'DE', 'EUR', 'Europe/Berlin', 'de', pg_temp.u(1), 'dev', 'vat_registered', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(1), true, true, 'active', '2026-01-01');
-- A's own default site, so that the sites written here are further addresses: only the default one takes A's country
insert into public.sites (workspace_id, name, country_code, is_default) values (pg_temp.u(101), 'Country 5096 A', 'FR', true);
insert into public.organisations (id, name, head_workspace_id) values (pg_temp.u(301), 'Country group', pg_temp.u(101));
update public.workspaces set organisation_id = pg_temp.u(301) where id = pg_temp.u(101);
-- a billing customer of A whose address is saved again
insert into public.members (id, workspace_id, status) values (pg_temp.u(203), pg_temp.u(101), 'customer');
insert into public.billing_parties (member_id, workspace_id, company, country_code) values (pg_temp.u(203), pg_temp.u(101), 'Client SA', 'DE');

-- the doors: what writes [value] (%1$L) under the case's tag (%2$s), what puts the row back before it, what reads the
-- stored value
create temp table doors (o int primary key, door text, reset_sql text, write_sql text, read_sql text);
insert into doors values
  (1, 'create_workspace_once', null,
   'select public.create_workspace_once(gen_random_uuid(), ''Business %2$s'', %1$L, ''EUR'', ''Europe/Paris'', ''dev'', false)',
   'select country_code from public.workspaces where name = ''Business %2$s'''),
  (2, 'create_organisation_house_once', null,
   format('select public.create_organisation_house_once(%L, ''House %%2$s'', %%1$L, ''EUR'', ''Europe/Paris'', ''fr'', gen_random_uuid())', pg_temp.u(301)),
   'select country_code from public.workspaces where name = ''House %2$s'''),
  (3, 'save_workspace_settings',
   format('update public.workspaces set country_code = ''DE'' where id = %L', pg_temp.u(102)),
   format('select public.save_workspace_settings(%L, null, jsonb_build_object(''country_code'', %%1$L))', pg_temp.u(102)),
   format('select country_code from public.workspaces where id = %L', pg_temp.u(102))),
  (4, 'the business''s own row',
   format('update public.workspaces set country_code = ''DE'' where id = %L', pg_temp.u(102)),
   format('update public.workspaces set country_code = %%1$L where id = %L', pg_temp.u(102)),
   format('select country_code from public.workspaces where id = %L', pg_temp.u(102))),
  (5, 'import_workspace_settings_v1',
   format('update public.workspaces set country_code = ''DE'' where id = %L', pg_temp.u(102)),
   format('select public.import_workspace_settings_v1(%L, gen_random_uuid(), %%1$L, ''EUR'', ''Europe/Berlin'', null, null)', pg_temp.u(102)),
   format('select country_code from public.workspaces where id = %L', pg_temp.u(102))),
  (6, 'upsert_site', null,
   format('select public.upsert_site(%L, null, ''Site %%2$s'', '''', '''', '''', %%1$L, '''')', pg_temp.u(101)),
   'select country_code from public.sites where name = ''Site %2$s'''),
  (7, 'save_supplier', null,
   format('select public.save_supplier(%L, null, ''Supplier %%2$s'', '''', '''', '''', '''', '''', %%1$L, '''', ''S-%%2$s'')', pg_temp.u(101)),
   'select country_code from public.suppliers where name = ''Supplier %2$s'''),
  (8, 'billing_customer_create_v1', null,
   format('select public.billing_customer_create_v1(%L, jsonb_build_object(''company'', ''Customer %%2$s'', ''country_code'', %%1$L))', pg_temp.u(101)),
   'select country_code from public.billing_parties where company = ''Customer %2$s'''),
  (9, 'billing_party_save_v1',
   format('update public.billing_parties set country_code = ''DE'' where member_id = %L', pg_temp.u(203)),
   format('select public.billing_party_save_v1(%L, %L, jsonb_build_object(''company'', ''Client SA'', ''country_code'', %%1$L))', pg_temp.u(101), pg_temp.u(203)),
   format('select country_code from public.billing_parties where member_id = %L', pg_temp.u(203))),
  (10, 'the person''s own profile',
   format('update public.profiles set country_code = ''DE'' where id = %L', pg_temp.u(1)),
   'update public.profiles set country_code = %1$L where id = auth.uid()',
   format('select country_code from public.profiles where id = %L', pg_temp.u(1))),
  (11, 'vat_filing_profile_save_v1', null,
   format('select public.vat_filing_profile_save_v1(%L, gen_random_uuid(), jsonb_build_object(''country_code'', %%1$L, ''valid_from'', ''2026-01-01'', ''tax_office'', ''Office %%2$s''))', pg_temp.u(101)),
   'select country_code from public.vat_filing_profiles where tax_office = ''Office %2$s''');

-- what each door answers and stores: [want_stored] null where nothing is written; 'DE' where a refused write leaves the
-- row as it was
create temp table cases (o int, val text, want_got text, want_stored text, primary key (o, val));
insert into cases
select d.o, c.val,
       case when c.val = 'ZZ' then 'DKX08'
            when c.val = '' and d.o in (1, 2, 3, 4, 5) then 'DKX08'
            when c.val = '' and d.o = 11 then 'DKV03'
            else 'written' end,
       case when c.val = 'fr' then 'FR'
            when c.val = ' de ' then 'DE'
            when c.val = '' and d.o between 6 and 10 then ''
            when d.reset_sql is not null then 'DE'
            else null end
  from doors d, (values ('fr'), (' de '), ('ZZ'), ('')) c(val);
-- Andorra: an address names it, a business is not created there
insert into cases values (1, 'AD', 'DKX08', null), (6, 'AD', 'written', 'AD');

create temp table answers (o int, val text, got text, stored text);
do $run$
declare
  v_case record;
  v_tag text;
  v_got text;
begin
  for v_case in select c.*, d.reset_sql, d.write_sql, d.read_sql from cases c join doors d using (o) order by c.o, c.val loop
    v_tag := v_case.o || '-' || left(md5(v_case.val), 6);
    if v_case.reset_sql is not null then execute v_case.reset_sql; end if;
    v_got := pg_temp.door(1, format(v_case.write_sql, v_case.val, v_tag));
    insert into answers values (v_case.o, v_case.val, v_got,
                                pg_temp.read(format(v_case.read_sql, v_case.val, v_tag)));
  end loop;
end $run$;

select is(a.got, c.want_got, format('%s, %L: %s', d.door, c.val, case c.want_got when 'written' then 'accepted' else 'refused with ' || c.want_got end))
  from answers a join cases c using (o, val) join doors d using (o) order by a.o, a.val;
select is(a.stored, c.want_stored, format('%s, %L: stored %s', d.door, c.val, coalesce(quote_literal(c.want_stored), 'nothing')))
  from answers a join cases c using (o, val) join doors d using (o)
 where c.want_got = 'written' or c.want_stored is not null
 order by a.o, a.val;

select * from finish();
rollback;
