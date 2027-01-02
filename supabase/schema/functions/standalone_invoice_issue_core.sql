-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.standalone_invoice_issue_core(p_workspace_id uuid, p_actor members, p_draft standalone_invoice_drafts)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- the issue instant, signed as its date (verify_invoice_signature reads issued_at::date), as 1043 does
  v_issued timestamptz := public.business_now(p_workspace_id);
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
  v_rentals jsonb;
  v_place text; -- the other country the building of a line stands in; null at home and where nothing was said
  v_place_vat text;
  v_abroad jsonb; -- the answer for the goods of this invoice; null without goods and in a dry run
  v_said jsonb;
  v_apart text := coalesce(current_setting('deskilo.goods_abroad_apart', true), '');
  v_away boolean; -- whether the customer is in another country than the seller
  v_answer text; -- the answer for the goods line, or for the goods a delivery charge belongs to
  v_way jsonb;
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
  v_seller_country := public.member_issuer_country(p_workspace_id, v_subject.id);
  v_gate := public.issuing_gate_on(v_seller_country, public.workspace_today(p_workspace_id));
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
  v_seller_country := public.member_issuer_country(p_workspace_id, v_subject.id);
  -- a document with goods never reads a missing country as the home one: it asks, and only a dry run counts on
  if v_buyer ? 'country_missing' and exists (select 1 from jsonb_array_elements(p_draft.lines) e where e ->> 'supply' = 'goods') then
    v_buyer_country := v_seller_country;
  end if;
  v_buyer := v_buyer - 'country_missing';
  v_away := public.eu_country_code(v_buyer_country) <> public.eu_country_code(v_seller_country);
  -- a dry run is told the ways of its document, and says itself what is missing
  if v_apart like '{%' then
    v_abroad := v_apart::jsonb;
    -- a rule that was agreed holds although the customer moved to the seller's country since
    v_away := v_away or exists (select 1 from jsonb_array_elements(v_abroad -> 'lines') l where l ->> 'answer' in ('free_union', 'free_export'));
  elsif v_apart <> '1' then
    v_abroad := public.invoice_goods_abroad(p_draft);
    v_missing := v_missing || array(select m from unnest(public.goods_abroad_missing(v_abroad)) m where m not like '%\_goods\_cross\_border');
  end if;
  -- a customer with a number in more than one country is invoiced with the one its document sells with
  if v_abroad #>> '{sale,vat_id}' is not null then v_buyer := v_buyer || jsonb_build_object('vat_id', v_abroad #> '{sale,vat_id}'); end if;
  v_capacity := coalesce(public.invoice_legal_snapshot(
                  p_workspace_id, v_subject.id, '{}'::jsonb) ->> 'buyer_capacity', 'unknown');
  select r.id into v_default_rate from public.vat_rates r
   where r.workspace_id = p_workspace_id and r.is_default and r.active
   order by r.valid_from desc limit 1;

  v_rentals := public.rental_charge_lines(p_workspace_id, v_subject.id, p_draft.lines);
  if jsonb_array_length(v_rentals -> 'missing') > 0 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01',
      detail = array_to_string(array(select jsonb_array_elements_text(v_rentals -> 'missing')), ',');
  end if;
  for v_in in select e from jsonb_array_elements(v_rentals -> 'lines') e loop
    v_idx := v_idx + 1;
    v_supply := coalesce(v_in ->> 'supply', '');
    v_pct := 0;
    v_answer := null;
    v_way := null;
    if v_away and v_supply = 'goods' then
      select l, l ->> 'answer' into v_way, v_answer from jsonb_array_elements(v_abroad -> 'lines') l where l -> 'line_id' = v_in -> 'line_id' limit 1;
    elsif v_away and public.invoice_charge_fact(v_in, p_draft.lines) #>> '{charge,with}' = 'goods' then
      -- a delivery charge is part of the price of the goods beside it, so it follows them; where they differ nobody splits it
      select jsonb_agg(l) -> 0, case when count(distinct l ->> 'answer') = 1 then min(l ->> 'answer') end into v_way, v_answer
        from jsonb_array_elements(v_abroad -> 'lines') l
        join jsonb_array_elements(p_draft.lines) d on d -> 'line_id' = l -> 'line_id';
      if v_way is not null and v_answer is null then
        v_missing := v_missing || ('line_' || v_idx || '_goods_charge');
        continue;
      end if;
    end if;
    -- #4433: a goods line names a stock item of this business; it leaves stock when the invoice is issued
    if v_supply = 'goods' then
      v_goods := public.standalone_invoice_goods_input(p_workspace_id, v_in, v_idx, v_seller_country,
                                                       -- goods that have an answer are refused by it, not by the country
                                                       case when coalesce(v_answer, 'customer_abroad') <> 'customer_abroad'
                                                            then v_seller_country else v_buyer_country end, v_treatment);
      if jsonb_array_length(v_goods -> 'missing') > 0 then
        v_missing := v_missing || array(select jsonb_array_elements_text(v_goods -> 'missing'));
        continue;
      end if;
      v_in := v_goods -> 'input';
    end if;
    if v_regime <> 'not_subject' and nullif(v_in ->> 'reservation_charge_id', '') is not null then
      -- a rental keeps the rate it was charged with
      v_pct := (v_in ->> 'vat_percent')::numeric;
    elsif v_regime = 'vat_registered' then
      begin
        v_rate := coalesce((v_in ->> 'vat_rate_id')::uuid, v_default_rate);
      exception when invalid_text_representation then v_rate := null; end;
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
    v_cat := case when v_answer = 'free_union' then 'K' when v_answer = 'free_export' then 'G' when v_answer is not null then ''
              when v_supply in ('general', 'property', 'goods') then
                public.supply_vat_category_for(
                  p_workspace_id, v_tp, v_treatment,
                  case when v_supply = 'goods' then 'general' else v_supply end, v_regime, v_seller_country,
                  v_buyer_country, v_capacity,
                  coalesce((v_ws.invoice_legal ->> 'reverse_charge')::boolean, true))
              else '' end;
    -- work on a building is taxed where the building stands: abroad that is not this seller's VAT, and nobody guesses whose it is
    v_place := case when v_supply = 'property' then nullif(public.eu_country_code(v_in ->> 'place_country'), '') end;
    if v_place = public.eu_country_code(v_seller_country) then v_place := null; end if;
    if v_place is not null then
      v_place_vat := public.building_vat_category(v_treatment, v_regime, v_seller_country, v_place, public.country_known(v_place, 'postal'),
                                                  coalesce(v_in ->> 'place_vat_reviewed', '') = 'true', v_capacity);
      if v_place_vat like 'place%' then
        v_missing := v_missing || ('line_' || v_idx || '_' || v_place_vat);
        continue;
      end if;
      if v_place_vat <> '' then v_cat := v_place_vat; end if;
      -- where nothing is asked, a word that is no country is not frozen as one
      if not public.country_known(v_place, 'postal') then v_place := null; end if;
    end if;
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
      if nullif(v_in ->> 'reservation_charge_id', '') is not null then
        v_out := jsonb_set(jsonb_set(v_out, '{line,commercial,reservation_charge_id}', v_in -> 'reservation_charge_id'),
                           '{line,text}', v_in -> 'text');
      end if;
      if v_place is not null then
        v_out := jsonb_set(v_out, '{line,commercial,place_country}', to_jsonb(v_place));
      end if;
      -- goods at home for the VAT that left the country: the line names the record. Its reason and who said it stay in the
      -- record, because the customer reads the lines
      if v_supply = 'goods' and v_abroad is not null then
        select s - 'reason' - 'by' into v_said from jsonb_array_elements(v_abroad -> 'lines') l
          join jsonb_array_elements(v_abroad -> 'said') s on s ->> 'from' = l ->> 'from' and s ->> 'to' = l ->> 'to'
         where l -> 'line_id' = v_in -> 'line_id'
           and (v_away or l ->> 'from' <> v_abroad ->> 'seller_country' or l ->> 'to' <> v_abroad ->> 'seller_country') limit 1;
        if found then v_out := jsonb_set(v_out, '{line,commercial,home_vat}', v_said); end if;
      end if;
      if v_answer in ('free_union', 'free_export') then
        v_out := jsonb_set(v_out, '{line,commercial,tax_facts}', coalesce(v_out #> '{line,commercial,tax_facts}', '{}'::jsonb)
          || jsonb_build_object('free_of_vat', public.goods_free_mark(v_abroad, v_answer, v_way ->> 'to', p_draft.service_date,
                                                                      public.workspace_today(p_workspace_id))));
      end if;
      v_out := jsonb_set(v_out, '{line,commercial}', (v_out #> '{line,commercial}') || public.invoice_charge_fact(v_in, p_draft.lines));
      if p_draft.deposit_quote_id is not null or p_draft.deposit_order_id is not null then
        v_out := jsonb_set(v_out, '{line,commercial,deposit}', jsonb_strip_nulls(jsonb_build_object('role', 'asked',
                             'for', v_in #>> '{deposit,for}', 'charges', v_in #>> '{deposit,charges}', 'received_on', v_in #>> '{deposit,received_on}')));
      end if;
      v_lines := v_lines || jsonb_build_array(v_out -> 'line');
      v_total := v_total + (v_out #>> '{line,amount_cents}')::bigint;
    end if;
  end loop;
  -- the paid deposit of the quote behind this invoice, below zero after the draft's own lines
  v_out := public.standalone_invoice_deposit_lines(p_draft, case when cardinality(v_missing) = 0 then v_lines end, v_ws.currency_code);
  v_missing := v_missing || array(select jsonb_array_elements_text(v_out -> 'missing'));
  v_lines := public.invoice_charges_settled(v_lines, v_out -> 'lines') || (v_out -> 'lines');
  v_total := v_total + coalesce((select sum((l ->> 'amount_cents')::bigint) from jsonb_array_elements(v_out -> 'lines') l), 0)::bigint;
  if v_total > 2000000000 then v_missing := v_missing || 'total_amount'::text; end if;
  if (v_total < 0 or (v_total = 0 and jsonb_array_length(v_out -> 'lines') = 0)) and cardinality(v_missing) = 0 then v_missing := v_missing || 'total_not_positive'::text; end if;
  if cardinality(v_missing) > 0 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = array_to_string(v_missing, ',');
  end if;

  -- a building abroad is no service of the EC sales list: the check of the buyer's number is asked for the other lines alone
  v_reverse_charge := exists (select 1 from jsonb_array_elements(v_lines) l where l ->> 'vat_category' = 'AE'
                                and l #>> '{commercial,place_country}' is null);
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
         || public.vat_components_entry(v_seller_country, g.pct, g.net, g.gross - g.net, v_tp)
         || case when g.cat = 'E' and g.pct = 0 and v_regime = 'vat_registered'
                      and v_treatment in ('auto', 'domestic')
                      and public.vat_zero_exemption_reason(p_workspace_id, v_tp) <> ''
                 then jsonb_build_object('exemption_reason',
                        public.vat_zero_exemption_reason(p_workspace_id, v_tp))
                 -- the sentence that frees the goods is the one of their day
                 when exists (select 1 from jsonb_array_elements(v_lines) l
                               where l ->> 'vat_category' = g.cat and l #> '{commercial,tax_facts,free_of_vat}' is not null)
                 then jsonb_build_object('exemption_reason',
                        public.goods_free_mention(v_seller_country, case g.cat when 'K' then 'union' else 'export' end, v_tp))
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
      || public.workspace_einvoice_address(p_workspace_id)
      -- #4736: an invoice made from a sales order names the order's reference (BT-14)
      || coalesce((select jsonb_build_object('order', o.reference) from public.customer_orders o
                    where o.workspace_id = p_workspace_id and o.id = p_draft.origin_order_id and o.reference is not null),
                  '{}'::jsonb),
    'buyer', (v_buyer || jsonb_build_object(
      'reference', left(btrim(coalesce(p_draft.buyer_reference, '')), 120),
      'order', left(btrim(coalesce(p_draft.purchase_order, '')), 120)))
      || public.member_einvoice_address(v_subject.id));

  -- the delivery term of the order or the quote whose goods are invoiced
  if v_abroad ? 'term' and coalesce(p_draft.origin_order_id, p_draft.origin_quote_id) is not null
     and exists (select 1 from jsonb_array_elements(p_draft.lines) e where e ->> 'supply' = 'goods') then
    v_parties := v_parties || jsonb_build_object('delivery_term', (v_abroad -> 'term') - 'senders');
  end if;
  -- the number the goods are free with, and what the checking service answered on the day
  if exists (select 1 from jsonb_array_elements(v_lines) l where l ->> 'vat_category' = 'K') then
    v_parties := v_parties || jsonb_build_object('goods_vat_check', jsonb_build_object(
      'vat_id', v_abroad #>> '{sale,vat_id}', 'status', v_abroad #>> '{sale,check}', 'checked_on', v_abroad #>> '{sale,checked_on}',
      'consultation', v_abroad #>> '{sale,consultation}'));
  end if;
  v_essentials := public.invoice_essentials_missing(p_workspace_id, v_subject.id, v_parties, v_vat_totals); v_essentials := v_essentials || public.invoice_lines_charged_vat(v_essentials, v_lines);
  if v_capacity_unknown then v_essentials := array_append(v_essentials, 'buyer_capacity_unknown'::text); end if;
  -- the business has judged the VAT of its buildings abroad line by line, and their reason is the law's own: what the totals ask about
  -- a category stays asked only where another line has it too
  if v_treatment not in ('reverse_charge', 'export', 'exempt')
     and exists (select 1 from jsonb_array_elements(v_lines) l where l ->> 'vat_category' in ('AE', 'G') and public.invoice_line_vat_settled(l))
     and not exists (select 1 from jsonb_array_elements(v_lines) l where not public.invoice_line_vat_settled(l)
                      and (l ->> 'vat_category' = 'G' or (l ->> 'vat_category' = 'E' and public.vat_zero_exemption_reason(p_workspace_id, v_tp) = ''))) then
    v_essentials := array_remove(v_essentials, 'exemption_reason'::text);
    if not v_reverse_charge then v_essentials := array_remove(v_essentials, 'vat_treatment_unreviewed'::text); end if;
  end if;
  if public.feature_effective(p_workspace_id, 'viesVerification')
     and v_treatment not in ('domestic', 'reverse_charge', 'export', 'exempt')
     and v_reverse_charge
     and not exists (select 1 from jsonb_array_elements(v_lines) l where l ->> 'vat_category' in ('G', 'E')
                       and not public.invoice_line_vat_settled(l)) then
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
  -- a guest who buys has no profile here: the business issues to them in its own name, never an invoice without an issuer
  if not found then
    v_issuer_name := v_ws.name;
  end if;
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

  perform set_config('deskilo.document_terms', coalesce(p_draft.payment_term_profile_id::text, ''), true);
  insert into public.invoices
    (id, workspace_id, member_id, issuer_member_id, number, period, title,
     lines, total_cents, currency, member_name, member_address,
     workspace_name, workspace_address, issuer_name, signature,
     replaces_invoice_id, replaces_number, details, parties, vat_totals,
     kind, signature_algo, source, service_date, due_on, payment_method)
  values
    (v_id, p_workspace_id, v_subject.id, p_actor.id, v_number, null,
     p_draft.service_date::text, v_lines, v_total::int, v_ws.currency_code,
     v_buyer ->> 'name', coalesce(v_buyer ->> 'street', ''), v_ws.name,
     case when v_site.id is not null and not v_site.is_default and (v_site.street <> '' or v_site.city <> '')
          then btrim(v_site.street || ', ' || v_site.postal_code || ' ' || v_site.city, ', ')
          else coalesce(v_ws.address, '') end, v_issuer_name, v_signature,
     null, '', null, v_parties, v_vat_totals,
     'full', 7, 'standalone', p_draft.service_date, p_draft.due_on, p_draft.payment_method);
  perform set_config('deskilo.document_terms', '', true);
  update public.reservation_charges c set invoice_id = v_id
   where c.workspace_id = p_workspace_id
     and c.id in (select (l #>> '{commercial,reservation_charge_id}')::uuid from jsonb_array_elements(v_lines) l);
  update public.standalone_invoice_drafts
     set status = 'issued', issued_invoice_id = v_id
   where id = p_draft.id;
  return v_id;
end $function$
