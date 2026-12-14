-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (three settings; one nullable service column; a tax reference domain and its two rows; one table; the booking of an
--  appointment answers a held time with its deposit; triggers on the invoice matches and the payment intents; a job)
--
-- #3637 (v3, studio S8, third slice) -- an appointment that asks a deposit: the time is held while the person pays it.
--   * The deposit's share of the price: a business default in the settings registry (sessions.appointment_deposit_percent,
--     0 asks none), overridden per service (services.session_deposit_percent). How long the time is held while it is paid:
--     sessions.appointment_hold_minutes (30). How many unpaid deposits a person may hold at once:
--     sessions.appointment_max_unpaid_deposits (1).
--   * Where a deposit is invoiced: a tax reference fact of the business's country (domain deposit_invoice, key
--     appointment), seeded for France and the United Kingdom; another country is a row once its treatment is verified.
--     Elsewhere, booking a service that asks a deposit is refused (DKO08 deposit_unsupported) before anything is written
--     or numbered; a service without a deposit books as before. A deposit also needs the standalone invoices and their
--     credit notes on.
--   * book_appointment_once: the price of the service is frozen on the session (offered_price_minor, currency) for every
--     appointment. With a deposit, the session is held for payment until its hold ends, the person's booking is held,
--     and the deposit is invoiced at once as one standalone line of the service ("Deposit: <service>", in the business's
--     language) at the service's VAT rate, for the person, its issuer the member who booked (the action it comes from, as
--     a pass sale's issuer is who sells). The hold ends before the free cancellation does (refused deposit_too_late
--     otherwise), and a person holds at most sessions.appointment_max_unpaid_deposits (1) unpaid deposits at a time
--     (deposit_pending, naming the limit). session_deposits keeps the deposit, its invoice and its state. The answer names the deposit and
--     until when the time is held; the person pays the invoice from Me as any invoice without a month.
--   * Confirmation: when the deposit invoice is settled -- its match confirmed and paying its total -- while the time is
--     still held, the session is scheduled and the booking booked (a trigger on invoice_matches, the order of the payment
--     path: the intent, the invoice, its match, then the deposit and its session). A declaration or a match waiting for
--     its validator confirms nothing.
--   * The hold lapses (session_deposit_holds_tick, every minute): an open online claim on the deposit invoice is withdrawn,
--     the invoice is credited in full by a credit note the server issues itself (invoice_credit_note_whole_core, the same
--     lines negated, numbered and signed as issue_invoice_credit_note_v1 numbers and signs one), the session expires and
--     the booking is cancelled, so the time is free again and nothing is owed.
--   * Money after the hold lapsed never brings the booking back: a capture whose claim was withdrawn stays the person's
--     unapplied credit (as 0901 keeps it), the deposit's share of it counted late (a payment of several invoices is shared
--     in the claim's order, each at most what it owes); a payment that settles the credited invoice is kept on it. Either opens the
--     deposit's reconciliation for whoever manages the billing (late_minor, late_sources, reconcile_state open), which
--     they close as refunded or kept as credit (session_deposit_reconcile_v1). Nothing is refunded automatically.
--   * The remainder of the price and a deposit kept on a late cancellation are the next slice's.
-- Refusals: DKO08 a booking refused (reason deposit_unsupported, with what is missing: country or features;
-- deposit_too_late; deposit_pending); DKO08
-- not_allowed for a reconciliation by someone who does not manage the billing, or of a deposit with no late money; DKN01
-- the appointments are off.

