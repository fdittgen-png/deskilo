-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4531 (1029): the local side of an accounting map is a record of the business and the key is derived from it. A tax map picks a rate by
-- its id and keeps the link when the rate is renamed or when its percent changes (the key is read for the day asked, following the rate's
-- versions); an unknown or another business's record is refused (DKA03); an account or item map needs a book mapping of the chart behind
-- its role (DKA04), the typed key included; a party is picked by id; a map whose record is retired or gone says so in the connection's
-- JSON and stays readable; the typed key still works for an older app where a record answers it. Rolled back.
begin;
select plan(22);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004531' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  return coalesce(v, 'null');
end $f$;
create function pg_temp.try(p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  return coalesce(v, 'null');
end $f$;
-- save a map as the owner; its answer is the connection JSON, or ERR sqlstate detail
create function pg_temp.save(p_kind text, p_key text, p_local uuid, p_on date default null) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.save_accounting_map_v1(%L, %L, %L, '''', ''X1'', '''', %L, %L)::text', pg_temp.u(401), p_kind, p_key, p_local, p_on))
$f$;
-- what the connection says of the map of [kind, key]: local_state
create function pg_temp.state(p_kind text, p_key text) returns text language sql as $f$
  select (select e ->> 'local_state' from jsonb_array_elements(public.accounting_connection_json(c) -> 'maps') e
           where e ->> 'kind' = p_kind and e ->> 'key' = p_key)
    from public.accounting_connections c where c.id = pg_temp.u(401)
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'maps4531' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Maps 4531', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"moneyTab": true, "invoicing": true, "accountingBook": true, "accountingConnectors": true}'),
  (pg_temp.u(102), 'Other 4531', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(2), '{"moneyTab": true, "invoicing": true, "accountingBook": true, "accountingConnectors": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(2), true, true, 'active', '2026-01-01');
insert into public.sites (id, workspace_id, name) values (pg_temp.u(301), pg_temp.u(101), 'Studio'), (pg_temp.u(302), pg_temp.u(102), 'Elsewhere');
insert into public.accounting_connections (id, workspace_id, issuer_site_id, target_id, auth_kind, status)
values (pg_temp.u(401), pg_temp.u(101), pg_temp.u(301), 'pennylane', 'token', 'connected');
insert into public.book_accounts (id, workspace_id, issuer_site_id, code, name, account_type) values
  (pg_temp.u(501), pg_temp.u(101), pg_temp.u(301), '706000', 'Sales', 'income'),
  (pg_temp.u(502), pg_temp.u(102), pg_temp.u(302), '706000', 'Sales', 'income');
insert into public.book_mappings (id, workspace_id, issuer_site_id, role, account_id, effective_from) values
  (pg_temp.u(601), pg_temp.u(101), pg_temp.u(301), 'revenue:standard', pg_temp.u(501), '2020-01-01'),
  (pg_temp.u(602), pg_temp.u(102), pg_temp.u(302), 'revenue:reduced', pg_temp.u(502), '2020-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, group_key, valid_from) values
  (pg_temp.u(701), pg_temp.u(101), 'Standard 20', 20, 'S', 'standard', '2014-01-01'),
  (pg_temp.u(703), pg_temp.u(102), 'Other 5.5', 5.5, 'S', 'reduced', '2014-01-01');

-- ── an account map names a book mapping of the chart ──
select is(pg_temp.run_as(1, format('select (e ->> ''key'') from jsonb_array_elements(public.save_accounting_map_v1(%L, ''account'', '''', '''', ''706000'', '''', %L, null) -> ''maps'') e', pg_temp.u(401), pg_temp.u(601))),
  'revenue:standard', 'a map picked from the chart has the key of its role, derived');
select is(pg_temp.state('account', 'revenue:standard'), 'ok', 'and says its record is there');
select is(pg_temp.save('account', '', pg_temp.u(602)), 'ERR DKA04 map_account_unknown', 'a book mapping of another business is no account of the chart');
select is(pg_temp.save('account', 'revenue:reduced', null), 'ERR DKA04 map_account_unknown', 'a typed role the chart does not carry is refused: no account behind it');
select ok(pg_temp.save('account', 'revenue:standard', null) like '{%', 'a typed role the chart carries is still taken (compatibility), and linked to its mapping');
select is((select local_id::text from public.accounting_maps where connection_id = pg_temp.u(401) and map_key = 'revenue:standard'), pg_temp.u(601)::text, 'the record is found from the typed key');

-- ── a tax map picks a rate by id ──
select ok(pg_temp.save('tax', '', pg_temp.u(701), '2026-06-01') like '{%', 'a tax map picks a rate of the business by its id');
select is(pg_temp.state('tax', 'VAT|FR|taxed|20|2014'), 'ok', 'its key is derived from the rate: scheme, country, treatment, percent, version');
select is(pg_temp.save('tax', '', pg_temp.u(703), '2026-06-01'), 'ERR DKA03', 'a rate of another business is refused');
select is(pg_temp.save('tax', '', gen_random_uuid(), '2026-06-01'), 'ERR DKA03', 'so is an unknown record');
update public.vat_rates set label = 'Normal 20 %' where id = pg_temp.u(701);
select is(pg_temp.state('tax', 'VAT|FR|taxed|20|2014'), 'ok', 'a rename of the rate leaves the map as it was');
-- the rate changes its percent in a new version: the old row ends, the new one supersedes it
update public.vat_rates set valid_to = '2027-12-31' where id = pg_temp.u(701);
insert into public.vat_rates (id, workspace_id, label, percent, category, group_key, valid_from, supersedes_id)
values (pg_temp.u(702), pg_temp.u(101), 'Standard 21', 21, 'S', 'standard', '2028-01-01', pg_temp.u(701));
select is(public.accounting_tax_key_at(pg_temp.u(101), pg_temp.u(701), '2026-06-01'), 'VAT|FR|taxed|20|2014', 'a document of the old year still reads the old key');
select is(public.accounting_tax_key_at(pg_temp.u(101), pg_temp.u(701), '2028-06-01'), 'VAT|FR|taxed|21|2028', 'a document of the new year reads the key of the rate in force, through the same map');

-- ── retired and gone ──
update public.vat_rates set active = false where id = pg_temp.u(701);
select is(pg_temp.state('tax', 'VAT|FR|taxed|20|2014'), 'retired', 'a map whose rate is retired says so, and stays readable');
delete from public.book_mappings where id = pg_temp.u(601);
select is(pg_temp.state('account', 'revenue:standard'), 'gone', 'a map whose book mapping is gone says so');

-- ── a party ──
select ok(pg_temp.save('party', '', pg_temp.u(201)) like '{%', 'a member is picked by id');
select is(pg_temp.state('party', 'member:' || pg_temp.u(201)), 'ok', 'the key carries the id, the state is read from the member');
select is(pg_temp.save('party', 'member:' || pg_temp.u(202), null), 'ERR DKA03', 'a typed party of another business is refused');
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(801), pg_temp.u(101), 1, 'Paper Ltd');
select ok(pg_temp.save('party', '', pg_temp.u(301)) like '{%', 'a site is picked by id too');
select is(pg_temp.state('party', 'site:' || pg_temp.u(301)), 'ok', 'its key is site:<id>');
select ok(pg_temp.save('party', '', pg_temp.u(801)) like '{%', 'and a supplier');
select is(pg_temp.state('party', 'supplier:' || pg_temp.u(801)), 'ok', 'its key is supplier:<id>');

select * from finish();
rollback;
