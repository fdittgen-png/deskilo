-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (an invoice names one missing fact more, seller_regime_unconfirmed; an app of the last release shows the key as it
--  is, and its legal identity page already gives the answer. seller_tax_number is a key it knows.)
--
-- Before its first invoice a business says how it stands towards VAT.
--
-- A new business is "outside the scope of VAT" because that is the column's default, not because somebody said so. Its
-- first invoice would freeze that text. The essentials of an invoice now name the open question until the regime is
-- confirmed on a legal identity form. A business that already issued an invoice is never stopped by it.
--
-- A French business exempt from VAT that has no VAT number states its registration number, as Germany and Spain already
-- ask of theirs: an invoice without either names nobody. Only an exempt seller is asked for it: one that charges VAT is
-- asked for its VAT number, one fact and not two.

-- ── 1. France asks an exempt seller for a number ─────────────────────────
-- The seed below inserts with "on conflict do nothing", so the row that is stored already is changed by name, one row.
do $fr$
declare
  v_rows int;
begin
  update public.tax_reference
     set value = jsonb_set(value, '{requires_tax_number}', 'true'::jsonb),
         source = 'invoice_essentials_missing (0409, 0410, 0419, 0422, 0426) and einvoice_mandates.dart (#2358): the gate as it stood; the VAT currency is art. 230 of Directive 2006/112/EC (#2356), typed in code, not re-verified; the tax number: a French business states its registration number (SIREN) on every invoice, art. R123-237 of the Code de commerce, and a small business exempt under art. 293 B of the CGI often has no VAT number that would name it'
   where domain = 'issuing_gate' and key = 'gate' and country = 'FR' and valid_from = date '1900-01-01'
     and value->>'requires_tax_number' = 'false';
  get diagnostics v_rows = row_count;
  if v_rows > 1 then raise exception '% issuing gates of France', v_rows using errcode = 'P0001'; end if;
end;
$fr$;

-- BEGIN GENERATED SEED (dart run tool/build_tax_reference_seed.dart)
insert into public.tax_reference
  (domain, country, key, valid_from, value, source, confirmed)
values
('issuing_gate', 'FR', 'gate', '1900-01-01', '{"supported":true,"requires_tax_number":true,"national_channel_required":false}'::jsonb, 'invoice_essentials_missing (0409, 0410, 0419, 0422, 0426) and einvoice_mandates.dart (#2358): the gate as it stood; the VAT currency is art. 230 of Directive 2006/112/EC (#2356), typed in code, not re-verified; the tax number: a French business states its registration number (SIREN) on every invoice, art. R123-237 of the Code de commerce, and a small business exempt under art. 293 B of the CGI often has no VAT number that would name it', false)
on conflict (domain, country, key, valid_from) do nothing;
-- END GENERATED SEED

-- ── 2. what an invoice still needs ───────────────────────────────────────

-- restates 1217: 8 of 235 lines change
CREATE OR REPLACE FUNCTION public.invoice_essentials_missing(p_workspace_id uuid, p_member_id uuid, p_parties jsonb, p_vat_totals jsonb)
 RETURNS text[]
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_missing text[] := '{}';
  v_seller jsonb := coalesce(p_parties -> 'seller', '{}'::jsonb);
  v_buyer jsonb := coalesce(p_parties -> 'buyer', '{}'::jsonb);
  v_regime text := coalesce(p_parties -> 'seller' ->> 'vat_regime', 'not_subject');
  v_capacity text;
  v_exempt_line boolean;
  v_reverse boolean;
  v_country text;
  v_cc text;
  v_buyer_cc text;
  v_national text;
  v_gate jsonb;
  v_own_exemption boolean;
  v_rate uuid;
  v_simplified boolean;
