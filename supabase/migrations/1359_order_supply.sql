-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two new functions; a line of the purchase draft may name an article, and without that key nothing changes)
--
-- What an order still needs, and who can bring it.
--
-- Until now an order for goods that are not there said nothing: 12 mugs were confirmed with 4 on hand, and whoever sold
-- them found out on the day of the delivery. order_supply_v1 answers it per goods line, in the unit of the stock:
--
--   * left = available + on_order + needed. Available is what is on hand in the real places of the business after what
--     other orders were promised. On order is what suppliers were asked for, after what those other orders still take of
--     it. The rest is needed. A purchase draft brings nothing yet: what drafts hold of the needed goods is told beside
--     it (in_drafts), and the one draft that holds something of the order is named (draft_id).
--   * Two lines of one item share what is there, in the order of the lines. Stock is counted per item.
--   * A unit that cannot be converted makes the figures unknown: only what is left is told, in the unit of the line.
--   * Whoever may buy also reads the offers for what is needed and stands in no draft yet: each active article of an active supplier,
--     with quantity, price, day of arrival and how that day stands to the day wanted. What is unknown is told as null.
--     Another currency is told as it is, never converted.
--
-- create_replenishment_draft_v1 takes the article that was chosen (mapping_id per line) instead of the preferred one.
-- Nothing is reserved and nothing is written by asking.
-- Refusals: DKN01 for whoever may not read orders, sees neither stock nor purchases, or names an order that is not of
-- this business; DKG11 mapping_unknown for an article that is put away or belongs to another supplier, item or variant.

-- What the recorded articles can bring of one item: the offers of order_supply_v1, which alone decides who reads them.
create or replace function public.order_supply_offers(
  p_workspace_id uuid, p_item_id uuid, p_variant_id uuid, p_needed numeric, p_wanted_on date)
returns jsonb language sql stable security definer set search_path = public as $fn$
  with article as (
    select m.id, m.supplier_id, s.name as supplier_name, m.article_ref, m.preferred, m.net_price_cents, m.price_currency,
           m.min_order_quantity, m.order_multiple, coalesce(eff.unit, i.inventory_unit) as unit,
           -- whole purchase units; an article's unit is always one of its item's, so it can be converted
           case when eff.unit is null then p_needed else ceil(p_needed * f.den / f.num) end as quantity,
           public.workspace_today(p_workspace_id)
             + coalesce(m.lead_days, case when public.feature_effective(p_workspace_id, 'supplierContacts') then s.order_lead_days end)
             as arrives_on
      from public.supplier_item_mappings m
      join public.suppliers s on s.id = m.supplier_id and s.workspace_id = m.workspace_id and s.status = 'active'
      join public.services i on i.id = m.item_id and i.workspace_id = m.workspace_id
     cross join lateral (select public.supplier_mapping_unit(p_workspace_id, i.id, m.purchase_unit) as unit) eff
      left join lateral public.unit_factor(p_workspace_id, i.id, eff.unit, i.inventory_unit) f on true
     where m.workspace_id = p_workspace_id and m.item_id = p_item_id and m.active
       and (p_variant_id is null or m.variant_id is null or m.variant_id = p_variant_id)
  ), ordered as (
    -- at least the article's minimum, then up to its next whole multiple, as the purchase draft does it
    select a.*, case when a.order_multiple is null then greatest(a.quantity, a.min_order_quantity)
                     else ceil(greatest(a.quantity, a.min_order_quantity) / a.order_multiple) * a.order_multiple end as buy
      from article a
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'mapping_id', o.id, 'supplier_id', o.supplier_id, 'supplier_name', o.supplier_name, 'article_ref', o.article_ref,
           'preferred', o.preferred, 'quantity', trim_scale(o.buy)::text, 'purchase_unit', o.unit,
           'unit_price_cents', o.net_price_cents, 'total_cents', round(o.buy * o.net_price_cents)::bigint,
           'currency', upper(o.price_currency), 'arrives_on', o.arrives_on, 'days_late', o.arrives_on - p_wanted_on)
           order by o.preferred desc, o.arrives_on nulls last, o.supplier_name, o.article_ref, o.id), '[]'::jsonb)
    from ordered o;
$fn$;
revoke execute on function public.order_supply_offers(uuid, uuid, uuid, numeric, date) from public, anon, authenticated;

-- What one order still needs, line by line, and for whoever buys the recorded offers. Null when there is nothing to say:
-- a return, a cancelled or closed order, an order without goods, a business without stock management.
create or replace function public.order_supply_v1(p_workspace_id uuid, p_order_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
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
         select min(o.expected_on) as expected_on
           from public.purchase_orders o join public.purchase_order_lines l on l.order_id = o.id
          where o.workspace_id = p_workspace_id and o.state in ('sent', 'partly_received') and o.closed_at is null
            and l.service_id = i.item_id and l.quantity - l.received_quantity - l.rejected_quantity > 0) coming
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
$fn$;
revoke execute on function public.order_supply_v1(uuid, uuid) from public, anon;
grant execute on function public.order_supply_v1(uuid, uuid) to authenticated;

