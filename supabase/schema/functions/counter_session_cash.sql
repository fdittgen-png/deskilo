-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_session_cash(p_session_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'float_minor', s.float_minor,
    'cash_sales_minor', coalesce((select sum(t.amount_minor) from public.counter_tenders t join public.counter_receipts r on r.id = t.receipt_id
                                   where r.till_session_id = s.id and r.state = 'finalized' and r.kind = 'sale' and t.kind = 'cash' and t.state = 'accepted'), 0),
    'cash_refunds_minor', coalesce((select sum(f.amount_minor) from public.counter_refunds f where f.till_session_id = s.id and f.kind = 'cash'), 0),
    'paid_in_minor', coalesce((select sum(e.amount_minor) from public.counter_cash_entries e where e.session_id = s.id and e.kind = 'paid_in'), 0),
    'paid_out_minor', coalesce((select sum(e.amount_minor) from public.counter_cash_entries e where e.session_id = s.id and e.kind = 'paid_out'), 0),
    'offline_refused_cash_minor', coalesce((select sum(o.cash_given_minor - o.change_minor) from public.counter_offline_sales o
                                              where o.till_session_id = s.id and o.state = 'refused'), 0),
    -- #4970: the cash of invoices paid at this till, less the payments reversed here
    'cash_invoice_payments_minor', public.counter_session_invoice_cash(s.id),
    'unresolved_card_minor', coalesce((select sum(t.amount_minor) from public.counter_tenders t join public.counter_receipts r on r.id = t.receipt_id
                                        where r.till_session_id = s.id and t.kind = 'card' and t.state in ('requested', 'unknown')), 0))
         || jsonb_build_object('expected_minor',
              s.float_minor
              + coalesce((select sum(t.amount_minor) from public.counter_tenders t join public.counter_receipts r on r.id = t.receipt_id
                           where r.till_session_id = s.id and r.state = 'finalized' and r.kind = 'sale' and t.kind = 'cash' and t.state = 'accepted'), 0)
              + public.counter_session_invoice_cash(s.id)
              - coalesce((select sum(f.amount_minor) from public.counter_refunds f where f.till_session_id = s.id and f.kind = 'cash'), 0)
              + coalesce((select sum(o.cash_given_minor - o.change_minor) from public.counter_offline_sales o
                           where o.till_session_id = s.id and o.state = 'refused'), 0)
              + coalesce((select sum(e.amount_minor) from public.counter_cash_entries e where e.session_id = s.id and e.kind = 'paid_in'), 0)
              - coalesce((select sum(e.amount_minor) from public.counter_cash_entries e where e.session_id = s.id and e.kind = 'paid_out'), 0))
    from public.counter_till_sessions s where s.id = p_session_id
$function$