begin
  if btrim(coalesce(v_seller ->> 'street', '')) = ''
     and btrim(coalesce(v_seller ->> 'city', '')) = '' then
    v_missing := array_append(v_missing, 'seller_address'::text);
  end if;
  -- #5113: a site that is a house, or a seller that changed while this invoice was made
  v_missing := v_missing || public.invoice_issuer_refusals(p_workspace_id, p_parties);
  v_country := public.invoice_issuer_country(p_workspace_id,
                 public.invoice_legal_snapshot(p_workspace_id, p_member_id, p_parties));
  v_cc := public.eu_country_code(v_country);
  v_gate := public.issuing_gate_on(v_cc, public.workspace_today(p_workspace_id));
  -- #2362: a seller whose country's gate says `sales_tax` has a list of its
  -- own: no VAT regime, VAT id, EN 16931 gate or reverse charge applies.
  if coalesce(v_gate ->> 'tax_system', 'vat') = 'sales_tax' then
    if not coalesce((v_gate ->> 'supported')::boolean, false)
       or not public.feature_effective(p_workspace_id, 'salesTax') then
      v_missing := array_append(v_missing, 'seller_country_unsupported'::text);
    end if;
    v_national := nullif(v_gate ->> 'currency', '');
    if v_national is not null
       and exists (select 1 from jsonb_array_elements(coalesce(p_vat_totals, '[]'::jsonb)) t
                    where coalesce((t ->> 'vat_cents')::bigint, 0) <> 0)
       and upper(coalesce((select w.currency_code from public.workspaces w
                            where w.id = p_workspace_id), '')) <> v_national then
      v_missing := array_append(v_missing, 'vat_national_currency'::text);
    end if;
    if btrim(coalesce(v_buyer ->> 'name', '')) = ''
       and btrim(coalesce(v_buyer ->> 'company', '')) = '' then
      v_missing := array_append(v_missing, 'buyer_name'::text);
    end if;
    -- #4105 -- the region the seller's country requires on the invoice
    v_missing := v_missing || public.invoice_region_missing(v_seller, v_buyer, v_country);
    return v_missing;
  end if;
  -- The first invoice is the last moment to ask how the business stands towards VAT: every document keeps the answer.
  -- A business that has issued before is not stopped; a seller under a sales tax has no such question and left above.
  if exists (select 1 from public.workspaces w
              where w.id = p_workspace_id and w.vat_regime_confirmed_at is null)
     and not exists (select 1 from public.invoices i where i.workspace_id = p_workspace_id) then
    v_missing := array_append(v_missing, 'seller_regime_unconfirmed'::text);
  end if;
  -- #2359/#2363 — up to the `simplified_invoice` threshold of the seller's
  -- country (VAT Notice 700 §16.4, RD 1619/2012 art. 4), VAT included, a less
  -- detailed invoice is enough, and it names no customer.
  v_simplified := coalesce((select sum((t ->> 'gross_cents')::bigint)
                    from jsonb_array_elements(coalesce(p_vat_totals, '[]'::jsonb)) t), 0)
        <= coalesce(public.tax_threshold_cents(v_cc, 'simplified_invoice'), -1);
  -- #2359 — HMRC's number: GB or XI, then nine or twelve digits (or the
  -- GD/HA government and health codes). The Dart twin is `looksLikeEuVatId`.
  if v_cc = 'GB' and v_regime = 'vat_registered'
     and btrim(coalesce(v_seller ->> 'vat_id', '')) <> ''
     and upper(regexp_replace(v_seller ->> 'vat_id', '[\s.\-]', '', 'g'))
         !~ '^(GB|XI)(\d{9}|\d{12}|GD\d{3}|HA\d{3})$' then
    v_missing := array_append(v_missing, 'seller_vat_id_format'::text);
  end if;
  -- #2360 — the Swiss UID: CHE-123.456.789 and the MWST suffix (TVA, IVA)
  -- art. 26 Abs. 2 lit. a MWSTG, with the modulus-11 check digit.
  if v_cc = 'CH' and v_regime = 'vat_registered'
     and btrim(coalesce(v_seller ->> 'vat_id', '')) <> ''
     and not public.swiss_uid_valid(v_seller ->> 'vat_id', true) then
    v_missing := array_append(v_missing, 'seller_uid_format'::text);
  end if;
  -- #2361 — Canada: the business number with its RT account (ETA s. 169(4),
  -- Input Tax Credit Information Regulations: 123456789 RT0001) and, when the
  -- QST is charged, Revenu Québec's number beside it (1234567890 TQ0001, kept
  -- in the legal identification). Dart twins: `isValidCanadianBn`,
  -- `isValidQstNumber`.
  if v_cc = 'CA' and v_regime = 'vat_registered' then
    if btrim(coalesce(v_seller ->> 'vat_id', '')) <> ''
       and upper(regexp_replace(v_seller ->> 'vat_id', '[\s.\-]', '', 'g'))
           !~ '^\d{9}RT\d{4}$' then
      v_missing := array_append(v_missing, 'seller_bn_format'::text);
    end if;
    if exists (select 1
                 from jsonb_array_elements(coalesce(p_vat_totals, '[]'::jsonb)) t,
                      jsonb_array_elements(coalesce(t -> 'components', '[]'::jsonb)) c
                where c ->> 'scheme' = 'QST')
       and upper(regexp_replace(coalesce(v_seller ->> 'legal_id', ''), '[\s.\-]', '', 'g'))
           !~ '^\d{10}TQ\d{4}$' then
      v_missing := array_append(v_missing, 'seller_qst_number'::text);
    end if;
  end if;
  -- A VAT-registered seller states its VAT number; so does an Italian
  -- forfettario (exempt), whose partita IVA is its only identifier.
  if (v_regime = 'vat_registered' or (v_cc = 'IT' and v_regime = 'exempt'))
     and btrim(coalesce(v_seller ->> 'vat_id', '')) = '' then
    v_missing := array_append(v_missing, 'seller_vat_id'::text);
  end if;
  -- #2356 — § 14 Abs. 4 Nr. 2 UStG / the Spanish NIF.
  if coalesce((v_gate ->> 'requires_tax_number')::boolean, false) and v_regime = 'exempt'
     and btrim(coalesce(v_seller ->> 'vat_id', '')) = ''
     and btrim(coalesce(v_seller ->> 'legal_id', '')) = '' then
    v_missing := array_append(v_missing, 'seller_tax_number'::text);
  end if;

  -- #2356 — the seller's own small-business exemption, not a buyer's.
  v_own_exemption := v_regime = 'exempt'
    and coalesce(v_buyer ->> 'vat_treatment', 'auto') in ('auto', 'domestic');
  -- #2440 — an E total that carries its own rate's reason (frozen by
  -- create_invoice) needs no seller-level text and is not unreviewed.
  select coalesce(bool_or(t ->> 'category' = 'G'
                          or (t ->> 'category' = 'E'
                              and btrim(coalesce(t ->> 'exemption_reason', '')) = '')), false),
         coalesce(bool_or(t ->> 'category' = 'AE'), false)
    into v_exempt_line, v_reverse
    from jsonb_array_elements(coalesce(p_vat_totals, '[]'::jsonb)) t;
  if v_exempt_line and not v_own_exemption
     and btrim(coalesce(
           case when v_buyer ->> 'vat_treatment' in ('exempt', 'export')
                then v_buyer ->> 'tax_exemption_reason'
                else v_seller ->> 'tax_exemption_reason' end, '')) = '' then
    v_missing := array_append(v_missing, 'exemption_reason'::text);
  end if;
  if v_reverse and btrim(coalesce(v_buyer ->> 'vat_id', '')) = '' then
    v_missing := array_append(v_missing, 'buyer_vat_id'::text);
  end if;

  -- #2356 — every member state of the Union; outside it, not here. #2359:
  -- but the United Kingdom, whose rules are in this function (VRN shape,
  -- sterling, the simplified invoice, the option to tax in 0418). #2360:
  -- and Switzerland (UID with its MWST suffix, 0420; the letting, 0421;
  -- the return in francs). #2361: and Canada (GST/HST/QST as components, 0423;
  -- the business number and the QST number, 0424; the return, 0425).
  -- #2358: nor where the law routes every invoice through a national channel the
  -- app does not speak yet — Italy (SdI), Spain (Verifactu), Poland (KSeF)
  -- and Romania (e-Factura). Dart twin: `nationalChannelRequired`.
  if not coalesce((v_gate ->> 'supported')::boolean, false)
     or (coalesce((v_gate ->> 'national_channel_required')::boolean, false)
         and not public.national_channel_issuing_open(p_workspace_id, v_cc, v_seller ->> 'vat_id', v_seller ->> 'legal_id')) then
    v_missing := array_append(v_missing, 'seller_country_unsupported'::text);
  end if;
  -- #2363 — a site where the State's VAT does not apply (the Canary Islands'
  -- IGIC, Ceuta and Melilla's IPSI): its postal-code prefixes are the gate's.
  if exists (select 1
               from jsonb_array_elements_text(coalesce(v_gate -> 'outside_vat_postal_codes', '[]'::jsonb)) p
              where upper(btrim(coalesce(v_seller ->> 'postal_code', ''))) like p || '%') then
    v_missing := array_append(v_missing, 'territory_outside_vat'::text);
  end if;
  -- #2356 — art. 230: the VAT in the national currency; #2359: in sterling
  -- (VAT Notice 700 §16: the total VAT payable in pounds); #2360: in francs
  -- (the return of the MWST is in francs and the app converts nothing);
  -- #2361: in Canadian dollars (the GST/HST and QST returns are in dollars).
  v_national := nullif(v_gate ->> 'currency', '');
  if v_national is not null
     and exists (select 1 from jsonb_array_elements(coalesce(p_vat_totals, '[]'::jsonb)) t
                  where coalesce((t ->> 'vat_cents')::int, 0) <> 0)
     and upper(coalesce((select w.currency_code from public.workspaces w
                          where w.id = p_workspace_id), '')) <> v_national then
    v_missing := array_append(v_missing, 'vat_national_currency'::text);
  end if;
  if v_regime = 'vat_registered' then
    v_rate := public.workspace_default_vat_rate_id(p_workspace_id);
    -- 0393: in force TODAY, inside its validity interval — an expired or
    -- not-yet-valid default no longer answers with its own percent.
    if v_rate is null or public.vat_rate_in_force(v_rate, public.workspace_today(p_workspace_id)) is null then
      v_missing := array_append(v_missing, 'vat_rate_unresolved'::text);
    end if;
    -- 0393: a charge billed at 0 % with no buyer treatment explaining it
    -- (export, exemption, reverse charge) and no 0 % rate of the seller's
    -- (0407) is a rate that was missing when the line was priced.
    if exists (select 1 from jsonb_array_elements(coalesce(p_vat_totals, '[]'::jsonb)) t
                where t ->> 'category' = 'O'
                  and coalesce((t ->> 'gross_cents')::int, 0) > 0) then
      v_missing := array_append(v_missing, 'vat_line_zero_unexplained'::text);
    end if;
  elsif exists (select 1 from jsonb_array_elements(coalesce(p_vat_totals, '[]'::jsonb)) t
                 where coalesce((t ->> 'percent')::numeric, 0) > 0) then
    -- 0393: a seller that does not charge VAT never issues a line with VAT
    -- on it (a rate left on an accessory or on the subscription tariff).
    v_missing := array_append(v_missing, 'vat_charged_not_registered'::text);
  end if;

  if btrim(coalesce(v_buyer ->> 'name', '')) = ''
     and btrim(coalesce(v_buyer ->> 'company', '')) = ''
     and not v_simplified then
    v_missing := array_append(v_missing, 'buyer_name'::text);
  end if;
  v_capacity := public.invoice_legal_snapshot(p_workspace_id, p_member_id, p_parties)
                  ->> 'buyer_capacity';
  if v_capacity = 'business' and not v_simplified
     and btrim(coalesce(v_buyer ->> 'street', '')) = ''
     and btrim(coalesce(v_buyer ->> 'city', '')) = '' then
    v_missing := array_append(v_missing, 'buyer_address'::text);
  end if;
  -- #2356 — the customer's own identifier, where the seller's law asks.
  v_buyer_cc := public.eu_country_code(coalesce(nullif(v_buyer ->> 'country', ''), v_country));
  if btrim(coalesce(v_buyer ->> 'vat_id', '')) = ''
     and btrim(coalesce(v_buyer ->> 'legal_id', '')) = ''
     and (   (v_cc = 'ES' and v_regime <> 'not_subject' and v_capacity = 'business')
          or (v_cc = 'IT' and v_regime <> 'not_subject' and v_buyer_cc = 'IT')
          or (v_cc = 'FR' and v_regime <> 'not_subject' and v_capacity = 'business'
              and v_buyer_cc = 'FR')) then
    v_missing := array_append(v_missing, 'buyer_tax_id'::text);
  end if;
  -- #4105 -- the region the seller's country requires on the invoice
  v_missing := v_missing || public.invoice_region_missing(v_seller, v_buyer, v_country);
  -- #1917/#2354: reverse charge, export and a free-text exemption are not
  -- reviewed classifications; those documents stay with the external
  -- accountant and no client override qualifies them. A buyer abroad is
  -- no longer one of them: since 0403 each line's place of supply decides
  -- (a desk carries the seller's VAT wherever its customer lives). #2356:
  -- nor is the seller's own small-business exemption.
  if exists (select 1 from jsonb_array_elements(coalesce(p_vat_totals, '[]'::jsonb)) t
              where t ->> 'category' in ('AE', 'G')
                 or (t ->> 'category' = 'E' and not v_own_exemption
                     and btrim(coalesce(t ->> 'exemption_reason', '')) = ''))
     or v_buyer ->> 'vat_treatment' in ('reverse_charge', 'export', 'exempt') then
    v_missing := array_append(v_missing, 'vat_treatment_unreviewed'::text);
  end if;
  return v_missing;
end;

$function$;

revoke execute on function public.invoice_essentials_missing(uuid, uuid, jsonb, jsonb) from public, anon;

select public.set_deskilo_schema_version(1297);
