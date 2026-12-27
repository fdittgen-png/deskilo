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
  v_lines jsonb;
begin
  if v_quote is null and p_draft.origin_order_id is not null then
    select o.origin_quote_id into v_quote from public.customer_orders o
     where o.workspace_id = p_draft.workspace_id and o.id = p_draft.origin_order_id;
  end if;
  if v_quote is not null then v_d := public.quote_deposit_standing(v_quote); end if;
  if v_d.id is null then return '{"lines": [], "missing": []}'::jsonb; end if;
  -- its invoice and its payment are held until this invoice stands, then read again: a payment taken back, a credit note
  -- or a void at the same moment is either seen here or waits. A preview gives them free with the block it rolls back.
  perform 1 from public.invoices i where i.id = v_d.invoice_id for update;
  perform 1 from public.invoice_matches x where x.invoice_id = v_d.invoice_id for update;
  v_d := public.quote_deposit_standing(v_quote);
  if v_d.id is null then return '{"lines": [], "missing": []}'::jsonb; end if;
  if public.invoice_settled_cents(v_d.invoice_id) < (select i.total_cents from public.invoices i where i.id = v_d.invoice_id) then
    return '{"lines": [], "missing": ["deposit_unpaid"]}'::jsonb;
  end if;
  if v_d.currency is distinct from p_currency then return '{"lines": [], "missing": ["currency"]}'::jsonb; end if;
  select * into v_inv from public.invoices i where i.id = v_d.invoice_id;
  select public.deposit_deduction_label(v_inv.number, nullif(w.default_locale, ''),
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
    into v_lines
    from jsonb_array_elements(v_inv.lines) with ordinality x (l, o)
    cross join lateral (
      select (x.l #>> '{commercial,amounts,net_minor}')::bigint + coalesce(sum((c #>> '{commercial,amounts,net_minor}')::bigint), 0)::bigint as net,
             (x.l #>> '{commercial,amounts,tax_minor}')::bigint + coalesce(sum((c #>> '{commercial,amounts,tax_minor}')::bigint), 0)::bigint as tax,
             (x.l #>> '{commercial,amounts,gross_minor}')::bigint + coalesce(sum((c #>> '{commercial,amounts,gross_minor}')::bigint), 0)::bigint as gross
        from public.invoices n cross join lateral jsonb_array_elements(n.lines) c
       where n.workspace_id = v_inv.workspace_id and n.credit_of_invoice_id = v_inv.id and n.voided_at is null
         and c #>> '{commercial,credits_line_id}' = x.l #>> '{commercial,line_id}') r
   where r.gross <> 0 or r.net <> 0;
  if p_lines is not null and exists (
       select 1 from jsonb_array_elements(p_lines || v_lines) l
        group by (l ->> 'vat_percent')::numeric, l ->> 'vat_category'
       having sum((l #>> '{commercial,amounts,gross_minor}')::bigint) < 0
           or sum((l #>> '{commercial,amounts,net_minor}')::bigint) < 0) then
    return '{"lines": [], "missing": ["deposit_exceeds"]}'::jsonb;
  end if;
  return jsonb_build_object('lines', v_lines, 'missing', '[]'::jsonb);
end
$function$
