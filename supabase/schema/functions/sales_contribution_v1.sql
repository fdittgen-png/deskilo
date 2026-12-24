-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sales_contribution_v1(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_business text;
  v_currency text;
  v_quote uuid;
  v_order public.customer_orders;
  v_status text;
  v_lines jsonb;
  v_frozen jsonb;
  v_on date;
begin
  if not coalesce(case p_source_kind when 'quote' then public.customer_quotes_readable(p_workspace_id)
                                     when 'order' then public.customer_orders_readable(p_workspace_id) end, false)
     or public.stock_sees_cost(p_workspace_id) is not true then
    raise exception 'reading an estimated contribution takes the rights to read the document and to see costs' using errcode = 'DKN01';
  end if;
  if p_source_kind = 'quote' then
    select q.id, q.status into v_quote, v_status from public.customer_quotes q where q.id = p_source_id and q.workspace_id = p_workspace_id;
    -- the order made from it keeps its lines: what that order was promised and got are this quote's goods
    select * into v_order from public.customer_orders o where o.origin_quote_id = v_quote and o.workspace_id = p_workspace_id;
  else
    select * into v_order from public.customer_orders o where o.id = p_source_id and o.workspace_id = p_workspace_id;
    v_quote := v_order.origin_quote_id;
    v_status := v_order.status;
  end if;
  if v_status is null then
    raise exception 'this document is not one of this business' using errcode = 'DKN01';
  end if;
  if public.feature_effective(p_workspace_id, 'stockManagement') is not true or v_status = 'cancelled'
     or (p_source_kind = 'order' and v_order.order_type = 'return') then
    return null;
  end if;
  select upper(w.currency_code) into v_business from public.workspaces w where w.id = p_workspace_id;
  -- the revision in force; an open amendment does not count
  if p_source_kind = 'quote' then
    select r.lines, r.frozen, r.issued_on, r.frozen #>> '{totals,currency}' into v_lines, v_frozen, v_on, v_currency
      from public.customer_quote_revisions r
     where r.quote_id = v_quote and r.superseded_at is null
     order by (r.status = 'sent') desc, r.revision desc limit 1;
  else
    select r.lines, r.frozen, r.ordered_on, public.customer_order_revision_currency(r) into v_lines, v_frozen, v_on, v_currency
      from public.customer_order_revisions r
     where r.order_id = v_order.id and r.superseded_at is null
       and r.status = case when v_status = 'draft' then 'draft' else 'confirmed' end
     order by r.revision desc limit 1;
  end if;
  v_currency := upper(coalesce(v_currency, v_business));
  if not exists (select 1 from jsonb_array_elements(v_lines) e where e ->> 'supply' = 'goods') then return null; end if;
  return (
    with line as (
      select x.pos, x.e ->> 'line_id' as line_id, coalesce(x.e ->> 'description', '') as description,
             x.e ->> 'supply' = 'goods' as goods, nullif(x.e ->> 'item_id', '')::uuid as item_id,
             nullif(x.e ->> 'variant_id', '')::uuid as variant_id, nullif(x.e #>> '{unit,code}', '') as unit,
             (x.e ->> 'quantity')::numeric as quantity,
             case when v_frozen is null then public.sales_contribution_draft_net(p_workspace_id, x.e, v_currency, v_on)
                  else (select public.invoice_line_net_cents(f) from jsonb_array_elements(v_frozen -> 'lines') f
                         where f #>> '{commercial,line_id}' = x.e ->> 'line_id' limit 1) end as net
        from jsonb_array_elements(v_lines) with ordinality x (e, pos)
    ), need as (
      -- in the unit of the stock, rounded as stock_outlook rounds it; null when the unit cannot be read
      select l.*, s.inventory_unit, round(l.quantity * f.num / f.den, 6) as need
        from line l
        left join public.services s on l.goods and s.id = l.item_id and s.workspace_id = p_workspace_id
        left join lateral public.unit_factor(p_workspace_id, s.id, l.unit, s.inventory_unit) f on s.id is not null and l.unit is not null
    ), rest as (
      -- a line amended to less than what left counts only what it still sells, its known goods first
      select n.*, least(coalesce(g.quantity, 0), n.need) as gone, least(coalesce(g.known, 0), n.need) as gone_known,
             g.cost / nullif(g.known, 0) as gone_unit, greatest(n.need - coalesce(g.quantity, 0), 0) as rest
        from need n left join public.sales_contribution_left(p_workspace_id, v_quote, v_order.id) g on g.line_id = n.line_id
    ), outlook as materialized (
      select k.item_id, k.promised from public.stock_outlook(p_workspace_id) k where k.item_id in (select n.item_id from need n)
    ), pool as (
      -- free: on hand in the real places less what other orders were promised; this order's own promise is not another's
      select i.item_id, greatest(hand.quantity - greatest(coalesce(k.promised, 0) - own.quantity, 0), 0) as free
        from (select distinct n.item_id from need n where n.item_id is not null) i
        left join outlook k on k.item_id = i.item_id
       cross join lateral (
         select coalesce(sum(b.quantity), 0) as quantity from public.stock_balances b
          where b.workspace_id = p_workspace_id and b.item_id = i.item_id and public.stock_real_site(b.location_id) is not null) hand
       cross join lateral (
         select coalesce(sum(round(g.quantity_left * f.num / f.den, 6)), 0) as quantity
           from public.order_goods_left(v_order.id) g
           join public.services s on s.id = g.item_id
          cross join lateral public.unit_factor(p_workspace_id, s.id, g.unit, s.inventory_unit) f
          where g.item_id = i.item_id and g.quantity_left > 0 and v_order.status in ('confirmed', 'invoiced')) own
    ), shelf as (
      -- an earlier line of the same item takes first
      select r.*, least(r.rest, greatest(p.free - coalesce(sum(r.rest) over earlier, 0), 0)) as taken
        from rest r left join pool p on p.item_id = r.item_id
      window earlier as (partition by r.item_id order by r.pos rows between unbounded preceding and 1 preceding)
    ), lot as (
      -- the known lots on hand a line may be taken from, those of its variant when it names one
      select h.*, k.quantity as lots, k.cost / nullif(k.quantity, 0) as lot_unit
        from shelf h
       cross join lateral (
         select coalesce(sum(b.quantity), 0) as quantity, sum(b.quantity * t.total_cost_minor / t.quantity_received) as cost
           from public.stock_balances b
           join public.stock_lots t on t.id = b.lot_id and t.workspace_id = b.workspace_id and t.cost_state = 'known'
          where b.workspace_id = p_workspace_id and b.item_id = h.item_id and b.quantity > 0
            and (h.variant_id is null or b.variant_id = h.variant_id) and public.stock_real_site(b.location_id) is not null) k
    ), covered as (
      -- what the earlier lines took of the same known lots is gone for this one
      select t.*, least(t.taken, greatest(t.lots - coalesce((
               select sum(least(e.taken, e.lots)) from lot e
                where e.item_id = t.item_id and e.pos < t.pos
                  and (e.variant_id is null or t.variant_id is null or e.variant_id = t.variant_id)), 0), 0)) as taken_known,
             t.rest - t.taken as buy
        from lot t
    ), bought as (
      select c.*, a.price_currency, a.unread as article_unread, a.unit_price as buy_unit
        from covered c
        left join lateral (
          select upper(m.price_currency) as price_currency, f.num is null as unread, m.net_price_cents * f.den::numeric / f.num as unit_price
            from public.supplier_item_mappings m
            join public.suppliers s on s.id = m.supplier_id and s.workspace_id = m.workspace_id and s.status = 'active'
            left join lateral public.unit_factor(p_workspace_id, m.item_id,
                   public.supplier_mapping_unit(p_workspace_id, m.item_id, m.purchase_unit), c.inventory_unit) f on true
           where m.workspace_id = p_workspace_id and m.item_id = c.item_id and m.active and m.preferred
             and (m.variant_id is null or m.variant_id = c.variant_id)
           order by (m.variant_id is not null) desc, m.id limit 1) a on c.buy > 0
    ), part as (
      -- the lots were paid in the business's currency, an article is priced in its own
      select b.pos, x.place, x.source, x.quantity, x.unit_cost, x.currency,
             case when x.currency = v_currency then round(x.quantity * x.unit_cost)::bigint end as cost
        from bought b
       cross join lateral (values (1, 'delivered', b.gone_known, b.gone_unit, v_business),
                                  (2, 'stock', b.taken_known, b.lot_unit, v_business),
                                  (3, 'supplier', b.buy, b.buy_unit, b.price_currency)) x (place, source, quantity, unit_cost, currency)
       where x.quantity > 0 and x.unit_cost is not null
    ), summed as (
      select p.pos, sum(p.quantity) as recorded, sum(p.quantity) filter (where p.cost is not null) as known, sum(p.cost) as cost,
             jsonb_agg(jsonb_build_object('from', p.source, 'quantity', trim_scale(p.quantity)::text,
               'unit_cost', trim_scale(round(p.unit_cost, 6))::text, 'cost_cents', p.cost) order by p.place)
               filter (where p.cost is not null) as parts
        from part p group by p.pos
    ), told as (
      select b.*, s.cost, s.parts, b.need - coalesce(s.known, 0) as without_cost,
             case when b.net is null or (b.goods and b.quantity is null) then 'open'
                  when not b.goods then 'none'
                  when b.need is null or (b.article_unread and b.buy > 0) then 'unit'
                  when b.need > coalesce(s.recorded, 0) then 'none'
                  when b.need > coalesce(s.known, 0) then 'currency' end as reason
        from bought b left join summed s on s.pos = b.pos
    ), total as (
      select case when bool_and(t.net is not null) then sum(t.net)::bigint end as net, coalesce(sum(t.cost), 0)::bigint as cost,
             bool_and(t.reason is null) as complete,
             jsonb_agg(jsonb_build_object('line_id', t.line_id, 'description', t.description, 'net_cents', t.net,
               'unit', coalesce(t.inventory_unit, t.unit), 'parts', coalesce(t.parts, '[]'::jsonb),
               'without_cost', trim_scale(t.without_cost)::text, 'reason', t.reason) order by t.pos) as lines
        from told t
    )
    select jsonb_build_object('currency', v_currency, 'net_cents', t.net, 'complete', t.complete, 'cost_cents', t.cost,
             'contribution_cents', case when t.complete then t.net - t.cost end,
             'percent', case when t.complete and t.net <> 0 then round((t.net - t.cost) * 100.0 / t.net, 1)::text end,
             'lines', t.lines)
      from total t
  );
end;
$function$
