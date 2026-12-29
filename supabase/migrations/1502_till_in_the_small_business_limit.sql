-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two functions for apps, small_business_turnover_v1 and small_business_till_told_v1; one table, small_business_till_told; helpers; two more
--  effects a threshold row may have; new versions of the rows of Germany and France and two new rows for France)
-- An app of the last release adds up the invoices itself, as before. It reads next_year and immediate rows only, whose amounts stay as they
-- were; the rows for goods have effects of their own, so it takes none of them for a limit of the turnover it knows.
--
-- The limit for small businesses is measured against everything a business sold: its invoices and the sales at its till.
--   * The day of an invoice is the day it was issued, the day of a sale at the till the day of its receipt, both on the clock of the business.
--   * Invoices count as they did in the app: net, not voided, without the settlements that only regroup invoices, credit notes taken off. An
--     invoice paid at the till counts once, as the invoice: the receipt of such a payment is no sale.
--   * A sale at the till counts whether or not a return holds it. The limit asks what was sold, not what was declared.
--   * What cannot be counted is named with its number. It is neither zero nor left out in silence.

-- ── 1. the limits ────────────────────────────────────────────────────────
-- Two effects more: goods_next_year and goods_immediate are the limits a business that sells goods has for everything it sells. Where a country
-- has such a row, its next_year and immediate rows are the limits for services alone; elsewhere they hold for everything, as in Germany.
-- restates 1106: 1 of 306 lines change (the patches of 1276 and 1412 are in it, and the two effects)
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
         and (p_value ->> 'effect') = any (array['next_year', 'immediate', 'goods_next_year', 'goods_immediate', 'annual_operations', 'simplified_invoice', 'stamp_duty'])
         and jsonb_typeof(p_value -> 'currency') = 'string' and (p_value ->> 'currency') ~ '^[A-Z]{3}$'
         and (not p_value ? 'charge_cents'
              or (jsonb_typeof(p_value -> 'charge_cents') = 'number'
                  and (p_value ->> 'charge_cents') ~ '^[1-9][0-9]*$')), false);
    when 'tax_point' then
      if exists (select 1 from jsonb_object_keys(p_value) k
                  where k <> all (array['standard', 'invoice_option', 'cash_option', 'cash_backstop', 'goods'])) then return false; end if;
      return coalesce((p_value ->> 'standard') = any (array['invoice', 'receipt', 'service_period', 'earlier_of'])
         and jsonb_typeof(p_value -> 'invoice_option') = 'boolean'
         and jsonb_typeof(p_value -> 'cash_option') = 'boolean'
         and (p_value ->> 'cash_backstop') = any (array['none', 'end_of_following_year', 'one_year_after_issue'])
         and (not p_value ? 'goods' or p_value -> 'goods' = '"delivery"'::jsonb), false);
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
    when 'withdrawal_period' then
      -- For how many days after an online purchase a notice can be sent, and who confirmed it and when.
      if exists (select 1 from jsonb_object_keys(p_value) k
                  where k <> all (array['days', 'dated_class_excepted', 'confirmed_by', 'confirmed_on'])) then return false; end if;
      if jsonb_typeof(p_value -> 'days') is distinct from 'number'
         or (p_value ->> 'days') !~ '^[1-9][0-9]{0,2}$' then return false; end if;
      if jsonb_typeof(p_value -> 'dated_class_excepted') is distinct from 'boolean' then return false; end if;
      if jsonb_typeof(p_value -> 'confirmed_by') is distinct from 'string'
         or btrim(p_value ->> 'confirmed_by') = '' then return false; end if;
      begin
        return coalesce(jsonb_typeof(p_value -> 'confirmed_on') = 'string'
           and to_char((p_value ->> 'confirmed_on')::date, 'YYYY-MM-DD') = (p_value ->> 'confirmed_on'), false);
      exception when invalid_datetime_format or datetime_field_overflow or invalid_text_representation then
        return false;
      end;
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


-- the version in force ends the day the next one begins
update public.tax_reference set valid_to = date '2025-01-01'
 where domain = 'threshold' and country = 'FR' and key in ('small_business_next_year', 'small_business_immediate')
   and valid_to is null and valid_from < date '2025-01-01';