-- ── 1. the settings ─────────────────────────────────────────────────────────────────────────────────────────────────
-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('sessions.appointment_hold_minutes', 'int', '30'::jsonb, 5, 1440, 'minutes', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'appointment deposit (#3637)', 'How long an appointment that asks a deposit is held while the person pays it: unpaid by then, the time is free again and the deposit invoice is credited. At most until the appointment starts.'),
('sessions.appointment_deposit_percent', 'int', '0'::jsonb, 0, 100, 'percent', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'appointment deposit (#3637)', 'The share of an appointment''s price paid as a deposit when it is booked; 0 asks none. Asked only where the country of the business supports a deposit invoice. A service may set its own.'),
('sessions.appointment_max_unpaid_deposits', 'int', '1'::jsonb, 1, 20, '', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'appointment deposit (#3637)', 'How many appointments with an unpaid deposit one person may hold at a time; another is refused until one is paid or its hold ends.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- ── 2. a service's own deposit ──────────────────────────────────────────────────────────────────────────────────────
-- audience: all row readers (a service's deposit share is as readable as its price)
alter table public.services
  add column if not exists session_deposit_percent int check (session_deposit_percent between 0 and 100);

-- ── 3. where a deposit is invoiced ──────────────────────────────────────────────────────────────────────────────────
-- the store learns the shape of a deposit_invoice row: {supported}
-- restates 1106: 4 of 294 lines change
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
    when 'deposit_invoice' then
      -- #3637: whether an appointment's deposit is invoiced in the country (key `appointment`).
      if exists (select 1 from jsonb_object_keys(p_value) k where k <> 'supported') then return false; end if;
      return coalesce(jsonb_typeof(p_value -> 'supported') = 'boolean', false);
    else
      return false;
  end case;
end;
$function$;
revoke execute on function public.tax_reference_valid(text, jsonb) from public, anon, authenticated;

-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)
insert into public.tax_reference
  (domain, country, key, valid_from, value, source, confirmed)
values
('deposit_invoice', 'FR', 'appointment', '1900-01-01', '{"supported":true}'::jsonb, '#3637 decision of 14 Dec 2026: an appointment''s deposit is invoiced when it is asked, as one line of the service at its VAT rate (a down payment on a service is taxed when it is received, art. 269-2-c CGI), and credited in full when the hold lapses unpaid', false),
('deposit_invoice', 'GB', 'appointment', '1900-01-01', '{"supported":true}'::jsonb, '#3637 decision of 14 Dec 2026: an appointment''s deposit is invoiced when it is asked, as one line of the service at its VAT rate (a deposit paid in advance creates a tax point when it is received, HMRC VAT Notice 700 section 14), and credited in full when the hold lapses unpaid', false)
on conflict (domain, country, key, valid_from) do nothing;
-- END GENERATED SEED

-- Whether an appointment's deposit is invoiced in [country]: its own row in force says so.
create or replace function public.deposit_invoice_supported(p_country text)
returns boolean language sql stable security definer set search_path = public as $fn$
  select coalesce((select (t.value ->> 'supported')::boolean
                     from public.tax_reference t
                    where t.domain = 'deposit_invoice' and t.key = 'appointment'
                      and t.country = upper(btrim(coalesce(p_country, '')))
                      and t.valid_from <= current_date and (t.valid_to is null or t.valid_to > current_date)
                    order by t.valid_from desc limit 1), false)
$fn$;
revoke execute on function public.deposit_invoice_supported(text) from public, anon;
grant execute on function public.deposit_invoice_supported(text) to authenticated;

-- ── 4. the deposits ─────────────────────────────────────────────────────────────────────────────────────────────────
-- One per appointment that asked one: its invoice, its amount, until when its time was held and what became of it --
-- held, paid, or lapsed with its credit note -- and money that arrived after it lapsed, for whoever manages the billing.
-- The person is the booking's: no member column of its own.
create table public.session_deposits (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  session_id uuid not null,
  booking_id uuid not null,
  invoice_id uuid not null,
  percent int not null check (percent between 1 and 100),
  amount_minor bigint not null check (amount_minor > 0),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  hold_until timestamptz not null,
  state text not null default 'held' check (state in ('held', 'paid', 'lapsed')),
  settled_at timestamptz,
  lapsed_at timestamptz,
  credit_note_id uuid,
  late_minor bigint not null default 0 check (late_minor >= 0),
  late_sources jsonb not null default '[]'::jsonb check (jsonb_typeof(late_sources) = 'array'),
  reconcile_state text check (reconcile_state in ('open', 'refunded', 'kept_as_credit')),
  reconciled_by uuid,
  reconciled_at timestamptz,
  reconcile_note text check (char_length(reconcile_note) <= 200),
  check ((state = 'paid') = (settled_at is not null)),
  check ((state = 'lapsed') = (lapsed_at is not null)),
  check ((reconcile_state is null) = (late_minor = 0)),
  check ((reconciled_at is null) = (reconcile_state is distinct from 'refunded' and reconcile_state is distinct from 'kept_as_credit')),
  unique (workspace_id, id),
  unique (session_id),
  unique (invoice_id),
  foreign key (workspace_id, session_id) references public.sessions (workspace_id, id),
  foreign key (workspace_id, booking_id) references public.session_bookings (workspace_id, id),
  foreign key (workspace_id, invoice_id) references public.invoices (workspace_id, id),
  foreign key (workspace_id, credit_note_id) references public.invoices (workspace_id, id),
  foreign key (workspace_id, reconciled_by) references public.members (workspace_id, id) on delete set null (reconciled_by)
);
select public.ensure_system_columns('session_deposits');
select public.ensure_table_guards('public.session_deposits', array['viewFinances', 'issueInvoices', 'manageBilling']);
create index session_deposits_held on public.session_deposits (hold_until) where state = 'held';
create index session_deposits_open on public.session_deposits (workspace_id) where reconcile_state = 'open';

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('session_deposits', 'viewFinances');
-- END EXPORT TABLE ROWS

-- ── 5. the deposit invoice ──────────────────────────────────────────────────────────────────────────────────────────
-- "Deposit: <service>" in the language [p_lang] names (fr, de, es, it; English otherwise)
create or replace function public.deposit_line_label(p_service text, p_lang text)
returns text language sql immutable set search_path = '' as $fn$
  select case lower(left(coalesce(btrim(p_lang), 'en'), 2))
           when 'fr' then 'Acompte : ' when 'de' then 'Anzahlung: ' when 'es' then 'Anticipo: '
           when 'it' then 'Acconto: ' else 'Deposit: ' end || btrim(coalesce(p_service, ''))
$fn$;
revoke execute on function public.deposit_line_label(text, text) from public, anon, authenticated;

-- The deposit of [p_session]'s appointment for [p_booking]: [p_amount] of the service invoiced to the booking's person as
-- one standalone line at the service's VAT rate, issued by [p_actor]; the deposit row that follows it.
create or replace function public.session_deposit_issue(p_session public.sessions, p_booking public.session_bookings,
                                                        p_percent int, p_amount bigint, p_actor public.members)
returns public.session_deposits language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_svc public.services;
  v_digits int := public.currency_minor_digits(p_session.currency);
  v_today date := public.workspace_today(p_session.workspace_id);
  v_draft public.standalone_invoice_drafts;
  v_invoice uuid;
  v_d public.session_deposits;
begin
  select * into v_svc from public.services s where s.workspace_id = p_session.workspace_id and s.id = p_session.service_id;
  insert into public.standalone_invoice_drafts (workspace_id, subject_member_id, service_date, due_on, lines)
  values (p_session.workspace_id, p_booking.member_id, v_today, v_today, jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
    'line_id', gen_random_uuid(),
    'description', public.deposit_line_label(v_svc.name,
                     (select nullif(w.default_locale, '') from public.workspaces w where w.id = p_session.workspace_id)),
    'quantity', '1', 'unit_price', trim_scale(p_amount::numeric / power(10::numeric, v_digits))::text,
    'basis', 'gross', 'supply', 'general', 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'H87'),
    'service_id', v_svc.id, 'vat_rate_id', v_svc.vat_rate_id))))
  returning * into v_draft;
  perform pg_advisory_xact_lock(hashtext(p_session.workspace_id::text));
  v_invoice := public.standalone_invoice_issue_core(p_session.workspace_id, p_actor, v_draft);
  insert into public.session_deposits (workspace_id, session_id, booking_id, invoice_id, percent, amount_minor, currency,
                                       hold_until)
  values (p_session.workspace_id, p_session.id, p_booking.id, v_invoice, p_percent, p_amount, p_session.currency,
          p_session.hold_until)
  returning * into v_d;
  return v_d;
