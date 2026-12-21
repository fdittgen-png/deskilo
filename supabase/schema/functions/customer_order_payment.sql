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
             'state', case when x.open_minor <= 0 then 'paid' when x.paid_minor = 0 then 'unpaid' else 'partly' end,
             'invoice_id', x.invoice_id, 'paid_minor', x.paid_minor, 'open_minor', greatest(x.open_minor, 0))
      from (select v.id as invoice_id, p.paid as paid_minor,
                   case when m.status = 'confirmed' and (m.resolution <> 'under_accepted' or m.writeoff_at is not null)
                        then 0 else v.total_cents - p.paid end as open_minor
              from public.customer_order_invoicings i
              join public.invoices v on v.id = i.invoice_id
              left join public.invoice_matches m on m.invoice_id = v.id
              -- an overpayment pays the invoice, no more
              cross join lateral (select case when m.status = 'confirmed' then least(m.paid_cents, v.total_cents)::bigint
                                              else 0::bigint end as paid) p
             where i.order_id = o.id) x),
    jsonb_build_object('state', 'none', 'invoice_id', null, 'paid_minor', 0, 'open_minor', 0));
$function$
