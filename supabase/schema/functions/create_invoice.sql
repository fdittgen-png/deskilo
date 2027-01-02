-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.create_invoice(p_workspace_id uuid, p_member_id uuid, p_period text, p_replaces uuid DEFAULT NULL::uuid, p_detailed boolean DEFAULT false, p_kind text DEFAULT 'full'::text, p_allow_zero boolean DEFAULT false, p_buyer_reference text DEFAULT ''::text, p_purchase_order text DEFAULT ''::text, p_correction_reason text DEFAULT ''::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  -- the instant the row is stamped with (issued_at defaults to public.business_now(p_workspace_id)); the signature states its day
  v_issued timestamptz := public.business_now(p_workspace_id);
  v_subject public.members;
  v_workspace public.workspaces;
  v_replaced public.invoices;
  v_replaces_number text := '';
  v_lines jsonb;
  v_details jsonb := null;
  v_parties jsonb;
  v_vat_totals jsonb;
  v_zero_category text;
  v_tz text;
  v_period_start timestamptz;
  v_period_end timestamptz;
  v_total int := 0;
  v_count int;
  v_number text;
  v_member_name text;
  v_member_address text;
  v_member_country text;
  v_member_vat text;
  v_issuer_name text;
  v_member_company text := '';
  v_member_person text := '';
  v_member_courtesy text := '';
  v_member_street text := '';
  v_member_postal text := '';
  v_member_city text := '';
  v_member_legal text := '';
  v_member_email text := '';
  v_member_phone text := '';
  v_reverse_charge boolean := false;
  v_treatment text := 'auto';
  v_treatment_reason text := '';
  v_buyer_category text := '';
  v_capacity text := 'unknown';
  v_seller_country text := '';
  v_capacity_unknown boolean := false;
  v_id uuid;
  v_signature text;
  v_site public.sites;
  v_essentials text[];
  v_gate jsonb;
  v_sales_tax boolean := false;
  v_st jsonb;
  v_st_missing text[] := '{}';
begin
  if p_kind not in ('full', 'subscription', 'usage') then
    raise exception 'unknown invoice kind' using errcode = 'DKN02';
  end if;
  -- #802 — the nightly run calls this with no session. It still writes a
  -- real issuer on the row (the owner), because issuer_member_id is NOT
  -- NULL and an invoice with no issuer is not a document anyone can
  -- answer for.
  if auth.uid() is null then
    select * into v_actor from public.members
      where workspace_id = p_workspace_id and is_owner and status = 'active'
      order by joined_at limit 1;
    if v_actor.id is null then raise exception 'workspace has no owner' using errcode = 'DKN04'; end if;
  else
    -- #816 — the matrix alone decides who issues.
    v_actor := public.issuing_member(p_workspace_id);
  end if;
  -- #513 — the CENTRAL permission decides: owner always passes,
  -- co-owner/admin/member per the workspace's role matrix; the
  -- legacy adminInvoicing flag keeps granting inside
  -- has_permission for compatibility.
  if auth.uid() is not null
     and not public.has_permission(p_workspace_id, 'issueInvoices') then
    raise exception 'admins may not issue invoices here' using errcode = 'DKN01';
  end if;
  -- #3994: a correction is of the kind of the invoice it replaces
  if p_replaces is not null then
    declare
      v_replaced_kind text := (select i.kind from public.invoices i
                                where i.id = p_replaces and i.workspace_id = p_workspace_id);
    begin
      if v_replaced_kind in ('subscription', 'usage') then
        if p_kind is null or p_kind = 'full' then
          p_kind := v_replaced_kind;
        elsif p_kind <> v_replaced_kind then
          raise exception 'a correction is of the kind of the invoice it replaces' using errcode = 'DKI08';
        end if;
      end if;
    end;
  end if;

  -- #3858: the lock first, so a change and this invoice never cross
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  perform set_config('deskilo.invoice_unseen', coalesce(p_replaces::text, ''), true);
  select * into v_subject from public.members
    where id = p_member_id and workspace_id = p_workspace_id
      and public.member_billable_in(id, p_period, p_kind) and not is_kiosk;
  if p_kind <> 'full' and exists (
    select 1 from public.invoices i
     where i.member_id = p_member_id and i.period = p_period and i.kind = 'full'
       and i.voided_at is null and i.id is distinct from p_replaces) then
    raise exception 'this month has a full invoice — void and replace it to add later use' using errcode = 'DKI07';
  end if;
  if v_subject.id is null then raise exception 'unknown subject member' using errcode = 'DKN04'; end if;
  if p_period is null or p_period !~ '^[0-9]{4}-[0-9]{2}$' then
    raise exception 'invalid period' using errcode = 'DKN02';
  end if;
  if exists (
    select 1 from public.invoices i
    where i.member_id = v_subject.id and i.period = p_period
      and (i.kind = p_kind or i.kind = 'full' or p_kind = 'full')
      and i.voided_at is null and i.id is distinct from p_replaces
  ) then
    raise exception 'period already invoiced for this member' using errcode = 'DKI07';
  end if;


  if not public.invoice_issuing_enabled(p_workspace_id, p_kind) then
    raise exception 'invoice_essentials_missing'
      using errcode = 'DKI01', detail = 'invoice_feature_disabled';
  end if;
  select * into v_workspace from public.workspaces where id = p_workspace_id;
  if p_replaces is null then
    v_lines := public.invoice_lines_for(p_member_id, p_period, p_kind);
  else
    -- what takes the place of a document that stands states its month as it is, credits alone included
    select coalesce(jsonb_agg(t.line order by t.ord), '[]'::jsonb) into v_lines
      from jsonb_array_elements(public.invoice_lines_for(p_member_id, p_period)) with ordinality as t(line, ord)
     where p_kind = 'full' or (p_kind = 'subscription') = (t.line ->> 'kind' is not distinct from 'subscription');
  end if;
  -- #954 — one representation of the rate on every line: a number,
  -- 0 when the line carried none, so every reader and every export
  -- sees the same thing.
  select coalesce(jsonb_agg(l || jsonb_build_object('vat_percent', coalesce((l->>'vat_percent')::numeric, 0))), '[]'::jsonb)
    into v_lines from jsonb_array_elements(v_lines) l;
  if jsonb_array_length(v_lines) = 0 and not p_allow_zero then
    raise exception 'nothing to invoice for this period' using errcode = 'DKN02';
  end if;
  select coalesce(sum((l->>'amount_cents')::int), 0) into v_total
    from jsonb_array_elements(v_lines) l;

  select coalesce(nullif(public.profile_full_name(pr), ''), pr.display_name, ''),
         coalesce(nullif(public.profile_postal_block(pr, v_workspace.country_code, v_workspace.default_locale), ''),
                  pr.address, ''),
         coalesce(pr.country_code, ''), coalesce(pr.vat_id, ''),
         coalesce(pr.company, ''), coalesce(pr.street, ''),
         coalesce(pr.postal_code, ''), coalesce(pr.city, ''),
         coalesce(pr.legal_id, ''), coalesce(pr.email, ''), coalesce(pr.phone, ''),
         coalesce(public.profile_person_name(pr), ''), coalesce(pr.courtesy, '')
    into v_member_name, v_member_address, v_member_country, v_member_vat,
         v_member_company, v_member_street, v_member_postal, v_member_city,
         v_member_legal, v_member_email, v_member_phone,
         v_member_person, v_member_courtesy
    from jsonb_populate_record(null::public.profiles,
           coalesce(public.billing_party_buyer(p_workspace_id, v_subject.id),
                    (select to_jsonb(p) from public.profiles p where p.id = v_subject.user_id and not public.member_profile_closed(v_subject.id)),
                    coalesce((select mi.identity from public.managed_identities mi
                               where mi.member_id = v_subject.id and not public.member_profile_closed(v_subject.id)), '{}'::jsonb))) pr;
  select coalesce(display_name, '') into v_issuer_name
    from public.profiles where id = v_actor.user_id;

  -- A 0% line is categorised by the workspace's declared regime, exactly
  -- as before VAT existed: outside the scope, or exempt.
  -- #2356 — a 0 % line is what the seller's own 0 % rate says it is.
  v_zero_category := public.vat_zero_category(
    p_workspace_id, coalesce(v_workspace.vat_regime, 'not_subject'),
    public.workspace_vat_tax_point(p_workspace_id, p_period));

  -- One entry per rate. Charges only: a credit is money moving.
  -- #895 — intra-EU B2B: a VAT-registered seller invoicing a business
  -- in ANOTHER member state charges no tax; the customer self-assesses
  -- (art. 196). The workspace may opt out.
  select coalesce(m.vat_treatment, 'auto'), coalesce(m.vat_exemption_reason, '')
    into v_treatment, v_treatment_reason from public.members m where m.id = v_subject.id;
  -- #2354 — the place of supply, line by line: a desk is taxed where
  -- the building stands (art. 47); only a general service follows a
  -- business customer elsewhere (art. 44). The seller is the site the
  -- member's documents name; the capacity is the stated one (0349).
  v_site := public.document_site_for_member(v_subject.id);
  v_seller_country := case when v_site.id is not null and not v_site.is_default
                                and coalesce(v_site.country_code, '') <> ''
                           then v_site.country_code
                           else coalesce(v_workspace.country_code, '') end;
  v_capacity := coalesce(public.invoice_legal_snapshot(
                  p_workspace_id, v_subject.id, '{}'::jsonb) ->> 'buyer_capacity', 'unknown');
  select coalesce(jsonb_agg(
           c.line
           || jsonb_build_object(
                'supply', c.supply,
                'vat_category', case when c.category <> '' then c.category
                                     when coalesce((c.line->>'vat_percent')::numeric, 0) > 0 then 'S'
                                     else v_zero_category end)
           || case when c.category <> '' then jsonb_build_object('vat_percent', 0)
                   else '{}'::jsonb end
           order by c.ord), '[]'::jsonb)
    into v_lines
    from (
      select t.line, t.ord, k.supply,
             public.supply_vat_category_for(
               p_workspace_id, public.workspace_vat_tax_point(p_workspace_id, p_period), v_treatment, k.supply,
               coalesce(v_workspace.vat_regime, 'not_subject'), v_seller_country,
               coalesce(nullif(v_member_country, ''), v_workspace.country_code),
               v_capacity,
               coalesce((v_workspace.invoice_legal->>'reverse_charge')::boolean, true)) as category
        from jsonb_array_elements(v_lines) with ordinality as t(line, ord)
        cross join lateral (
          select case when t.line->>'supply' = 'general' then 'general'
                      else 'property' end as supply) k
    ) c;
  v_reverse_charge := exists (select 1 from jsonb_array_elements(v_lines) l
                               where l->>'vat_category' = 'AE');
  v_buyer_category := coalesce((select l->>'vat_category' from jsonb_array_elements(v_lines) l
                                 where l->>'vat_category' in ('AE', 'G', 'E') limit 1), '');
  -- A general service to a customer abroad: business or consumer decides,
  -- and nobody stated it. Refuse rather than guess (#1917).
  v_capacity_unknown :=
        v_capacity not in ('business', 'consumer')
    and coalesce(v_treatment, 'auto') not in ('domestic', 'reverse_charge', 'export', 'exempt')
    and coalesce(v_workspace.vat_regime, 'not_subject') = 'vat_registered'
    and public.eu_country_code(coalesce(nullif(v_member_country, ''), v_workspace.country_code))
        <> public.eu_country_code(v_seller_country)
    and exists (select 1 from jsonb_array_elements(v_lines) l where l->>'supply' = 'general');
  -- #2362: a seller in sales-tax mode adds the tax of the site's postal code
  -- to NET line amounts, per jurisdiction; every other seller is untouched.
  v_gate := public.issuing_gate_on(v_seller_country, public.workspace_today(p_workspace_id));
  v_sales_tax := coalesce(v_gate ->> 'tax_system', 'vat') = 'sales_tax'
                 and coalesce((v_gate ->> 'supported')::boolean, false)
                 and public.feature_effective(p_workspace_id, 'salesTax');
  if v_sales_tax then
    v_st := public.sales_tax_invoice(
      p_workspace_id, v_subject.id,
      case when v_site.id is not null and not v_site.is_default
                and (v_site.street <> '' or v_site.city <> '')
           then v_site.postal_code else coalesce(v_workspace.postal_code, '') end,
      v_lines, public.workspace_vat_tax_point(p_workspace_id, p_period));
    v_lines := v_st -> 'lines';
    v_vat_totals := v_st -> 'vat_totals';
    v_total := (v_st ->> 'total_cents')::int;
    v_st_missing := array(select jsonb_array_elements_text(v_st -> 'missing'));
    v_reverse_charge := false;
    v_capacity_unknown := false;
  else
  with charges as (
    select coalesce((l->>'vat_percent')::numeric, 0) as percent,
           coalesce(l->>'vat_category', '') as line_category,
           (l->>'amount_cents')::int as gross,
           round((l->>'amount_cents')::int * 100.0
                 / (100 + coalesce((l->>'vat_percent')::numeric, 0)))::int as net
      from jsonb_array_elements(v_lines) l
     where (l->>'amount_cents')::int > 0
        or coalesce((l->>'vat_percent')::numeric, 0) > 0
  )
  select coalesce(jsonb_agg(jsonb_build_object(
      'percent', percent,
      'category', case when line_category <> '' then line_category
                       when percent > 0 then 'S' else v_zero_category end,
      'gross_cents', gross,
      'net_cents', net,
      'vat_cents', gross - net)
      -- #2361: a Canadian total states its GST / HST / QST apart.
      || public.vat_components_entry(v_seller_country, percent, net, gross - net, public.workspace_vat_tax_point(p_workspace_id, p_period))
      || case when line_category = 'E' and percent = 0
                   and coalesce(v_workspace.vat_regime, 'not_subject') = 'vat_registered'
                   and coalesce(v_treatment, 'auto') in ('auto', 'domestic')
                   and public.vat_zero_exemption_reason(
                         p_workspace_id, public.workspace_vat_tax_point(p_workspace_id, p_period)) <> ''
              then jsonb_build_object('exemption_reason',
                     public.vat_zero_exemption_reason(
                       p_workspace_id, public.workspace_vat_tax_point(p_workspace_id, p_period)))
              else '{}'::jsonb end
      order by percent desc, line_category), '[]'::jsonb)
    into v_vat_totals
    from (
      select percent, line_category, sum(gross)::int as gross, sum(net)::int as net
        from charges group by percent, line_category
    ) grouped;
  end if;

  v_site := public.document_site_for_member(v_subject.id);
  v_parties := jsonb_build_object(
    'seller', jsonb_build_object(
      'name', v_workspace.name,
      'site', coalesce(v_site.name, ''),
      'site_id', v_site.id,
      'site_default', coalesce(v_site.is_default, true),
      'street', case when v_site.id is not null and not v_site.is_default and (v_site.street <> '' or v_site.city <> '') then v_site.street
                       else coalesce(nullif(v_workspace.street, ''), coalesce(v_workspace.address, '')) end,
      'city', case when v_site.id is not null and not v_site.is_default and (v_site.street <> '' or v_site.city <> '') then v_site.city else coalesce(v_workspace.city, '') end,
      'postal_code', case when v_site.id is not null and not v_site.is_default and (v_site.street <> '' or v_site.city <> '') then v_site.postal_code else coalesce(v_workspace.postal_code, '') end,
      'country', case when v_site.id is not null and not v_site.is_default and v_site.country_code <> '' then v_site.country_code else v_workspace.country_code end,
      'vat_id', case when v_site.id is not null and not v_site.is_default and v_site.vat_id <> '' then v_site.vat_id else coalesce(v_workspace.vat_id, '') end,
      'legal_id', case when v_site.id is not null and not v_site.is_default and v_site.legal_id <> '' then v_site.legal_id else coalesce(v_workspace.legal_id, '') end,
      'vat_regime', coalesce(v_workspace.vat_regime, 'not_subject'),
      'tax_exemption_reason',
        case when v_site.id is not null and not v_site.is_default and v_site.tax_exemption_reason <> '' then v_site.tax_exemption_reason
             else coalesce(v_workspace.tax_exemption_reason, '') end)
      || public.workspace_einvoice_address(p_workspace_id),
    'buyer', jsonb_build_object(
      'name', v_member_name,
      'company', v_member_company,
      'person', v_member_person,
      'courtesy', v_member_courtesy,
      'street', case when v_member_street <> '' then v_member_street else v_member_address end,
      'postal_code', v_member_postal,
      'city', v_member_city,
      'legal_id', v_member_legal,
      'member_number', coalesce(v_subject.member_number, ''),
      'email', v_member_email,
      'phone', v_member_phone,
      'country', coalesce(nullif(v_member_country, ''),
                          v_workspace.country_code),
      'reference', left(btrim(coalesce(p_buyer_reference, '')), 120),
      'order', left(btrim(coalesce(p_purchase_order, '')), 120),
      'vat_id', v_member_vat,
      'vat_treatment', v_treatment,
      'tax_exemption_reason', v_treatment_reason)
      || public.member_einvoice_address(v_subject.id));

  -- #2362: the customer's exemption certificate is cited on the invoice.
  if v_st is not null and jsonb_typeof(v_st -> 'certificate') = 'object' then
    v_parties := jsonb_set(v_parties, '{buyer,exemption_certificate}', v_st -> 'certificate');
  end if;
  -- #2440 — RD 1619/2012 art. 15: a Spanish correction names its reason.
  if public.eu_country_code(v_parties -> 'seller' ->> 'country') = 'ES'
     and (p_replaces is not null or v_total < 0)
     and upper(btrim(coalesce(p_correction_reason, ''))) in ('R1', 'R2', 'R3', 'R4', 'R5') then
    v_parties := v_parties || jsonb_build_object(
      'correction_reason', upper(btrim(p_correction_reason)));
  end if;

  if p_detailed then
    v_tz := v_workspace.timezone;
    v_period_start := to_timestamp(p_period || '-01', 'YYYY-MM-DD') at time zone v_tz;
    v_period_end := (to_timestamp(p_period || '-01', 'YYYY-MM-DD') + make_interval(months => 1)) at time zone v_tz;
    v_details := jsonb_build_object(
      'ledger', coalesce((
        select jsonb_agg(jsonb_build_object(
            'on', coalesce(le.occurred_on, le.created_at::date)::text,
            'category', le.category,
            'description', le.description,
            'amount_cents', case when le.kind = 'credit'
                                 then -le.amount_cents
                                 else le.amount_cents end)
            -- #3809: the description as facts, in the signed annex.
            || case when le.text_facts is null then '{}'::jsonb
                    else jsonb_build_object('text', le.text_facts) end
          order by coalesce(le.occurred_on, le.created_at::date), le.created_at)
        from public.ledger_entries le
        where le.member_id = p_member_id and le.period = p_period
      ), '[]'::jsonb),
      'attendance', coalesce((
        select jsonb_agg(jsonb_build_object(
            'starts_at', to_char(r.starts_at at time zone v_tz,
                                 'YYYY-MM-DD"T"HH24:MI'),
            'ends_at', to_char(r.ends_at at time zone v_tz,
                               'YYYY-MM-DD"T"HH24:MI'),
            'status', r.status,
            'space', coalesce(
              (select s.name || ' · ' || d.name
                 from public.seats s
                 join public.desks d on d.id = s.desk_id
                where s.id = r.seat_id),
              (select d.name from public.desks d where d.id = r.desk_id),
              (select o.name from public.offices o where o.id = r.office_id),
              (select l.name from public.levels l where l.id = r.level_id),
              ''),
            'site', coalesce((public.reservation_site(r)).name, ''))
          order by r.starts_at)
        from public.reservations r
        where r.member_id = p_member_id
          and r.status in ('reserved', 'checked_in', 'completed')
          and r.starts_at >= v_period_start and r.starts_at < v_period_end
      ), '[]'::jsonb));
  end if;

  if p_replaces is not null then
    select * into v_replaced from public.invoices
      where id = p_replaces and workspace_id = p_workspace_id;

    if v_replaced.source = 'standalone' then
      raise exception 'invoice_essentials_missing'
        using errcode = 'DKI01', detail = 'standalone_not_replaceable';
    end if;
    if v_replaced.id is null then raise exception 'unknown invoice' using errcode = 'DKN04'; end if;
    if exists (select 1 from public.invoices
                where replaces_invoice_id = p_replaces) then
      raise exception 'invoice already replaced' using errcode = 'DKI05';
    end if;
    if exists (select 1 from public.invoice_matches
                where invoice_id = p_replaces) then
      raise exception 'invoice is matched' using errcode = 'DKI04';
    end if;
    if v_replaced.settled_by_invoice_id is not null then
      raise exception 'invoice is settled' using errcode = 'DKI04';
    end if;
    if v_replaced.voided_at is null then
      update public.invoices
         set voided_at = public.business_now(p_workspace_id), voided_by_name = v_issuer_name
       where id = p_replaces;
    end if;
    v_replaces_number := v_replaced.number;
  end if;

  -- #4262 -- the invoice-approval policy applies to every issuing command: the
  -- approval's own application and the dry runs are the only callers that do not.
  if coalesce(current_setting('deskilo.invoice_approved', true), '') <> '1'
     and coalesce(current_setting('deskilo.invoice_dry_run', true), '') <> '1'
     and public.validation_requires(p_workspace_id, 'invoice_issue', v_total) then
    raise exception 'invoice_essentials_missing'
      using errcode = 'DKI01', detail = 'approval_required';
  end if;
  -- #1916 -- the essentials of a legal invoice, before a number is taken.
  v_essentials := public.invoice_essentials_missing(
    p_workspace_id, v_subject.id, v_parties, v_vat_totals);
  if public.eu_country_code(v_parties -> 'seller' ->> 'country') = 'ES'
     and (p_replaces is not null or v_total < 0)
     and upper(btrim(coalesce(p_correction_reason, ''))) not in ('R1', 'R2', 'R3', 'R4', 'R5') then
    v_essentials := array_append(v_essentials, 'correction_reason'::text);
  end if;
  if v_capacity_unknown then
    v_essentials := array_append(v_essentials, 'buyer_capacity_unknown'::text);
  end if;
  -- #2354 — a general service reverse-charged under the automatic rule
  -- is reviewed once the buyer's number is verified in VIES; an outage
  -- refuses, it never falls back to domestic VAT.
  if public.feature_effective(p_workspace_id, 'viesVerification')
     and coalesce(v_treatment, 'auto') not in ('domestic', 'reverse_charge', 'export', 'exempt')
     and exists (select 1 from jsonb_array_elements(v_lines) l where l->>'vat_category' = 'AE')
     and not exists (select 1 from jsonb_array_elements(v_lines) l
                      where l->>'vat_category' in ('G', 'E')) then
    v_essentials := array_remove(v_essentials, 'vat_treatment_unreviewed'::text);
    if not public.member_vies_verified(v_subject.id, v_member_vat) then
      v_essentials := array_append(v_essentials, 'vies_unverified'::text);
    end if;
  end if;
  v_essentials := v_essentials || v_st_missing;
  if cardinality(v_essentials) > 0 then
    raise exception 'invoice_essentials_missing'
      using errcode = 'DKI01', detail = array_to_string(v_essentials, ',');
  end if;

  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  -- #2356 — a credit note takes the series the owner set up for it.
  v_number := public.next_document_number(p_workspace_id,
    case when v_total < 0
              and public.feature_effective(p_workspace_id, 'numberSequences')
              and exists (select 1 from public.number_sequences s
                           where s.workspace_id = p_workspace_id
                             and s.journal = 'credit_note')
         then 'credit_note' else 'invoice' end);

  v_issuer_name := public.invoice_issued_by(p_workspace_id, v_actor, v_subject.id, v_workspace.name);
  v_id := gen_random_uuid();
  v_signature := encode(extensions.digest(convert_to(concat_ws('|',
      v_id::text, v_number, p_workspace_id::text, v_subject.id::text,
      v_member_name, v_member_address, v_workspace.name,
      case when v_site.id is not null and not v_site.is_default and (v_site.street <> '' or v_site.city <> '')
          then btrim(v_site.street || ', ' || v_site.postal_code || ' ' || v_site.city, ', ')
          else coalesce(v_workspace.address, '') end, v_issuer_name,
      p_period, v_lines::text, v_total::text, v_workspace.currency_code,
      v_issued::date::text, coalesce(p_replaces::text, ''),
      v_replaces_number, coalesce(v_details::text, ''),
      v_parties::text, v_vat_totals::text, p_kind),
      'UTF8'), 'sha256'), 'hex');

  insert into public.invoices
    (id, workspace_id, member_id, issuer_member_id, number, period, title,
     lines, total_cents, currency, member_name, member_address,
     workspace_name, workspace_address, issuer_name, signature,
     replaces_invoice_id, replaces_number, details, parties, vat_totals,
     kind, signature_algo)
  values
    (v_id, p_workspace_id, v_subject.id, v_actor.id, v_number, p_period,
     p_period, v_lines, v_total, v_workspace.currency_code,
     v_member_name, v_member_address, v_workspace.name,
     case when v_site.id is not null and not v_site.is_default and (v_site.street <> '' or v_site.city <> '')
          then btrim(v_site.street || ', ' || v_site.postal_code || ' ' || v_site.city, ', ')
          else coalesce(v_workspace.address, '') end, v_issuer_name, v_signature,
     p_replaces, v_replaces_number, v_details, v_parties, v_vat_totals,
     p_kind, 7);
  -- #3858: the terms this invoice freezes for its period
  if p_kind in ('subscription', 'full') then
    perform set_config('deskilo.invoice_unseen', concat_ws(',', p_replaces::text, v_id::text), true);
    insert into public.member_period_terms (workspace_id, member_id, period, invoice_id,
      subscription_pct, paused, fee_cents, included_half_days)
    select p_workspace_id, v_subject.id, p_period, v_id,
           (x.s ->> 'subscription_pct')::int,
           public.member_paused_on(v_subject.id, to_date(p_period || '-01', 'YYYY-MM-DD'), v_subject.status),
           (x.s ->> 'fee_cents')::int, (x.s ->> 'included_half_days')::int
      from (select public.member_statement(v_subject.id, p_period) as s) x;
  end if;
  perform set_config('deskilo.invoice_unseen', '', true);
  return v_id;
end;
$function$
