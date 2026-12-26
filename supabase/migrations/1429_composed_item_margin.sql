-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- A composed item in variants is sold only with its variant named, and the item figures cost a charged item that is made of
-- others by its components.
--   * A sale that names no variant of a composed item in variants is refused (DKG12), at the till, from the queue of a till that
--     was offline and on a document, as it is for a plain item: which components leave depends on the variant.
--   * Before: a composed item was costed by the bills of the item itself. Bought ready made once and made from others since,
--     it kept its old cost and showed a margin that was too good; never bought itself, it showed none.
--   * Now: the cost is the sum of what its components cost, each by the quantity that left and by the method of the business
--     (average or last). With one component of unknown cost the margin is unknown.
--   * A component bought in another unit than its stock is counted in is converted; a unit that does not convert makes its
--     cost unknown.
--   * A plain item reads as before, and so does every key of the answer.
--   * An item made of others has no stock of its own, so the items whose opening stock is still to be entered leave it out.

-- The definition p_def with the one place p_old written as p_new; null unless it is there exactly once.
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.kpi_item_margins(uuid, text, text)'::regprocedure);
begin
  -- one more figure
  v_def := pg_temp.anchor_replace(v_def, $a$  v_prices jsonb; v_products jsonb; v_vendors jsonb;$a$,
    $n$  -- What one unit of the stock of an item costs, for what a composed item is made of.
  v_part_cost jsonb;
  v_prices jsonb; v_products jsonb; v_vendors jsonb;$n$);
  -- the unit a bill line was bought in
  v_def := pg_temp.anchor_replace(v_def, $a$else l.quantity end as qty,
$a$,
    $n$else l.quantity end as qty,
           -- A supply is counted in the unit of the stock; a line says the unit it was bought in.
           case when l.service_id is not null then nullif(btrim(l.unit), '') end as bought_in,
$n$);
  -- and its quantity in the unit of the stock
  v_def := pg_temp.anchor_replace(v_def, $a$'qty', r.qty, 'cost', r.cost,
$a$,
    $n$'qty', r.qty, 'cost', r.cost,
           -- the same quantity in the unit of the stock; null when the unit does not convert to it
           'stocked', (select r.qty * f.num / f.den
                         from public.services s
                        cross join lateral public.unit_factor(p_workspace_id, s.id, r.bought_in, s.inventory_unit) f
                        where s.id = r.item),
$n$);
  -- the consumptions one by one
  v_def := pg_temp.anchor_replace(v_def, $a$  -- billing month, net of VAT.
  select coalesce(jsonb_agg(jsonb_build_object(
           'item', x.item, 'units', x.units, 'net', x.net)), '[]'::jsonb)
    into v_sales
    from (select (e.payload ->> 'service_id')::uuid as item,
                 sum(coalesce((e.payload ->> 'quantity')::numeric, 1)) as units,
                 sum(public.vat_split_net(le.amount_cents, coalesce(le.vat_percent, 0))) as net
            from public.events e
$a$,
    $n$  -- billing month, net of VAT. A consumption that took the components of its
  -- item says them in its movements; 'own' counts the units sold as themselves.
  with sold as (
          select e.id, (e.payload ->> 'service_id')::uuid as item,
                 coalesce((e.payload ->> 'quantity')::numeric, 1) as units,
                 public.vat_split_net(le.amount_cents, coalesce(le.vat_percent, 0)) as net
            from public.events e
$n$);
  -- then by item, with the components they took
  v_def := pg_temp.anchor_replace(v_def, $a$           group by 1) x;
$a$,
    $n$  ), taken as (
    select m.event_id, m.item_id as part, sum(m.quantity) as quantity
      from public.stock_movements m
     where m.workspace_id = p_workspace_id and m.reason = 'sale' and m.composition_id is not null
       and m.event_id in (select s.id from sold s)
     group by 1, 2
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'item', x.item, 'units', x.units, 'net', x.net, 'own', x.own,
           'parts', (select jsonb_object_agg(p.part, p.quantity)
                       from (select t.part, sum(t.quantity) as quantity from taken t
                              where t.event_id in (select s.id from sold s where s.item = x.item)
                              group by 1) p))), '[]'::jsonb)
    into v_sales
    from (select s.item, sum(s.units) as units, sum(s.net) as net,
                 coalesce(sum(s.units) filter (where not exists (select 1 from taken t where t.event_id = s.id)), 0) as own
            from sold s group by 1) x;
