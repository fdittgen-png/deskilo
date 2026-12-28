-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_supply_v1(p_workspace_id uuid, p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_o public.customer_orders;
  v_buys boolean := public.has_permission(p_workspace_id, 'managePurchases');
begin
  if not public.customer_orders_readable(p_workspace_id) then
    raise exception 'reading what an order needs takes the right to read orders' using errcode = 'DKN01';
  end if;
  -- without stock management there is nothing to tell, whatever rights over stock the reader holds
  if public.feature_effective(p_workspace_id, 'stockManagement') is not true then return null; end if;
  if not (v_buys or public.has_permission(p_workspace_id, 'viewStock') or public.has_permission(p_workspace_id, 'manageStock')) then
    raise exception 'reading what an order needs takes a right over stock or purchases' using errcode = 'DKN01';
  end if;
  select * into v_o from public.customer_orders o where o.id = p_order_id and o.workspace_id = p_workspace_id;
  if v_o.id is null then
    raise exception 'this order is not one of this business' using errcode = 'DKN01';
  end if;
  if v_o.order_type = 'return' or v_o.status not in ('draft', 'confirmed', 'invoiced') or v_o.closed_at is not null then
    return null;
  end if;
  return (
    with revision as (
      select r.lines, r.requested_on from public.customer_order_revisions r
       where r.order_id = v_o.id and r.superseded_at is null
         and r.status = case when v_o.status = 'draft' then 'draft' else 'confirmed' end
       order by r.revision desc limit 1
    ), line as (
      select x.pos, x.e ->> 'line_id' as line_id, nullif(x.e ->> 'item_id', '')::uuid as item_id,
             nullif(x.e ->> 'variant_id', '')::uuid as variant_id, nullif(x.e #>> '{unit,code}', '') as unit,
             coalesce(public.document_day(x.e ->> 'requested_on'), r.requested_on) as wanted_on,
             -- nothing of a draft is delivered yet
             case when v_o.status = 'draft' then (x.e ->> 'quantity')::numeric else g.quantity_left end as quantity
        from revision r
       cross join lateral jsonb_array_elements(r.lines) with ordinality x (e, pos)
        left join public.order_goods_left(v_o.id) g on g.line_id = x.e ->> 'line_id'
       where x.e ->> 'supply' = 'goods' and x.e ->> 'quantity' is not null
         -- a composed item is neither on hand nor bought: nothing is said of it
         and not exists (select 1 from public.item_composition_in_use(nullif(x.e ->> 'item_id', '')::uuid, nullif(x.e ->> 'variant_id', '')::uuid))
    ), need as (
      -- the need in the unit of the stock, rounded as stock_outlook rounds it; null when the unit cannot be read
      select l.*, s.inventory_unit, round(l.quantity * f.num / f.den, 6) as need
        from line l
        left join public.services s on s.id = l.item_id and s.workspace_id = p_workspace_id
        left join lateral public.unit_factor(p_workspace_id, s.id, l.unit, s.inventory_unit) f on s.id is not null
    ), outlook as materialized (
      select k.* from public.stock_outlook(p_workspace_id) k where k.item_id in (select n.item_id from need n)
    ), item as (
      select n.item_id, bool_or(n.need is null) as unread,
             -- the outlook counts this very order once it is confirmed
             case when v_o.status = 'draft' then 0 else coalesce(sum(n.need), 0) end as own
        from need n where n.item_id is not null group by n.item_id
    ), pool as (
      select i.item_id, i.unread or coalesce(k.unread, 0) > draft.unread as unread, coming.expected_on,
             coalesce(k.on_order, 0) as on_order, coalesce(k.in_drafts, 0) as in_drafts,
             -- below zero, it is what other orders still take of the goods on their way
             hand.quantity - (coalesce(k.promised, 0) - i.own) as free
        from item i
        left join outlook k on k.item_id = i.item_id
       cross join lateral (
         select coalesce(sum(b.quantity), 0) as quantity from public.stock_balances b
          where b.workspace_id = p_workspace_id and b.item_id = i.item_id and public.stock_real_site(b.location_id) is not null) hand
       cross join lateral (
         select min(coalesce(l.seller_ships_on, o.seller_ships_on, o.expected_on)) as expected_on
           from public.purchase_orders o join public.purchase_order_lines l on l.order_id = o.id
          where o.workspace_id = p_workspace_id and o.state in ('sent', 'partly_received') and o.closed_at is null
            and l.service_id = i.item_id and l.quantity - l.received_quantity - l.rejected_quantity + l.replaced_quantity > 0) coming
       -- a purchase draft in a strange unit adds nothing to in_drafts, and must not hide the other figures
       cross join lateral (
         select count(*) as unread
           from public.purchase_orders o join public.purchase_order_lines l on l.order_id = o.id
           join public.services s on s.id = l.service_id
          where o.workspace_id = p_workspace_id and o.state = 'draft' and o.closed_at is null and l.service_id = i.item_id
            and l.quantity - l.received_quantity - l.rejected_quantity > 0
            and not exists (select 1 from public.unit_factor(p_workspace_id, s.id, nullif(btrim(l.unit), ''), s.inventory_unit))) draft
    ), shelf as (
      -- an earlier line of the same item takes first
      select n.*, p.expected_on, p.on_order as coming, p.in_drafts as drafts, p.free, coalesce(p.unread, true) as unread,
             least(n.need, greatest(greatest(p.free, 0) - coalesce(sum(n.need) over earlier, 0), 0)) as available
        from need n left join pool p on p.item_id = n.item_id
      window earlier as (partition by n.item_id order by n.pos rows between unbounded preceding and 1 preceding)
    ), way as (
      select h.*, least(h.need - h.available, greatest(h.coming + least(h.free, 0)
               - coalesce(sum(h.need - h.available) over earlier, 0), 0)) as on_order
        from shelf h
      window earlier as (partition by h.item_id order by h.pos rows between unbounded preceding and 1 preceding)
    ), short as (
      select w.*, w.need - w.available - w.on_order as needed from way w
    ), told as (
      select s.*, least(s.needed, greatest(s.drafts - coalesce(sum(s.needed) over earlier, 0), 0)) as in_drafts
        from short s
      window earlier as (partition by s.item_id order by s.pos rows between unbounded preceding and 1 preceding)
    ), holder as (
      -- the purchase drafts whose lines in_drafts counts, for an item that is needed
      select distinct o.id
        from public.purchase_orders o join public.purchase_order_lines l on l.order_id = o.id
        join public.services s on s.id = l.service_id
       where o.workspace_id = p_workspace_id and o.state = 'draft' and o.closed_at is null
         and l.service_id in (select t.item_id from told t where not t.unread and t.needed > 0)
         and l.quantity - l.received_quantity - l.rejected_quantity > 0
         and exists (select 1 from public.unit_factor(p_workspace_id, s.id, nullif(btrim(l.unit), ''), s.inventory_unit))
    )
    select case when count(*) > 0 then jsonb_build_object('order_id', v_o.id,
             'draft_id', (select case when count(*) = 1 then min(h.id::text) end from holder h), 'lines', jsonb_agg(
             jsonb_build_object('line_id', t.line_id, 'item_id', t.item_id, 'variant_id', t.variant_id, 'unread', t.unread)
             || case when t.unread
                  then jsonb_build_object('unit', t.unit, 'left', trim_scale(t.quantity)::text, 'available', null,
                                          'on_order', null, 'expected_on', null, 'needed', null, 'in_drafts', null)
                  else jsonb_build_object('unit', coalesce(t.inventory_unit, t.unit), 'left', trim_scale(t.need)::text,
                         'available', trim_scale(t.available)::text, 'on_order', trim_scale(t.on_order)::text,
                         'expected_on', case when t.on_order > 0 then t.expected_on end, 'needed', trim_scale(t.needed)::text,
                         'in_drafts', trim_scale(t.in_drafts)::text) end
             || case when v_buys and not t.unread and t.needed > t.in_drafts
                  then jsonb_build_object('offers', public.order_supply_offers(p_workspace_id, t.item_id, t.variant_id,
                                                                               t.needed - t.in_drafts, t.wanted_on))
                  else '{}'::jsonb end
             order by t.pos)) end
      from told t
  );
end;
$function$
