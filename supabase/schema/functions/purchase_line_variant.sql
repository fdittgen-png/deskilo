-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_line_variant(p_line purchase_order_lines)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.stock_variant_label(l.variant_id) from public.purchase_order_lines l
   where l.id = p_line.id and l.variant_id is not null and not public.mcp_is_delegated()
     and l.workspace_id in (select public.workspaces_permitting(array['managePurchases', 'viewFinances']));
$function$
