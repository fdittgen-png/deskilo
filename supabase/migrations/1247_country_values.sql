-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (one new function; stored country values of sites and billing customers normalised; nine check constraints validated;
-- no column, no signature, no issued document changes)
--
-- The countries stored before the one country rule are brought to it where they can be, and what is left is counted.
--   * A site's or a billing customer's country (the two columns whose earlier rule let a value other than a code in:
--     a length of at most two, two letters of either case) is trimmed and upper-cased when that gives a country of the
--     postal list, or replaced by the code of the postal country it names in one of the five languages the app speaks
--     ("France", "Allemagne"). Anything else stays as it is: it is shown as stored until the person picks a country.
--     The names are the postal_country rows of the tax reference, the store both country lists already read: no second
--     country table. Only rows outside the rule are read; a replay finds none left to change.
--   * country_values_audit() answers, for every column held by the rule, how many stored values the rule would refuse:
--     the table, the column and the count, never a value (an address is personal data). Only the installation's
--     operator, or the service role, may ask.
--   * The checks of the columns whose earlier rule was already the code (a business, a profile, a supplier, a VAT
--     filing profile, the national channel acceptances and the counter's country rows) are validated: that rule was
--     checked on every row it holds, so none can be outside. The sites, the billing customers and the feature
--     registry's countries stay not valid: a value outside the rule may remain there, and the audit counts it.
--   * Issued invoices, their legal snapshots and frozen revisions are never read nor written here.
-- An app of the last release reads a site's or a customer's country as the code it would have picked; nothing else
-- changes for it.

-- ── the normalisation ──────────────────────────────────────────────────────────────────────────────────────
-- The code [p_value] stands for, or null when it stands for none: trimmed, an empty value stays empty; a code of the
-- postal list in either case is that code; a postal country's name in one of the five languages, read without case, is
-- its code when exactly one country carries that name.
create or replace function pg_temp.country_code_of(p_value text)
returns text language sql stable as $fn$
  with typed as (select btrim(p_value, E' \t\r\n') as v)
  select case
    when typed.v = '' then ''
    when public.country_known(upper(typed.v), 'postal') then upper(typed.v)
    else (select min(t.country)
            from public.tax_reference t
            cross join lateral jsonb_each_text(t.value -> 'names') n
           where t.domain = 'postal_country' and lower(n.value) = lower(typed.v)
          having count(distinct t.country) = 1)
  end
  from typed
$fn$;

-- Brings every stored country of [p_tables] that is outside the rule to the code it stands for, and returns how many
-- rows changed. Bounded: only a row the rule refuses is read, and only one whose value stands for a code is written,
-- so a second run changes nothing. The write goes through the tables' own triggers (the normalisation, the reference
-- check, the system columns' stamp): the code written is one of the postal list, so none of them refuses it.
create or replace function pg_temp.country_values_normalise(p_tables text[])
returns int language plpgsql as $fn$
declare
  v_table text;
  v_rows int;
  v_total int := 0;
begin
  foreach v_table in array p_tables loop
    execute format(
      'update public.%I set country_code = pg_temp.country_code_of(country_code)
        where not public.country_code_ok(country_code, true)
          and pg_temp.country_code_of(country_code) is not null', v_table);
    get diagnostics v_rows = row_count;
    v_total := v_total + v_rows;
  end loop;
  return v_total;
end;
$fn$;

do $normalise$
begin
  perform pg_temp.country_values_normalise(array['sites', 'billing_parties']);
end;
$normalise$;

-- ── the audit ──────────────────────────────────────────────────────────────────────────────────────────────
-- For every column a check of the country rule holds (one that calls country_code_ok or country_codes_ok), how many
-- stored values that check refuses. Read from the catalogue, so a column the rule reaches later is counted without a
-- change here. Names and counts only: a stored value is never returned. Refuses a caller who is neither the
-- installation's operator nor the service role (DKN01): the count spans every business of the installation.
create or replace function public.country_values_audit()
returns table (table_name text, column_name text, non_conforming bigint)
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_check record;
begin
  if not public.is_instance_operator() and coalesce(auth.jwt() ->> 'role', '') <> 'service_role' then
    perform public.refuse('DKN01', null, 'only the operator of this installation reads the country audit');
  end if;
  for v_check in
    select c.relname::text as tbl, a.attname::text as col, pg_get_expr(k.conbin, k.conrelid) as rule
      from pg_constraint k
      join pg_class c on c.oid = k.conrelid
      join pg_namespace n on n.oid = c.relnamespace and n.nspname = 'public'
      join pg_attribute a on a.attrelid = c.oid and a.attnum = k.conkey[1]
     where k.contype = 'c' and cardinality(k.conkey) = 1
       and pg_get_expr(k.conbin, k.conrelid) ~ '\mcountry_codes?_ok\('
     order by 1, 2
  loop
    table_name := v_check.tbl;
    column_name := v_check.col;
    -- a check refuses a row only when its expression is false: null passes, as it does on a write
    execute format('select count(*) from public.%I where (%s) is false', v_check.tbl, v_check.rule)
      into non_conforming;
    return next;
  end loop;
end;
$fn$;
revoke execute on function public.country_values_audit() from public, anon;
grant execute on function public.country_values_audit() to authenticated, service_role;

-- ── the checks every stored value already met ──────────────────────────────────────────────────────────────
-- Each of these columns was held, since it was created, by a checked rule that is the code itself (two upper-case
-- letters, or empty where allowed): no stored value can be outside, so validating reads every row and finds none.
alter table public.workspaces validate constraint workspaces_country_code_check;
alter table public.profiles validate constraint profiles_country_code_check;
alter table public.suppliers validate constraint suppliers_country_code_check;
alter table public.vat_filing_profiles validate constraint vat_filing_profiles_country_code_check;
alter table public.national_channel_acceptances validate constraint national_channel_acceptances_country_code_check;
alter table public.counter_country_operations validate constraint counter_country_operations_country_code_check;
alter table public.counter_evidence_kinds validate constraint counter_evidence_kinds_country_code_check;
alter table public.counter_evidence validate constraint counter_evidence_country_code_check;
alter table public.counter_exemptions validate constraint counter_exemptions_country_code_check;

select public.set_deskilo_schema_version(1247);
