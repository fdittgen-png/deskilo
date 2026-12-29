-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_payment(o customer_orders)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select coalesce((
    select jsonb_build_object(
             -- given up is a word of its own: such an order was never paid, and nothing is asked for it any more
             'state', case when x.voided then 'void'
                           when x.open_minor > 0 then case when x.paid_minor = 0 then 'unpaid' else 'partly' end
                           when x.credited > 0 and x.owed <= 0 then 'credited'
                           when x.given_up > 0 then 'given_up' else 'paid' end,
             'invoice_id', x.invoice_id, 'paid_minor', x.paid_minor, 'open_minor', x.open_minor, 'given_up_minor', x.given_up)
      from (select v.id as invoice_id, v.voided_at is not null as voided, b.credited, b.total as owed, b.given_up,
                   -- an overpayment pays what is owed, no more
                   case when v.voided_at is null then greatest(least(b.paid, b.total), 0) else 0 end as paid_minor,
                   -- a payment that waits for its approval has paid nothing yet: it is open
                   case when v.voided_at is null then greatest(b.total - b.paid - b.given_up, 0) else 0 end as open_minor
              from public.customer_order_invoicings i
              join public.invoices v on v.id = i.invoice_id
             cross join lateral public.invoice_balance(v.id) b
             where i.order_id = o.id) x),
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
