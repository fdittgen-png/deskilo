-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- #4536 (1031) -- what an address may name, as reference rows.
--
-- A `postal_country` row is a country an address may name, with its name in
-- each language the app speaks; a `subdivision` row is a region of a
-- country's addresses with the name its post prints. Every assigned
-- ISO 3166-1 country is a row, the operating countries among them; the
-- seven countries with a region list carry their subdivisions. A row of
-- either shape that misses a name, or carries another key, is not stored.
begin;
select plan(12);

select is((select count(*)::int from public.tax_reference where domain = 'postal_country' and valid_to is null),
          249, 'every assigned ISO 3166-1 country is a country an address may name');
select is((select count(*)::int from public.tax_reference t
            where t.domain = 'country' and t.valid_to is null
              and not exists (select 1 from public.tax_reference p
                               where p.domain = 'postal_country' and p.country = t.country)),
          0, 'every country a workspace can be created in is also one an address may name');
select is((select string_agg(distinct country, ',' order by country) from public.tax_reference where domain = 'subdivision'),
          'CA,CH,ES,IE,IT,RO,US', 'the countries with a region list carry their subdivisions');
select is((select value ->> 'name' from public.tax_reference where domain = 'subdivision' and country = 'RO' and key = 'B'),
          'București', 'a subdivision carries the name its post prints');
select is((select value #>> '{names,fr}' from public.tax_reference where domain = 'postal_country' and country = 'NZ'),
          'Nouvelle-Zélande', 'a country outside the operating ones is named in each language');

select ok(public.tax_reference_valid('postal_country', '{"names":{"de":"a","en":"b","es":"c","fr":"d","it":"e"}}'),
          'a country named in the five languages is a postal country');
select ok(not public.tax_reference_valid('postal_country', '{"names":{"de":"a","en":"b","es":"c","fr":"d"}}'),
          'a country missing one language is not');
select ok(not public.tax_reference_valid('postal_country', '{"names":{"de":"a","en":" ","es":"c","fr":"d","it":"e"}}'),
          'a blank name is not a name');
select ok(not public.tax_reference_valid('postal_country', '{"names":{"de":"a","en":"b","es":"c","fr":"d","it":"e"},"x":1}'),
          'a postal country carries nothing but its names');
select ok(public.tax_reference_valid('subdivision', '{"name":"Alba"}'),
          'a subdivision with its name is a subdivision');
select ok(not public.tax_reference_valid('subdivision', '{"name":""}'),
          'a subdivision without a name is not');
select throws_ok(
  $$insert into public.tax_reference (domain, country, key, valid_from, value, source, confirmed)
    values ('subdivision', 'NZ', 'AUK', '1900-01-01', '{"name":3}'::jsonb, 'test', false)$$,
  '23514', null, 'a malformed row is not stored');

select * from finish();
rollback;
