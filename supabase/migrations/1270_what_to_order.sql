-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (new keys in the answers of stock_low_v1, stock_replenishment_v1 and create_replenishment_draft_v1; stock_low_rows is
--  internal and answers more columns. An app of the last release reads the new proposals and ignores the figures.)
--
-- "What to order" counts what is on its way and what customers were promised, and its draft order carries the supplier's
-- price, quantities and day.
--   * order_goods_left: what is left to deliver of a customer order's goods, line by line.
--   * stock_outlook: per item, in its inventory unit, what sent orders still bring, what drafts would order and what
--     customers were promised. A line whose unit has no factor to the inventory unit is counted as unread.
--   * stock_low_rows: with one active point for an item, the proposal starts from the projected stock (on hand, plus on
--     order, less promised). Orders name no site, so with several points it stays as it was and the figures hold for
--     all places.
--   * create_replenishment_draft_v1: price, description, minimum and multiple of the article, and the expected day.

-- What is left to deliver of each goods line of order [p_order_id], in the line's own unit, from the revision in force:
-- ordered less delivered, and nothing for a line whose goods left when its invoice was issued, which is the test
-- deliver_goods_v1 makes. The order's status and type are the caller's question.
create or replace function public.order_goods_left(p_order_id uuid)
returns table(line_id text, item_id uuid, unit text, quantity_left numeric)
language sql stable security definer set search_path = public as $fn$
  select e ->> 'line_id', nullif(e ->> 'item_id', '')::uuid, nullif(e #>> '{unit,code}', ''),
         case when exists (
                select 1 from public.customer_order_invoicings i
                  join public.stock_movements x on x.workspace_id = i.workspace_id and x.invoice_id = i.invoice_id
                 where i.workspace_id = o.workspace_id and i.order_id = o.id
                   and x.invoice_line_id::text = e ->> 'line_id' and x.reason = 'sale'
                   and not exists (select 1 from public.goods_delivery_movements gm where gm.movement_id = x.id))
              then 0
              else greatest((e ->> 'quantity')::numeric - coalesce(g.delivered, 0), 0) end
    from public.customer_orders o
    join public.customer_order_revisions r on r.order_id = o.id and r.status = 'confirmed' and r.superseded_at is null
   cross join lateral jsonb_array_elements(r.lines) e
    left join lateral public.goods_delivered(o.workspace_id, 'order', o.id) g on g.line_id::text = e ->> 'line_id'
   where o.id = p_order_id and e ->> 'supply' = 'goods';
$fn$;
revoke execute on function public.order_goods_left(uuid) from public, anon, authenticated;

-- What moves the stock of each item of [p_workspace_id] next, in the item's inventory unit: [on_order], what sent and
-- partly received purchase orders still bring (accepted and rejected goods are settled); [in_drafts], what draft orders
-- would order; [promised], what is left to deliver of confirmed and invoiced customer orders, returns aside. [unread]
-- counts the open lines whose unit has no factor to the inventory unit: they are in none of the three figures.
create or replace function public.stock_outlook(p_workspace_id uuid)
returns table(item_id uuid, on_order numeric, in_drafts numeric, promised numeric, unread integer)
language sql stable security definer set search_path = public as $fn$
  with open_line as (
    select l.service_id as item_id, nullif(btrim(l.unit), '') as unit,
           l.quantity - l.received_quantity - l.rejected_quantity as quantity,
           case when o.state = 'draft' then 'draft' else 'order' end as kind
      from public.purchase_orders o
      join public.purchase_order_lines l on l.order_id = o.id
     where o.workspace_id = p_workspace_id and o.state in ('draft', 'sent', 'partly_received')
       and l.service_id is not null
    union all
    select g.item_id, g.unit, g.quantity_left, 'promise'
      from public.customer_orders o
     cross join lateral public.order_goods_left(o.id) g
     where o.workspace_id = p_workspace_id and o.status in ('confirmed', 'invoiced') and o.order_type <> 'return'
       and g.item_id is not null
  ), counted as (
    -- six decimals, as the stock ledger keeps a quantity
    select s.id as item_id, w.kind, f.num is null as unknown,
           trim_scale(round(w.quantity * f.num / f.den, 6)) as quantity
      from open_line w
      join public.services s on s.id = w.item_id and s.workspace_id = p_workspace_id
      left join lateral public.unit_factor(p_workspace_id, s.id, w.unit, s.inventory_unit) f on true
     where w.quantity > 0
  )
  select c.item_id,
         coalesce(sum(c.quantity) filter (where c.kind = 'order'), 0),
         coalesce(sum(c.quantity) filter (where c.kind = 'draft'), 0),
         coalesce(sum(c.quantity) filter (where c.kind = 'promise'), 0),
         (count(*) filter (where c.unknown))::integer
    from counted c
   group by c.item_id;
$fn$;
revoke execute on function public.stock_outlook(uuid) from public, anon, authenticated;

-- What is at or below its reorder point, on hand or as projected, at [p_site_id] (null: every site), and what to order.
-- It answers more columns than before, so it is made anew.
drop function if exists public.stock_low_rows(uuid, uuid);
create function public.stock_low_rows(p_workspace_id uuid, p_site_id uuid)
returns table(point_id uuid, item_id uuid, item_name text, unit text, variant_id uuid, site_id uuid, site_code text,
  on_hand numeric, reorder_point numeric, proposed numeric, since timestamptz,
  on_order numeric, in_drafts numeric, promised numeric, projected numeric, all_places boolean, unread integer)
language sql stable security definer set search_path = public as $fn$
  with point as (
    -- the points of the item are counted over every site, whichever is asked for: they share one set of orders
    select r.*, count(*) over (partition by r.item_id) > 1 as shared
      from public.stock_reorder_points r
     where r.workspace_id = p_workspace_id and r.active
  ), held as (
    select p.*, s.name as item_name, s.inventory_unit, l.code,
           public.stock_site_on_hand(p.workspace_id, p.item_id, p.variant_id, p.site_id) as on_hand,
           coalesce(o.on_order, 0) as on_order, coalesce(o.in_drafts, 0) as in_drafts,
           coalesce(o.promised, 0) as promised, coalesce(o.unread, 0) as unread
      from point p
      join public.services s on s.id = p.item_id
      join public.stock_locations l on l.id = p.site_id
      left join public.stock_outlook(p_workspace_id) o on o.item_id = p.item_id
     where p_site_id is null or p.site_id = p_site_id
  ), ahead as (
    -- no order says which site it is for: with several points nothing is projected
    select h.*, case when h.shared then h.on_hand else h.on_hand + h.on_order - h.promised end as projected
      from held h
  )
  select a.id, a.item_id, a.item_name, a.inventory_unit, a.variant_id, a.site_id, a.code, a.on_hand, a.reorder_point,
         case when a.reorder_quantity is not null
                then case when a.projected <= a.reorder_point then a.reorder_quantity else 0 end
              when a.target_quantity is not null then greatest(a.target_quantity - a.projected, 0) end,
         (select e.created_at from public.events e
           where e.workspace_id = a.workspace_id and e.type = 'stock_low'
             and e.payload ->> 'point' = a.id::text and not (e.payload ? 'ended')
           order by e.created_at limit 1),
         a.on_order, a.in_drafts, a.promised, a.projected, a.shared, a.unread
    from ahead a
   where a.on_hand <= a.reorder_point or a.projected <= a.reorder_point
   order by a.code, a.item_name, a.variant_id nulls first;
$fn$;
revoke execute on function public.stock_low_rows(uuid, uuid) from public, anon, authenticated;

-- What is low in [p_workspace_id], for whoever sees the stock or buys, with the figures its proposal comes from.
-- restates 0856
CREATE OR REPLACE FUNCTION public.stock_low_v1(p_workspace_id uuid, p_site_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.stock_reorder_reader(p_workspace_id);
  return jsonb_build_object('rows', coalesce((
    select jsonb_agg(jsonb_build_object(
             'point_id', r.point_id, 'item_id', r.item_id, 'item_name', r.item_name, 'unit', r.unit,
             'variant_id', r.variant_id, 'site_id', r.site_id, 'site_code', r.site_code,
             'on_hand', r.on_hand::text, 'reorder_point', r.reorder_point::text,
             'proposed', r.proposed::text, 'since', r.since,
             'on_order', r.on_order::text, 'in_drafts', r.in_drafts::text, 'promised', r.promised::text,
             'projected', r.projected::text, 'all_places', r.all_places, 'unread', r.unread))
      from public.stock_low_rows(p_workspace_id, p_site_id) r), '[]'::jsonb));
end;
$function$;
revoke execute on function public.stock_low_v1(uuid, uuid) from public, anon;
grant execute on function public.stock_low_v1(uuid, uuid) to authenticated;

-- What to order from whom, in the purchase unit of the preferred article: what is left to propose, and apart from it
-- what is low but already on its way.
-- restates 0856
CREATE OR REPLACE FUNCTION public.stock_replenishment_v1(p_workspace_id uuid, p_site_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.stock_reorder_reader(p_workspace_id);
  return (
    with l as (
      select r.point_id, r.item_id, r.item_name, r.unit, r.variant_id, r.site_id, r.site_code,
             m.supplier_id, m.article_ref, eff.unit as purchase_unit,
             case when m.id is null then null
                  when eff.unit is null or f.num is null then r.proposed
                  else ceil(r.proposed * f.den / f.num) end as quantity,
             r.proposed as inventory_quantity,
             jsonb_build_object('on_hand', r.on_hand::text, 'on_order', r.on_order::text, 'in_drafts', r.in_drafts::text,
               'promised', r.promised::text, 'projected', r.projected::text, 'all_places', r.all_places,
               'unread', r.unread) as figures
        from public.stock_low_rows(p_workspace_id, p_site_id) r
        left join lateral (
          select mm.* from public.supplier_item_mappings mm
           where mm.workspace_id = p_workspace_id and mm.item_id = r.item_id and mm.preferred and mm.active
             and (mm.variant_id is null or mm.variant_id = r.variant_id)
           order by (mm.variant_id is not null) desc limit 1) m on true
        left join lateral (select public.supplier_mapping_unit(p_workspace_id, r.item_id, m.purchase_unit) as unit) eff on true
        left join lateral (select x.num, x.den from public.unit_factor(p_workspace_id, r.item_id, eff.unit, r.unit) x) f on true
    )
    select jsonb_build_object(
      'groups', coalesce((
        select jsonb_agg(t.g order by t.g ->> 'supplier_name') from (
          select jsonb_build_object('supplier_id', l.supplier_id, 'supplier_name', s.name,
                   'lines', jsonb_agg(jsonb_build_object(
                     'point_id', l.point_id, 'item_id', l.item_id, 'item_name', l.item_name, 'variant_id', l.variant_id,
                     'site_id', l.site_id, 'site_code', l.site_code, 'article_ref', l.article_ref,
                     'purchase_unit', coalesce(l.purchase_unit, l.unit), 'quantity', l.quantity::text,
                     'inventory_quantity', l.inventory_quantity::text) || l.figures order by l.site_code, l.item_name)) as g
            from l join public.suppliers s on s.id = l.supplier_id
           where l.supplier_id is not null and coalesce(l.inventory_quantity, 0) > 0 group by l.supplier_id, s.name) t), '[]'::jsonb),
      'no_supplier', coalesce((
        select jsonb_agg(jsonb_build_object(
                 'point_id', l.point_id, 'item_id', l.item_id, 'item_name', l.item_name, 'variant_id', l.variant_id,
                 'site_id', l.site_id, 'site_code', l.site_code, 'unit', l.unit,
                 'inventory_quantity', l.inventory_quantity::text) || l.figures order by l.site_code, l.item_name)
          from l where l.supplier_id is null and coalesce(l.inventory_quantity, 0) > 0), '[]'::jsonb),
      -- low, yet nothing is left to propose because an order already brings it: listed apart, so an app that does not
      -- know the key shows no line of nothing
      'on_its_way', coalesce((
        select jsonb_agg(jsonb_build_object(
                 'point_id', l.point_id, 'item_id', l.item_id, 'item_name', l.item_name, 'variant_id', l.variant_id,
                 'site_id', l.site_id, 'site_code', l.site_code, 'unit', l.unit) || l.figures
                 order by l.site_code, l.item_name)
          from l where l.inventory_quantity = 0 and (l.figures ->> 'on_order')::numeric > 0), '[]'::jsonb))
  );
end;
$function$;
revoke execute on function public.stock_replenishment_v1(uuid, uuid) from public, anon;
grant execute on function public.stock_replenishment_v1(uuid, uuid) to authenticated;

-- A draft purchase order of [p_lines] from [p_supplier_id], priced from the preferred articles. [without_price] in the
-- answer counts the lines whose article has no price in the business's currency.
-- restates 0856: 29 of 81 lines change
CREATE OR REPLACE FUNCTION public.create_replenishment_draft_v1(p_workspace_id uuid, p_request_id uuid, p_supplier_id uuid, p_lines jsonb)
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
    if coalesce(e ->> 'quantity', '') !~ '^[0-9]{1,12}(\.[0-9]{1,6})?$' or (e ->> 'quantity')::numeric <= 0 then
      perform public.stock_config_refuse(format('lines[%s].quantity', i - 1), 'quantity_invalid');
    end if;
    select mm.* into v_m from public.supplier_item_mappings mm
     where mm.workspace_id = p_workspace_id and mm.supplier_id = p_supplier_id and mm.item_id = v_item
       and mm.preferred and mm.active and (mm.variant_id is null or mm.variant_id is not distinct from v_variant)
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
grant execute on function public.create_replenishment_draft_v1(uuid, uuid, uuid, jsonb) to authenticated;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

do $patch$
declare
  v_def text;
begin
  -- the order says goods are left to deliver by the same count: goods that left with its invoice are no longer owed
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.customer_order_json(public.customer_orders)'::regprocedure),
    $o$    'goods_to_deliver', o.order_type <> 'return' and o.status in ('confirmed', 'invoiced') and exists (
      select 1 from public.customer_order_revisions r
       cross join lateral jsonb_array_elements(r.lines) e
       where r.order_id = o.id and r.status = 'confirmed' and r.superseded_at is null
         and e ->> 'supply' = 'goods'
         and (e ->> 'quantity')::numeric > coalesce((
               select g.delivered from public.goods_delivered(o.workspace_id, 'order', o.id) g
                where g.line_id::text = e ->> 'line_id'), 0)));
$o$,
    $n$    'goods_to_deliver', o.order_type <> 'return' and o.status in ('confirmed', 'invoiced') and exists (
      select 1 from public.order_goods_left(o.id) g where g.quantity_left > 0));
$n$);
  if v_def is null then raise exception '1270: customer_order_json anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1270);
