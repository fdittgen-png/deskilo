-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two new lookups, issuing_gate_on and vat_percent_components_on, executable by the service role only;
--  vat_components_entry dropped and created again with a fifth parameter, a date defaulted to null that reads today
--  as before, still executable by the service role only; create_invoice and invoice_essentials_missing restated
--  whole with their parameters unchanged; standalone_invoice_issue_core, invoice_credit_note_whole_core,
--  issue_invoice_credit_note_v1 and vat_return_summary patched at anchors, their parameters unchanged;
--  issuing_gate_of and vat_percent_components untouched. An app of the last release calls none of the changed
--  lookups; create_invoice answers it as before, and its rarer refusals keep their words with a code in place of
--  P0001, which that app's invoice runner shows with the same general words as before.)
--
-- #5114 -- a dated rule is read on the day of the business event it governs, not on the database's day.
--
-- Two days, two rules (ADR 0041 section 4; art. 63 and 65 of Directive 2006/112/EC):
--  * the issuing gate (supported, tax number required, national channel required, currency, tax system) governs the
--    act of issuing: it is read on the issue day in the workspace's time zone (workspace_today), by the issue and by
--    the check of the essentials alike, so both agree around midnight;
--  * the rate components govern the tax: they are read on the tax point. create_invoice takes the period's
--    (vat_tax_point), a standalone invoice its own, a credit note the tax point frozen on the invoice it credits (so
--    it reverses the very split it credits), and a VAT return's input rows the last day of the period.
-- Each lookup reads the half-open validity interval of the dated tax_reference rows; overlapping rows resolve to the
-- latest start, as the components already did; a missing row behaves as before (no gate: not supported; no
-- components: none stated). A retry after a reference refresh reads the same dated rows and so takes the same
-- decision. Live checks (record_national_channel_acceptance_v1, national_channel_from_*,
-- public_workspace_tax_treatment) keep reading today.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end
$f$;

-- ── the dated lookups ───────────────────────────────────────────────────────
-- A dated form of each lookup takes the day it reads; without a day it reads no rule (a gate not found refuses the
-- issue). The forms without a day keep reading today for the live checks.
create or replace function public.issuing_gate_on(p_country text, p_on date)
returns jsonb
language sql stable security definer set search_path = public as $fn$
  select t.value
    from public.tax_reference t
   where t.domain = 'issuing_gate' and t.key = 'gate'
     and t.country = public.eu_country_code(p_country)
     and t.valid_from <= p_on
     and (t.valid_to is null or t.valid_to > p_on)
   order by t.valid_from desc
   limit 1;
$fn$;
revoke execute on function public.issuing_gate_on(text, date) from public, anon, authenticated;

create or replace function public.vat_percent_components_on(p_country text, p_percent numeric, p_on date)
returns jsonb
language sql stable security definer set search_path = public as $fn$
  select t.value -> 'components'
    from public.tax_reference t
   where t.domain = 'rate_component'
     and t.country = upper(btrim(coalesce(p_country, '')))
     and (t.value ->> 'percent')::numeric = p_percent
     and t.valid_from <= p_on
     and (t.valid_to is null or t.valid_to > p_on)
   order by t.valid_from desc
   limit 1;
$fn$;
revoke execute on function public.vat_percent_components_on(text, numeric, date) from public, anon, authenticated;

-- The entry takes the day of its tax point; without one it reads today's version, as before.
drop function if exists public.vat_components_entry(text, numeric, bigint, bigint);
create function public.vat_components_entry(
  p_country text, p_percent numeric, p_net bigint, p_vat bigint, p_on date default null
) returns jsonb
language plpgsql stable set search_path = public as $fn$
declare
  v_def jsonb := case when p_on is null then public.vat_percent_components(p_country, p_percent)
                      else public.vat_percent_components_on(p_country, p_percent, p_on) end;
  v_out jsonb := '[]'::jsonb;
  v_left bigint := p_vat;
  v_n int;
  v_c jsonb;
  v_tax bigint;
begin
  if v_def is null then return '{}'::jsonb; end if;
  v_n := jsonb_array_length(v_def);
  for i in 0 .. v_n - 1 loop
    v_c := v_def -> i;
    -- Each component is rounded on the same base; the last takes the rest
    -- so that the components always add up to the entry's tax.
    v_tax := case when i = v_n - 1 then v_left
                  else round(p_net * (v_c ->> 'percent')::numeric / 100)::bigint end;
    v_left := v_left - v_tax;
    v_out := v_out || jsonb_build_object(
      'scheme', v_c ->> 'scheme', 'authority', v_c ->> 'authority',
      'percent', (v_c ->> 'percent')::numeric, 'base_cents', p_net, 'tax_cents', v_tax);
  end loop;
  return jsonb_build_object('components', v_out);
end;
$fn$;
revoke execute on function public.vat_components_entry(text, numeric, bigint, bigint, date)
  from public, anon, authenticated;

