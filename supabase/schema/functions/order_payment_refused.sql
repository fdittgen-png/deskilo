-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_payment_refused(p_order customer_orders, p_amount bigint)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rev public.customer_order_revisions := public.order_revision_confirmed(p_order.id);
  v_left bigint;
begin
  if p_order.order_type = 'return' then
    raise exception 'a return order is not paid' using errcode = 'DKQ11';
  end if;
  if exists (select 1 from public.customer_order_invoicings i cross join lateral public.invoice_standing(i.invoice_id) s
              where i.order_id = p_order.id and s.collector_id is not null) then
    perform public.refuse('DKQ03', (select jsonb_build_object('reason', 'collected') || public.invoice_collective_json(i.invoice_id)
                                      from public.customer_order_invoicings i where i.order_id = p_order.id),
      'the invoice of this order is in a collective invoice: record the payment there');
  end if;
  if p_order.status <> 'confirmed' or exists (select 1 from public.customer_order_invoicings i where i.order_id = p_order.id) then
    raise exception 'only a confirmed order without an invoice takes a payment in advance' using errcode = 'DKQ03';
  end if;
  -- a payment is in the business's currency, and an amount is never converted
  if upper(public.customer_order_revision_currency(v_rev))
     is distinct from (select upper(w.currency_code) from public.workspaces w where w.id = p_order.workspace_id) then
    raise exception 'the order is in another currency than the business takes payments in'
      using errcode = 'DKQ06', detail = 'currency';
  end if;
  -- the money of a deposit is recorded on its own invoice: never a second document for the same money
  perform public.order_deposit_unpaid_refused(p_order);
  v_left := greatest(coalesce((v_rev.frozen #>> '{totals,total_cents}')::bigint, 0) - public.customer_order_prepaid_minor(p_order), 0);
  if p_amount > v_left then
    raise exception 'the payments of an order do not pass its total' using errcode = 'DKC18', detail = v_left::text;
  end if;
end
$function$
