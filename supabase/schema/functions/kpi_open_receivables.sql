-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_open_receivables(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_scope jsonb := public.kpi_overview_scope(p_workspace_id, 'sales.open_receivables', p_from, p_to);
begin
  perform public.require_overview_functions(p_workspace_id, array['invoicing']);
  return public.overview_money_figure('sales.open_receivables', p_from, p_to, v_scope, (
    select jsonb_agg(jsonb_build_object('currency', t.currency, 'amount_minor', t.amount::text, 'count', t.n))
      -- The sum of the customers' page (still due, and what waits for a confirmation), without the rest that page asks
      -- of every invoice for its lists: one question less for each of some thousand invoices.
      from (with o as materialized (
                    select i.currency, public.invoice_still_due_cents(i.id) as still_due,
                           coalesce(p.pending, 0) + case when m.status = 'pending' and not coalesce(p.of_match, false)
                                                         then coalesce(m.paid_cents, 0) else 0 end as awaiting
                      from public.invoices i
                      left join lateral (select x.status, x.paid_cents, x.event_id from public.invoice_matches x
                                          where x.invoice_id = i.id order by x.matched_at desc limit 1) m on true
                      left join lateral (select sum(y.amount_cents) filter (where e.status = 'pending') as pending,
                                                bool_or(y.event_id = m.event_id) as of_match
                                           from public.invoice_match_payments y join public.events e on e.id = y.event_id
                                          where y.invoice_id = i.id) p on true
                     where i.workspace_id = p_workspace_id and i.voided_at is null
                       and i.settled_by_invoice_id is null and i.total_cents >= 0)
            select o.currency, sum(o.still_due + o.awaiting) as amount, count(*) as n
              from o where o.still_due > 0 or o.awaiting > 0 group by o.currency) t));
end
$function$
