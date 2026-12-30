-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_credit_note_whole_core(p_workspace_id uuid, p_invoice_id uuid, p_actor members, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
  v_issued timestamptz := public.business_now(p_workspace_id);
begin
  v_digest := encode(sha256(convert_to(jsonb_build_object('invoice_id', p_invoice_id, 'whole', true)::text, 'UTF8')), 'hex');
  v_id := public.financial_receipt_replay_v1(p_workspace_id, p_actor.id, p_request_id, 'invoice_credit_note', v_digest);
  if v_id is not null then
    return v_id;
  end if;
  perform public.interworkspace_hold_source(p_workspace_id, 'invoice', p_invoice_id);
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into v_inv from public.invoices i where i.id = p_invoice_id and i.workspace_id = p_workspace_id for update;
  if v_inv.id is null or v_inv.source <> 'standalone' or v_inv.total_cents <= 0 or v_inv.credit_of_invoice_id is not null
     or v_inv.voided_at is not null
     or exists (select 1 from public.invoices c where c.workspace_id = p_workspace_id and c.credit_of_invoice_id = p_invoice_id
                                                  and c.voided_at is null) then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'not_creditable';
  end if;
  if public.deposit_deducted_by(p_invoice_id) is not null then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'deposit_deducted:' || public.deposit_deducted_by(p_invoice_id);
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
  v_inv.parties := v_inv.parties - 'delivery_term';
  v_seller_country := coalesce(nullif(v_inv.parties #>> '{seller,country}', ''),
                               (select w.country_code from public.workspaces w where w.id = p_workspace_id), '');
  -- the breakdown is the sum of the credit's lines per rate and category, with the invoice's own exemption wording
  select coalesce(jsonb_agg(jsonb_build_object(
           'percent', g.pct, 'category', g.cat,
           'gross_cents', g.gross, 'net_cents', g.net, 'vat_cents', g.gross - g.net)
         || public.vat_components_entry(v_seller_country, g.pct, g.net, g.gross - g.net,
           coalesce((v_inv.lines #>> '{0,commercial,tax_facts,tax_point}')::date, v_inv.service_date))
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
  -- no profile behind the acting record (a guest's purchase): the business's name as the corrected invoice froze it
  if not found then
    v_issuer_name := v_inv.workspace_name;
  end if;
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
$function$
