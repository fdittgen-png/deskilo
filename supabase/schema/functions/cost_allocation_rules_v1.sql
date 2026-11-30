-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.cost_allocation_rules_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not public.kpi_readable(p_workspace_id, 'finance.cost_allocation') then
    raise exception 'not allowed to read the cost allocation' using errcode = '42501';
  end if;
  if not public.feature_effective(p_workspace_id, 'purchaseAnalytics') then
    raise exception 'the purchase figures are not enabled for this workspace' using errcode = '42501';
  end if;
  return coalesce((select jsonb_agg(public.cost_allocation_rule_json(r)
                                    order by r.rule_id, r.revision desc)
                     from public.bi_cost_allocation_rules r
                    where r.workspace_id = p_workspace_id), '[]'::jsonb);
end;
$function$
