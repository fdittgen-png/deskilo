-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4539 (1035): a controlled field holds a value of its reference whatever writes it. This file is the import's door: the configuration
-- import names a VAT rate by its label for a service, a package, an accessory, a credit product and the subscription; a label that names
-- no rate of the business, a retired rate or another business's rate stops the import with the code the commands and the direct writes
-- give (636, 637), and nothing of the file is written; a row that already holds the retired rate of a label keeps it. Rolled back.
begin;
select plan(24);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004539' || lpad(n::text, 4, '0'))::uuid;
$$;
-- [p_sql] as the user [n]: the SQLSTATE of its refusal, or 'written'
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
-- the owner imports [p_configuration] into A
create function pg_temp.import(p_configuration jsonb) returns text language sql as $f$
  select pg_temp.door(1, format('select public.import_workspace_configuration(%L, %L::jsonb, ''merge'')', pg_temp.u(101), p_configuration))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'doors4539-import@example.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, default_locale, created_by, environment, feature_flags) values
  (pg_temp.u(101), 'Doors 4539 A', 'FR', 'EUR', 'Europe/Paris', 'fr', pg_temp.u(1), 'dev', '{"services": true, "moneyTab": true}'),
  (pg_temp.u(102), 'Doors 4539 B', 'FR', 'EUR', 'Europe/Paris', 'fr', pg_temp.u(1), 'dev', '{"services": true, "moneyTab": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(1), true, true, 'active', '2026-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, active) values
  (pg_temp.u(501), pg_temp.u(101), 'Std 20', 20, true),
  (pg_temp.u(502), pg_temp.u(101), 'Old 10', 10, false),
  (pg_temp.u(503), pg_temp.u(102), 'B 20', 20, true);

-- the bad labels: none of A's, A's retired one, B's
create temp table bad (kase text, n int, label text);
insert into bad values ('unknown', 1, 'Nowhere 99'), ('retired', 2, 'Old 10'), ('another business''s', 3, 'B 20');

-- a new row of each kind, with the label
create temp table kinds (o int, tbl text, entry jsonb);
insert into kinds values
  (1, 'services', '{"name": "Coaching", "price_cents": 5000}'),
  (2, 'packages', '{"name": "Ten days", "days": 10, "price_cents": 9000}'),
  (3, 'accessories', '{"name": "Screen", "supplement_cents": 500}'),
  (4, 'credit_products', '{"name": "Ten half days", "half_days": 10, "price_cents": 20000, "validity_months": 12}');

create temp table matrix (n serial, door text, kase text, got text);
insert into matrix (door, kase, got)
select 'import ' || k.tbl, b.kase, pg_temp.import(jsonb_build_object('tables', jsonb_build_object(k.tbl, jsonb_build_array(k.entry || jsonb_build_object('vat_rate', b.label)))))
  from kinds k, bad b order by k.o, b.n;
insert into matrix (door, kase, got)
select 'import the subscription', b.kase, pg_temp.import(jsonb_build_object('workspace', jsonb_build_object('subscription_vat_rate', b.label)))
  from bad b order by b.n;

select is(m.got, 'DKG11', format('VAT rate, %s, %s label: refused with the code of the field', m.door, m.kase))
  from (select * from matrix order by n) m;

select is((select count(*)::int from public.services where workspace_id = pg_temp.u(101))
          + (select count(*)::int from public.packages where workspace_id = pg_temp.u(101))
          + (select count(*)::int from public.accessories where workspace_id = pg_temp.u(101))
          + (select count(*)::int from public.credit_products where workspace_id = pg_temp.u(101)), 0,
  'a refused label writes no row of the file');
select is((select subscription_vat_rate_id from public.workspaces where id = pg_temp.u(101)), null::uuid, 'nor the subscription''s rate');

-- a live label is taken; a row that holds the rate keeps it when the rate is retired and the file is imported again
select is(pg_temp.import('{"tables": {"packages": [{"name": "Month", "days": 20, "price_cents": 30000, "vat_rate": "Std 20"}]}, "workspace": {"subscription_vat_rate": "Std 20"}}'),
  'written', 'an active rate of the business is taken by its label');
select is((select vat_rate_id from public.packages where workspace_id = pg_temp.u(101) and name = 'Month'), pg_temp.u(501), 'and lands on the row');
update public.vat_rates set active = false where id = pg_temp.u(501);
select is(pg_temp.import('{"tables": {"packages": [{"name": "Month", "days": 20, "price_cents": 32000, "vat_rate": "Std 20"}]}, "workspace": {"subscription_vat_rate": "Std 20"}}'),
  'written', 'a package and the subscription keep the rate they hold once it is retired');
select is((select vat_rate_id from public.packages where workspace_id = pg_temp.u(101) and name = 'Month'), pg_temp.u(501), 'and the rate is still the package''s');

-- a site's country and the business's language (1041): a value that its reference does not hold, through the import
select is(pg_temp.import('{"tables": {"sites": [{"name": "Annex", "country_code": "QQ"}]}}'), 'DKX08',
  'country, import sites, unknown value: refused with the code of the field');
select is(pg_temp.import('{"workspace": {"default_locale": "pt"}}'), 'DKX08',
  'language, import the business''s language, unknown value: refused with the code of the field');
select is((select count(*)::int from public.sites where workspace_id = pg_temp.u(101) and name = 'Annex')
          + (select count(*)::int from public.workspaces where id = pg_temp.u(101) and default_locale = 'pt'), 0,
  'and neither was written');

select * from finish();
rollback;
