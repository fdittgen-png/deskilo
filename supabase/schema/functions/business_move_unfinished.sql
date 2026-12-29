-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_unfinished(p_businesses uuid[])
 RETURNS SETOF text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with orders as (
    select o as linked, o.id, o.state, o.origin, o.proposed_at, public.interworkspace_stands(o) as stands,
           s.id is not null as has_sale, s.status in ('draft', 'confirmed') and s.closed_at is null as sale_open,
           p.state in ('draft', 'sent', 'partly_received') and p.closed_at is null as purchase_open,
           case when s.reference is not null then 'sales order ' || s.reference
                when q.reference is not null then 'quote ' || q.reference
                when s.id is not null then 'a sales order without a number yet' else 'no sales order yet' end || ' of ' || seller.name as sale,
           case when p.reference is not null then 'purchase order ' || p.reference
                when p.id is not null then 'a purchase order without a number yet' else 'no purchase order yet' end || ' of ' || buyer.name as purchase
      from public.interworkspace_orders o
     cross join lateral (select case when o.workspace_id = any (p_businesses) then 'this business' else 'the business ' || o.workspace_id end) seller(name)
     cross join lateral (select case when o.buyer_workspace_id = any (p_businesses) then 'this business' else 'the business ' || o.buyer_workspace_id end) buyer(name)
      left join public.customer_orders s on s.id = o.sales_order_id
      left join public.customer_quotes q on q.id = o.quote_id
      left join public.purchase_orders p on p.id = o.purchase_order_id
     where o.workspace_id = any (p_businesses) or o.buyer_workspace_id = any (p_businesses)
  ), found as (
    -- a proposal whose document changed since cannot be answered any more: it is not open, only its link is
    select 1 as part, x.proposed_at as at, x.id::text as key, 'an order is proposed and not answered: ' || x.sale || ', ' || x.purchase as said
      from orders x where x.state = 'proposed' and x.stands and public.interworkspace_current(x.linked)
    union all
    -- an accepted quote waits for its sales order; a document that was deleted waits for nothing
    select 1, x.proposed_at, x.id::text, 'an order is not finished: ' || x.sale || ', ' || x.purchase
      from orders x where x.state = 'linked' and x.stands
       and (coalesce(x.sale_open, not x.has_sale and x.origin = 'quote') or coalesce(x.purchase_open, false)
            or exists (select 1 from public.interworkspace_changes c where c.order_id = x.id and c.state = 'pending'))
    union all
    -- goods are on their way whether or not the link still stands
    select 2, x.proposed_at, x.id::text, 'goods are on their way and not booked in: ' || x.sale || ', ' || x.purchase
      from orders x where x.purchase_open and exists (select 1 from public.interworkspace_deliveries d where d.order_id = x.id)
       and exists (select 1 from jsonb_array_elements(coalesce(public.interworkspace_shipment(x.linked) -> 'lines', '[]')) l where (l ->> 'proposed')::numeric > 0)
    union all
    select 3, null, l.partner::text, 'the link with the business ' || l.partner || ' is still open: one of the two ends it'
      from (select case when b.workspace_id = any (p_businesses) then b.target_workspace_id else b.workspace_id end as partner
              from (select workspace_id, target_workspace_id, state from public.billing_party_links
                    union all select workspace_id, target_workspace_id, state from public.party_links) b
             where b.state in ('requested', 'confirmed') and (b.workspace_id = any (p_businesses) or b.target_workspace_id = any (p_businesses))) l
     group by l.partner
  )
  select f.said from found f order by f.part, f.at, f.key;
$function$
