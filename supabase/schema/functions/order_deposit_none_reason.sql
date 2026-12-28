-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_deposit_none_reason(p_workspace_id uuid, p_day date)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when not public.workspace_charges_vat_on(w.id, p_day)
                or public.issuing_gate_on(w.country_code, public.workspace_today(w.id)) ->> 'tax_system' = 'sales_tax' then null
              when not public.received_deposit_supported(w.id) then 'country'
              when not public.feature_effective(w.id, 'standaloneInvoicing') then 'switched_off' end
    from public.workspaces w where w.id = p_workspace_id
$function$
