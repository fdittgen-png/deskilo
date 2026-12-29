-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_replaced_settle(p_order interworkspace_orders)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform 1 from public.purchase_orders p where p.id = p_order.purchase_order_id for update;
  if not exists (select 1 from public.purchase_orders p
                  where p.id = p_order.purchase_order_id and p.state in ('partly_received', 'received') and p.closed_at is null)
     or exists (select 1 from public.customer_orders s where s.id = p_order.sales_order_id and s.status = 'cancelled') then
    return;
  end if;
  update public.purchase_order_lines l set replaced_quantity = w.replaced
    from (select x.id, greatest(least(x.rejected_quantity, coalesce(b.refused_again, 0)), x.received_quantity + x.rejected_quantity - x.quantity, 0) as replaced
            from public.purchase_order_lines x left join public.interworkspace_refused_back(p_order) b on b.line_id = x.id
           where x.order_id = p_order.purchase_order_id) w
   where l.id = w.id and l.replaced_quantity <> w.replaced;
  if found then
    update public.purchase_orders p set state = public.purchase_order_arrival_state(p.id)
     where p.id = p_order.purchase_order_id and p.state <> public.purchase_order_arrival_state(p.id);
  end if;
end;
$function$
