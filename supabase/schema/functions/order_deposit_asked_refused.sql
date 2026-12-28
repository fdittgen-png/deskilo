-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_deposit_asked_refused(p_order customer_orders, p_amount bigint)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_left bigint := ((public.order_revision_confirmed(p_order.id)).frozen #>> '{totals,total_cents}')::bigint - public.customer_order_prepaid_minor(p_order);
begin
  if p_amount > v_left then
    perform public.refuse('DKQ06', jsonb_build_object('field', 'amount', 'below', greatest(v_left, 0) + 1), 'a deposit is not above what is left of the order');
  end if;
end
$function$
