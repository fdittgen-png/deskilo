-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.provider_settlement_cost_set(p_workspace_id uuid, p_provider text, p_settlement_id text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object(
           'period', c.period, 'method', c.method, 'description', c.description,
           'cost_count', c.cost_count, 'amount_net_cents', c.amount_net_cents, 'currency', c.currency)
         order by c.period, c.method, c.description, c.currency), '[]'::jsonb)
    from public.provider_settlement_costs c
   where c.workspace_id = p_workspace_id and c.provider = p_provider and c.settlement_id = p_settlement_id
$function$
