-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (two new internal functions and one trigger on tax_reference; no function's parameters change. An app of the last
-- release saves a tax reference value as before; a second split of a combined rate it would have made ambiguous is
-- refused with DKL02, which that app shows as its generic "could not save": nothing was written.)
--
-- #5117 -- regional exceptions: the split of a combined rate has one answer on a day. The components of a combined
-- rate (`rate_component` rows, 0455) are chosen by the seller's country and the rate alone, never by a subdivision of
-- an address (docs/domain/contracts/regional-exceptions.md). Two rows of one country with the same percent and a
-- different split, in force on a common day, left the precedence to `order by valid_from desc limit 1`: on the same
-- start the server's pick was undefined, and the app's preview could pick the other one. Such a pair is now refused
-- when it is written, so the reading never has to choose:
--
--   * rate_component_conflict(country, key, percent, components, valid_from, valid_to), internal: the key of another
--     value of the country, with the same percent and another split, whose validity meets [valid_from, valid_to).
--     Versions of the same key never conflict (a new version closes its predecessor). The same split under another key
--     supplements nothing and is not a conflict. A row that ended on or before valid_from is history, not a
--     competitor: an effective-date change is written as the old value ending and the new one starting on that day.
--   * the trigger rate_component_one_split on tax_reference refuses such a row with DKL02 {reason:
--     'rate_component_conflict', key: <the other key>}: on insert (set_tax_reference, a migration's seed), and on an
--     update that changes the split or extends the validity (a withdrawal reopening a predecessor). An update that only
--     ends a row is never refused. set_tax_reference itself is not changed. The app's form makes the same check before
--     sending (rateComponentConflict).
--
-- Rows already stored are not touched, and nothing an issued invoice froze (vat_totals) changes.

create or replace function public.rate_component_conflict(p_country text, p_key text, p_percent numeric,
                                                          p_components jsonb, p_valid_from date, p_valid_to date)
returns text language sql stable set search_path = public as $fn$
  select t.key
    from public.tax_reference t
   where t.domain = 'rate_component'
     and t.country = upper(btrim(coalesce(p_country, '')))
     and t.key <> btrim(coalesce(p_key, ''))
     and (t.value ->> 'percent')::numeric = p_percent
     and (t.value -> 'components') is distinct from p_components
     and (t.valid_to is null or t.valid_to > p_valid_from)
     and (p_valid_to is null or t.valid_from < p_valid_to)
   order by t.key
   limit 1;
$fn$;
revoke execute on function public.rate_component_conflict(text, text, numeric, jsonb, date, date) from public, anon, authenticated;

create or replace function public.rate_component_one_split()
returns trigger language plpgsql set search_path = public as $fn$
declare
  v_other text;
begin
  -- an update that only ends a row, or changes nothing of its split, makes no new competitor
  if tg_op = 'UPDATE' and new.value = old.value
     and (old.valid_to is null or (new.valid_to is not null and new.valid_to <= old.valid_to)) then
    return new;
  end if;
  v_other := public.rate_component_conflict(new.country, new.key, (new.value ->> 'percent')::numeric,
                                            new.value -> 'components', new.valid_from, new.valid_to);
  if v_other is not null then
    perform public.refuse('DKL02', jsonb_build_object('reason', 'rate_component_conflict', 'key', v_other),
      'another split of the same rate is in force');
  end if;
  return new;
end;
$fn$;
revoke execute on function public.rate_component_one_split() from public, anon, authenticated;

create trigger rate_component_one_split
  before insert or update of valid_to, value on public.tax_reference
  for each row when (new.domain = 'rate_component') execute function public.rate_component_one_split();

select public.set_deskilo_schema_version(1226);