update public.tax_reference set valid_to = date '2026-01-01'
 where domain = 'threshold' and country = 'DE' and key in ('small_business_next_year', 'small_business_immediate')
   and valid_to is null and valid_from < date '2026-01-01';

-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)
insert into public.tax_reference
  (domain, country, key, valid_from, value, source, confirmed)
values
('threshold', 'DE', 'small_business_immediate', '2026-01-01', '{"cents":10000000,"effect":"immediate","currency":"EUR"}'::jsonb, '§ 19 (1) UStG, gesetze-im-internet.de: the turnover of the running year; checked 29 December 2026', true),
('threshold', 'DE', 'small_business_next_year', '2026-01-01', '{"cents":2500000,"effect":"next_year","currency":"EUR"}'::jsonb, '§ 19 (1) UStG, gesetze-im-internet.de: the turnover of the year before; checked 29 December 2026', true),
('threshold', 'FR', 'small_business_goods_immediate', '2025-01-01', '{"cents":9350000,"effect":"goods_immediate","currency":"EUR"}'::jsonb, 'BOI-TVA-DECLA-40-10-10 of 1 July 2026, § 130, 295, bofip.impots.gouv.fr: the limit for goods, the running year; checked 29 December 2026', true),
('threshold', 'FR', 'small_business_goods_next_year', '2025-01-01', '{"cents":8500000,"effect":"goods_next_year","currency":"EUR"}'::jsonb, 'BOI-TVA-DECLA-40-10-10 of 1 July 2026, § 140, 160, bofip.impots.gouv.fr: goods and services together, the year before; checked 29 December 2026', true),
('threshold', 'FR', 'small_business_immediate', '2025-01-01', '{"cents":4125000,"effect":"immediate","currency":"EUR"}'::jsonb, 'BOI-TVA-DECLA-40-10-10 of 1 July 2026, § 130, 295, bofip.impots.gouv.fr: the limit for services, the running year; checked 29 December 2026', true),
('threshold', 'FR', 'small_business_next_year', '2025-01-01', '{"cents":3750000,"effect":"next_year","currency":"EUR"}'::jsonb, 'BOI-TVA-DECLA-40-10-10 of 1 July 2026, § 140, 160, bofip.impots.gouv.fr: services alone, the year before; checked 29 December 2026', true)
on conflict (domain, country, key, valid_from) do nothing;
-- END GENERATED SEED

-- ── 2. told once ─────────────────────────────────────────────────────────
-- Which limit of which year somebody has read to be passed only because the sales at the till count. Who and when are the system columns.
create table public.small_business_till_told (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  year int not null check (year between 2000 and 9998),
  limit_key text not null check (limit_key ~ '^[a-z_]{1,64}$'),
  unique (workspace_id, year, limit_key)
);
select public.ensure_system_columns('small_business_till_told');
select public.ensure_table_guards('public.small_business_till_told', array['viewFinances'], null);
comment on table public.small_business_till_told is
  'The limits for small businesses, by year, of which a person with manageBilling has confirmed that they were passed only because the sales at the till count. Written by small_business_till_told_v1 alone.';

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('small_business_till_told', 'viewFinances');
-- END EXPORT TABLE ROWS

