-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_order_price_net(p_order_line_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select o.vat_rate_percent is not null
      or public.workspace_charges_vat_on(o.workspace_id, public.book_local_day(o.workspace_id, coalesce(h.happened_at, h.created_datetime)))
      or exists (select 1 from public.purchase_documents d
                   join public.purchase_lines x on x.purchase_id = d.id and x.service_id = o.service_id
                   join public.services s on s.id = o.service_id
                  cross join lateral public.stock_unit_factor(s.id, coalesce(nullif(x.unit, ''), s.inventory_unit)) billed
                  cross join lateral public.stock_unit_factor(s.id, coalesce(nullif(o.unit, ''), s.inventory_unit)) ordered
                  where d.workspace_id = o.workspace_id and d.purchase_order_id = o.order_id and d.kind = 'bill' and d.state = 'approved'
                    and public.stock_bill_line_speaks(x) and d.currency = h.currency and x.quantity > 0
                    and round(x.net_cents * ordered.num * billed.den / (x.quantity * ordered.den * billed.num)) = o.unit_price_cents)
    from public.purchase_order_lines o join public.purchase_orders h on h.id = o.order_id
   where o.id = p_order_line_id;
$function$
