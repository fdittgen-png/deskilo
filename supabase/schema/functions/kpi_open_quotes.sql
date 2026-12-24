-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_open_quotes(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_scope jsonb := public.kpi_overview_scope(p_workspace_id, 'sales.open_quotes', p_from, p_to);
  v_count bigint;
begin
  perform public.require_overview_functions(p_workspace_id, array['customerQuotes']);
  select count(*) into v_count from public.customer_quotes q
   where q.workspace_id = p_workspace_id and q.status = 'sent'
     -- the same rule as the mark "expired" of the quotes' page
     and exists (select 1 from public.customer_quote_revisions r
                  where r.quote_id = q.id and r.status = 'sent' and r.superseded_at is null
                    and r.valid_until >= public.workspace_today(p_workspace_id));
  return public.overview_count_figure('sales.open_quotes', p_from, p_to, v_scope, v_count);
end
$function$
