-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_rate_in_force(p_workspace_id uuid, p_item_id uuid, p_param text)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select r.id
    from public.services s
    join public.vat_rates r on r.workspace_id = s.workspace_id
     and r.id::text = nullif(public.item_effective_core(s.id) #>> array['parameters', p_param, 'value'], 'null')
   where s.id = p_item_id and s.workspace_id = p_workspace_id and p_param in ('vat_rate_id', 'default_purchase_vat_rate_id');
$function$
