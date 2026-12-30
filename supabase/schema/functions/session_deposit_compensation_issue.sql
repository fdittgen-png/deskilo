-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_deposit_compensation_issue(p_deposit session_deposits, p_actor members, p_amount bigint)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inv public.invoices;
  v_service text;
  v_lang text;
  v_line jsonb;
  v_vat_totals jsonb;
  v_country text;
  v_issuer_name text;
  v_number text;
  v_id uuid := gen_random_uuid();
  v_issued timestamptz := public.business_now(p_deposit.workspace_id);
  v_signature text;
begin
  select * into v_inv from public.invoices i where i.id = p_deposit.invoice_id;
  select sv.name into v_service from public.sessions s join public.services sv on sv.id = s.service_id
   where s.id = p_deposit.session_id;
  select nullif(w.default_locale, '') into v_lang from public.workspaces w where w.id = p_deposit.workspace_id;
  v_line := v_inv.lines -> 0;
  v_line := v_line || jsonb_build_object(
    'label', public.arrhes_compensation_line_label(v_service, v_lang), 'amount_cents', -p_amount,
    'vat_percent', 0, 'vat_category', 'O',
    'commercial', ((v_line -> 'commercial') - 'sells') || jsonb_build_object(
      'line_id', md5('session_deposit_compensation:' || p_deposit.id::text)::uuid,
      'unit_price', (v_line #> '{commercial,unit_price}') || jsonb_build_object('basis', 'gross',
        'amount', trim_scale(p_amount::numeric / power(10::numeric, public.currency_minor_digits(p_deposit.currency)))::text),
      'tax_facts', (v_line #> '{commercial,tax_facts}') || jsonb_build_object('category', 'O', 'vat_percent', 0),
      'amounts', (v_line #> '{commercial,amounts}') || jsonb_build_object(
        'net_minor', (-p_amount)::text, 'tax_minor', '0', 'gross_minor', (-p_amount)::text)));
  v_country := coalesce(nullif(v_inv.parties #>> '{seller,country}', ''),
                        (select w.country_code from public.workspaces w where w.id = p_deposit.workspace_id), '');
  v_vat_totals := jsonb_build_array(jsonb_build_object('percent', 0, 'category', 'O', 'gross_cents', -p_amount,
                    'net_cents', -p_amount, 'vat_cents', 0, 'exemption_reason', public.indemnity_vat_reason(v_lang))
                  || public.vat_components_entry(v_country, 0, -p_amount, 0));
  select coalesce(display_name, '') into v_issuer_name from public.profiles where id = p_actor.user_id;
  perform pg_advisory_xact_lock(hashtext(p_deposit.workspace_id::text));
  -- the series the owner set up for credit notes, else the invoices' (as invoice_credit_note_whole_core numbers one)
  v_number := public.next_document_number(p_deposit.workspace_id,
    case when public.feature_effective(p_deposit.workspace_id, 'numberSequences')
              and exists (select 1 from public.number_sequences s
                           where s.workspace_id = p_deposit.workspace_id and s.journal = 'credit_note')
         then 'credit_note' else 'invoice' end);
  v_line := public.invoice_legacy_line_labels(jsonb_build_array(v_line),
    public.invoice_issue_format_locale(p_deposit.workspace_id, v_inv.member_id, v_inv.parties, v_issued));
  -- algorithm 7, over the facts verify_invoice_signature reads back
  v_signature := encode(extensions.digest(convert_to(concat_ws('|',
      v_id::text, v_number, p_deposit.workspace_id::text, v_inv.member_id::text,
      v_inv.member_name, v_inv.member_address, v_inv.workspace_name,
      coalesce(v_inv.workspace_address, ''), v_issuer_name,
      null::text, v_line::text, (-p_amount)::text, v_inv.currency,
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
    (v_id, p_deposit.workspace_id, v_inv.member_id, p_actor.id, v_number, null,
     v_inv.title, v_line, (-p_amount)::int, v_inv.currency,
     v_inv.member_name, v_inv.member_address, v_inv.workspace_name,
     v_inv.workspace_address, v_issuer_name, v_signature,
     null, '', null, v_inv.parties, v_vat_totals,
     'full', 7, 'standalone', v_inv.service_date,
     public.workspace_today(p_deposit.workspace_id), v_inv.id, v_issued);
  return v_id;
end;
$function$
