-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.make_order_deposit_v1(p_workspace_id uuid, p_order_id uuid, p_payment_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_o public.customer_orders;
begin
  perform public.customer_order_actor(p_workspace_id);
  select * into v_o from public.customer_orders o where o.id = p_order_id and o.workspace_id = p_workspace_id for update;
  if v_o.id is null then perform public.refuse('DKQ01', null, 'unknown order'); end if;
  if not exists (select 1 from public.customer_order_advances(v_o) a where a.payment_id = p_payment_id) then
    perform public.refuse('DKQ01', null, 'unknown payment of this order');
  end if;
  return public.order_deposit_make(p_payment_id);
end
$function$
