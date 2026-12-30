-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_deposits_json(p_order customer_orders)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'deposits', coalesce((select jsonb_agg(jsonb_build_object(
        'invoice_id', i.id, 'number', i.number, 'amount_minor', i.total_cents, 'vat_minor', i.total_cents - (select sum(public.invoice_line_net_cents(l)) from jsonb_array_elements(i.lines) l),
        'due_minor', b.open, 'given_up_minor', b.given_up, 'from_payment', d.payment_ledger_id is not null,
        'asked_on', (d.asked_at at time zone w.timezone)::date) || jsonb_strip_nulls(jsonb_build_object('collective', public.invoice_collective_json(i.id))) order by d.asked_at, d.id)
      from public.order_deposits_standing(p_order.id, p_order.origin_quote_id) d
      join public.invoices i on i.id = d.invoice_id join public.workspaces w on w.id = d.workspace_id
     cross join lateral public.invoice_standing(i.id) b), '[]'::jsonb),
    -- whether a payment that is confirmed now makes its deposit invoice: the page says so while one waits
    'deposits_apply', public.order_deposit_applies(p_order),
    'deposits_none_reason', public.order_deposit_none_reason(p_order.workspace_id, public.workspace_today(p_order.workspace_id)),
    'deposits_missing', coalesce((select jsonb_agg(jsonb_build_object('payment_id', a.payment_id, 'amount_minor', a.left_minor,
        'missing', to_jsonb(string_to_array(p.deposit_missing, ','))) order by a.recorded_at, a.payment_id)
      from public.customer_order_advances(p_order) a join public.customer_order_payments p on p.event_id = a.event_id
     where p.deposit_missing is not null and a.left_minor > 0), '[]'::jsonb))
$function$
