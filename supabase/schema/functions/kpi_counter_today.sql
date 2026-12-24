-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_counter_today(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_scope jsonb := public.kpi_overview_scope(p_workspace_id, 'sales.counter_today', p_from, p_to);
  v_today date := public.workspace_today(p_workspace_id);
begin
  perform public.require_overview_functions(p_workspace_id, array['counterReceipts']);
  return public.overview_money_figure('sales.counter_today', p_from, p_to, v_scope, (
    select jsonb_agg(jsonb_build_object('currency', t.currency, 'amount_minor', t.amount::text, 'count', t.n))
      -- the sales as the day's report of the till adds them; a correction stands in that report on its own
      from (select r.currency, sum(r.total_minor) as amount, count(*) as n
              from public.workspaces w
             cross join lateral (select coalesce(nullif(w.timezone, ''), 'UTC') as tz) z
              join public.counter_receipts r on r.workspace_id = w.id
             where w.id = p_workspace_id and r.state = 'finalized' and r.kind = 'sale'
               and r.finalized_at >= v_today::timestamp at time zone z.tz
               and r.finalized_at < (v_today + 1)::timestamp at time zone z.tz
             group by r.currency) t));
end
$function$