end;
$fn$;
revoke execute on function public.session_deposit_issue(public.sessions, public.session_bookings, int, bigint, public.members)
  from public, anon, authenticated;

-- ── 6. the credit note the server issues itself ─────────────────────────────────────────────────────────────────────
-- A credit note of the whole of [p_invoice_id] (a standalone invoice no live credit note has touched), issued by
-- [p_actor] under [p_request_id]: every line negated, the invoice's parties, rates and categories, numbered and signed as
-- issue_invoice_credit_note_v1 numbers and signs one. For the server's own decisions (a lapsed deposit); no client
-- calls it. Answers the credit note, or the one the same request issued before.
create or replace function public.invoice_credit_note_whole_core(p_workspace_id uuid, p_invoice_id uuid,
                                                                 p_actor public.members, p_request_id uuid)
returns uuid language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_inv public.invoices;
  v_digest text;
  v_id uuid;
  v_number text;
  v_lines jsonb;
  v_total bigint;
  v_seller_country text;
  v_vat_totals jsonb;
  v_issuer_name text;
  v_signature text;
  v_issued timestamptz := now();
begin
  v_digest := encode(sha256(convert_to(jsonb_build_object('invoice_id', p_invoice_id, 'whole', true)::text, 'UTF8')), 'hex');
  v_id := public.financial_receipt_replay_v1(p_workspace_id, p_actor.id, p_request_id, 'invoice_credit_note', v_digest);
  if v_id is not null then
    return v_id;
  end if;
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into v_inv from public.invoices i where i.id = p_invoice_id and i.workspace_id = p_workspace_id for update;
  if v_inv.id is null or v_inv.source <> 'standalone' or v_inv.total_cents <= 0 or v_inv.credit_of_invoice_id is not null
     or v_inv.voided_at is not null
     or exists (select 1 from public.invoices c where c.workspace_id = p_workspace_id and c.credit_of_invoice_id = p_invoice_id
                                                  and c.voided_at is null) then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'not_creditable';
  end if;
  select coalesce(sum((l #>> '{commercial,amounts,gross_minor}')::bigint), 0) into v_total from jsonb_array_elements(v_inv.lines) l;
  -- each line whole, negated, naming the line it credits
  select jsonb_agg(l
           || jsonb_build_object('amount_cents', -(l #>> '{commercial,amounts,gross_minor}')::bigint)
           || jsonb_build_object('commercial', (l -> 'commercial') || jsonb_build_object(
                'line_id', md5('invoice_credit_line:' || p_request_id::text || ':' || (l #>> '{commercial,line_id}'))::uuid,
                'credits_line_id', l #>> '{commercial,line_id}',
                'amounts', (l #> '{commercial,amounts}') || jsonb_build_object(
                  'net_minor', (-(l #>> '{commercial,amounts,net_minor}')::bigint)::text,
                  'tax_minor', (-(l #>> '{commercial,amounts,tax_minor}')::bigint)::text,
                  'gross_minor', (-(l #>> '{commercial,amounts,gross_minor}')::bigint)::text)))
           order by o)
    into v_lines
    from jsonb_array_elements(v_inv.lines) with ordinality as x(l, o);
  select * into v_inv from public.invoices i where i.id = p_invoice_id;
  v_seller_country := coalesce(nullif(v_inv.parties #>> '{seller,country}', ''),
                               (select w.country_code from public.workspaces w where w.id = p_workspace_id), '');
  -- the breakdown is the sum of the credit's lines per rate and category, with the invoice's own exemption wording
  select coalesce(jsonb_agg(jsonb_build_object(
           'percent', g.pct, 'category', g.cat,
           'gross_cents', g.gross, 'net_cents', g.net, 'vat_cents', g.gross - g.net)
         || public.vat_components_entry(v_seller_country, g.pct, g.net, g.gross - g.net)
         || coalesce((select jsonb_build_object('exemption_reason', t ->> 'exemption_reason')
                        from jsonb_array_elements(v_inv.vat_totals) t
                       where (t ->> 'percent')::numeric = g.pct and t ->> 'category' = g.cat
                         and coalesce(t ->> 'exemption_reason', '') <> '' limit 1), '{}'::jsonb)
         order by g.pct desc, g.cat), '[]'::jsonb)
    into v_vat_totals
    from (
      select (l ->> 'vat_percent')::numeric as pct, l ->> 'vat_category' as cat,
             sum((l #>> '{commercial,amounts,gross_minor}')::bigint)::int as gross,
             sum((l #>> '{commercial,amounts,net_minor}')::bigint)::int as net
        from jsonb_array_elements(v_lines) l group by 1, 2) g;
  select coalesce(display_name, '') into v_issuer_name from public.profiles where id = p_actor.user_id;
  -- #2356's rule: a credit note takes the series the owner set up for it
  v_number := public.next_document_number(p_workspace_id,
    case when public.feature_effective(p_workspace_id, 'numberSequences')
              and exists (select 1 from public.number_sequences s
                           where s.workspace_id = p_workspace_id and s.journal = 'credit_note')
         then 'credit_note' else 'invoice' end);
  v_id := gen_random_uuid();
  v_lines := public.invoice_legacy_line_labels(v_lines,
    public.invoice_issue_format_locale(p_workspace_id, v_inv.member_id, v_inv.parties, v_issued));
  -- algorithm 7, over the facts verify_invoice_signature reads back
  v_signature := encode(extensions.digest(convert_to(concat_ws('|',
      v_id::text, v_number, p_workspace_id::text, v_inv.member_id::text,
      v_inv.member_name, v_inv.member_address, v_inv.workspace_name,
      coalesce(v_inv.workspace_address, ''), v_issuer_name,
      null::text, v_lines::text, (-v_total)::text, v_inv.currency,
      v_issued::date::text, '', '', '',
      v_inv.parties::text, v_vat_totals::text, 'full'),
      'UTF8'), 'sha256'), 'hex');
  insert into public.invoices
    (id, workspace_id, member_id, issuer_member_id, number, period, title,
     lines, total_cents, currency, member_name, member_address,
     workspace_name, workspace_address, issuer_name, signature,
     replaces_invoice_id, replaces_number, details, parties, vat_totals,
     kind, signature_algo, source, service_date, due_on, credit_of_invoice_id, issued_at)
  values
    (v_id, p_workspace_id, v_inv.member_id, p_actor.id, v_number, null,
     v_inv.title, v_lines, (-v_total)::int, v_inv.currency,
     v_inv.member_name, v_inv.member_address, v_inv.workspace_name,
     v_inv.workspace_address, v_issuer_name, v_signature,
     null, '', null, v_inv.parties, v_vat_totals,
     'full', 7, 'standalone', v_inv.service_date, public.workspace_today(p_workspace_id), p_invoice_id, v_issued);
  perform public.invoice_credit_goods_return(p_workspace_id, p_actor.id, p_invoice_id, v_id);
  insert into public.financial_command_receipts
    (workspace_id, actor_member_id, request_id, command_kind, payload_digest, state, invoice_id, subject_invoice_id)
  values (p_workspace_id, p_actor.id, p_request_id, 'invoice_credit_note', v_digest, 'applied', v_id, p_invoice_id);
  return v_id;
end;
$fn$;
revoke execute on function public.invoice_credit_note_whole_core(uuid, uuid, public.members, uuid)
  from public, anon, authenticated;

-- ── 7. booking an appointment ───────────────────────────────────────────────────────────────────────────────────────
-- [member]'s appointment for [service] at [starts_at] with [practitioner] or, null, anyone: the session of capacity one and
-- the booking in it, in one transaction, the price frozen; with a deposit, held until it is paid and its invoice issued;
-- or a refusal with the next free times.
-- restates 1176: 69 of 135 lines change
create or replace function public.book_appointment_once(p_workspace_id uuid, p_request_id uuid, p_service_id uuid,
                                                        p_practitioner_id uuid, p_starts_at timestamptz, p_member_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_ws public.workspaces;
  v_t record;
  f record;
  r record;
  v_price bigint;
  v_percent int;
  v_deposit bigint := 0;
  v_hold_until timestamptz;
  v_max int;
  v_actor public.members;
  v_s public.sessions;
  v_b public.session_bookings;
  v_d public.session_deposits;
begin
  if not public.feature_effective(p_workspace_id, 'sessionAppointments') then
    perform public.refuse('DKN01', null, 'the appointments are off');
  end if;
  if p_request_id is null or p_service_id is null or p_starts_at is null or p_member_id is null
     or not public.session_may_act_for(p_workspace_id, p_member_id) then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to book for this person');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'book',
    md5(concat_ws('|', 'appointment', auth.uid(), p_service_id, coalesce(p_practitioner_id::text, 'anyone'), p_starts_at,
                  p_member_id)));
  if v_done is not null then
    return v_done;
  end if;
  select * into v_ws from public.workspaces w where w.id = p_workspace_id;
  select * into v_t from public.session_appointment_times(p_workspace_id, p_service_id);
  if v_t.duration_minutes is null then
    perform public.refuse('DKO08', '{"reason": "not_bookable"}'::jsonb, 'this service is not booked as an appointment');
  end if;
  -- the price as it stands now, and the deposit it asks: refused before anything is written where none can be invoiced
  select s.price_cents, coalesce(s.session_deposit_percent,
                                 (public.setting_value(p_workspace_id, 'sessions.appointment_deposit_percent') #>> '{}')::int)
    into v_price, v_percent
    from public.services s where s.workspace_id = p_workspace_id and s.id = p_service_id;
  v_deposit := round(coalesce(v_price, 0) * coalesce(v_percent, 0) / 100.0)::bigint;
  if v_deposit > 0 then
    if not public.deposit_invoice_supported(v_ws.country_code) then
      perform public.refuse('DKO08', '{"reason": "deposit_unsupported", "missing": "country"}'::jsonb,
                            'a deposit is not invoiced in this country');
    end if;
    if not public.feature_effective(p_workspace_id, 'invoiceCreditNotes') then
      perform public.refuse('DKO08', '{"reason": "deposit_unsupported", "missing": "features"}'::jsonb,
                            'a deposit needs the invoices without a month and their credit notes');
    end if;
    -- the hold ends before the free cancellation does: a time held and let lapse costs what a late cancellation costs
    v_hold_until := now() + make_interval(mins =>
                      (public.setting_value(p_workspace_id, 'sessions.appointment_hold_minutes') #>> '{}')::int);
    if v_hold_until > p_starts_at - make_interval(hours =>
                        (public.session_booking_rules(p_workspace_id, p_service_id) ->> 'cancel_hours')::int) then
      perform public.refuse('DKO08', '{"reason": "deposit_too_late"}'::jsonb,
                            'a time that asks a deposit is held only until its free cancellation ends');
    end if;
    -- at most sessions.appointment_max_unpaid_deposits unpaid deposits per person, under the person's lock S3's core
    -- takes too
    perform pg_advisory_xact_lock(hashtextextended('session_member:' || p_member_id::text, 0));
    v_max := (public.setting_value(p_workspace_id, 'sessions.appointment_max_unpaid_deposits') #>> '{}')::int;
    if (select count(*) from public.session_deposits d join public.session_bookings b on b.id = d.booking_id
         where d.workspace_id = p_workspace_id and b.member_id = p_member_id and d.state = 'held') >= v_max then
      perform public.refuse('DKO08', jsonb_build_object('reason', 'deposit_pending', 'max', v_max),
                            'this person holds as many unpaid deposits as the business allows');
    end if;
    -- the deposit invoice is issued on this person's action: its issuer is who books, as a sale's is who sells
    select * into v_actor from public.members m
     where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
    if v_actor.id is null then
      perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to book for this person');
    end if;
  end if;
  <<practitioners>>
  for f in
    select x.practitioner_id, x.starts_at, x.ends_at
      from public.session_free_times_core(p_workspace_id, p_service_id, p_practitioner_id,
                                          (p_starts_at at time zone v_ws.timezone)::date) x
     where x.starts_at = p_starts_at
     order by x.rank
  loop
    for r in
      select rm.id, rm.name from public.session_rooms rm join public.services s on s.workspace_id = rm.workspace_id and s.id = p_service_id
       where rm.workspace_id = p_workspace_id and rm.retired_at is null and coalesce(s.delivery, 'on_site') <> 'online'
         and (s.room_kind is null or lower(btrim(rm.kind)) = lower(btrim(s.room_kind)))
      union all
      select null::uuid, null::text from public.services s
       where s.workspace_id = p_workspace_id and s.id = p_service_id and s.delivery = 'online'
      order by 2 nulls first, 1
    loop
      begin
        insert into public.sessions (workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at,
                                     buffer_before_minutes, buffer_after_minutes, occupied, capacity, origin, state)
        values (p_workspace_id, p_service_id, f.practitioner_id, r.id, f.starts_at, f.ends_at, v_t.buffer_before,
                v_t.buffer_after, tstzrange(f.starts_at, f.starts_at, '[)'), 1, 'appointment', 'scheduled')
        returning * into v_s;
        exit practitioners;
      exception when exclusion_violation or sqlstate 'DKO02' or sqlstate 'DKO15' then
        -- taken meanwhile (another booking committed first, or a place booking holds the room): the next one
        v_s := null;
      end;
    end loop;
  end loop;
  if v_s.id is null then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'taken',
      'next', public.session_next_free_times(p_workspace_id, p_service_id, p_practitioner_id, p_starts_at, 5)),
      'this time is not free');
  end if;
  v_b := public.session_book_core(p_workspace_id, v_s.id, p_member_id, false);
  -- the price is frozen once the booking is made: S3's core takes a pass for a priced session, an appointment is paid
  -- by its invoices
  update public.sessions
     set offered_price_minor = v_price, currency = case when v_price is not null then v_ws.currency_code end,
         state = case when v_deposit > 0 then 'held_for_payment' else state end,
         hold_until = case when v_deposit > 0 then v_hold_until end
   where id = v_s.id
  returning * into v_s;
  if v_deposit > 0 then
    update public.session_bookings set state = 'held', held_until = v_s.hold_until where id = v_b.id returning * into v_b;
    v_d := public.session_deposit_issue(v_s, v_b, v_percent, v_deposit, v_actor);
  end if;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_strip_nulls(jsonb_build_object(
    'booking_id', v_b.id, 'state', v_b.state, 'held_until', v_b.held_until,
    'session_id', v_s.id, 'practitioner_id', v_s.practitioner_id, 'room_id', v_s.room_id, 'starts_at', v_s.starts_at,
    'ends_at', v_s.ends_at, 'rule_version', v_b.rule_version, 'cancel_deadline', v_b.cancel_deadline,
    'price_minor', v_s.offered_price_minor, 'currency', v_s.currency,
    'deposit', case when v_d.id is not null then jsonb_build_object('deposit_id', v_d.id, 'invoice_id', v_d.invoice_id,
                 'number', (select i.number from public.invoices i where i.id = v_d.invoice_id),
                 'amount_minor', v_d.amount_minor, 'currency', v_d.currency) end))
    || '{"replayed": false}'::jsonb);
end;
$fn$;
revoke execute on function public.book_appointment_once(uuid, uuid, uuid, uuid, timestamptz, uuid) from public, anon;
grant execute on function public.book_appointment_once(uuid, uuid, uuid, uuid, timestamptz, uuid) to authenticated;

-- ── 8. money after the hold lapsed ──────────────────────────────────────────────────────────────────────────────────
-- [p_amount] arrived for the lapsed deposit [p_deposit] by [p_kind] [p_ref] (a payment intent, or the invoice's match):
-- once per source, the amount it carries now; the reconciliation is open again until whoever manages the billing closes it.
create or replace function public.session_deposit_late(p_deposit uuid, p_kind text, p_ref uuid, p_amount bigint,
                                                       p_ledger uuid)
returns void language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_sources jsonb;
begin
  select coalesce(jsonb_agg(e) filter (where not (e ->> 'kind' = p_kind and e ->> 'ref' = p_ref::text)), '[]'::jsonb)
    into v_sources
    from public.session_deposits d, jsonb_array_elements(d.late_sources) e
   where d.id = p_deposit;
  if p_amount > 0 then
    v_sources := v_sources || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('kind', p_kind, 'ref', p_ref,
                   'amount_minor', p_amount, 'ledger_entry_id', p_ledger, 'at', now())));
  end if;
  update public.session_deposits d
     set late_sources = coalesce(v_sources, '[]'::jsonb),
         late_minor = (select coalesce(sum((e ->> 'amount_minor')::bigint), 0) from jsonb_array_elements(coalesce(v_sources, '[]'::jsonb)) e),
         reconcile_state = case when coalesce(jsonb_array_length(v_sources), 0) = 0 then null
                                when d.late_sources is distinct from coalesce(v_sources, '[]'::jsonb) then 'open'
                                else d.reconcile_state end,
         reconciled_by = case when d.late_sources is distinct from coalesce(v_sources, '[]'::jsonb) then null else d.reconciled_by end,
         reconciled_at = case when d.late_sources is distinct from coalesce(v_sources, '[]'::jsonb) then null else d.reconciled_at end,
         reconcile_note = case when d.late_sources is distinct from coalesce(v_sources, '[]'::jsonb) then null else d.reconcile_note end
   where d.id = p_deposit;
end;
$fn$;
revoke execute on function public.session_deposit_late(uuid, text, uuid, bigint, uuid) from public, anon, authenticated;

-- ── 9. confirmation on settlement ───────────────────────────────────────────────────────────────────────────────────
-- The deposit of [p_invoice_id] follows its match: settled -- confirmed and paying the total -- while its time is held,
-- the appointment is confirmed; after the hold lapsed, what the match holds is late money. Never refused because of it.
create or replace function public.session_deposits_follow_settlement(p_invoice_id uuid)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v_d public.session_deposits;
  v_m public.invoice_matches;
  v_total bigint;
begin
  select * into v_d from public.session_deposits d where d.invoice_id = p_invoice_id for update;
  if v_d.id is null then
    return;
  end if;
  select * into v_m from public.invoice_matches m where m.invoice_id = p_invoice_id;
  select i.total_cents into v_total from public.invoices i where i.id = p_invoice_id;
  if v_d.state = 'held' and v_m.status = 'confirmed' and v_m.paid_cents >= v_total then
    perform 1 from public.sessions s where s.id = v_d.session_id and s.state = 'held_for_payment' for update;
    if found and exists (select 1 from public.session_bookings b where b.id = v_d.booking_id and b.state = 'held') then
      update public.sessions set state = 'scheduled', hold_until = null where id = v_d.session_id;
      update public.session_bookings set state = 'booked', held_until = null where id = v_d.booking_id;
      update public.session_deposits set state = 'paid', settled_at = now() where id = v_d.id;
    end if;
  elsif v_d.state = 'lapsed' then
    perform public.session_deposit_late(v_d.id, 'match', p_invoice_id,
      case when v_m.status = 'confirmed' then coalesce(v_m.paid_cents, 0) else 0 end, null);
  end if;
end;
$fn$;
revoke execute on function public.session_deposits_follow_settlement(uuid) from public, anon, authenticated;

create or replace function public.session_deposits_on_settlement()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if tg_op in ('UPDATE', 'DELETE') then
    perform public.session_deposits_follow_settlement(old.invoice_id);
  end if;
  if tg_op in ('INSERT', 'UPDATE') and (tg_op = 'INSERT' or new.invoice_id is distinct from old.invoice_id
                                        or new.status is distinct from old.status or new.paid_cents is distinct from old.paid_cents) then
    perform public.session_deposits_follow_settlement(new.invoice_id);
  end if;
  return null;
end;
$fn$;
revoke execute on function public.session_deposits_on_settlement() from public, anon, authenticated;
create trigger session_deposits_on_settlement after insert or update or delete on public.invoice_matches
  for each row execute function public.session_deposits_on_settlement();

-- A capture whose claim was withdrawn (by the lapse, or by the person) applies nothing: for a lapsed deposit it is late
-- money, the person's unapplied credit.
create or replace function public.session_deposits_on_capture()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_i record;
  v_left bigint := new.amount_cents;
  v_share bigint;
begin
  -- the payment is shared over the invoices it claimed in the order a claim applies them (apply_payment_claim), each
  -- taking at most what it still owes: a lapsed deposit's late money is its own share, never the whole payment
  for v_i in select i.id, public.invoice_still_due_cents(i.id) as due from public.invoices i
              where i.id = any (new.claimed_invoice_ids) order by i.issued_at nulls last, i.number, i.id
  loop
    v_share := greatest(least(coalesce(v_i.due, 0), v_left), 0);
    v_left := v_left - v_share;
    if exists (select 1 from public.session_deposits d where d.invoice_id = v_i.id and d.state = 'lapsed') then
      perform public.session_deposit_late((select d.id from public.session_deposits d where d.invoice_id = v_i.id for update),
                                          'payment', new.id, v_share, new.ledger_entry_id);
    end if;
  end loop;
  return null;
end;
$fn$;
revoke execute on function public.session_deposits_on_capture() from public, anon, authenticated;
create trigger session_deposits_on_capture after update of status on public.payment_intents
  for each row when (new.status = 'captured' and old.status is distinct from 'captured'
                     and new.claim_withdrawn_at is not null and new.claimed_invoice_ids is not null)
  execute function public.session_deposits_on_capture();

-- ── 10. the hold lapses ─────────────────────────────────────────────────────────────────────────────────────────────
-- [p_deposit]'s hold ended unpaid: its open online claim withdrawn, its invoice credited in full by the server, its
-- session expired and its booking cancelled. In the payment path's order: the intents, the invoice, the deposit, the
-- session. A deposit settled meanwhile is confirmed instead.
create or replace function public.session_deposit_lapse(p_deposit uuid)
returns boolean language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_d public.session_deposits;
  v_inv public.invoices;
  v_actor public.members;
begin
  select * into v_d from public.session_deposits d where d.id = p_deposit;
  perform 1 from public.payment_intents p
   where p.workspace_id = v_d.workspace_id and v_d.invoice_id = any (p.claimed_invoice_ids) and p.status = 'created'
   order by p.id for update;
  select * into v_inv from public.invoices i where i.id = v_d.invoice_id for update;
  select * into v_d from public.session_deposits d where d.id = p_deposit for update;
  if v_d.state <> 'held' or v_d.hold_until > now() then
    return false;
  end if;
  perform public.session_deposits_follow_settlement(v_d.invoice_id);
  if (select d.state from public.session_deposits d where d.id = p_deposit) <> 'held' then
    return false;
  end if;
  update public.payment_intents p set claim_withdrawn_at = now()
   where p.workspace_id = v_d.workspace_id and v_d.invoice_id = any (p.claimed_invoice_ids) and p.status = 'created'
     and p.claim_withdrawn_at is null;
  select * into v_actor from public.members m where m.id = v_inv.issuer_member_id;
  update public.session_deposits
     set state = 'lapsed', lapsed_at = now(),
         credit_note_id = public.invoice_credit_note_whole_core(v_d.workspace_id, v_d.invoice_id, v_actor,
                            md5('session_deposit_lapse:' || v_d.id::text)::uuid)
   where id = v_d.id;
  perform 1 from public.sessions s where s.id = v_d.session_id for update;
  update public.sessions set state = 'expired', state_reason = 'hold_lapsed', hold_until = null
   where id = v_d.session_id and state = 'held_for_payment';
  update public.session_bookings
     set state = 'cancelled', held_until = null, cancelled_at = now(), cancelled_late = false
   where id = v_d.booking_id and state <> 'cancelled';
  -- money the invoice already holds (settled after the hold ended, or for a booking no longer held) is late money
  perform public.session_deposits_follow_settlement(v_d.invoice_id);
  return true;
end;
$fn$;
revoke execute on function public.session_deposit_lapse(uuid) from public, anon, authenticated;

create or replace function public.session_deposit_holds_tick()
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_id uuid;
  v_lapsed int := 0;
begin
  for v_id in select d.id from public.session_deposits d where d.state = 'held' and d.hold_until <= now() order by d.hold_until, d.id
  loop
    if public.session_deposit_lapse(v_id) then
      v_lapsed := v_lapsed + 1;
    end if;
  end loop;
  return jsonb_build_object('holds_lapsed', v_lapsed);
end;
$fn$;
revoke execute on function public.session_deposit_holds_tick() from public, anon, authenticated;
grant execute on function public.session_deposit_holds_tick() to service_role;

do $cron$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule('deskilo-session-deposit-holds')
      where exists (select 1 from cron.job where jobname = 'deskilo-session-deposit-holds');
    perform cron.schedule('deskilo-session-deposit-holds', '* * * * *', $job$select public.session_deposit_holds_tick()$job$);
  else
    raise notice 'pg_cron unavailable: an operator runs session_deposit_holds_tick() instead';
  end if;
end
$cron$;

-- ── 11. the reconciliation ──────────────────────────────────────────────────────────────────────────────────────────
-- The deposits of [p_workspace_id] whose hold lapsed and for which money arrived, the open ones first: the person, the
-- service and the appointment, the deposit and its invoice, what arrived and how, and how it was settled. For whoever
-- reads the business's finances.
create or replace function public.session_deposit_reconciliations_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if not (public.has_permission(p_workspace_id, 'viewFinances') or public.has_permission(p_workspace_id, 'manageBilling')) then
    perform public.refuse('DKN01', null, 'the deposits are read by whoever reads the finances');
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'deposit_id', d.id, 'member_id', b.member_id,
             'member_name', coalesce(nullif(btrim(p.display_name), ''), i.member_name),
             'service_name', sv.name, 'starts_at', s.starts_at,
             'invoice_id', d.invoice_id, 'number', i.number, 'credit_note_id', d.credit_note_id,
             'amount_minor', d.amount_minor, 'late_minor', d.late_minor, 'currency', d.currency,
             'sources', d.late_sources, 'state', d.reconcile_state, 'reconciled_at', d.reconciled_at,
             'note', d.reconcile_note)
           order by (d.reconcile_state = 'open') desc, d.lapsed_at desc, d.id)
      from public.session_deposits d
      join public.session_bookings b on b.id = d.booking_id
      join public.sessions s on s.id = d.session_id
      join public.services sv on sv.id = s.service_id
      join public.invoices i on i.id = d.invoice_id
      left join public.members m on m.id = b.member_id
      left join public.profiles p on p.id = m.user_id
     where d.workspace_id = p_workspace_id and d.reconcile_state is not null), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.session_deposit_reconciliations_v1(uuid) from public, anon;
grant execute on function public.session_deposit_reconciliations_v1(uuid) to authenticated;

-- [p_outcome] (refunded, kept_as_credit) for the late money of [p_deposit_id], by whoever manages the billing: said once;
-- the same outcome again answers the same.
create or replace function public.session_deposit_reconcile_v1(p_workspace_id uuid, p_deposit_id uuid, p_outcome text,
                                                               p_note text)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_d public.session_deposits;
  v_me uuid;
begin
  if not public.has_permission(p_workspace_id, 'manageBilling') then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'late money is settled by whoever manages the billing');
  end if;
  select * into v_d from public.session_deposits d where d.workspace_id = p_workspace_id and d.id = p_deposit_id for update;
  if v_d.id is null or v_d.reconcile_state is null or p_outcome not in ('refunded', 'kept_as_credit')
     or char_length(btrim(coalesce(p_note, ''))) > 200 then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'no late money of this deposit to settle that way');
  end if;
  if v_d.reconcile_state = 'open' then
    select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
    update public.session_deposits
       set reconcile_state = p_outcome, reconciled_by = v_me, reconciled_at = now(), reconcile_note = nullif(btrim(p_note), '')
     where id = v_d.id
    returning * into v_d;
  end if;
  return jsonb_build_object('deposit_id', v_d.id, 'state', v_d.reconcile_state, 'late_minor', v_d.late_minor);
end;
$fn$;
revoke execute on function public.session_deposit_reconcile_v1(uuid, uuid, text, text) from public, anon;
grant execute on function public.session_deposit_reconcile_v1(uuid, uuid, text, text) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1183);
