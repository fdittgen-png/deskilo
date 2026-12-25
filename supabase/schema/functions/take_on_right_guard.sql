-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_right_guard(p_workspace uuid, p_kind text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then
    perform public.refuse('DKN01', null, 'whoever brings a file is signed in');
  end if;
  if public.mcp_is_delegated() then
    perform public.refuse('DKU02', null, 'files are brought in the app, not by an assistant');
  end if;
  case p_kind
    when 'customers' then perform public.billing_manage_guard(p_workspace);
    when 'suppliers' then perform public.supplier_guard(p_workspace);
    when 'items' then
      perform public.stock_config_actor(p_workspace);
      perform public.command_actor(p_workspace, 'manageServices', null, 'not allowed to create an item');
    when 'stock' then
      perform public.stock_config_actor(p_workspace);
      perform public.command_actor(p_workspace, 'approveStockAdjustments', null, 'an opening is made by someone who may approve adjustments');
    else
      perform public.take_on_any_guard(p_workspace);
      perform public.refuse('DKG11', '{"field": "kind", "reason": "unknown"}'::jsonb, 'a file brings customers, suppliers, items or stock');
  end case;
end;
$function$