-- ── create_invoice: the gate on the issue day, the components on the period's tax point ──
-- Restated whole from its snapshot (pg_get_functiondef of the replayed schema, every earlier patch in it): 33 patches
-- since 0142. Besides the two days, the signature's day is read from one stamp taken at the start, the instant the row
-- is stamped with, as the credit notes do; each refusal keeps its words and gains its code (DKN01 not allowed, DKN02
-- an argument or a period that cannot be invoiced, DKN04 an unknown member or invoice, DKI04 settled, as elsewhere);
-- the period's end is a month later by make_interval, the same instant.
-- restates 0142: 14 of 490 lines change
CREATE OR REPLACE FUNCTION public.create_invoice(p_workspace_id uuid, p_member_id uuid, p_period text, p_replaces uuid DEFAULT NULL::uuid, p_detailed boolean DEFAULT false, p_kind text DEFAULT 'full'::text, p_allow_zero boolean DEFAULT false, p_buyer_reference text DEFAULT ''::text, p_purchase_order text DEFAULT ''::text, p_correction_reason text DEFAULT ''::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  -- the instant the row is stamped with (issued_at defaults to now()); the signature states its day
  v_issued timestamptz := now();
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
  v_lines := public.invoice_lines_for(p_member_id, p_period, p_kind);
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
           coalesce((select to_jsonb(p) from public.profiles p where p.id = v_subject.user_id),
                    coalesce((select mi.identity from public.managed_identities mi
                               where mi.member_id = v_subject.id), '{}'::jsonb))) pr;
  select coalesce(display_name, '') into v_issuer_name
    from public.profiles where id = v_actor.user_id;

  -- A 0% line is categorised by the workspace's declared regime, exactly
  -- as before VAT existed: outside the scope, or exempt.
  -- #2356 — a 0 % line is what the seller's own 0 % rate says it is.
  v_zero_category := public.vat_zero_category(
    p_workspace_id, coalesce(v_workspace.vat_regime, 'not_subject'),
    public.vat_tax_point(p_period));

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
               p_workspace_id, public.vat_tax_point(p_period), v_treatment, k.supply,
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
      v_lines, public.vat_tax_point(p_period));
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
      || public.vat_components_entry(v_seller_country, percent, net, gross - net, public.vat_tax_point(p_period))
      || case when line_category = 'E' and percent = 0
                   and coalesce(v_workspace.vat_regime, 'not_subject') = 'vat_registered'
                   and coalesce(v_treatment, 'auto') in ('auto', 'domestic')
                   and public.vat_zero_exemption_reason(
                         p_workspace_id, public.vat_tax_point(p_period)) <> ''
              then jsonb_build_object('exemption_reason',
                     public.vat_zero_exemption_reason(
                       p_workspace_id, public.vat_tax_point(p_period)))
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
         set voided_at = now(), voided_by_name = v_issuer_name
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
$function$;
revoke execute on function public.create_invoice(uuid, uuid, text, uuid, boolean, text, boolean, text, text, text)
  from public, anon;

-- ── a standalone invoice: the gate on the issue day, the components on its tax point ──
do $patch$
declare
  v_def text := pg_get_functiondef(
    'public.standalone_invoice_issue_core(uuid, public.members, public.standalone_invoice_drafts)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$v_gate := public.issuing_gate_of(v_seller_country);$o$,
    $n$v_gate := public.issuing_gate_on(v_seller_country, public.workspace_today(p_workspace_id));$n$);
  if v_def is null then raise exception 'standalone_invoice_issue_core: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$public.vat_components_entry(v_seller_country, g.pct, g.net, g.gross - g.net)$o$,
    $n$public.vat_components_entry(v_seller_country, g.pct, g.net, g.gross - g.net, v_tp)$n$);
  if v_def is null then raise exception 'standalone_invoice_issue_core: anchor 2 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;

-- ── the check of the essentials reads the gate of the same day as the issue ──
-- Restated whole from its snapshot (pg_get_functiondef of the replayed schema, 0701's and 1212's patches in it): a
-- third anchored patch would pass the ceiling. Against it the change is the gate read on the issue day in the
-- workspace's zone, as the issue reads it, and the default rate's validity read on that same day.
-- restates 0600: 2 of 228 lines change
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
  if coalesce((v_gate ->> 'requires_tax_number')::boolean, false) and v_regime <> 'not_subject'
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
         and not public.national_channel_accepted(p_workspace_id, v_cc)) then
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
revoke execute on function public.invoice_essentials_missing(uuid, uuid, jsonb, jsonb)
  from public, anon, authenticated;

-- ── a credit note splits its tax as the invoice it credits did ──────────────
do $patch$
declare
  v_def text := pg_get_functiondef('public.invoice_credit_note_whole_core(uuid, uuid, public.members, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$public.vat_components_entry(v_seller_country, g.pct, g.net, g.gross - g.net)$o$,
    $n$public.vat_components_entry(v_seller_country, g.pct, g.net, g.gross - g.net,
           coalesce((v_inv.lines #>> '{0,commercial,tax_facts,tax_point}')::date, v_inv.service_date))$n$);
  if v_def is null then raise exception 'invoice_credit_note_whole_core: anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.issue_invoice_credit_note_v1(uuid, uuid, uuid, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$public.vat_components_entry(v_seller_country, g.pct, g.net, g.gross - g.net)$o$,
    $n$public.vat_components_entry(v_seller_country, g.pct, g.net, g.gross - g.net,
           coalesce((v_inv.lines #>> '{0,commercial,tax_facts,tax_point}')::date, v_inv.service_date))$n$);
  if v_def is null then raise exception 'issue_invoice_credit_note_v1: anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;

-- ── a VAT return splits its input rows by the components in force at the period's end ──
do $patch$
declare
  v_def text := pg_get_functiondef('public.vat_return_summary(uuid, date, date)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$a.gross_cents - a.net_cents) -> 'components'$o$,
    $n$a.gross_cents - a.net_cents, p_end) -> 'components'$n$);
  if v_def is null then raise exception 'vat_return_summary: anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1217);