$n$);
  -- what a unit of the stock of an item costs
  v_def := pg_temp.anchor_replace(v_def, $a$            from lines l group by 1) c;
$a$,
    $n$            from lines l group by 1) c;

  -- The same per unit of the stock, in which the movements of a component count;
  -- unknown when a bill it rests on names a unit that does not convert.
  with lines as (
    select * from jsonb_to_recordset(v_lines) x(
      item uuid, dated date, created timestamptz, stocked numeric, cost bigint)
  )
  select coalesce(jsonb_object_agg(c.item, c.unit_cost), '{}'::jsonb)
    into v_part_cost
    from (select l.item,
                 case when v_method = 'last'
                      then (array_agg(l.cost / nullif(l.stocked, 0) order by l.dated desc, l.created desc))[1]
                      when bool_and(l.stocked is not null) then sum(l.cost) / nullif(sum(l.stocked), 0) end as unit_cost
            from lines l group by 1) c;
$n$);
  -- the cost of a composed item
  v_def := pg_temp.anchor_replace(v_def, $a$x(item uuid, units numeric, net bigint)
  ), costed as (
    select s.item, s.units, s.net, (v_cost ->> s.item::text)::numeric as unit_cost
      from sales s
$a$,
    $n$x(item uuid, units numeric, net bigint, own numeric, parts jsonb)
  ), costed as (
    -- A composed item costs what its components cost, all of them or none; what was sold as itself, its own cost.
    select s.item, s.units, s.net,
           case when s.parts is null then (v_cost ->> s.item::text)::numeric
                else (made.cost + case when s.own = 0 then 0 else s.own * (v_cost ->> s.item::text)::numeric end)
                     / nullif(s.units, 0) end as unit_cost
      from sales s
     cross join lateral (
       select case when bool_and(v_part_cost ->> p.key is not null)
                   then sum(p.value::numeric * (v_part_cost ->> p.key)::numeric) end as cost
         from jsonb_each_text(coalesce(s.parts, '{}'::jsonb)) p) made
$n$);
  if v_def is null then
    raise exception 'kpi_item_margins: a place to change is not there once' using errcode = 'XX000';
  end if;
  execute v_def;
end $patch$;
revoke execute on function public.kpi_item_margins(uuid, text, text) from public, anon;

-- the components of a sold line: none are guessed for an item whose variant is not named
do $patch$
declare
  v_def text := pg_temp.anchor_replace(
    pg_get_functiondef('public.sold_line_parts(uuid, uuid, uuid, uuid, text, numeric, date, jsonb, boolean)'::regprocedure),
    $a$  for c in select * from public.sold_components($a$,
    $n$  -- which components leave depends on the variant: it is named, never guessed
  if p_variant_id is null and exists (select 1 from public.item_variants v where v.item_id = p_item_id and v.active) then
    raise exception 'this item has variants: the sale must name its variant' using errcode = 'DKG12';
  end if;
  for c in select * from public.sold_components($n$);
begin
  if v_def is null then
    raise exception 'sold_line_parts: a place to change is not there once' using errcode = 'XX000';
  end if;
  execute v_def;
end $patch$;
revoke execute on function public.sold_line_parts(uuid, uuid, uuid, uuid, text, numeric, date, jsonb, boolean) from public, anon, authenticated;

-- the items whose opening stock is still to be entered: not those made of others, which no door lets in
-- restates 1380
create or replace function public.stock_never_moved_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
begin
  perform public.stock_reader(p_workspace_id);
  return coalesce((
    select jsonb_agg(jsonb_build_object('item_id', s.id, 'variant_id', v.id,
             'variant_label', case when v.id is not null then public.stock_variant_label(v.id) end) order by s.name, s.id, v.canonical)
      from public.services s
      left join public.item_variants v on v.workspace_id = s.workspace_id and v.item_id = s.id and v.active
     where s.workspace_id = p_workspace_id and s.stockable and s.active
       and not exists (select 1 from public.item_composition_in_use(s.id, v.id, public.workspace_today(p_workspace_id)))
       -- goods that moved without naming a variant may have been any of them
       and not exists (select 1 from public.stock_movements m
                        where m.workspace_id = s.workspace_id and m.item_id = s.id
                          and (v.id is null or m.variant_id is null or m.variant_id = v.id))), '[]'::jsonb);
end
$function$;
revoke execute on function public.stock_never_moved_v1(uuid) from public, anon;
grant execute on function public.stock_never_moved_v1(uuid) to authenticated;

select public.set_deskilo_schema_version(1429);
