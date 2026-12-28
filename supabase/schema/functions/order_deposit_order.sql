-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_deposit_order(p_workspace_id uuid, p_order_id uuid)
 RETURNS customer_orders
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_o public.customer_orders;
begin
  select * into v_o from public.customer_orders o where o.id = p_order_id and o.workspace_id = p_workspace_id for update;
  if v_o.id is null then perform public.refuse('DKQ01', null, 'unknown order'); end if;
  if not public.quote_deposit_supported(p_workspace_id) then
    perform public.refuse('DKQ18', jsonb_build_object('reason', case when public.received_deposit_supported(p_workspace_id) then 'received_only' else 'country' end, 'country',
      (select upper(btrim(coalesce(w.country_code, ''))) from public.workspaces w where w.id = p_workspace_id)),
      'a deposit invoice is not known in the country of this business');
  end if;
  if not public.order_deposit_applies(v_o) then
    perform public.refuse('DKQ03', null, 'a deposit is asked on a confirmed order without an invoice');
  end if;
  perform public.order_deposit_unpaid_refused(v_o);
  return v_o;
end
$function$
