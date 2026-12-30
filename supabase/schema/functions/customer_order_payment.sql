-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_payment(o customer_orders)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select coalesce((
    -- the state follows the invoice that collects the money, the amounts are those of the order's own invoice
    select jsonb_build_object(
             'state', s.state, 'invoice_id', i.invoice_id, 'paid_minor', s.paid, 'open_minor', s.open, 'given_up_minor', s.given_up)
             || jsonb_strip_nulls(jsonb_build_object('collective', public.invoice_collective_json(i.invoice_id)))
      from public.customer_order_invoicings i
     cross join lateral public.invoice_standing(i.invoice_id) s
     where i.order_id = o.id),
    jsonb_build_object('state', 'none', 'invoice_id', null, 'paid_minor', 0, 'open_minor', 0, 'given_up_minor', 0))
  || (select jsonb_build_object(
               'advance_minor', coalesce(sum(a.left_minor), 0),
               -- one that counts and has no credit yet awaits its confirmation
               'advance_pending_minor', coalesce(sum(a.counted_minor) filter (where a.payment_id is null), 0),
               'advances', coalesce(jsonb_agg(jsonb_build_object('payment_id', a.payment_id, 'left_minor', a.left_minor)
                                              order by a.recorded_at, a.payment_id)
                                    filter (where a.left_minor > 0), '[]'::jsonb))
        from public.customer_order_advances(o) a) || public.order_deposits_json(o);
$function$
