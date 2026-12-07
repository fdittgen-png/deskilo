-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a country row may name the phone wallets its payers use; the countries where Wero or Lydia are in use name them)
--
-- #4648 -- the payment instructions offer the wallets of the business's country only: a French business sees Lydia
-- and Wero, a Belgian, German or Luxembourg one Wero, every other neither, unless a value is already stored. The
-- wallets of a country are reference data, beside its banking scheme in its `country` row, edited by the platform
-- administrator like the rest of the row. An app of the last release reads the row as before: it ignores the new key.

-- ── 1. the shape: a country row may name wallets ─────────────────────────
-- restates 0605: 8 of 290 lines change
CREATE OR REPLACE FUNCTION public.tax_reference_valid(p_domain text, p_value jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_allowed text[];
begin
  -- A missing key makes a comparison NULL, and a CHECK passes on NULL: every
  -- answer is coalesced to false (the shapes of 0427 and 0430 had the hole).
  if p_value is null or jsonb_typeof(p_value) <> 'object' then return false; end if;
  case p_domain
    when 'rate' then
      v_allowed := array['label', 'percent', 'group', 'category', 'exemption_reason', 'position'];
      if exists (select 1 from jsonb_object_keys(p_value) k where k <> all (v_allowed)) then return false; end if;
      if jsonb_typeof(p_value -> 'label') is distinct from 'string'
         or btrim(p_value ->> 'label') = '' then return false; end if;
      if jsonb_typeof(p_value -> 'percent') is distinct from 'number' then return false; end if;
      if (p_value ->> 'percent')::numeric < 0 or (p_value ->> 'percent')::numeric > 99.999 then return false; end if;
      if jsonb_typeof(p_value -> 'group') is distinct from 'string'
         or (p_value ->> 'group') <> all (array['standard', 'intermediate', 'reduced', 'super_reduced',
                                               'zero', 'exempt', 'not_subject', 'deposit', 'excise']) then
        return false;
      end if;
      if jsonb_typeof(p_value -> 'category') is distinct from 'string'
         or (p_value ->> 'category') <> all (array['S', 'Z', 'E', 'O']) then return false; end if;
      if p_value ? 'exemption_reason' and jsonb_typeof(p_value -> 'exemption_reason') <> 'string' then return false; end if;
      if p_value ? 'position' and (jsonb_typeof(p_value -> 'position') <> 'number'
                                   or (p_value ->> 'position') !~ '^[0-9]+$') then return false; end if;
      return true;
    when 'eu_member' then
      -- A member state ({}), or another spelling of one ({alias_of}).
      return coalesce(p_value = '{}'::jsonb
          or (p_value ? 'alias_of'
              and not exists (select 1 from jsonb_object_keys(p_value) k where k <> 'alias_of')
              and jsonb_typeof(p_value -> 'alias_of') = 'string'
              and (p_value ->> 'alias_of') ~ '^[A-Z]{2}$'), false);
    when 'catalogue_note' then
      if exists (select 1 from jsonb_object_keys(p_value) k where k <> 'text') then return false; end if;
      return coalesce(jsonb_typeof(p_value -> 'text') = 'string' and btrim(p_value ->> 'text') <> '', false);
    when 'group_example' then
      if exists (select 1 from jsonb_object_keys(p_value) k where k <> all (array['group', 'text', 'position'])) then return false; end if;
      if jsonb_typeof(p_value -> 'group') is distinct from 'string'
         or (p_value ->> 'group') <> all (array['standard', 'intermediate', 'reduced', 'super_reduced',
                                               'zero', 'exempt', 'not_subject', 'deposit', 'excise']) then
        return false;
      end if;
      if p_value ? 'position' and (jsonb_typeof(p_value -> 'position') <> 'number'
                                   or (p_value ->> 'position') !~ '^[0-9]+$') then return false; end if;
      return coalesce(jsonb_typeof(p_value -> 'text') = 'string' and btrim(p_value ->> 'text') <> '', false);
    when 'threshold' then
      if exists (select 1 from jsonb_object_keys(p_value) k where k <> all (array['cents', 'effect', 'currency', 'charge_cents'])) then return false; end if;
      return coalesce(jsonb_typeof(p_value -> 'cents') = 'number' and (p_value ->> 'cents') ~ '^[1-9][0-9]*$'
         and (p_value ->> 'effect') = any (array['next_year', 'immediate', 'annual_operations', 'simplified_invoice', 'stamp_duty'])
         and jsonb_typeof(p_value -> 'currency') = 'string' and (p_value ->> 'currency') ~ '^[A-Z]{3}$'
         and (not p_value ? 'charge_cents'
              or (jsonb_typeof(p_value -> 'charge_cents') = 'number'
                  and (p_value ->> 'charge_cents') ~ '^[1-9][0-9]*$')), false);
    when 'tax_point' then
      if exists (select 1 from jsonb_object_keys(p_value) k
                  where k <> all (array['standard', 'invoice_option', 'cash_option', 'cash_backstop'])) then return false; end if;
      return coalesce((p_value ->> 'standard') = any (array['invoice', 'receipt', 'service_period', 'earlier_of'])
         and jsonb_typeof(p_value -> 'invoice_option') = 'boolean'
         and jsonb_typeof(p_value -> 'cash_option') = 'boolean'
         and (p_value ->> 'cash_backstop') = any (array['none', 'end_of_following_year', 'one_year_after_issue']), false);
    when 'mandate' then
      if exists (select 1 from jsonb_object_keys(p_value) k where k <> all (array['duty', 'from'])) then return false; end if;
      if (p_value ->> 'duty') <> all (array['receive_all', 'issue_large', 'issue_all', 'e_reporting', 'invoice_records'])
         or (p_value ->> 'duty') is null then return false; end if;
      begin
        return coalesce(jsonb_typeof(p_value -> 'from') = 'string'
           and to_char((p_value ->> 'from')::date, 'YYYY-MM-DD') = (p_value ->> 'from'), false);
      exception when invalid_datetime_format or datetime_field_overflow or invalid_text_representation then
        return false;
      end;
    when 'issuing_gate' then
      if exists (select 1 from jsonb_object_keys(p_value) k
                  where k <> all (array['supported', 'requires_tax_number', 'national_channel_required', 'currency', 'tax_system',
                           'outside_vat_postal_codes'])) then return false; end if;
      return coalesce(jsonb_typeof(p_value -> 'supported') = 'boolean'
         and jsonb_typeof(p_value -> 'requires_tax_number') = 'boolean'
         and jsonb_typeof(p_value -> 'national_channel_required') = 'boolean'
         and (not p_value ? 'currency'
              or (jsonb_typeof(p_value -> 'currency') = 'string' and (p_value ->> 'currency') ~ '^[A-Z]{3}$'))
         and (not p_value ? 'tax_system'
              or (jsonb_typeof(p_value -> 'tax_system') = 'string'
                  and (p_value ->> 'tax_system') = any (array['vat', 'sales_tax'])))
         and (not p_value ? 'outside_vat_postal_codes'
              or (jsonb_typeof(p_value -> 'outside_vat_postal_codes') = 'array'
                  and not exists (select 1 from jsonb_array_elements(p_value -> 'outside_vat_postal_codes') e
                                   where jsonb_typeof(e) <> 'string'
                                      or (e #>> '{}') !~ '^[0-9A-Z]{1,5}$'))), false);
    when 'exemption_text' then
      if exists (select 1 from jsonb_object_keys(p_value) k where k <> all (array['regime', 'text'])) then return false; end if;
      return coalesce(jsonb_typeof(p_value -> 'regime') = 'string' and btrim(p_value ->> 'regime') <> ''
         and jsonb_typeof(p_value -> 'text') = 'string' and btrim(p_value ->> 'text') <> '', false);
    when 'vat_id_pattern' then
      if exists (select 1 from jsonb_object_keys(p_value) k where k <> 'pattern') then return false; end if;
      if jsonb_typeof(p_value -> 'pattern') is distinct from 'string' or btrim(p_value ->> 'pattern') = '' then return false; end if;
      -- A pattern the database cannot compile is not a pattern.
      begin
        perform '' ~ (p_value ->> 'pattern');
      exception when invalid_regular_expression then
        return false;
      end;
      return true;
    when 'form_box' then
      -- A rated box of a return form: the wording it prints and the fiscal
      -- groups it adds up (or, for a catch-all box, every group but these).
      if exists (select 1 from jsonb_object_keys(p_value) k
                  where k <> all (array['label', 'groups', 'exclude_groups', 'categories'])) then return false; end if;
      -- The line categories a box adds beyond the rated sales (CH 383: the
      -- acquisition tax), each one the return lines know.
      if p_value ? 'categories' and (
           jsonb_typeof(p_value -> 'categories') <> 'array'
           or jsonb_array_length(p_value -> 'categories') = 0
           or exists (select 1 from jsonb_array_elements(p_value -> 'categories') e
                       where jsonb_typeof(e) <> 'string'
                          or (e #>> '{}') <> all (array['S', 'Z', 'E', 'O', 'AE', 'G', 'asset', 'acquisition']))) then
        return false;
      end if;
      if jsonb_typeof(p_value -> 'label') is distinct from 'string'
         or btrim(p_value ->> 'label') = '' then return false; end if;
      declare
        v_known text[] := array['standard', 'intermediate', 'reduced', 'super_reduced',
                                'zero', 'exempt', 'not_subject', 'deposit', 'excise'];
        v_take text[] := '{}';
        v_left text[] := '{}';
      begin
        if p_value ? 'groups' then
          if jsonb_typeof(p_value -> 'groups') <> 'array'
             or exists (select 1 from jsonb_array_elements(p_value -> 'groups') e
                         where jsonb_typeof(e) <> 'string') then return false; end if;
          select coalesce(array_agg(e #>> '{}'), '{}') into v_take
            from jsonb_array_elements(p_value -> 'groups') e;
        end if;
        if p_value ? 'exclude_groups' then
          if jsonb_typeof(p_value -> 'exclude_groups') <> 'array'
             or exists (select 1 from jsonb_array_elements(p_value -> 'exclude_groups') e
                         where jsonb_typeof(e) <> 'string') then return false; end if;
          select coalesce(array_agg(e #>> '{}'), '{}') into v_left
            from jsonb_array_elements(p_value -> 'exclude_groups') e;
        end if;
        -- A box that selects nothing, a group nobody knows, or a group both
        -- taken and excluded is not a selector.
        return cardinality(v_take) + cardinality(v_left) > 0
           and v_take <@ v_known and v_left <@ v_known
           and not v_take && v_left;
      end;
    when 'account_map' then
      -- A default an accounting export or the chart preview proposes: an
      -- account number (or a chart's code) and/or the export's tax code.
      if exists (select 1 from jsonb_object_keys(p_value) k
                  where k <> all (array['format', 'role', 'account', 'tax_code', 'label'])) then return false; end if;
      if (p_value ->> 'format') is null
         or (p_value ->> 'format') <> all (array['coa', 'fec', 'datev', 'sage', 'saf_t', 'ch_kmu']) then return false; end if;
      if jsonb_typeof(p_value -> 'role') is distinct from 'string'
         or btrim(p_value ->> 'role') = '' then return false; end if;
      if p_value ? 'label' and jsonb_typeof(p_value -> 'label') <> 'string' then return false; end if;
      if p_value ? 'account' and (jsonb_typeof(p_value -> 'account') <> 'string'
                                  or btrim(p_value ->> 'account') = '') then return false; end if;
      if p_value ? 'tax_code' and (jsonb_typeof(p_value -> 'tax_code') <> 'string'
                                   or btrim(p_value ->> 'tax_code') = '') then return false; end if;
      return p_value ? 'account' or p_value ? 'tax_code';
    when 'sales_tax' then
      -- The tax a postal code carries, one component per jurisdiction.
      if exists (select 1 from jsonb_object_keys(p_value) k where k <> all (array['state', 'components'])) then return false; end if;
      if jsonb_typeof(p_value -> 'state') is distinct from 'string'
         or (p_value ->> 'state') !~ '^[A-Z]{2}$' then return false; end if;
      if jsonb_typeof(p_value -> 'components') is distinct from 'array'
         or jsonb_array_length(p_value -> 'components') = 0 then return false; end if;
      if exists (select 1 from jsonb_array_elements(p_value -> 'components') c
                  where jsonb_typeof(c) <> 'object') then return false; end if;
      if exists (select 1 from jsonb_array_elements(p_value -> 'components') c
                  where exists (select 1 from jsonb_object_keys(c) k
                                 where k <> all (array['level', 'label', 'percent']))) then return false; end if;
      if exists (select 1 from jsonb_array_elements(p_value -> 'components') c
                  where jsonb_typeof(c -> 'level') is distinct from 'string'
                     or (c ->> 'level') <> all (array['state', 'county', 'city', 'district'])
                     or jsonb_typeof(c -> 'label') is distinct from 'string'
                     or btrim(c ->> 'label') = ''
                     or jsonb_typeof(c -> 'percent') is distinct from 'number') then return false; end if;
      return not exists (select 1 from jsonb_array_elements(p_value -> 'components') c
                          where (c ->> 'percent')::numeric < 0 or (c ->> 'percent')::numeric > 20);
    when 'document_language' then
      -- The languages a document of a country may be written in.
      if exists (select 1 from jsonb_object_keys(p_value) k
                  where k <> all (array['languages', 'customer_language', 'required_by_subdivision'])) then return false; end if;
      if jsonb_typeof(p_value -> 'languages') is distinct from 'array'
         or jsonb_array_length(p_value -> 'languages') not between 1 and 10
         or exists (select 1 from jsonb_array_elements(p_value -> 'languages') l
                     where jsonb_typeof(l) <> 'string' or (l #>> '{}') !~ '^[a-z]{2}$') then return false; end if;
      if jsonb_typeof(p_value -> 'customer_language') is distinct from 'boolean' then return false; end if;
      return not (p_value ? 'required_by_subdivision')
         or (jsonb_typeof(p_value -> 'required_by_subdivision') = 'object'
             and not exists (select 1 from jsonb_each(p_value -> 'required_by_subdivision') s
                              where s.key !~ '^[A-Z0-9]{1,3}$' or jsonb_typeof(s.value) <> 'string'
                                 or (s.value #>> '{}') !~ '^[a-z]{2}$'));
    when 'postal_country' then
      -- #4536: a country an address may name, with its name in each language
      -- the app speaks, every one written.
      if exists (select 1 from jsonb_object_keys(p_value) k where k <> 'names') then return false; end if;
      if jsonb_typeof(p_value -> 'names') is distinct from 'object' then return false; end if;
      if exists (select 1 from jsonb_object_keys(p_value -> 'names') k
                  where k <> all (array['de', 'en', 'es', 'fr', 'it'])) then return false; end if;
      return (select count(*) = 5 from jsonb_each(p_value -> 'names') n
               where jsonb_typeof(n.value) = 'string' and btrim(n.value #>> '{}') <> '');
    when 'subdivision' then
      -- #4536: a subdivision of a country's addresses, with the name its post
      -- prints.
      if exists (select 1 from jsonb_object_keys(p_value) k where k <> 'name') then return false; end if;
      return coalesce(jsonb_typeof(p_value -> 'name') = 'string' and btrim(p_value ->> 'name') <> '', false);
    when 'document_paper' then
      -- #3852: the usual paper of a country's documents, and the papers they
      -- may use: known papers, each once, holding the usual one.
      if exists (select 1 from jsonb_object_keys(p_value) k
                  where k <> all (array['paper', 'papers'])) then return false; end if;
      if p_value ? 'paper'
         and (jsonb_typeof(p_value -> 'paper') is distinct from 'string'
              or (p_value ->> 'paper') <> all (array['A4', 'Letter'])) then
        return false;
      end if;
      return not p_value ? 'papers'
        or (jsonb_typeof(p_value -> 'papers') = 'array'
            and jsonb_array_length(p_value -> 'papers') > 0
            and not exists (select 1 from jsonb_array_elements(p_value -> 'papers') e
                             where jsonb_typeof(e) is distinct from 'string'
                                or (e #>> '{}') <> all (array['A4', 'Letter']))
            and (select count(distinct e) = count(*) from jsonb_array_elements_text(p_value -> 'papers') e)
            and (p_value -> 'papers') ? coalesce(p_value ->> 'paper', 'A4'));
    when 'country' then
      -- A country a workspace can be created in: its currency, the zone of
      -- its capital and how its banks identify an account.
      if exists (select 1 from jsonb_object_keys(p_value) k
                  where k <> all (array['currency', 'time_zone', 'banking_scheme', 'position', 'wallets'])) then return false; end if;
      -- #4648 -- the phone wallets the payment instructions have a field for
      if p_value ? 'wallets' and (jsonb_typeof(p_value -> 'wallets') is distinct from 'array'
         or exists (select 1 from jsonb_array_elements(p_value -> 'wallets') w
                     where jsonb_typeof(w) is distinct from 'string' or w #>> '{}' <> all (array['lydia', 'wero'])))
        then return false; end if;
      if jsonb_typeof(p_value -> 'currency') is distinct from 'string'
         or (p_value ->> 'currency') !~ '^[A-Z]{3}$' then return false; end if;
      if jsonb_typeof(p_value -> 'time_zone') is distinct from 'string'
         or (p_value ->> 'time_zone') !~ '^[A-Za-z0-9_+-]+(/[A-Za-z0-9_+-]+){0,2}$'
         or length(p_value ->> 'time_zone') > 64 then return false; end if;
      if jsonb_typeof(p_value -> 'banking_scheme') is distinct from 'string'
         or (p_value ->> 'banking_scheme') <> all (array['sepa', 'uk', 'us', 'ca', 'ch']) then return false; end if;
      return not (p_value ? 'position')
         or (jsonb_typeof(p_value -> 'position') = 'number' and (p_value ->> 'position') ~ '^[0-9]+$');
    when 'retention' then
      -- How long a kind of record is kept, and from when the clock runs.
      if exists (select 1 from jsonb_object_keys(p_value) k where k <> all (array['years', 'from'])) then return false; end if;
      if jsonb_typeof(p_value -> 'years') is distinct from 'number'
         or (p_value ->> 'years') !~ '^[0-9]+$' then return false; end if;
      if (p_value ->> 'years')::int < 1 or (p_value ->> 'years')::int > 100 then return false; end if;
      return jsonb_typeof(p_value -> 'from') = 'string'
         and (p_value ->> 'from') = any (array['fiscal_year_end', 'document_date']);
    when 'rate_component' then
      -- The taxes inside a combined rate: they add up to the rate.
      if exists (select 1 from jsonb_object_keys(p_value) k where k <> all (array['percent', 'components'])) then return false; end if;
      if jsonb_typeof(p_value -> 'percent') is distinct from 'number' then return false; end if;
      if (p_value ->> 'percent')::numeric <= 0 or (p_value ->> 'percent')::numeric > 99.999 then return false; end if;
      if jsonb_typeof(p_value -> 'components') is distinct from 'array'
         or jsonb_array_length(p_value -> 'components') = 0 then return false; end if;
      if exists (select 1 from jsonb_array_elements(p_value -> 'components') c
                  where jsonb_typeof(c) <> 'object') then return false; end if;
      if exists (select 1 from jsonb_array_elements(p_value -> 'components') c
                  where exists (select 1 from jsonb_object_keys(c) k
                                 where k <> all (array['scheme', 'authority', 'percent']))) then return false; end if;
      if exists (select 1 from jsonb_array_elements(p_value -> 'components') c
                  where jsonb_typeof(c -> 'scheme') is distinct from 'string'
                     or btrim(c ->> 'scheme') = ''
                     or jsonb_typeof(c -> 'authority') is distinct from 'string'
                     or btrim(c ->> 'authority') = ''
                     or jsonb_typeof(c -> 'percent') is distinct from 'number') then return false; end if;
      if exists (select 1 from jsonb_array_elements(p_value -> 'components') c
                  where (c ->> 'percent')::numeric <= 0) then return false; end if;
      return (select abs(sum((c ->> 'percent')::numeric) - (p_value ->> 'percent')::numeric) < 0.0000001
                from jsonb_array_elements(p_value -> 'components') c);
    when 'taxability' then
      -- Whether a kind of line is taxed in a state.
      if exists (select 1 from jsonb_object_keys(p_value) k where k <> 'status') then return false; end if;
      return coalesce(jsonb_typeof(p_value -> 'status') = 'string'
         and (p_value ->> 'status') = any (array['taxable', 'exempt', 'not_applicable']), false);
    else
      return false;
  end case;
end;
$function$;
revoke execute on function public.tax_reference_valid(text, jsonb) from public, anon, authenticated;

-- ── 2. the version each new one follows ends where the new one begins ───
-- One open version of each country whose payers use a wallet ends where the new one, seeded below, begins: as 0600
-- ends a version, by name, one row each (set_tax_reference is the platform owner's).
do $close$
declare
  v_rows int;
begin
  update public.tax_reference set valid_to = date '2026-12-06'
   where domain = 'country' and key = 'catalogue' and country = 'BE' and valid_from = date '1900-01-01' and valid_to is null;
  get diagnostics v_rows = row_count;
  if v_rows <> 1 then raise exception '1106: % open versions of BE', v_rows using errcode = 'P0001'; end if;
  update public.tax_reference set valid_to = date '2026-12-06'
   where domain = 'country' and key = 'catalogue' and country = 'DE' and valid_from = date '1900-01-01' and valid_to is null;
  get diagnostics v_rows = row_count;
  if v_rows <> 1 then raise exception '1106: % open versions of DE', v_rows using errcode = 'P0001'; end if;
  update public.tax_reference set valid_to = date '2026-12-06'
   where domain = 'country' and key = 'catalogue' and country = 'FR' and valid_from = date '1900-01-01' and valid_to is null;
  get diagnostics v_rows = row_count;
  if v_rows <> 1 then raise exception '1106: % open versions of FR', v_rows using errcode = 'P0001'; end if;
  update public.tax_reference set valid_to = date '2026-12-06'
   where domain = 'country' and key = 'catalogue' and country = 'LU' and valid_from = date '1900-01-01' and valid_to is null;
  get diagnostics v_rows = row_count;
  if v_rows <> 1 then raise exception '1106: % open versions of LU', v_rows using errcode = 'P0001'; end if;
end;
$close$;

-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)
insert into public.tax_reference
  (domain, country, key, valid_from, value, source, confirmed)
values
('country', 'BE', 'catalogue', '2026-12-06', '{"currency":"EUR","time_zone":"Europe/Brussels","banking_scheme":"sepa","position":2,"wallets":["wero"]}'::jsonb, 'the catalogue a workspace is created from (#711): ISO 3166-1 country, ISO 4217 currency, IANA zone of the capital, banking scheme of the payment instructions. Creation defaults only: not a tax or issuing fact (issuing_gate carries those). The phone wallets its payers use (#4648): Wero, live person to person in Belgium, Germany, France and Luxembourg, and Lydia in France, as checked on 6 December 2026.', true),
('country', 'DE', 'catalogue', '2026-12-06', '{"currency":"EUR","time_zone":"Europe/Berlin","banking_scheme":"sepa","position":4,"wallets":["wero"]}'::jsonb, 'the catalogue a workspace is created from (#711): ISO 3166-1 country, ISO 4217 currency, IANA zone of the capital, banking scheme of the payment instructions. Creation defaults only: not a tax or issuing fact (issuing_gate carries those). The phone wallets its payers use (#4648): Wero, live person to person in Belgium, Germany, France and Luxembourg, and Lydia in France, as checked on 6 December 2026.', true),
('country', 'FR', 'catalogue', '2026-12-06', '{"currency":"EUR","time_zone":"Europe/Paris","banking_scheme":"sepa","position":8,"wallets":["lydia","wero"]}'::jsonb, 'the catalogue a workspace is created from (#711): ISO 3166-1 country, ISO 4217 currency, IANA zone of the capital, banking scheme of the payment instructions. Creation defaults only: not a tax or issuing fact (issuing_gate carries those). The phone wallets its payers use (#4648): Wero, live person to person in Belgium, Germany, France and Luxembourg, and Lydia in France, as checked on 6 December 2026.', true),
('country', 'LU', 'catalogue', '2026-12-06', '{"currency":"EUR","time_zone":"Europe/Luxembourg","banking_scheme":"sepa","position":14,"wallets":["wero"]}'::jsonb, 'the catalogue a workspace is created from (#711): ISO 3166-1 country, ISO 4217 currency, IANA zone of the capital, banking scheme of the payment instructions. Creation defaults only: not a tax or issuing fact (issuing_gate carries those). The phone wallets its payers use (#4648): Wero, live person to person in Belgium, Germany, France and Luxembourg, and Lydia in France, as checked on 6 December 2026.', true)
on conflict (domain, country, key, valid_from) do nothing;
-- END GENERATED SEED

select public.set_deskilo_schema_version(1106);
