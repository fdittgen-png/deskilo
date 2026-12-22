-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (two new functions; the registry's countries check restated to accept the EU group the registry already stores;
--  every stored list brought to the rule, then the check validated; no column and no signature changes)
--
-- The feature registry's countries are brought to the one country rule, and its check is validated.
--   * feature_registry_entries_countries_check (1244) was added not valid and asks every member of a list to be a
--     country code. The chain itself writes one list outside it: recapitulativeStatement is offered in `@eu`, the
--     member that stands for every EU member state (0486). That value is not wrong: feature_available_in() and the app
--     resolve `@eu` against the eu_member rows of the tax reference, and the app's feature manifest names it, so the
--     generated registry rows write it again. Replacing it with today's member states would type that list a second
--     time; dropping it would offer the statement everywhere. So the check is restated: every member is a country
--     code or `@eu`, and a list is never empty.
--   * A hosted installation may hold lists the chain never wrote. normalized_country_codes() repairs any list by one
--     rule, and only a row whose list it changes is written; a list already within the rule is not touched.
--   * A repair never widens where a feature is offered: dropping an unknown member only narrows a list, but a list
--     that names no known country at all would become null, every country. Such a row is never repaired: the
--     migration stops and names each feature and its stored list, and the operator fixes those rows by hand, on
--     purpose, before applying it again.
--   * VALIDATE then reads every row and fails the migration on one still outside the rule, rather than skipping it.
-- An app of the last release reads the registry as before; it already reads `@eu`, null and upper-case codes.

-- ── the rule ─────────────────────────────────────────────────────────────────────────────────────────────────────
-- [p_codes] as the registry's rule stores it. Each member, trimmed:
--   * `@eu` in any case is `@eu`;
--   * a code of the postal list in any case is that code;
--   * a code the tax reference names as an alias of a postal country (EL, Greece's VAT prefix) is that country;
--   * the name of a postal country in one of the five languages, read without case, is its code when exactly one
--     country carries that name;
--   * anything else (an empty member, an unknown code, an unknown group) is dropped.
-- A code kept twice is kept once, where it first stood. A list left with no member is null, which the registry reads
-- as every country (an empty list is refused by the check). Null stays null. Stable: it reads the tax reference.
create or replace function public.normalized_country_codes(p_codes text[])
returns text[] language sql stable set search_path = public as $fn$
  select array_agg(kept.code order by kept.first_at)
    from (select c.code, min(m.ord) as first_at
            from unnest(p_codes) with ordinality as m(member, ord)
            cross join lateral (select btrim(m.member, E' \t\r\n') as v) t
            cross join lateral (
              select case
                when t.v is null or t.v = '' then null
                when lower(t.v) = '@eu' then '@eu'
                when public.country_known(upper(t.v), 'postal') then upper(t.v)
                else coalesce(
                  (select min(a.value ->> 'alias_of')
                     from public.tax_reference a
                    where a.country = upper(t.v)
                      and public.country_known(a.value ->> 'alias_of', 'postal')
                   having count(distinct a.value ->> 'alias_of') = 1),
                  (select min(n.country)
                     from public.tax_reference n
                     cross join lateral jsonb_each_text(n.value -> 'names') x
                    where n.domain = 'postal_country' and lower(x.value) = lower(t.v)
                   having count(distinct n.country) = 1))
              end as code) c
           where c.code is not null
           group by c.code) kept
$fn$;
revoke execute on function public.normalized_country_codes(text[]) from public, anon, authenticated;

-- Repairs every registry list by normalized_country_codes() and returns how many rows changed. Refuses before writing
-- anything when a non-null list names no known country (DKX08, reason country_unknown, the country rule's own code;
-- the detail maps each such feature to its stored list, and the message names them too): turning such a list into
-- every country is a decision for the operator, not for a repair.
create or replace function public.feature_registry_countries_repair()
returns integer language plpgsql set search_path = public as $fn$
declare
  v_unknown jsonb;
  v_named text;
  v_rows integer;
begin
  select jsonb_object_agg(e.feature_key, to_jsonb(e.countries)),
         string_agg(e.feature_key || ' ' || e.countries::text, ', ' order by e.feature_key)
    into v_unknown, v_named
    from public.feature_registry_entries e
   where e.countries is not null and public.normalized_country_codes(e.countries) is null;
  if v_unknown is not null then
    perform public.refuse('DKX08',
      jsonb_build_object('field', 'countries', 'reason', 'country_unknown', 'features', v_unknown),
      format('feature registry countries name no known country: %s. Fix these rows by hand before this migration.',
        v_named));
  end if;
  update public.feature_registry_entries
     set countries = public.normalized_country_codes(countries)
   where countries is distinct from public.normalized_country_codes(countries);
  get diagnostics v_rows = row_count;
  return v_rows;
end;
$fn$;
revoke execute on function public.feature_registry_countries_repair() from public, anon, authenticated;

-- ── the check, restated with the EU group ────────────────────────────────────────────────────────────────────────
alter table public.feature_registry_entries drop constraint feature_registry_entries_countries_check;
alter table public.feature_registry_entries add constraint feature_registry_entries_countries_check
  check (countries is null
         or (cardinality(countries) > 0 and public.country_codes_ok(array_remove(countries, '@eu')))) not valid;

-- ── every stored list brought to the rule, then the check validated ──────────────────────────────────────────────
do $repair$
begin
  perform public.feature_registry_countries_repair();
end;
$repair$;

alter table public.feature_registry_entries validate constraint feature_registry_entries_countries_check;

select public.set_deskilo_schema_version(1259);