-- ── 3. what was sold ─────────────────────────────────────────────────────
-- What a line of an invoice or of a receipt was sold as: goods, service, general where it says only that it is not a letting, or null where it
-- says nothing. A deposit is of the kind of what it was paid for.
create function public.sold_line_kind(p_line jsonb)
returns text language sql immutable set search_path = public as $fn$
  select case
           when 'goods' in (p_line #>> '{commercial,supply}', p_line ->> 'supply', p_line #>> '{commercial,sells}', p_line ->> 'sells',
                          p_line #>> '{commercial,deposit,for}') then 'goods'
           when 'service' in (p_line #>> '{commercial,sells}', p_line ->> 'sells') or p_line #>> '{commercial,deposit,for}' = 'service'
             or coalesce(p_line #>> '{commercial,supply}', p_line ->> 'supply') = 'property' then 'service'
           else coalesce(nullif(p_line #>> '{commercial,supply}', ''), nullif(p_line ->> 'supply', ''))
         end;
$fn$;

-- Everything a business sold in a year, one row per invoice and per receipt, net, in the order it was sold; a credit note and a correction are
-- below zero. unsaid is the part of services whose invoice does not say what it is. unread is what a receipt holds without saying whether it was
-- goods or a service: it is in neither. counted is false for what is in another currency than the business: its own total stands in foreign_minor.
create function public.small_business_sold(p_workspace_id uuid, p_year int)
returns table(sold_at timestamptz, day date, kind text, number text, currency text, counted boolean,
              goods bigint, services bigint, unsaid bigint, unread bigint, foreign_minor bigint)
language sql stable security definer set search_path = public as $fn$
  with ws as (
    select w.id, coalesce(nullif(w.timezone, ''), 'UTC') as tz, upper(w.currency_code) as currency,
           make_date(p_year, 1, 1)::timestamp at time zone coalesce(nullif(w.timezone, ''), 'UTC') as since,
           make_date(p_year + 1, 1, 1)::timestamp at time zone coalesce(nullif(w.timezone, ''), 'UTC') as until
      from public.workspaces w where w.id = p_workspace_id
  )
  select i.issued_at, (i.issued_at at time zone ws.tz)::date, 'invoice', i.number, upper(coalesce(i.currency, ws.currency)), c.counted,
         g.goods, n.net - g.goods, case when l.any_unsaid then n.net - g.goods - l.said else 0 end, 0::bigint, i.total_cents::bigint
    from ws
    join public.invoices i on i.workspace_id = ws.id and i.voided_at is null and i.kind <> 'settlement'
     and i.issued_at >= ws.since and i.issued_at < ws.until
    cross join lateral (select upper(coalesce(i.currency, ws.currency)) = ws.currency as counted) c
    -- an invoice without its tax totals counts its charges, as the app did; a credit note without them what it gives back
    cross join lateral (select coalesce(public.kpi_invoice_net(i.vat_totals), case when i.total_cents < 0 then i.total_cents
             else (select coalesce(sum((e ->> 'amount_cents')::numeric::bigint) filter (where (e ->> 'amount_cents')::numeric > 0), 0)
                     from jsonb_array_elements(case when jsonb_typeof(i.lines) = 'array' then i.lines else '[]'::jsonb end) e) end)::bigint as net) n
    cross join lateral (
      select coalesce(sum(x.net) filter (where x.sold = 'goods'), 0)::bigint as goods, coalesce(sum(x.net) filter (where x.sold = 'service'), 0)::bigint as said,
             coalesce(bool_and(x.sold = 'goods'), false) as all_goods, coalesce(bool_or(coalesce(x.sold, 'general') not in ('goods', 'service')), true) as any_unsaid
        from (select coalesce(public.sold_line_kind(e), 'general') as sold, public.invoice_line_net_cents(e) as net
                from jsonb_array_elements(case when jsonb_typeof(i.lines) = 'array' then i.lines else '[]'::jsonb end) e) x) l
    -- the total of the invoice stands: where every line is goods, a cent of rounding does not become a service
    cross join lateral (select case when l.all_goods then n.net else l.goods end as goods) g
  union all
  select r.finalized_at, (r.finalized_at at time zone ws.tz)::date, case r.kind when 'sale' then 'receipt' else 'correction' end, r.number,
         upper(r.currency), upper(r.currency) = ws.currency, s.sign * l.goods, s.sign * l.services, 0::bigint, s.sign * l.unread, s.sign * r.total_minor
    from ws
    join public.counter_receipts r on r.workspace_id = ws.id and r.state = 'finalized' and r.kind in ('sale', 'correction')
     and r.finalized_at >= ws.since and r.finalized_at < ws.until
    cross join lateral (select case r.kind when 'sale' then 1 else -1 end as sign) s
    -- at the till every catalogue item is goods or not, so a line that is not goods is a service there
    cross join lateral (
      select coalesce(sum(x.net) filter (where x.sold = 'goods'), 0)::bigint as goods, coalesce(sum(x.net) filter (where x.sold <> 'goods'), 0)::bigint as services,
             coalesce(sum(x.net) filter (where x.sold is null), 0)::bigint as unread
        from (select public.sold_line_kind(k.frozen) as sold, k.net_minor as net from public.counter_receipt_lines k
               where k.workspace_id = ws.id and k.receipt_id = r.id) x) l;
$fn$;

-- The turnover of a business in a year against each limit its country has. Its caller has asked who may read it.
--   * Whoever sold goods has the limits for goods, for everything together, from the first goods on, and beside them the limits for services,
--     for the services alone. A business that sold services only has the limits for services. That both are measured in the running year
--     too is the project's reading of the French rule, which says it in these words for the year before.
--   * A limit is passed when the sum is over it: exactly at it is not passed.
--   * passed_on is the day the running sum was over the limit for the first time. A correction that brings the sum under it again does not
--     undo that: the day stands. A voided invoice is as if it had never been.
--   * passed_on_invoices is the same day without the till. Empty beside a passed_on, only the till's sales passed the limit.
create function public.small_business_turnover_of(p_workspace_id uuid, p_year int)
returns jsonb language sql stable security definer set search_path = public as $fn$
  with ws as (
    select w.id, upper(w.currency_code) as currency, upper(btrim(coalesce(w.country_code, ''))) as country,
           -- the limits of a year are those in force at its end, and of the running year those of today
           least(make_date(p_year, 12, 31), (now() at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date) as on_day
      from public.workspaces w where w.id = p_workspace_id
  ), sold as materialized (
    select s.*, row_number() over (order by s.sold_at, s.kind collate "C", s.number collate "C") as n from public.small_business_sold(p_workspace_id, p_year) s
  ), run as materialized (
    select s.day, sum(s.goods + s.services) over w as everything, sum(s.services) over w as services, bool_or(s.goods > 0) over w as with_goods,
           sum(case when s.kind = 'invoice' then s.goods + s.services else 0 end) over w as inv_everything,
           sum(case when s.kind = 'invoice' then s.services else 0 end) over w as inv_services,
           bool_or(s.kind = 'invoice' and s.goods > 0) over w as inv_with_goods
      from sold s where s.counted window w as (order by s.n)
  ), rows_of as (
    select t.key, t.value ->> 'effect' as effect, (t.value ->> 'cents')::bigint as cents, t.source, t.confirmed
      from ws join public.tax_reference t on t.domain = 'threshold' and t.country = ws.country and t.valid_from <= ws.on_day
       and (t.valid_to is null or t.valid_to > ws.on_day)
     where t.value ->> 'currency' = ws.currency and t.value ->> 'effect' in ('next_year', 'immediate', 'goods_next_year', 'goods_immediate')
  ), sums as (
    select coalesce(sum(s.goods), 0)::bigint as goods, coalesce(sum(s.services), 0)::bigint as services, coalesce(sum(s.unsaid), 0)::bigint as unsaid,
           coalesce(sum(s.goods) filter (where s.kind <> 'invoice'), 0)::bigint as till_goods,
           coalesce(sum(s.services) filter (where s.kind <> 'invoice'), 0)::bigint as till_services,
           coalesce(bool_or(s.goods > 0), false) as with_goods
      from sold s where s.counted
  ), limits as (
    select r.*, r.effect like 'goods\_%' as for_goods,
           case when r.effect like 'goods\_%' then 'everything' when exists (select 1 from rows_of g where g.effect like 'goods\_%') then 'services' else 'everything' end as measures
      from rows_of r
  )
  select jsonb_build_object(
    'version', 1, 'year', p_year, 'currency', ws.currency,
    'turnover_minor', sums.goods + sums.services, 'goods_minor', sums.goods, 'services_minor', sums.services,
    'till_minor', sums.till_goods + sums.till_services, 'till_goods_minor', sums.till_goods, 'till_services_minor', sums.till_services,
    -- the part of the services whose invoices do not say what they were for
    'unsaid_minor', sums.unsaid,
    'limits', (select coalesce(jsonb_agg(jsonb_build_object(
                 'key', l.key, 'effect', replace(l.effect, 'goods_', ''), 'measures', l.measures, 'for_goods', l.for_goods,
                 'limit_minor', l.cents, 'measured_minor', case l.measures when 'services' then sums.services else sums.goods + sums.services end,
                 'till_minor', case l.measures when 'services' then sums.till_services else sums.till_goods + sums.till_services end,
                 'passed_on', p.passed_on, 'passed_on_invoices', p.passed_on_invoices,
                 'till_told', exists (select 1 from public.small_business_till_told d where d.workspace_id = ws.id and d.year = p_year and d.limit_key = l.key),
                 'source', l.source, 'confirmed', l.confirmed) order by l.cents desc, l.key collate "C"), '[]'::jsonb)
                from limits l
                cross join lateral (
                  select min(r.day) filter (where case l.measures when 'services' then r.services else r.everything end > l.cents and (r.with_goods or not l.for_goods)) as passed_on,
                         min(r.day) filter (where case l.measures when 'services' then r.inv_services else r.inv_everything end > l.cents
                                                  and (r.inv_with_goods or not l.for_goods)) as passed_on_invoices
                    from run r) p
               where sums.with_goods or not l.for_goods),
    'not_counted', (select coalesce(jsonb_agg(jsonb_build_object('kind', s.kind, 'number', s.number, 'day', s.day, 'currency', s.currency,
                              'amount_minor', case when s.counted then s.unread else s.foreign_minor end,
                              'reason', case when s.counted then 'kind' else 'currency' end) order by s.n), '[]'::jsonb)
                      from sold s where not s.counted or s.unread <> 0))
    from ws cross join sums;
$fn$;

-- What a business sold in a year, how much of it at the till, and the day each limit for small businesses was passed. For whoever may read all
-- of its invoices.
create function public.small_business_turnover_v1(p_workspace_id uuid, p_year int)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.command_actor(p_workspace_id, 'viewFinances', null, 'you may not read the turnover');
  if p_year is null or p_year not between 2000 and 9998 then
    raise exception 'a year between 2000 and 9998' using errcode = 'DKN02', detail = 'year';
  end if;
  return public.small_business_turnover_of(p_workspace_id, p_year);
end;
$fn$;

-- Somebody has read that only the till's sales passed this limit in this year. Said twice it stays said once; of a limit that was not passed by
-- the till there is nothing to confirm.
create function public.small_business_till_told_v1(p_workspace_id uuid, p_year int, p_limit_key text)
returns void language plpgsql security definer set search_path = public as $fn$
begin
  perform public.command_actor(p_workspace_id, 'manageBilling', null, 'you may not confirm this');
  if p_year is null or p_year not between 2000 and 9998 then
    raise exception 'a year between 2000 and 9998' using errcode = 'DKN02', detail = 'year';
  end if;
  if exists (select 1 from public.small_business_till_told d where d.workspace_id = p_workspace_id and d.year = p_year and d.limit_key = p_limit_key) then
    return;
  end if;
  if not exists (select 1 from jsonb_array_elements(public.small_business_turnover_of(p_workspace_id, p_year) -> 'limits') l
                  where l ->> 'key' = p_limit_key and l ->> 'passed_on' is not null and l ->> 'passed_on_invoices' is null) then
    raise exception 'the till did not pass this limit' using errcode = 'DKN02', detail = 'limit';
  end if;
  insert into public.small_business_till_told (workspace_id, year, limit_key) values (p_workspace_id, p_year, p_limit_key)
  on conflict (workspace_id, year, limit_key) do nothing;
end;
$fn$;

revoke execute on function public.sold_line_kind(jsonb) from public, anon, authenticated;
revoke execute on function public.small_business_sold(uuid, int) from public, anon, authenticated;
revoke execute on function public.small_business_turnover_of(uuid, int) from public, anon, authenticated;
revoke execute on function public.small_business_turnover_v1(uuid, int) from public, anon;
grant execute on function public.small_business_turnover_v1(uuid, int) to authenticated;
revoke execute on function public.small_business_till_told_v1(uuid, int, text) from public, anon;
grant execute on function public.small_business_till_told_v1(uuid, int, text) to authenticated;

select public.set_deskilo_schema_version(1502);
