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
      -- The sum of the customers' page: what may still be collected and what waits, by the one rule of an invoice's balance.
      from (with o as materialized (
                    select i.currency, b.to_collect as still_due, b.waiting as awaiting
                      from public.invoices i
                     cross join lateral public.invoice_balance(i.id) b
                     where i.workspace_id = p_workspace_id and i.voided_at is null
                       and i.settled_by_invoice_id is null and i.total_cents >= 0)
            select o.currency, sum(o.still_due + o.awaiting) as amount, count(*) as n
              from o where o.still_due > 0 or o.awaiting > 0 group by o.currency) t));
end
$function$
