-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A country is stored as an upper-case ISO 3166-1 alpha-2 code, by one rule in one place.
--   * The ratchet: every text column of a public table named country, country_code, *_country or *_country_code has a
--     check that calls country_code_ok, and every text[] column named countries one that calls country_codes_ok. A
--     column that holds a wildcard keeps its own rule and is named below with the reason; the list is closed both ways.
--     The failing answer lists every column still outside the rule: it is the inventory.
--   * The shape: two upper-case letters, nothing around them; empty only where the column allows it.
--   * The two lists: where a business may be based (the operating list, the tax reference's country rows) and what an
--     address may name (the postal list, its postal_country rows). A country only an address may name is not one a
--     business is based in.
-- Rolled back.
begin;
select plan(24);

-- the columns that keep their own rule, each with why
create temp table country_rule_exempt (tbl text, col text, reason text not null check (length(reason) > 0),
  primary key (tbl, col));
insert into country_rule_exempt values
  ('tax_reference', 'country',
   'a reference row names one country or ''*'', the row every country shares (the account map, the defaults): the wildcard is its meaning'),
  ('counter_mandatory_operations', 'country_code',
   'an obligation names one country or ''*'', the duty every country shares (issuing and reconciling): the wildcard is its meaning');

-- every column that holds a country, and whether a check on it calls the rule
create temp table country_columns as
select c.relname::text as tbl, a.attname::text as col, format_type(a.atttypid, a.atttypmod) as typ,
       exists (select 1 from pg_constraint k
                where k.conrelid = c.oid and k.contype = 'c' and a.attnum = any (k.conkey)
                  and position(case when a.atttypid = 'text[]'::regtype then 'country_codes_ok(' else 'country_code_ok(' end
                               in pg_get_constraintdef(k.oid)) > 0) as ruled
  from pg_class c
  join pg_namespace n on n.oid = c.relnamespace and n.nspname = 'public'
  join pg_attribute a on a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped
 where c.relkind in ('r', 'p')
   and ((a.atttypid = 'text'::regtype
         and (a.attname in ('country', 'country_code') or a.attname like '%\_country' or a.attname like '%\_country\_code'))
     or (a.atttypid = 'text[]'::regtype and a.attname = 'countries'));

-- ── CO-1, the ratchet ──
select is(
  (select array_agg(tbl || '.' || col || ' ' || typ order by tbl, col) from country_columns c
    where not c.ruled and not exists (select 1 from country_rule_exempt e where e.tbl = c.tbl and e.col = c.col)),
  null,
  'every column that holds a country is held by country_code_ok or country_codes_ok, or named with its reason');
select is(
  (select array_agg(e.tbl || '.' || e.col order by e.tbl, e.col) from country_rule_exempt e
    where not exists (select 1 from country_columns c where c.tbl = e.tbl and c.col = e.col and not c.ruled)),
  null,
  'every named exception is a column that holds a country and keeps its own rule');
select ok((select count(*) from country_columns where ruled) >= 10, 'the rule holds the columns it was written for');
-- the tables whose earlier rule let a value other than a code in: a value stored before the rule that no code stands
-- for stays until it is corrected, and a new write meets the rule
select is(
  (select array_agg(r.relname::text order by r.relname) from pg_constraint k
     join pg_class r on r.oid = k.conrelid
     join pg_namespace n on n.oid = r.relnamespace and n.nspname = 'public'
    where k.contype = 'c' and k.convalidated
      and r.relname in ('sites', 'billing_parties')
      and position('country_code_ok(' in pg_get_constraintdef(k.oid)) > 0),
  null,
  'the rule stays not valid where a value other than a code could be stored before it');

-- ── CO-2, the shape ──
select is(public.country_code_ok('FR', false), true, 'FR is a country code');
select is(public.country_code_ok('fr', false), false, 'fr is not: a code is upper case');
select is(public.country_code_ok('F', false), false, 'F is not: two letters');
select is(public.country_code_ok('FRA', false), false, 'FRA is not: no three-letter codes');
select is(public.country_code_ok('1A', false), false, '1A is not: letters only');
select is(public.country_code_ok(' FR', false), false, ' FR is not: nothing around the letters');
select is(public.country_code_ok('', false), false, 'empty is not a country where one is required');
select is(public.country_code_ok('', true), true, 'empty is accepted where the column allows none');
select is(public.country_code_ok(null, true), false, 'null is never a country code');
select is(public.country_codes_ok(array['FR', 'DE']), true, 'a list of codes');
select is(public.country_codes_ok(array['FR', 'de']), false, 'a list with one lower-case code is refused');
select is(public.country_codes_ok(array['FR', '']), false, 'a list never holds an empty code');

-- ── CO-4, the two lists ──
select is(public.country_known('FR', 'operating'), true, 'France: a business may be based there');
select is(public.country_known('FR', 'postal'), true, 'and an address may name it');
select is(public.country_known('AD', 'operating'), false, 'Andorra, only on the postal list: no business is based there');
select is(public.country_known('AD', 'postal'), true, 'and an address may name it');
select is(public.country_known('ZZ', 'postal'), false, 'ZZ is on no list');
select is(public.country_known('fr', 'postal'), false, 'a list holds codes, not their lower case: the commands upper-case first');
select throws_ok($$select public.country_known('FR', 'nowhere')$$, 'DKX08', null, 'a list that does not exist is refused');
select is(
  (select array_agg(t.country order by t.country) from (select distinct country from public.tax_reference where domain = 'country') t
    where not public.country_known(t.country, 'postal')),
  null,
  'every country a business may be based in is one an address may name');

select * from finish();
rollback;
