-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.quote_deposit_draft_lines(p_quote customer_quotes, p_draft_id uuid, p_percent numeric, p_amount bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rev public.customer_quote_revisions;
  v_order_rev public.customer_order_revisions;
  v_order uuid;
  v_typed jsonb;
  v_frozen jsonb;
  v_total bigint;
  v_amount bigint;
  v_currency text;
  v_digits integer;
  v_lang text;
  v_label text;
  v_split jsonb;
  v_taken jsonb;
  v_below bigint;
begin
  select r.* into v_rev from public.customer_quote_decisions d
    join public.customer_quote_revisions r on r.id = d.revision_id where d.quote_id = p_quote.id;
  v_typed := v_rev.lines;
  v_frozen := v_rev.frozen;
  select o.id into v_order from public.customer_orders o
   where o.workspace_id = p_quote.workspace_id and o.origin_quote_id = p_quote.id and o.status = 'confirmed';
  if v_order is not null then
    v_order_rev := public.customer_order_in_force(v_order);
    v_typed := v_order_rev.lines;
    v_frozen := v_order_rev.frozen;
  end if;
  v_total := (v_frozen #>> '{totals,total_cents}')::bigint;
  if (p_percent is null) = (p_amount is null) then
    perform public.refuse('DKQ06', jsonb_build_object('field', 'amount'), 'a deposit is a share or an amount');
  end if;
  if p_percent is not null and (p_percent <= 0 or p_percent >= 100 or scale(trim_scale(p_percent)) > 2) then
    perform public.refuse('DKQ06', jsonb_build_object('field', 'percent'), 'the share of a deposit is above 0 and below 100');
  end if;
  v_amount := coalesce(p_amount, round(v_total * p_percent / 100)::bigint);
  v_taken := public.order_deposits_taken(v_order, p_quote.id);
  v_below := least(v_total, v_total + 1 - (select coalesce(sum((t ->> 'gross_minor')::bigint), 0) from jsonb_array_elements(v_taken) t));
  if v_amount <= 0 or v_amount >= v_below then
    perform public.refuse('DKQ06', jsonb_build_object('field', 'amount', 'below', v_below),
                          'a deposit is above zero and below the total');
  end if;
  select w.currency_code, public.document_language_for(w.id, p_quote.subject_member_id) into v_currency, v_lang
    from public.workspaces w where w.id = p_quote.workspace_id;
  v_digits := public.currency_minor_digits(v_currency);
  v_label := public.deposit_document_label(public.quote_deposit_subject(p_quote.reference, p_percent, v_lang), v_lang,
               public.quote_deposit_is_arrhes(p_quote.workspace_id, p_quote.subject_member_id));
  v_split := public.deposit_split(p_quote.workspace_id, v_frozen -> 'lines', v_typed, v_amount, v_taken);
  return jsonb_build_object('amount_minor', v_amount, 'split', v_split, 'lines', (
    select jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
             'line_id', md5('quote_deposit:' || p_draft_id::text || ':' || s.o)::uuid,
             'description', v_label, 'quantity', '1',
             'unit_price', trim_scale((s.p ->> 'gross_minor')::numeric / power(10::numeric, v_digits))::text,
             'basis', 'gross', 'base_quantity', '1', 'supply', s.p ->> 'supply', 'sells', s.p ->> 'sells', 'vat_rate_id', s.p ->> 'vat_rate_id',
             'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'H87'),
             -- the share is kept here until the deposit is issued; the invoice's line says role and kind only
             'deposit', jsonb_build_object('role', 'asked', 'for', s.p ->> 'for', 'percent', trim_scale(p_percent),
               'charges', case when v_split @> '[{"for": "goods"}]'::jsonb then 'goods' end))) order by s.o)
      from jsonb_array_elements(v_split) with ordinality s (p, o)));
end
$function$
