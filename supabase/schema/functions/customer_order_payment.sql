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
             'state', case when x.voided then 'void'
                           when x.credited > 0 and x.owed <= 0 then 'credited'
                           when x.open_minor <= 0 then 'paid' when x.paid_minor = 0 then 'unpaid' else 'partly' end,
             'invoice_id', x.invoice_id, 'paid_minor', x.paid_minor, 'open_minor', greatest(x.open_minor, 0))
      from (select v.id as invoice_id, v.voided_at is not null as voided, c.credited, w.owed, p.paid as paid_minor,
                   case when v.voided_at is not null
                             or (m.status = 'confirmed' and (m.resolution <> 'under_accepted' or m.writeoff_at is not null))
                        then 0 else w.owed - p.paid end as open_minor
              from public.customer_order_invoicings i
              join public.invoices v on v.id = i.invoice_id
              left join public.invoice_matches m on m.invoice_id = v.id
              -- a credit note's total is negative; one that was itself cancelled credits nothing
              cross join lateral (select coalesce(-sum(n.total_cents), 0)::bigint as credited from public.invoices n
                                   where n.workspace_id = v.workspace_id and n.credit_of_invoice_id = v.id
                                     and n.voided_at is null) c
              cross join lateral (select v.total_cents - c.credited as owed) w
              -- an overpayment pays what is owed, no more
              cross join lateral (select case when v.voided_at is null and m.status = 'confirmed'
                                              then greatest(least(m.paid_cents, w.owed), 0)::bigint
                                              else 0::bigint end as paid) p
             where i.order_id = o.id) x),
    jsonb_build_object('state', 'none', 'invoice_id', null, 'paid_minor', 0, 'open_minor', 0))
  || (select jsonb_build_object(
               'advance_minor', coalesce(sum(a.left_minor), 0),
               -- one that counts and has no credit yet awaits its confirmation
               'advance_pending_minor', coalesce(sum(a.counted_minor) filter (where a.payment_id is null), 0),
               'advances', coalesce(jsonb_agg(jsonb_build_object('payment_id', a.payment_id, 'left_minor', a.left_minor)
                                              order by a.recorded_at, a.payment_id)
                                    filter (where a.left_minor > 0), '[]'::jsonb))
        from public.customer_order_advances(o) a) || public.order_deposits_json(o);
$function$