-- The purchase draft of one supplier. A line may name the article to buy; without it the preferred one is taken.
-- restates 1272: 7 of 86 lines change
create or replace function public.create_replenishment_draft_v1(p_workspace_id uuid, p_request_id uuid, p_supplier_id uuid, p_lines jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done jsonb;
  e jsonb;
  i int := 0;
  v_item uuid;
  v_variant uuid;
  v_mapping uuid;
  v_m public.supplier_item_mappings;
  v_name text;
  v_unit text;
  v_lines jsonb := '[]'::jsonb;
  v_order jsonb;
  v_currency text;
  v_same boolean;
  v_quantity numeric;
  v_lead int;
  v_without int := 0;
begin
  perform public.purchase_order_actor(p_workspace_id);
  if not (public.feature_effective(p_workspace_id, 'stockManagement')
          and public.feature_effective(p_workspace_id, 'stockReorder')) then
    raise exception 'reorder points are off in this business' using errcode = 'DKG01';
  end if;
  if p_request_id is null or coalesce(jsonb_typeof(p_lines), '') <> 'array'
     or jsonb_array_length(p_lines) not between 1 and 200 then
    perform public.stock_config_refuse('lines', 'malformed');
  end if;
  v_digest := md5(coalesce(p_supplier_id::text, '') || '|' || p_lines::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'replenishment_draft', v_digest);
  if v_done is not null then return v_done; end if;
  -- the order is saved in the business's currency, so only an article priced in it has a price to give
  select upper(w.currency_code) into v_currency from public.workspaces w where w.id = p_workspace_id;
  for e in select value from jsonb_array_elements(p_lines) loop
    i := i + 1;
    v_item := public.stock_config_uuid(e, 'item_id', format('lines[%s].item_id', i - 1));
    v_variant := public.stock_config_uuid(e, 'variant_id', format('lines[%s].variant_id', i - 1));
    v_mapping := public.stock_config_uuid(e, 'mapping_id', format('lines[%s].mapping_id', i - 1));
    if coalesce(e ->> 'quantity', '') !~ '^[0-9]{1,12}(\.[0-9]{1,6})?$' or (e ->> 'quantity')::numeric <= 0 then
      perform public.stock_config_refuse(format('lines[%s].quantity', i - 1), 'quantity_invalid');
    end if;
    -- the article that was chosen, or the preferred one when none is named
    select mm.* into v_m from public.supplier_item_mappings mm
     where mm.workspace_id = p_workspace_id and mm.supplier_id = p_supplier_id and mm.item_id = v_item and mm.active
       and case when v_mapping is null
                then mm.preferred and (mm.variant_id is null or mm.variant_id is not distinct from v_variant)
                else mm.id = v_mapping and (mm.variant_id is null or v_variant is null or mm.variant_id = v_variant) end
     order by (mm.variant_id is not null) desc limit 1;
    if v_m.id is null then
      perform public.stock_config_refuse(format('lines[%s]', i - 1), 'mapping_unknown');
    end if;
    select s.name, s.inventory_unit into v_name, v_unit from public.services s where s.id = v_item;
    -- at least the article's minimum, then up to its next whole multiple
    v_quantity := greatest((e ->> 'quantity')::numeric, coalesce(v_m.min_order_quantity, 0));
    if v_m.order_multiple is not null then
      v_quantity := ceil(v_quantity / v_m.order_multiple) * v_m.order_multiple;
    end if;
    -- a price in another currency is never read as an amount of this one: the line stays at 0 and is counted
    v_same := v_m.net_price_cents is not null and upper(v_m.price_currency) = v_currency;
    if not v_same then
      v_without := v_without + 1;
    end if;
    v_lead := greatest(v_lead, v_m.lead_days);
    v_lines := v_lines || jsonb_build_array(jsonb_build_object(
      'service_id', v_item,
      'description', coalesce(nullif(btrim(v_m.purchase_description), ''), v_m.article_ref || ' ' || v_name),
      'quantity', v_quantity::text,
      'unit', coalesce(public.supplier_mapping_unit(p_workspace_id, v_item, v_m.purchase_unit), v_unit),
      'unit_price_cents', case when v_same then v_m.net_price_cents else 0 end));
  end loop;
  -- the longest lead time of the articles decides the day; with none, the supplier's own
  if v_lead is null and public.feature_effective(p_workspace_id, 'supplierContacts') then
    select s.order_lead_days into v_lead from public.suppliers s where s.id = p_supplier_id and s.workspace_id = p_workspace_id;
  end if;
  v_order := public.save_purchase_order_v1(p_workspace_id, md5(p_request_id::text || 'replenishment')::uuid, null,
    jsonb_build_object('supplier_id', p_supplier_id, 'lines', v_lines,
      'expected_on', public.workspace_today(p_workspace_id) + v_lead)) || jsonb_build_object('without_price', v_without);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'replenishment_draft', v_digest, v_order);
end;
$function$;
revoke execute on function public.create_replenishment_draft_v1(uuid, uuid, uuid, jsonb) from public, anon;

select public.set_deskilo_schema_version(1359);
