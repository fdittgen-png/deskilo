-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (four new functions and the triggers that call them; master_reference_known restated; twelve check constraints
-- replaced, not valid; no column, no signature, no stored value changes)
--
-- A country is stored as an upper-case ISO 3166-1 alpha-2 code, by one rule in one place, whatever writes it.
--   * country_code_ok(code, allow_empty): the shape, two upper-case letters with nothing around them, or empty where
--     the column allows none. country_codes_ok(codes): every code of a list. Every check of a column that holds a
--     country calls one of them; the two columns that hold the wildcard '*' (the tax reference and the counter's
--     mandatory operations: the row every country shares) keep their own rule.
--   * country_known(code, list): whether a list holds the code. 'operating' is where a business may be based (the tax
--     reference's `country` rows, which the app's country catalogue lists), 'postal' what an address may name (its
--     `postal_country` rows, which the app's postal geography lists). master_reference_known reads its two country
--     kinds through it, so the existence check of every door is this one.
--   * country_code_normalised: the country a person writes into a business, a profile, a site, a supplier or a billing
--     customer is trimmed and upper-cased before anything else reads it, whatever the door (a command, a direct
--     update, the configuration import, an assistant's operation).
--   * The existence check (master_references_known) now also holds a profile (the postal list, or none) and a VAT
--     filing profile (the operating list: a country whose tax the app declares).
--   * The checks are added not valid: a value stored before the rule stays as it is until it is corrected, and every
--     new write meets the rule. Issued documents and frozen snapshots are never read nor written here.
-- Refusals: DKX08 {"field": <column>, "reason": "country_unknown"} for a code no list holds, the code every door already
-- gives for a value outside its reference. An app of the last release sends upper-case codes from its lists: it reads
-- no difference, except that a profile or a VAT filing profile naming a country no list holds is now refused.

-- ── the shape ──────────────────────────────────────────────────────────────────────────────────────────────
-- Whether [p_code] is the shape of a stored country: two upper-case ASCII letters, or '' when [p_allow_empty].
-- Null is never a code. Immutable: it is the body of the column checks.
create or replace function public.country_code_ok(p_code text, p_allow_empty boolean)
returns boolean language sql immutable set search_path = public as $fn$
  select coalesce(p_code ~ '^[A-Z]{2}$' or (p_allow_empty and p_code = ''), false)
$fn$;
-- a check runs with the rights of whoever writes the row: a person's own profile is written directly
revoke execute on function public.country_code_ok(text, boolean) from public, anon;
grant execute on function public.country_code_ok(text, boolean) to authenticated;

-- Whether every code of [p_codes] is a country code (never empty). An empty list holds no wrong code.
create or replace function public.country_codes_ok(p_codes text[])
returns boolean language sql immutable set search_path = public as $fn$
  select p_codes is not null
     and not exists (select 1 from unnest(p_codes) c where not public.country_code_ok(c, false))
$fn$;
revoke execute on function public.country_codes_ok(text[]) from public, anon;
grant execute on function public.country_codes_ok(text[]) to authenticated;

-- ── the two lists ──────────────────────────────────────────────────────────────────────────────────────────
-- Whether the list [p_list] holds the country [p_code]: 'operating' where a business may be based, 'postal' what an
-- address may name. The code is read as given: a door trims and upper-cases first, so a lower-case code is on no
-- list. Refuses a list that does not exist (DKX08, reason list_unknown), so a misspelt list never answers "unknown"
-- for every country.
create or replace function public.country_known(p_code text, p_list text)
returns boolean language plpgsql stable set search_path = public as $fn$
begin
  if p_list is null or p_list not in ('operating', 'postal') then
    perform public.refuse('DKX08', jsonb_build_object('field', 'list', 'reason', 'list_unknown'),
      format('%s is not a country list', coalesce(p_list, 'null')));
  end if;
  -- the same rows the app's two lists are read from: no second country table
  return public.country_code_ok(p_code, false)
     and exists (select 1 from public.tax_reference t
                  where t.domain = case p_list when 'operating' then 'country' else 'postal_country' end
                    and t.country = p_code);
end;
$fn$;
revoke execute on function public.country_known(text, text) from public, anon, authenticated;

-- master_reference_known keeps its kinds and its reading of any case; its two country kinds read the lists above
-- restates 1041
create or replace function public.master_reference_known(p_kind text, p_value text)
returns boolean language sql stable set search_path = public as $fn$
  select case p_kind
    when 'country' then public.country_known(upper(p_value), 'operating')
    when 'postal_country' then public.country_known(upper(p_value), 'postal')
    when 'currency' then exists (select 1 from public.currency_reference c where c.code = p_value)
    when 'language' then public.document_language_supported(p_value)
    else false
  end
$fn$;
revoke execute on function public.master_reference_known(text, text) from public, anon, authenticated;

-- ── the normalisation ──────────────────────────────────────────────────────────────────────────────────────
-- Trims and upper-cases the country columns named in tg_argv of the row being written, so every door stores the code
-- and every later trigger and check reads it. Only a text value is touched; null and the other columns stay.
create or replace function public.country_code_normalised()
returns trigger language plpgsql set search_path = public as $fn$
declare
  v_new jsonb := to_jsonb(new);
  v_set jsonb := '{}'::jsonb;
  v_col text;
  v_code text;
begin
  foreach v_col in array tg_argv loop
    continue when jsonb_typeof(v_new -> v_col) is distinct from 'string';
    v_code := upper(btrim(v_new ->> v_col, E' \t\r\n'));
    if v_code is distinct from v_new ->> v_col then
      v_set := v_set || jsonb_build_object(v_col, v_code);
    end if;
  end loop;
  if v_set <> '{}'::jsonb then
    new := jsonb_populate_record(new, v_set);
  end if;
  return new;
end;
$fn$;
revoke execute on function public.country_code_normalised() from public, anon, authenticated;

-- Before every insert and every update, not only one naming the column: the checks below are not valid, so an old row
-- holding `fr` would refuse an unrelated change; normalised, it passes. The name sorts before every other trigger of
-- these tables, so the reference check and the money guard read the code, not what was typed.
drop trigger if exists country_code_normalised on public.workspaces;
create trigger country_code_normalised before insert or update on public.workspaces
  for each row execute function public.country_code_normalised('country_code');
drop trigger if exists country_code_normalised on public.profiles;
create trigger country_code_normalised before insert or update on public.profiles
  for each row execute function public.country_code_normalised('country_code');
drop trigger if exists country_code_normalised on public.sites;
create trigger country_code_normalised before insert or update on public.sites
  for each row execute function public.country_code_normalised('country_code');
drop trigger if exists country_code_normalised on public.suppliers;
create trigger country_code_normalised before insert or update on public.suppliers
  for each row execute function public.country_code_normalised('country_code');
drop trigger if exists country_code_normalised on public.billing_parties;
create trigger country_code_normalised before insert or update on public.billing_parties
  for each row execute function public.country_code_normalised('country_code');

-- ── the existence check, on the two tables that had none ───────────────────────────────────────────────────
drop trigger if exists master_references_known on public.profiles;
create trigger master_references_known before insert or update of country_code on public.profiles
  for each row execute function public.master_references_known('country_code', 'postal_country?');
drop trigger if exists master_references_known on public.vat_filing_profiles;
create trigger master_references_known before insert or update of country_code on public.vat_filing_profiles
  for each row execute function public.master_references_known('country_code', 'country');

-- ── the column checks ──────────────────────────────────────────────────────────────────────────────────────
-- Each replaces the column's own rule (two letters of either case, a length of at most two, or the same pattern
-- written again); not valid, so a value stored before stays until it is corrected.
alter table public.workspaces drop constraint if exists workspaces_country_code_check;
alter table public.workspaces add constraint workspaces_country_code_check
  check (public.country_code_ok(country_code, false)) not valid;
alter table public.profiles drop constraint if exists profiles_country_code_check;
alter table public.profiles add constraint profiles_country_code_check
  check (public.country_code_ok(country_code, true)) not valid;
alter table public.sites drop constraint if exists sites_country_code_check;
alter table public.sites add constraint sites_country_code_check
  check (public.country_code_ok(country_code, true)) not valid;
alter table public.suppliers drop constraint if exists suppliers_country_code_check;
alter table public.suppliers add constraint suppliers_country_code_check
  check (public.country_code_ok(country_code, true)) not valid;
alter table public.billing_parties drop constraint if exists billing_parties_country_code_check;
alter table public.billing_parties add constraint billing_parties_country_code_check
  check (public.country_code_ok(country_code, true)) not valid;
alter table public.vat_filing_profiles drop constraint if exists vat_filing_profiles_country_code_check;
alter table public.vat_filing_profiles add constraint vat_filing_profiles_country_code_check
  check (public.country_code_ok(country_code, false)) not valid;
alter table public.national_channel_acceptances drop constraint if exists national_channel_acceptances_country_code_check;
alter table public.national_channel_acceptances add constraint national_channel_acceptances_country_code_check
  check (public.country_code_ok(country_code, false)) not valid;
alter table public.counter_country_operations drop constraint if exists counter_country_operations_country_code_check;
alter table public.counter_country_operations add constraint counter_country_operations_country_code_check
  check (public.country_code_ok(country_code, false)) not valid;
alter table public.counter_evidence_kinds drop constraint if exists counter_evidence_kinds_country_code_check;
alter table public.counter_evidence_kinds add constraint counter_evidence_kinds_country_code_check
  check (public.country_code_ok(country_code, false)) not valid;
alter table public.counter_evidence drop constraint if exists counter_evidence_country_code_check;
alter table public.counter_evidence add constraint counter_evidence_country_code_check
  check (public.country_code_ok(country_code, false)) not valid;
alter table public.counter_exemptions drop constraint if exists counter_exemptions_country_code_check;
alter table public.counter_exemptions add constraint counter_exemptions_country_code_check
  check (public.country_code_ok(country_code, false)) not valid;
-- a feature offered in some countries names them; none named is every country
alter table public.feature_registry_entries drop constraint if exists feature_registry_entries_countries_check;
alter table public.feature_registry_entries add constraint feature_registry_entries_countries_check
  check (countries is null or (cardinality(countries) > 0 and public.country_codes_ok(countries))) not valid;

select public.set_deskilo_schema_version(1245);
