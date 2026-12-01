-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- #4162 (leaf 5, AC7) -- a released app that reads a line's quantity as an integer (v1.0.3:
-- lib/features/money/domain/invoice.dart:223 `(line['quantity'] as num?)?.toInt() ?? 1`, printed as
-- `'qty': '${line.quantity}'` by v1.0.3:lib/features/money/domain/report_data.dart:275) reads a measured line's
-- legacy members, `quantity` 1 and `label` (0996), and showed 1.5 h as 1. From now on a newly issued line that an
-- integer reader cannot state truly (every line but exactly one piece, since 0996 writes legacy quantity 1) carries its measure
-- in its legacy label, in the language and format locale its document is frozen in (0753): "Consulting · 1,5 h ×
-- 80,00 EUR". Its plain description moves to `commercial.description`, which today's reader prints. Exactly one
-- piece keeps its legacy label; the legacy quantity stays 1 everywhere; issued rows are never rewritten.
--   1. format_locale_decimal_separator: the one place the database knows a decimal separator. The frozen pair
--      (document language _ seller country) is read as the app reads it (defaultFormatLocale, app_format.dart):
--      the exact pairing it ships, Spanish in the Americas as es_MX, else the language's home pairing; an unknown
--      locale reads '.'. No grouping separator, ever. format_locale_decimal_separator_test compares every row with
--      intl, for every format locale the app ships.
--   2. invoice_issue_format_locale: the format locale invoice_legal_language_freeze will freeze on a row, from the
--      same inputs, so a label can be written (and signed) before the row exists.
--   3. invoice_line_description: an issued line's plain description, the one home of that rule;
--      invoice_legacy_line_labels: the labels.
--   4. standalone_invoice_issue_core and issue_invoice_credit_note_v1 restated from the live definitions: each
--      writes the labels just before it signs its lines (7 of 256 and 3 of 203 lines change; the core now signs its issue instant through v_issued, as 1043 does).
--   5. the server's readers of an issued line's description read it through invoice_line_description:
--      service_fulfilment_line_scope (an engagement's scope) and kpi_sales_quality (sales grouped by line).

create or replace function public.format_locale_decimal_separator(p_locale text)
returns text language sql immutable set search_path = public as $fn$
  with r(n, locale, sep) as (values
    -- BEGIN FORMAT LOCALE DECIMAL SEPARATORS
    (1, 'de_DE', ','),
    (2, 'de_AT', ','),
    (3, 'de_CH', '.'),
    (4, 'en_GB', '.'),
    (5, 'en_US', '.'),
    (6, 'en_CA', '.'),
    (7, 'en_IE', '.'),
    (8, 'en_AU', '.'),
    (9, 'es_ES', ','),
    (10, 'es_MX', '.'),
    (11, 'fr_FR', ','),
    (12, 'fr_BE', ','),
    (13, 'fr_CA', ','),
    (14, 'fr_CH', ','),
    (15, 'it_IT', ','),
    (16, 'it_CH', '.'),
    (17, 'nl_NL', ','),
    (18, 'nl_BE', ','),
    (19, 'pt_PT', ','),
    (20, 'pl_PL', ','),
    (21, 'sv_SE', ','),
    (22, 'da_DK', ','),
    (23, 'nb_NO', ','),
    (24, 'fi_FI', ','),
    (25, 'cs_CZ', ','),
    (26, 'hu_HU', ','),
    (27, 'ro_RO', ','),
    (28, 'el_GR', ','),
    (29, 'ja_JP', '.')
    -- END FORMAT LOCALE DECIMAL SEPARATORS
  ), p as (
    select split_part(coalesce(p_locale, ''), '_', 1) as lang, upper(split_part(coalesce(p_locale, ''), '_', 2)) as region
  )
  select coalesce(
    (select r.sep from r, p where r.locale = p.lang || '_' || p.region),
    (select r.sep from r, p where r.locale = 'es_MX' and p.lang = 'es' and p.region in (
      -- BEGIN AMERICAS REGIONS
      'US', 'CA', 'MX', 'AR', 'CL', 'CO', 'PE', 'VE', 'EC', 'UY', 'PY', 'BO', 'CR', 'PA', 'DO', 'GT', 'HN', 'NI', 'SV', 'PR', 'CU'
      -- END AMERICAS REGIONS
    )),
    (select r.sep from r, p where p.lang <> '' and r.locale like p.lang || '\_%' order by r.n limit 1),
    '.')
$fn$;
revoke execute on function public.format_locale_decimal_separator(text) from public, anon, authenticated;

create or replace function public.invoice_issue_format_locale(
  p_workspace_id uuid, p_member_id uuid, p_parties jsonb, p_at timestamptz
) returns text
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_country text;
  v_subdivision text;
  v_day date;
begin
  -- what invoice_legal_language_freeze reads (0753), over the legal snapshot invoice_legal_freeze writes before it
  select upper(coalesce(nullif(public.invoice_legal_snapshot(p_workspace_id, p_member_id, p_parties) ->> 'seller_country', ''),
                        w.country_code)),
         coalesce(nullif(p_parties #>> '{seller,subdivision}', ''), w.invoice_legal ->> 'subdivision', ''),
         (coalesce(p_at, now()) at time zone w.timezone)::date
    into v_country, v_subdivision, v_day
    from public.workspaces w where w.id = p_workspace_id;
  return public.invoice_document_language(p_workspace_id, p_member_id, v_country, v_subdivision, v_day)
    || '_' || v_country;
end;
$fn$;
revoke execute on function public.invoice_issue_format_locale(uuid, uuid, jsonb, timestamptz) from public, anon, authenticated;

create or replace function public.invoice_line_description(p_line jsonb)
returns text language sql immutable set search_path = public as $fn$
  -- the plain description of an issued line: commercial.description since 1050, else its label as it always was
  select coalesce(nullif(p_line #>> '{commercial,description}', ''), p_line ->> 'label', '')
$fn$;
revoke execute on function public.invoice_line_description(jsonb) from public, anon, authenticated;

create or replace function public.invoice_legacy_line_labels(p_lines jsonb, p_format_locale text)
returns jsonb language plpgsql stable set search_path = public as $fn$
declare
  v_out jsonb := '[]'::jsonb;
  v_line jsonb;
  v_c jsonb;
  v_sep text := public.format_locale_decimal_separator(p_format_locale);
  v_desc text;
  v_qty text;
  v_unit text;
  v_cur text;
  v_price numeric;
  v_base numeric;
  v_exp integer;
begin
  for v_line in select l from jsonb_array_elements(coalesce(p_lines, '[]'::jsonb)) l loop
    v_c := v_line -> 'commercial';
    if jsonb_typeof(v_c) = 'object' and v_c ->> 'version' = '1' then
      v_qty := v_c ->> 'quantity';
      -- an integer reader reads quantity 1 on every line: only exactly one piece is stated truly by it
      if v_qty::numeric <> 1 or coalesce(v_c #>> '{unit,code}', '') <> 'piece' then
        -- a credit line copies its invoice line: its description, never the invoice line's measure
        v_desc := public.invoice_line_description(v_line);
        v_unit := coalesce(v_c #>> '{unit,label}', '');
        v_cur := v_c #>> '{unit_price,currency}';
        v_exp := public.currency_minor_digits(v_cur);
        v_price := (v_c #>> '{unit_price,amount}')::numeric;
        if scale(v_price) < v_exp then v_price := round(v_price, v_exp); end if;
        v_base := coalesce(nullif(v_c #>> '{unit_price,base_quantity}', ''), '1')::numeric;
        v_line := v_line || jsonb_build_object(
          'label', v_desc || ' · ' || replace(v_qty, '.', v_sep) || ' ' || v_unit
            || ' × ' || replace(v_price::text, '.', v_sep) || ' ' || v_cur
            || case when v_base <> 1 then ' / ' || replace(trim_scale(v_base)::text, '.', v_sep) || ' ' || v_unit
                    else '' end,
          'commercial', v_c || jsonb_build_object('description', v_desc));
      end if;
    end if;
    v_out := v_out || jsonb_build_array(v_line);
  end loop;
  return v_out;
end;
$fn$;
revoke execute on function public.invoice_legacy_line_labels(jsonb, text) from public, anon, authenticated;

-- restates 0820: 7 of 256 lines change (the live body, patched since by anchor)
CREATE OR REPLACE FUNCTION public.standalone_invoice_issue_core(p_workspace_id uuid, p_actor members, p_draft standalone_invoice_drafts)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- the issue instant, signed as its date (verify_invoice_signature reads issued_at::date), as 1043 does
  v_issued timestamptz := now();
  v_ws public.workspaces;
  v_subject public.members;
  v_site public.sites;
  v_buyer jsonb;
  v_tp date;
  v_zero text;
  v_regime text;
  v_treatment text;
  v_treatment_reason text;
  v_capacity text;
  v_seller_country text;
  v_buyer_country text;
  v_gate jsonb;
  v_default_rate uuid;
  v_rate uuid;
  v_pct numeric;
  v_cat text;
  v_supply text;
  v_in jsonb;
  v_out jsonb;
  v_lines jsonb := '[]'::jsonb;
  v_missing text[] := '{}';
  v_idx integer := 0;
  v_total bigint := 0;
  v_vat_totals jsonb;
  v_parties jsonb;
  v_essentials text[];
  v_issuer_name text;
  v_number text;
  v_id uuid;
  v_signature text;
  v_capacity_unknown boolean;
  v_reverse_charge boolean;
  v_goods jsonb;
begin
  if p_draft.status <> 'draft' then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'draft_closed';
  end if;
  if not public.invoice_issuing_enabled(p_workspace_id, 'full') then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'invoice_feature_disabled';
  end if;
  v_subject := public.standalone_invoice_subject(p_workspace_id, p_draft.subject_member_id);
  select * into v_ws from public.workspaces where id = p_workspace_id;
  v_regime := coalesce(v_ws.vat_regime, 'not_subject');

  if p_draft.service_date is null then v_missing := v_missing || 'service_date'::text; end if;
  if p_draft.due_on is null then v_missing := v_missing || 'due_on'::text;
  elsif p_draft.due_on < public.workspace_today(p_workspace_id) then v_missing := v_missing || 'due_on_before_issue'::text;
  elsif p_draft.due_on > public.workspace_today(p_workspace_id) + 365 then v_missing := v_missing || 'due_on_too_far'::text; end if;
  if jsonb_array_length(p_draft.lines) = 0 then v_missing := v_missing || 'lines'::text; end if;
  if jsonb_array_length(p_draft.lines) > 100 then v_missing := v_missing || 'lines_too_many'::text; end if;
  if v_ws.currency_code is null or v_ws.currency_code !~ '^[A-Z]{3}$' then
    v_missing := v_missing || 'currency'::text;
  end if;
  -- a seller that adds sales tax to net amounts is not supported by this producer
  v_seller_country := coalesce(v_ws.country_code, '');
  v_gate := public.issuing_gate_of(v_seller_country);
  if coalesce(v_gate ->> 'tax_system', 'vat') = 'sales_tax'
     and coalesce((v_gate ->> 'supported')::boolean, false)
     and public.feature_effective(p_workspace_id, 'salesTax') then
    v_missing := v_missing || 'sales_tax_unsupported'::text;
  end if;
  if cardinality(v_missing) > 0 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = array_to_string(v_missing, ',');
  end if;

  v_tp := least(p_draft.service_date, public.workspace_today(p_workspace_id));
  v_zero := public.vat_zero_category(p_workspace_id, v_regime, v_tp);
  v_buyer := public.standalone_invoice_buyer(p_workspace_id, v_subject.id);
  v_treatment := coalesce(v_buyer ->> 'vat_treatment', 'auto');
  v_treatment_reason := coalesce(v_buyer ->> 'tax_exemption_reason', '');
  v_buyer_country := coalesce(nullif(v_buyer ->> 'country', ''), v_ws.country_code);
  v_site := public.document_site_for_member(v_subject.id);
  v_seller_country := case when v_site.id is not null and not v_site.is_default
                                and coalesce(v_site.country_code, '') <> ''
                           then v_site.country_code
                           else coalesce(v_ws.country_code, '') end;
  v_capacity := coalesce(public.invoice_legal_snapshot(
                  p_workspace_id, v_subject.id, '{}'::jsonb) ->> 'buyer_capacity', 'unknown');
  select r.id into v_default_rate from public.vat_rates r
   where r.workspace_id = p_workspace_id and r.is_default and r.active
   order by r.valid_from desc limit 1;

  for v_in in select e from jsonb_array_elements(p_draft.lines) e loop
    v_idx := v_idx + 1;
    v_supply := coalesce(v_in ->> 'supply', '');
    v_pct := 0;
    -- #4433: a goods line names a stock item of this business; it leaves stock when the invoice is issued
    if v_supply = 'goods' then
      v_goods := public.standalone_invoice_goods_input(p_workspace_id, v_in, v_idx, v_seller_country,
                                                       v_buyer_country, v_treatment);
      if jsonb_array_length(v_goods -> 'missing') > 0 then
        v_missing := v_missing || array(select jsonb_array_elements_text(v_goods -> 'missing'));
        continue;
      end if;
      v_in := v_goods -> 'input';
    end if;
    if v_regime <> 'not_subject' then
      begin
        v_rate := coalesce((v_in ->> 'vat_rate_id')::uuid, v_default_rate);
      exception when others then v_rate := null; end;
      if v_rate is null or not exists (select 1 from public.vat_rates r
                                        where r.id = v_rate and r.workspace_id = p_workspace_id) then
        v_missing := v_missing || ('line_' || v_idx || '_vat_rate');
        continue;
      end if;
      v_pct := public.vat_rate_percent_at(v_rate, v_tp);
      if v_pct is null then
        v_missing := v_missing || ('line_' || v_idx || '_vat_rate');
        continue;
      end if;
    end if;
    v_cat := case when v_supply in ('general', 'property', 'goods') then
                public.supply_vat_category_for(
                  p_workspace_id, v_tp, v_treatment,
                  case when v_supply = 'goods' then 'general' else v_supply end, v_regime, v_seller_country,
                  v_buyer_country, v_capacity,
                  coalesce((v_ws.invoice_legal ->> 'reverse_charge')::boolean, true))
              else '' end;
    if v_cat <> '' then v_pct := 0; end if;
    v_out := public.standalone_invoice_line_v1(
      case when v_supply = 'goods' then v_in || jsonb_build_object('supply', 'general') else v_in end, v_idx, v_ws.currency_code, v_pct,
      case when v_cat <> '' then v_cat when v_pct > 0 then 'S' else v_zero end, v_tp);
    if jsonb_array_length(v_out -> 'missing') > 0 then
      v_missing := v_missing || array(select jsonb_array_elements_text(v_out -> 'missing'));
    else
      if v_supply = 'goods' then
        v_out := jsonb_set(v_out, '{line}', public.standalone_invoice_goods_mark(v_out -> 'line', v_in));
      end if;
      v_lines := v_lines || jsonb_build_array(v_out -> 'line');
      v_total := v_total + (v_out #>> '{line,amount_cents}')::bigint;
    end if;
  end loop;
  if v_total > 2000000000 then v_missing := v_missing || 'total_amount'::text; end if;
  if v_total <= 0 and cardinality(v_missing) = 0 then v_missing := v_missing || 'total_not_positive'::text; end if;
  if cardinality(v_missing) > 0 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = array_to_string(v_missing, ',');
  end if;

  v_reverse_charge := exists (select 1 from jsonb_array_elements(v_lines) l where l ->> 'vat_category' = 'AE');
  v_capacity_unknown :=
        v_capacity not in ('business', 'consumer')
    and v_treatment not in ('domestic', 'reverse_charge', 'export', 'exempt')
    and v_regime = 'vat_registered'
    and public.eu_country_code(v_buyer_country) <> public.eu_country_code(v_seller_country)
    and exists (select 1 from jsonb_array_elements(v_lines) l where l ->> 'supply' = 'general');

  -- the breakdown is the sum of the frozen line amounts, per rate and category
  select coalesce(jsonb_agg(jsonb_build_object(
           'percent', g.pct, 'category', g.cat,
           'gross_cents', g.gross, 'net_cents', g.net, 'vat_cents', g.gross - g.net)
         || public.vat_components_entry(v_seller_country, g.pct, g.net, g.gross - g.net)
         || case when g.cat = 'E' and g.pct = 0 and v_regime = 'vat_registered'
                      and v_treatment in ('auto', 'domestic')
                      and public.vat_zero_exemption_reason(p_workspace_id, v_tp) <> ''
                 then jsonb_build_object('exemption_reason',
                        public.vat_zero_exemption_reason(p_workspace_id, v_tp))
                 else '{}'::jsonb end
         order by g.pct desc, g.cat), '[]'::jsonb)
    into v_vat_totals
    from (
      select (l ->> 'vat_percent')::numeric as pct, l ->> 'vat_category' as cat,
             sum((l #>> '{commercial,amounts,gross_minor}')::bigint)::int as gross,
             sum((l #>> '{commercial,amounts,net_minor}')::bigint)::int as net
        from jsonb_array_elements(v_lines) l group by 1, 2) g;

  v_parties := jsonb_build_object(
    'seller', jsonb_build_object(
      'name', v_ws.name,
      'site', coalesce(v_site.name, ''),
      'site_id', v_site.id,
      'site_default', coalesce(v_site.is_default, true),
      'street', case when v_site.id is not null and not v_site.is_default and (v_site.street <> '' or v_site.city <> '') then v_site.street
                       else coalesce(nullif(v_ws.street, ''), coalesce(v_ws.address, '')) end,
      'city', case when v_site.id is not null and not v_site.is_default and (v_site.street <> '' or v_site.city <> '') then v_site.city else coalesce(v_ws.city, '') end,
      'postal_code', case when v_site.id is not null and not v_site.is_default and (v_site.street <> '' or v_site.city <> '') then v_site.postal_code else coalesce(v_ws.postal_code, '') end,
      'country', case when v_site.id is not null and not v_site.is_default and v_site.country_code <> '' then v_site.country_code else v_ws.country_code end,
      'vat_id', case when v_site.id is not null and not v_site.is_default and v_site.vat_id <> '' then v_site.vat_id else coalesce(v_ws.vat_id, '') end,
      'legal_id', case when v_site.id is not null and not v_site.is_default and v_site.legal_id <> '' then v_site.legal_id else coalesce(v_ws.legal_id, '') end,
      'vat_regime', v_regime,
      'tax_exemption_reason',
        case when v_site.id is not null and not v_site.is_default and v_site.tax_exemption_reason <> '' then v_site.tax_exemption_reason
             else coalesce(v_ws.tax_exemption_reason, '') end)
      || public.workspace_einvoice_address(p_workspace_id),
    'buyer', (v_buyer || jsonb_build_object(
      'reference', left(btrim(coalesce(p_draft.buyer_reference, '')), 120),
      'order', left(btrim(coalesce(p_draft.purchase_order, '')), 120)))
      || public.member_einvoice_address(v_subject.id));

  v_essentials := public.invoice_essentials_missing(p_workspace_id, v_subject.id, v_parties, v_vat_totals);
  if v_capacity_unknown then v_essentials := array_append(v_essentials, 'buyer_capacity_unknown'::text); end if;
  if public.feature_effective(p_workspace_id, 'viesVerification')
     and v_treatment not in ('domestic', 'reverse_charge', 'export', 'exempt')
     and v_reverse_charge
     and not exists (select 1 from jsonb_array_elements(v_lines) l where l ->> 'vat_category' in ('G', 'E')) then
    v_essentials := array_remove(v_essentials, 'vat_treatment_unreviewed'::text);
    if not public.member_vies_verified(v_subject.id, coalesce(v_buyer ->> 'vat_id', '')) then
      v_essentials := array_append(v_essentials, 'vies_unverified'::text);
    end if;
  end if;
  -- the workspace's policy may send this amount for approval: not bypassed here
  if public.validation_requires(p_workspace_id, 'invoice_issue', v_total::int) then
    v_essentials := array_append(v_essentials, 'approval_required'::text);
  end if;
  if cardinality(v_essentials) > 0 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = array_to_string(v_essentials, ',');
  end if;

  select coalesce(display_name, '') into v_issuer_name from public.profiles where id = p_actor.user_id;
  v_number := public.next_document_number(p_workspace_id, 'invoice');
  v_id := gen_random_uuid();
  -- #4162: a line an integer reader cannot state truly carries its measure in its legacy label, in the language and
  -- format locale this invoice is frozen in (0753)
  v_lines := public.invoice_legacy_line_labels(v_lines,
    public.invoice_issue_format_locale(p_workspace_id, v_subject.id, v_parties, v_issued));
  -- the signature of algorithm 7, over the same facts; a standalone invoice has no period
  v_signature := encode(extensions.digest(convert_to(concat_ws('|',
      v_id::text, v_number, p_workspace_id::text, v_subject.id::text,
      v_buyer ->> 'name', coalesce(v_buyer ->> 'street', ''), v_ws.name,
      case when v_site.id is not null and not v_site.is_default and (v_site.street <> '' or v_site.city <> '')
          then btrim(v_site.street || ', ' || v_site.postal_code || ' ' || v_site.city, ', ')
          else coalesce(v_ws.address, '') end, v_issuer_name,
      null::text, v_lines::text, v_total::text, v_ws.currency_code,
      v_issued::date::text, '', '', '',
      v_parties::text, v_vat_totals::text, 'full'),
      'UTF8'), 'sha256'), 'hex');

  insert into public.invoices
    (id, workspace_id, member_id, issuer_member_id, number, period, title,
     lines, total_cents, currency, member_name, member_address,
     workspace_name, workspace_address, issuer_name, signature,
     replaces_invoice_id, replaces_number, details, parties, vat_totals,
     kind, signature_algo, source, service_date, due_on)
  values
    (v_id, p_workspace_id, v_subject.id, p_actor.id, v_number, null,
     p_draft.service_date::text, v_lines, v_total::int, v_ws.currency_code,
     v_buyer ->> 'name', coalesce(v_buyer ->> 'street', ''), v_ws.name,
     case when v_site.id is not null and not v_site.is_default and (v_site.street <> '' or v_site.city <> '')
          then btrim(v_site.street || ', ' || v_site.postal_code || ' ' || v_site.city, ', ')
          else coalesce(v_ws.address, '') end, v_issuer_name, v_signature,
     null, '', null, v_parties, v_vat_totals,
     'full', 7, 'standalone', p_draft.service_date, p_draft.due_on);
  update public.standalone_invoice_drafts
     set status = 'issued', issued_invoice_id = v_id
   where id = p_draft.id;
  return v_id;
end $function$;
revoke execute on function public.standalone_invoice_issue_core(uuid, public.members, public.standalone_invoice_drafts)
  from public, anon, authenticated;

-- restates 1043: 3 of 203 lines change (the live body)
CREATE OR REPLACE FUNCTION public.issue_invoice_credit_note_v1(p_workspace_id uuid, p_invoice_id uuid, p_request_id uuid, p_lines jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_digest text;
  v_id uuid;
  v_number text;
  v_inv public.invoices;
  v_ws public.workspaces;
  v_missing text[] := '{}';
  v_seen text[] := '{}';
  v_idx integer := 0;
  v_req jsonb;
  v_orig jsonb;
  v_line text;
  v_qty numeric;
  v_orig_qty numeric;
  v_before numeric;
  v_out jsonb;
  v_new jsonb;
  v_prev record;
  v_net bigint;
  v_tax bigint;
  v_gross bigint;
  v_lines jsonb := '[]'::jsonb;
  v_total bigint := 0;
  v_seller_country text;
  v_vat_totals jsonb;
  v_issuer_name text;
  v_today date;
  v_signature text;
  v_issued timestamptz := now();
  v_dec constant text := '^[0-9]{1,12}(\.[0-9]{1,6})?$';
begin
  v_actor := public.issuing_member(p_workspace_id);
  if not public.feature_effective(p_workspace_id, 'invoiceCreditNotes') then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'invoice_feature_disabled';
  end if;
  if p_request_id is null then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'request_id_required';
  end if;
  v_digest := encode(sha256(convert_to(jsonb_build_object(
    'invoice_id', p_invoice_id, 'lines', coalesce(p_lines, 'null'::jsonb))::text, 'UTF8')), 'hex');
  v_id := public.financial_receipt_replay_v1(p_workspace_id, v_actor.id, p_request_id, 'invoice_credit_note', v_digest);
  if v_id is not null then
    select number into v_number from public.invoices where id = v_id;
    return jsonb_build_object('invoice_id', v_id, 'number', v_number, 'replayed', true);
  end if;
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into v_inv from public.invoices i
   where i.id = p_invoice_id and i.workspace_id = p_workspace_id for update;
  if v_inv.id is null or v_inv.source <> 'standalone' or v_inv.total_cents <= 0 or v_inv.credit_of_invoice_id is not null then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'not_creditable';
  end if;
  if v_inv.voided_at is not null then
    raise exception 'invoice already voided' using errcode = 'DKI03', detail = '{"reason": "voided"}';
  end if;
  if jsonb_typeof(p_lines) is distinct from 'array' or jsonb_array_length(p_lines) = 0 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'lines';
  end if;
  if jsonb_array_length(p_lines) > 100 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'lines_too_many';
  end if;
  select * into v_ws from public.workspaces where id = p_workspace_id;
  v_seller_country := coalesce(nullif(v_inv.parties #>> '{seller,country}', ''), v_ws.country_code, '');

  for v_req in select e from jsonb_array_elements(p_lines) e loop
    v_idx := v_idx + 1;
    v_line := case when jsonb_typeof(v_req) = 'object' then v_req ->> 'line_id' end;
    select l into v_orig from jsonb_array_elements(v_inv.lines) l where l #>> '{commercial,line_id}' = v_line;
    if v_orig is null or v_line = any (v_seen) then
      v_missing := v_missing || ('line_' || v_idx || '_unknown');
      continue;
    end if;
    v_seen := v_seen || v_line;
    if coalesce(btrim(v_req ->> 'quantity'), '') !~ v_dec or (v_req ->> 'quantity')::numeric <= 0 then
      v_missing := v_missing || ('line_' || v_idx || '_quantity');
      continue;
    end if;
    v_qty := (v_req ->> 'quantity')::numeric;
    v_orig_qty := (v_orig #>> '{commercial,quantity}')::numeric;
    -- what the live credit notes of this invoice took from the line before, quantity and amounts
    select coalesce(sum((cl #>> '{commercial,quantity}')::numeric), 0) as qty,
           coalesce(sum((cl #>> '{commercial,amounts,net_minor}')::bigint), 0) as net,
           coalesce(sum((cl #>> '{commercial,amounts,tax_minor}')::bigint), 0) as tax,
           coalesce(sum((cl #>> '{commercial,amounts,gross_minor}')::bigint), 0) as gross
      into v_prev
      from public.invoices ci, jsonb_array_elements(ci.lines) cl
     where ci.workspace_id = p_workspace_id and ci.credit_of_invoice_id = p_invoice_id and ci.voided_at is null
       and cl #>> '{commercial,credits_line_id}' = v_line;
    v_before := v_prev.qty;
    if v_qty > v_orig_qty - v_before then
      v_missing := v_missing || ('line_' || v_idx || '_quantity_over');
      continue;
    end if;
    if v_qty = v_orig_qty - v_before then
      -- the last of the line: exactly what is left of its amounts (the credits are negative)
      v_net := (v_orig #>> '{commercial,amounts,net_minor}')::bigint + v_prev.net;
      v_tax := (v_orig #>> '{commercial,amounts,tax_minor}')::bigint + v_prev.tax;
      v_gross := (v_orig #>> '{commercial,amounts,gross_minor}')::bigint + v_prev.gross;
    else
      -- the same line rule as the issue, at the credited quantity, with the invoice's price, basis, rate and category
      v_out := public.standalone_invoice_line_v1(jsonb_build_object(
          'description', v_orig ->> 'label',
          'quantity', trim_scale(v_qty)::text,
          'unit_price', v_orig #>> '{commercial,unit_price,amount}',
          'base_quantity', v_orig #>> '{commercial,unit_price,base_quantity}',
          'basis', v_orig #>> '{commercial,unit_price,basis}',
          'supply', case when v_orig ->> 'supply' = 'property' then 'property' else 'general' end,
          'unit', v_orig #> '{commercial,unit}',
          'line_id', v_line),
        v_idx, v_inv.currency, (v_orig ->> 'vat_percent')::numeric, v_orig ->> 'vat_category',
        (v_orig #>> '{commercial,tax_facts,tax_point}')::date);
      if jsonb_array_length(v_out -> 'missing') > 0 then
        v_missing := v_missing || ('line_' || v_idx || '_quantity');
        continue;
      end if;
      v_net := (v_out #>> '{line,commercial,amounts,net_minor}')::bigint;
      v_tax := (v_out #>> '{line,commercial,amounts,tax_minor}')::bigint;
      v_gross := (v_out #>> '{line,commercial,amounts,gross_minor}')::bigint;
    end if;
    -- the credit line: the invoice's line at the credited quantity, negated, naming the line it credits
    v_new := v_orig
      || jsonb_build_object('amount_cents', -v_gross)
      || jsonb_build_object('commercial', (v_orig -> 'commercial')
           || jsonb_build_object(
                'line_id', md5('invoice_credit_line:' || p_request_id::text || ':' || v_line)::uuid,
                'credits_line_id', v_line,
                'quantity', trim_scale(v_qty)::text,
                'amounts', (v_orig #> '{commercial,amounts}') || jsonb_build_object(
                  'net_minor', (-v_net)::text, 'tax_minor', (-v_tax)::text, 'gross_minor', (-v_gross)::text)));
    v_lines := v_lines || jsonb_build_array(v_new);
    v_total := v_total - v_gross;
  end loop;
  if cardinality(v_missing) > 0 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = array_to_string(v_missing, ',');
  end if;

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

  select coalesce(display_name, '') into v_issuer_name from public.profiles where id = v_actor.user_id;
  -- #2356's rule: a credit note takes the series the owner set up for it
  v_number := public.next_document_number(p_workspace_id,
    case when public.feature_effective(p_workspace_id, 'numberSequences')
              and exists (select 1 from public.number_sequences s
                           where s.workspace_id = p_workspace_id and s.journal = 'credit_note')
         then 'credit_note' else 'invoice' end);
  v_id := gen_random_uuid();
  v_today := public.workspace_today(p_workspace_id);
  -- #4162: each credit line's legacy label states its own measure, in the credit note's own frozen locale (0753)
  v_lines := public.invoice_legacy_line_labels(v_lines,
    public.invoice_issue_format_locale(p_workspace_id, v_inv.member_id, v_inv.parties, v_issued));
  -- algorithm 7, over the facts verify_invoice_signature reads back
  v_signature := encode(extensions.digest(convert_to(concat_ws('|',
      v_id::text, v_number, p_workspace_id::text, v_inv.member_id::text,
      v_inv.member_name, v_inv.member_address, v_inv.workspace_name,
      coalesce(v_inv.workspace_address, ''), v_issuer_name,
      null::text, v_lines::text, v_total::text, v_inv.currency,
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
    (v_id, p_workspace_id, v_inv.member_id, v_actor.id, v_number, null,
     v_inv.title, v_lines, v_total::int, v_inv.currency,
     v_inv.member_name, v_inv.member_address, v_inv.workspace_name,
     v_inv.workspace_address, v_issuer_name, v_signature,
     null, '', null, v_inv.parties, v_vat_totals,
     'full', 7, 'standalone', v_inv.service_date, v_today, p_invoice_id, v_issued);

  perform public.invoice_credit_goods_return(p_workspace_id, v_actor.id, p_invoice_id, v_id);

  insert into public.financial_command_receipts
    (workspace_id, actor_member_id, request_id, command_kind, payload_digest, state, invoice_id, subject_invoice_id)
  values (p_workspace_id, v_actor.id, p_request_id, 'invoice_credit_note', v_digest, 'applied', v_id, p_invoice_id);
  return jsonb_build_object('invoice_id', v_id, 'number', v_number, 'replayed', false);
end
$function$;
revoke execute on function public.issue_invoice_credit_note_v1(uuid, uuid, uuid, jsonb) from public, anon;
grant execute on function public.issue_invoice_credit_note_v1(uuid, uuid, uuid, jsonb) to authenticated;

-- restates 0852: the engagement's scope reads the line's plain description, not the legacy label
CREATE OR REPLACE FUNCTION public.service_fulfilment_line_scope(p_line jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'description', public.invoice_line_description(p_line),
    'quantity', coalesce(p_line #>> '{commercial,quantity}', ''),
    'unit', coalesce(nullif(p_line #>> '{commercial,unit,label}', ''), p_line #>> '{commercial,unit,code}', ''));
$function$;
revoke execute on function public.service_fulfilment_line_scope(jsonb) from public, anon, authenticated;

-- restates 0674: 1 of 199 lines change, the sales are grouped by the plain description
CREATE OR REPLACE FUNCTION public.kpi_sales_quality(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- A technical bound on the listed rows, not a business value.
  c_rows constant int := 10;
  v_currency text; v_tz text; v_now_month text;
  v_start date; v_cut date;
  v_rooms_on boolean; v_mixed boolean;
  v_lines jsonb; v_revenue jsonb; v_services jsonb; v_rooms jsonb;
  v_quality text[] := '{}'; v_reasons text[] := '{}';
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not public.kpi_readable(p_workspace_id, 'sales.revenue_by_kind')
     or not public.kpi_readable(p_workspace_id, 'sales.room_margin') then
    raise exception 'not allowed to read the sales figures of this workspace'
      using errcode = '42501';
  end if;
  if not public.feature_effective(p_workspace_id, 'workspaceStatus') then
    raise exception 'the workspace status is not enabled for this workspace'
      using errcode = '42501';
  end if;
  if p_from is null or p_to is null
     or p_from !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' or p_to !~ '^[0-9]{4}-(0[1-9]|1[0-2])$'
     or p_from > p_to
     or to_date(p_to, 'YYYY-MM') > to_date(p_from, 'YYYY-MM') + interval '23 months' then
    raise exception 'the KPI months must be YYYY-MM, from <= to, at most 24 months'
      using errcode = '22023';
  end if;

  select w.currency_code, coalesce(nullif(w.timezone, ''), 'UTC') into v_currency, v_tz
    from public.workspaces w where w.id = p_workspace_id;
  if v_currency is null or btrim(v_currency) = '' then
    raise exception 'the workspace has no currency' using errcode = '22023';
  end if;
  v_currency := upper(v_currency);
  v_now_month := to_char(now() at time zone v_tz, 'YYYY-MM');
  v_start := to_date(p_from, 'YYYY-MM');
  v_cut := (to_date(p_to, 'YYYY-MM') + interval '1 month')::date - 1;
  v_rooms_on := public.feature_effective(p_workspace_id, 'externalRooms');

  -- Every sales line of the invoices of the months, net and gross.
  select coalesce(jsonb_agg(jsonb_build_object(
           'invoice_id', i.id, 'period', i.period,
           'currency', upper(coalesce(i.currency, v_currency)),
           'kind', coalesce(nullif(l ->> 'kind', ''), 'other'),
           'label', btrim(public.invoice_line_description(l)),
           'gross', (l ->> 'amount_cents')::bigint,
           -- A line without its net is split by its own rate; an explicit 0
           -- is a rate, a missing or unreadable one leaves the net unknown.
           'net', coalesce((l ->> 'net_cents')::bigint,
                           case when (l ->> 'vat_percent') ~ '^[0-9]+(\.[0-9]+)?$'
                                then public.vat_split_net((l ->> 'amount_cents')::bigint,
                                                          (l ->> 'vat_percent')::numeric) end))), '[]'::jsonb)
    into v_lines
    from public.invoices i
    cross join lateral jsonb_array_elements(case when jsonb_typeof(i.lines) = 'array'
                                                 then i.lines else '[]'::jsonb end) l
   where i.workspace_id = p_workspace_id and i.voided_at is null
     and i.kind <> 'settlement' and i.period between p_from and p_to
     and coalesce(l ->> 'kind', '') not in ('payment', 'expense', 'settled_invoice');

  v_mixed := exists (
    select 1 from public.invoices i
     where i.workspace_id = p_workspace_id and i.voided_at is null
       and i.kind <> 'settlement' and i.period between p_from and p_to
       and upper(coalesce(i.currency, v_currency)) <> v_currency);
  -- ... and the rooms' costs, which the margin reads.
  v_mixed := v_mixed or (v_rooms_on and exists (
    select 1 from public.room_rentals r
     where r.workspace_id = p_workspace_id and r.status <> 'draft'
       and upper(r.currency) <> v_currency));

  with lines as (
    select * from jsonb_to_recordset(v_lines) x(
      invoice_id uuid, period text, currency text, kind text, label text, gross bigint, net bigint)
  ), kinds as (
    select l.kind, count(*) as n, sum(l.net) as net, sum(l.gross) as gross
      from lines l group by 1
  ), months as (
    select l.period, sum(l.net) as net, sum(l.gross) as gross from lines l group by 1
  )
  select jsonb_build_object(
           'invoices', (select count(distinct invoice_id) from lines),
           'lines', (select count(*) from lines),
           'net_unknown_lines', (select count(*) from lines where net is null),
           'net_minor', case when v_mixed then null
                             when exists (select 1 from lines)
                                  and not exists (select 1 from lines where net is not null) then null
                             else (select coalesce(sum(net), 0) from lines)::text end,
           'gross_minor', case when v_mixed then null
                               else (select coalesce(sum(gross), 0) from lines)::text end,
           'kinds', coalesce((select jsonb_agg(jsonb_build_object(
                      'kind', k.kind, 'lines', k.n,
                      'net_minor', case when v_mixed then null else k.net::text end,
                      'gross_minor', case when v_mixed then null else k.gross::text end)
                    order by k.net desc nulls last, k.kind) from kinds k), '[]'::jsonb),
           'months', coalesce((select jsonb_agg(jsonb_build_object(
                       'month', m.period,
                       'net_minor', case when v_mixed then null else m.net::text end,
                       'gross_minor', case when v_mixed then null else m.gross::text end)
                     order by m.period) from months m), '[]'::jsonb))
    into v_revenue;

  with lines as (
    select * from jsonb_to_recordset(v_lines) x(
      invoice_id uuid, period text, currency text, kind text, label text, gross bigint, net bigint)
  ), services as (
    select l.label, l.kind, count(*) as n, sum(l.net) as net, sum(l.gross) as gross,
           row_number() over (order by sum(l.net) desc nulls last, l.label, l.kind) as rank
      from lines l where l.kind in ('service', 'package') group by 1, 2
  )
  select jsonb_build_object(
           'services', count(*),
           'net_minor', case when v_mixed or (count(*) > 0 and count(net) = 0) then null
                             else coalesce(sum(net), 0)::text end,
           'rows', coalesce(jsonb_agg(jsonb_build_object(
                     'rank', rank, 'name', label, 'kind', kind, 'lines', n,
                     'net_minor', case when v_mixed then null else net::text end,
                     'gross_minor', case when v_mixed then null else gross::text end)
                   order by rank) filter (where rank <= c_rows), '[]'::jsonb))
    into v_services
    from services;

  if v_rooms_on then
    with charged as (
      select c.rental_id, count(*) as uses, sum(c.amount_cents)::bigint as charges
        from public.reservation_charges c
       where c.workspace_id = p_workspace_id and c.reversed_at is null
         and c.period between p_from and p_to
       group by 1
    ), expected as (
      select s.contract_id as rental_id, sum(o.amount_cents)::bigint as cost
        from public.expense_schedules s
        join public.expense_occurrences o on o.schedule_id = s.id
       where s.workspace_id = p_workspace_id and s.origin = 'workspace_contract'
         and o.status <> 'rejected' and o.due_on between v_start and v_cut
       group by 1
    ), rooms as (
      select r.id, r.office_id, btrim(o.name) as name, r.cost_kind,
             coalesce(c.uses, 0) as uses, coalesce(c.charges, 0) as charges,
             case when r.cost_kind = 'per_use' then r.cost_cents * coalesce(c.uses, 0)
                  else coalesce(e.cost, 0) end as cost
        from public.room_rentals r
        join public.offices o on o.id = r.office_id
        left join charged c on c.rental_id = r.id
        left join expected e on e.rental_id = r.id
       where r.workspace_id = p_workspace_id
         and (c.rental_id is not null or e.rental_id is not null
              or (r.status = 'active' and r.available_from <= v_cut
                  and (r.available_until is null or r.available_until >= v_start)))
    )
    select jsonb_build_object(
             'rooms', count(*),
             'uses', coalesce(sum(uses), 0),
             'charges_minor', case when v_mixed then null else coalesce(sum(charges), 0)::text end,
             'cost_minor', case when v_mixed then null else coalesce(sum(cost), 0)::text end,
             'margin_minor', case when v_mixed then null else coalesce(sum(charges - cost), 0)::text end,
             'rows', coalesce(jsonb_agg(jsonb_build_object(
                       'office_id', office_id, 'name', name, 'cost_kind', cost_kind, 'uses', uses,
                       'charges_minor', case when v_mixed then null else charges::text end,
                       'cost_minor', case when v_mixed then null else cost::text end,
                       'margin_minor', case when v_mixed then null else (charges - cost)::text end)
                     order by charges - cost desc, name, office_id), '[]'::jsonb))
      into v_rooms
      from rooms;
  end if;

  if v_mixed then
    v_quality := v_quality || 'unavailable'::text;
    v_reasons := v_reasons || 'currency_mix'::text;
  end if;
  if p_to >= v_now_month then
    v_quality := v_quality || 'partial'::text;
    v_reasons := v_reasons || 'period_not_over'::text;
  end if;
  if exists (select 1 from jsonb_array_elements(v_lines) e where e -> 'net' = 'null'::jsonb) then
    v_quality := v_quality || 'partial'::text;
    v_reasons := v_reasons || 'net_unknown'::text;
  end if;
  if not v_rooms_on then
    v_reasons := v_reasons || 'external_rooms_off'::text;
  end if;

  return jsonb_build_object(
    'kpi', 'sales.quality', 'version', 1,
    'from', p_from, 'to', p_to, 'timezone', v_tz, 'cutoff', v_cut,
    'currency', v_currency,
    'revenue', v_revenue,
    'services', v_services,
    'rooms', v_rooms,
    'quality', to_jsonb(v_quality),
    'reasons', to_jsonb(v_reasons),
    'computed_at', now());
end
$function$;
revoke execute on function public.kpi_sales_quality(uuid, text, text) from public, anon;
grant execute on function public.kpi_sales_quality(uuid, text, text) to authenticated;

select public.set_deskilo_schema_version(1050);
