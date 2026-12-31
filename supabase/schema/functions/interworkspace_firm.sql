-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_firm(p_order interworkspace_orders, p_side text, OUT state text, OUT terms jsonb)
 RETURNS record
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_sale public.customer_orders;
  v_rev public.customer_order_revisions;
  v_purchase public.purchase_orders;
begin
  state := 'none';
  if p_side = 'seller' then
    select * into v_sale from public.customer_orders o where o.id = p_order.sales_order_id;
    if v_sale.id is null then return; end if;
    state := case v_sale.status when 'draft' then 'draft' when 'cancelled' then 'cancelled' else 'stands' end;
    select * into v_rev from public.customer_order_revisions r where r.order_id = v_sale.id and r.status = 'confirmed' and r.superseded_at is null;
    if v_rev.id is null then return; end if;
    begin
      terms := public.interworkspace_sales_terms(v_sale.workspace_id, v_sale.reference, v_rev.lines, v_rev.frozen, v_rev.ordered_on, null, v_rev.requested_on);
    exception when sqlstate 'DKQ19' then
      if state = 'stands' then state := 'unstated'; end if;
    end;
  else
    select * into v_purchase from public.purchase_orders o where o.id = p_order.purchase_order_id;
    if v_purchase.id is null then return; end if;
    state := case v_purchase.state when 'draft' then 'draft' when 'cancelled' then 'cancelled' else 'stands' end;
    terms := public.interworkspace_purchase_terms(v_purchase);
    if v_purchase.closed_at is not null then
      terms := terms || (select jsonb_build_object('net_cents', sum((public.purchase_order_line_amounts(l, l.received_quantity)).net)::bigint,
          'lines', jsonb_agg(x.e || jsonb_build_object('quantity', trim_scale(l.received_quantity)::text) order by x.i))
        from jsonb_array_elements(terms -> 'lines') with ordinality x(e, i)
        join public.purchase_order_lines l on l.id = (x.e ->> 'id')::uuid and l.received_quantity > 0);
    end if;
  end if;
end;
$function$
