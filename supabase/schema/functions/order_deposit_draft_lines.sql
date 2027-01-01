-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_deposit_draft_lines(p_order customer_orders, p_draft_id uuid, p_percent numeric, p_amount bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rev public.customer_order_revisions := public.order_revision_confirmed(p_order.id);
  v_total bigint := (v_rev.frozen #>> '{totals,total_cents}')::bigint;
  v_taken jsonb := public.order_deposits_taken(p_order.id, p_order.origin_quote_id);
  v_left bigint;
  v_amount bigint;
  v_digits int;
  v_lang text;
  v_word text;
  v_subject text;
  v_label text;
  v_split jsonb;
begin
  if (p_percent is null) = (p_amount is null) then
    perform public.refuse('DKQ06', jsonb_build_object('field', 'amount'), 'a deposit is a share or an amount');
  end if;
  if p_percent is not null and (p_percent <= 0 or p_percent >= 100 or scale(trim_scale(p_percent)) > 2) then
    perform public.refuse('DKQ06', jsonb_build_object('field', 'percent'), 'the share of a deposit is above 0 and below 100');
  end if;
  v_left := v_total - (select coalesce(sum((t ->> 'gross_minor')::bigint), 0) from jsonb_array_elements(v_taken) t);
  v_amount := coalesce(p_amount, round(v_total * p_percent / 100)::bigint);
  -- an order amended below what came in: the issuer names it like anything else it misses, and the payment stays a credit
  if v_amount > v_left then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'deposit_exceeds';
  end if;
  if v_amount <= 0 then
    perform public.refuse('DKQ06', jsonb_build_object('field', 'amount', 'below', v_left), 'a deposit is above zero');
  end if;
  select public.currency_minor_digits(w.currency_code), public.document_language_for(w.id, p_order.subject_member_id) into v_digits, v_lang
    from public.workspaces w where w.id = p_order.workspace_id;
  -- null for the words in English, whose share is written with a point
  v_word := '{"fr": "commande ", "de": "Auftrag ", "es": "pedido ", "it": "ordine "}'::jsonb ->> lower(left(coalesce(v_lang, 'en'), 2));
  v_subject := coalesce(v_word, 'order ') || p_order.reference;
  if p_percent is not null then
    v_subject := v_subject || ' (' || case when v_word is not null
      then replace(trim_scale(p_percent)::text, '.', ',') else trim_scale(p_percent)::text end || ' %)';
  end if;
  v_label := public.deposit_document_label(v_subject, v_lang, public.quote_deposit_is_arrhes(p_order.workspace_id, p_order.subject_member_id));
  v_split := public.deposit_split(p_order.workspace_id, v_rev.frozen -> 'lines', v_rev.lines, v_amount, v_taken);
  return jsonb_build_object('amount_minor', v_amount, 'split', v_split, 'lines', (
    select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
             'line_id', md5('order_deposit:' || p_draft_id::text || ':' || s.o)::uuid,
             'description', v_label, 'quantity', '1',
             'unit_price', trim_scale((s.p ->> 'gross_minor')::numeric / power(10::numeric, v_digits))::text,
             'basis', 'gross', 'base_quantity', '1', 'supply', s.p ->> 'supply', 'sells', s.p ->> 'sells', 'vat_rate_id', s.p ->> 'vat_rate_id',
             'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'H87'),
             'deposit', jsonb_build_object('role', 'asked', 'for', s.p ->> 'for', 'percent', trim_scale(p_percent),
               'charges', case when v_split @> '[{"for": "goods"}]'::jsonb then 'goods' end))) order by s.o)
      from jsonb_array_elements(v_split) with ordinality s (p, o)));
end
$function$
