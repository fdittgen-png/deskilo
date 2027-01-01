-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.standalone_invoice_deposit_lines(p_draft standalone_invoice_drafts, p_lines jsonb, p_currency text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_quote uuid := p_draft.origin_quote_id;
  v_d public.customer_quote_deposits;
  v_inv public.invoices;
  v_label text;
  v_lines jsonb := '[]'::jsonb;
  v_part jsonb;
  v_count int := 0;
  v_pairs jsonb;
  v_corrected jsonb := '[]'::jsonb; -- the lines that take off a deposit of another rate where the new one applies to the whole sale
begin
  if v_quote is null and p_draft.origin_order_id is not null then
    select o.origin_quote_id into v_quote from public.customer_orders o
     where o.workspace_id = p_draft.workspace_id and o.id = p_draft.origin_order_id;
  end if;
  -- the invoices and the payments of the deposits are held until this invoice stands, then read again: a payment taken back,
  -- a credit note or a void at the same moment is either seen here or waits. A preview gives them free with its block.
  perform 1 from public.invoices i
   where i.id in (select x.id from public.order_deposits_standing(p_draft.origin_order_id, v_quote) d
                   cross join lateral public.invoice_standing(d.invoice_id) s
                   cross join lateral unnest(array[d.invoice_id, s.collector_id]) x(id)) order by i.id for update;
  perform 1 from public.invoice_matches x
   where x.invoice_id in (select c.id from public.order_deposits_standing(p_draft.origin_order_id, v_quote) d
                          cross join lateral public.invoice_standing(d.invoice_id) s
                          cross join lateral unnest(array[d.invoice_id, s.collector_id]) c(id)) order by x.invoice_id for update;
  for v_d in select * from public.order_deposits_standing(p_draft.origin_order_id, v_quote) d order by d.asked_at, d.id loop
    v_count := v_count + 1;
    if (select b.open > 0 from public.invoice_standing(v_d.invoice_id) b) then
      return '{"lines": [], "missing": ["deposit_unpaid"]}'::jsonb;
    end if;
    if v_d.currency is distinct from p_currency then return '{"lines": [], "missing": ["currency"]}'::jsonb; end if;
    select * into v_inv from public.invoices i where i.id = v_d.invoice_id;
    select public.deposit_deduction_label(v_inv.number, public.document_language_for(w.id, p_draft.subject_member_id),
             public.quote_deposit_is_arrhes(w.id, p_draft.subject_member_id))
      into v_label from public.workspaces w where w.id = p_draft.workspace_id;
    -- each line of the deposit invoice less what its live credit notes gave back, their amounts being below zero; the price
    -- is below zero, not the quantity, so a credit note of the final invoice can still give the line back whole
    select coalesce(jsonb_agg((x.l - 'text') || jsonb_build_object('label', v_label, 'amount_cents', -r.gross,
             'commercial', ((x.l -> 'commercial') - 'description') || jsonb_build_object(
               'line_id', md5('deposit_deducted:' || p_draft.id::text || ':' || (x.l #>> '{commercial,line_id}'))::uuid,
               'unit_price', (x.l #> '{commercial,unit_price}') || jsonb_build_object('amount',
                 trim_scale(-r.gross::numeric / power(10::numeric, public.currency_minor_digits(v_d.currency)))::text),
               'amounts', (x.l #> '{commercial,amounts}') || jsonb_build_object(
                 'net_minor', (-r.net)::text, 'tax_minor', (-r.tax)::text, 'gross_minor', (-r.gross)::text),
               'deposit', jsonb_strip_nulls(jsonb_build_object('role', 'deducted', 'for', x.l #>> '{commercial,deposit,for}',
                                             'charges', x.l #>> '{commercial,deposit,charges}', 'invoice_id', v_inv.id)))) order by x.o), '[]'::jsonb)
      into v_part
      from jsonb_array_elements(v_inv.lines) with ordinality x (l, o)
      cross join lateral (
        select (x.l #>> '{commercial,amounts,net_minor}')::bigint + coalesce(sum((c #>> '{commercial,amounts,net_minor}')::bigint), 0)::bigint as net,
               (x.l #>> '{commercial,amounts,tax_minor}')::bigint + coalesce(sum((c #>> '{commercial,amounts,tax_minor}')::bigint), 0)::bigint as tax,
               (x.l #>> '{commercial,amounts,gross_minor}')::bigint + coalesce(sum((c #>> '{commercial,amounts,gross_minor}')::bigint), 0)::bigint as gross
          from public.invoices n cross join lateral jsonb_array_elements(n.lines) c
         where n.workspace_id = v_inv.workspace_id and n.credit_of_invoice_id = v_inv.id and n.voided_at is null
           and c #>> '{commercial,credits_line_id}' = x.l #>> '{commercial,line_id}') r
     where r.gross <> 0 or r.net <> 0;
    v_lines := v_lines || v_part;
  end loop;
  if p_lines is not null and v_count > 0 then
    v_pairs := public.deposit_rate_pairs(p_draft, p_lines, v_lines, p_currency);
    if v_pairs is null then return '{"lines": [], "missing": ["deposit_exceeds"]}'::jsonb; end if;
    if jsonb_typeof(v_pairs) = 'object' then
      v_corrected := v_pairs -> 'corrected';
      -- the sale became cheaper than what was paid for it: that is money to give back, not an invoice
      if (select sum((l #>> '{commercial,amounts,gross_minor}')::bigint) from jsonb_array_elements(p_lines || v_lines) l) < 0 then
        return '{"lines": [], "missing": ["deposit_exceeds"]}'::jsonb;
      end if;
    else
      v_lines := v_pairs || v_lines;
    end if;
  end if;
  if p_lines is not null and exists (
       select 1 from jsonb_array_elements(p_lines || v_lines) l
        -- the group of an old rate comes out below zero there, by exactly the deposit it takes off
        where not v_corrected @> jsonb_build_array(coalesce(l #> '{commercial,line_id}', 'null'::jsonb))
        group by (l ->> 'vat_percent')::numeric, l ->> 'vat_category'
       having sum((l #>> '{commercial,amounts,gross_minor}')::bigint) < 0
           -- net and tax are rounded for each deposit: together they may pass the order's by a cent for each
           or sum((l #>> '{commercial,amounts,net_minor}')::bigint) < -v_count) then
    return '{"lines": [], "missing": ["deposit_exceeds"]}'::jsonb;
  end if;
  return jsonb_build_object('lines', v_lines, 'missing', '[]'::jsonb);
end
$function$
