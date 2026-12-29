-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_no_other_way(p_purchase_order_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_state text := (select o.state from public.remote_orders o where o.purchase_order_id = p_purchase_order_id
                      and o.state in ('sending', 'received', 'confirmed', 'withdrawing'));
begin
  if v_state is not null then
    perform public.refuse('DKR19', jsonb_build_object('state', v_state), 'this order is under way with a business on another server');
  end if;
end;
$function$
