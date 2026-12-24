-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_open_payables(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_scope jsonb := public.kpi_overview_scope(p_workspace_id, 'purchases.open_payables', p_from, p_to);
begin
  perform public.require_overview_functions(p_workspace_id, array['purchases']);
  return public.overview_money_figure('purchases.open_payables', p_from, p_to, v_scope, (
    select jsonb_agg(jsonb_build_object('currency', t.currency, 'amount_minor', t.amount::text, 'count', t.n))
      from (select o.currency, sum(o.remaining) as amount, count(*) as n
              from (select ob.currency, ob.amount_cents - coalesce(p.paid, 0) as remaining
                      from public.purchase_obligations ob
                      left join lateral (select sum(a.amount_cents) as paid
                                           from public.purchase_settlement_allocations a
                                          where a.workspace_id = ob.workspace_id and a.obligation_id = ob.id) p on true
                     where ob.workspace_id = p_workspace_id and ob.state <> 'cancelled'
                       -- what an invoice of the person took off is settled, as on the page of the purchases
                       and public.purchase_obligation_invoice(ob) is null) o
             where o.remaining > 0 group by o.currency) t));
end
$function$
