-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_payment_deposit_v1(p_workspace_id uuid, p_order_id uuid, p_amount_minor bigint, p_paid_on date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members := public.customer_order_actor(p_workspace_id);
  v_o public.customer_orders;
begin
  select * into v_o from public.customer_orders o where o.id = p_order_id and o.workspace_id = p_workspace_id;
  if v_o.id is null then perform public.refuse('DKQ01', null, 'unknown order'); end if;
  if p_amount_minor is null or p_amount_minor <= 0 then
    perform public.refuse('DKQ06', jsonb_build_object('field', 'amount'), 'a payment is above zero');
  end if;
  perform public.order_payment_refused(v_o, p_amount_minor);
  return public.order_deposit_worked(v_o, p_amount_minor, v_actor.id, p_paid_on);
end
$function$
