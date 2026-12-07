-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a country row may name the phone wallets its payers use; the countries where Wero or Lydia are in use name them)
--
-- #4648 -- the payment instructions offer the wallets of the business's country only: a French business sees Lydia
-- and Wero, a Belgian, German or Luxembourg one Wero, every other neither, unless a value is already stored. The
-- wallets of a country are reference data, beside its banking scheme in its `country` row, edited by the platform
-- administrator like the rest of the row. An app of the last release reads the row as before: it ignores the new key.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
begin
  if position(p_old in p_def) = 0 then
    return null;
  end if;
  return replace(p_def, p_old, p_new);
end
$f$;

-- ── 1. the shape: a country row may name wallets ─────────────────────────
do $patch$
declare
  v_def text := pg_get_functiondef('public.tax_reference_valid(text, jsonb)'::regprocedure);
  v_new text;
begin
  v_new := pg_temp.anchor_replace(v_def,
    $o$                  where k <> all (array['currency', 'time_zone', 'banking_scheme', 'position'])) then return false; end if;$o$,
    $n$                  where k <> all (array['currency', 'time_zone', 'banking_scheme', 'position', 'wallets'])) then return false; end if;
      -- #4648 -- the phone wallets the payment instructions have a field for
      if p_value ? 'wallets' and (jsonb_typeof(p_value -> 'wallets') is distinct from 'array'
         or exists (select 1 from jsonb_array_elements(p_value -> 'wallets') w
                     where jsonb_typeof(w) is distinct from 'string' or w #>> '{}' <> all (array['lydia', 'wero'])))
        then return false; end if;$n$);
  if v_new is null then
    raise exception '1105: tax_reference_valid country anchor missing' using errcode = 'P0001';
  end if;
  execute v_new;
end
$patch$;

-- ── 2. the rows in force: where the wallets are in use ───────────────────
update public.tax_reference t
   set value = t.value || jsonb_build_object('wallets', w.wallets)
  from (values ('FR', '["lydia", "wero"]'::jsonb), ('BE', '["wero"]'::jsonb), ('DE', '["wero"]'::jsonb),
               ('LU', '["wero"]'::jsonb)) as w(country, wallets)
 where t.domain = 'country' and t.key = 'catalogue' and t.country = w.country and t.valid_to is null
   and not (t.value ? 'wallets');

-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)
insert into public.tax_reference
  (domain, country, key, valid_from, value, source, confirmed)
values
('country', 'BE', 'catalogue', '1900-01-01', '{"currency":"EUR","time_zone":"Europe/Brussels","banking_scheme":"sepa","position":2,"wallets":["wero"]}'::jsonb, 'the catalogue a workspace is created from (#711): ISO 3166-1 country, ISO 4217 currency, IANA zone of the capital, banking scheme of the payment instructions. Creation defaults only: not a tax or issuing fact (issuing_gate carries those).', false),
('country', 'DE', 'catalogue', '1900-01-01', '{"currency":"EUR","time_zone":"Europe/Berlin","banking_scheme":"sepa","position":4,"wallets":["wero"]}'::jsonb, 'the catalogue a workspace is created from (#711): ISO 3166-1 country, ISO 4217 currency, IANA zone of the capital, banking scheme of the payment instructions. Creation defaults only: not a tax or issuing fact (issuing_gate carries those).', false),
('country', 'FR', 'catalogue', '1900-01-01', '{"currency":"EUR","time_zone":"Europe/Paris","banking_scheme":"sepa","position":8,"wallets":["lydia","wero"]}'::jsonb, 'the catalogue a workspace is created from (#711): ISO 3166-1 country, ISO 4217 currency, IANA zone of the capital, banking scheme of the payment instructions. Creation defaults only: not a tax or issuing fact (issuing_gate carries those).', false),
('country', 'LU', 'catalogue', '1900-01-01', '{"currency":"EUR","time_zone":"Europe/Luxembourg","banking_scheme":"sepa","position":14,"wallets":["wero"]}'::jsonb, 'the catalogue a workspace is created from (#711): ISO 3166-1 country, ISO 4217 currency, IANA zone of the capital, banking scheme of the payment instructions. Creation defaults only: not a tax or issuing fact (issuing_gate carries those).', false)
on conflict (domain, country, key, valid_from) do nothing;
-- END GENERATED SEED

select public.set_deskilo_schema_version(1105);
