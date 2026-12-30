-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_credit_note_lines_core(p_workspace_id uuid, p_invoice_id uuid, p_request_id uuid, p_lines jsonb, p_actor members, p_reason text DEFAULT NULL::text, p_goods jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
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
  v_issued timestamptz := public.business_now(p_workspace_id);
  v_dec constant text := '^[0-9]{1,12}(\.[0-9]{1,6})?$';
begin
  v_digest := encode(sha256(convert_to((jsonb_build_object(
    'invoice_id', p_invoice_id, 'lines', coalesce(p_lines, 'null'::jsonb))
    || jsonb_strip_nulls(jsonb_build_object('reason', nullif(btrim(p_reason), ''), 'goods', p_goods)))::text, 'UTF8')), 'hex');
  v_id := public.financial_receipt_replay_v1(p_workspace_id, p_actor.id, p_request_id, 'invoice_credit_note', v_digest);
  if v_id is not null then
    select number into v_number from public.invoices where id = v_id;
    return jsonb_build_object('invoice_id', v_id, 'number', v_number, 'replayed', true);
  end if;
  perform public.interworkspace_hold_source(p_workspace_id, 'invoice', p_invoice_id);
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into v_inv from public.invoices i
   where i.id = p_invoice_id and i.workspace_id = p_workspace_id for update;
  if v_inv.id is null or v_inv.source <> 'standalone' or v_inv.total_cents <= 0 or v_inv.credit_of_invoice_id is not null then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'not_creditable';
  end if;
  if v_inv.voided_at is not null then
    raise exception 'invoice already voided' using errcode = 'DKI03', detail = '{"reason": "voided"}';
  end if;
  if public.deposit_deducted_by(p_invoice_id) is not null then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'deposit_deducted:' || public.deposit_deducted_by(p_invoice_id);
  end if;
  if p_goods is not null then
    if coalesce(p_goods ->> 'to', '') not in ('origin', 'place', 'customer') then
      raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'goods';
    end if;
    if p_goods ->> 'to' = 'place' and not exists (
         select 1 from public.stock_locations l
          where l.workspace_id = p_workspace_id and l.id::text = lower(p_goods ->> 'location_id') and l.active
            and not public.stock_place_is_virtual(l.id)) then
      raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'goods_place';
    end if;
    p_goods := jsonb_strip_nulls(jsonb_build_object('to', p_goods ->> 'to',
      'location_id', case when p_goods ->> 'to' = 'place' then lower(p_goods ->> 'location_id') end));
  end if;
  v_inv.parties := v_inv.parties - 'delivery_term';
  p_reason := nullif(btrim(p_reason), '');
  if char_length(p_reason) > 300 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'reason_too_long';
  end if;
  if p_reason is not null then
    v_inv.parties := coalesce(v_inv.parties, '{}'::jsonb) || jsonb_build_object('correction_reason', p_reason);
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

  if public.credit_note_lacks_deposit_line(v_inv, v_lines) then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'deposit_line';
  end if;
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
     kind, signature_algo, source, service_date, due_on, credit_of_invoice_id, issued_at, credit_goods)
  values
    (v_id, p_workspace_id, v_inv.member_id, p_actor.id, v_number, null,
     v_inv.title, v_lines, v_total::int, v_inv.currency,
     v_inv.member_name, v_inv.member_address, v_inv.workspace_name,
     v_inv.workspace_address, v_issuer_name, v_signature,
     null, '', null, v_inv.parties, v_vat_totals,
     'full', 7, 'standalone', v_inv.service_date, v_today, p_invoice_id, v_issued, p_goods);

  perform public.invoice_credit_goods_return(p_workspace_id, p_actor.id, p_invoice_id, v_id);

  insert into public.financial_command_receipts
    (workspace_id, actor_member_id, request_id, command_kind, payload_digest, state, invoice_id, subject_invoice_id)
  values (p_workspace_id, p_actor.id, p_request_id, 'invoice_credit_note', v_digest, 'applied', v_id, p_invoice_id);
  return jsonb_build_object('invoice_id', v_id, 'number', v_number, 'replayed', false);
end;
$function$
