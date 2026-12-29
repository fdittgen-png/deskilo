-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new function that reads; what is restated answers as before, so an app of the last release sees no difference)
--
-- While an item is set up its form shows what buying and selling will do to the stock and the money. The draft is not stored, and
-- the functions of a sale read stored rows: so their arithmetic stands here in functions that take values, and both use it.

-- What a quantity of a unit that holds num / den of another one is in that other one.
create or replace function public.unit_quantity(p_quantity numeric, p_num bigint, p_den bigint)
 returns numeric language sql immutable set search_path to 'public'
as $function$ select p_quantity * p_num / p_den $function$;

-- What one pack costs in minor units: its own price, else the price of one times what it holds, rounded to the minor unit.
create or replace function public.pack_price(p_price bigint, p_own bigint, p_num bigint, p_den bigint)
 returns bigint language sql immutable set search_path to 'public'
as $function$ select coalesce(p_own, round(p_price::numeric * p_num / p_den)::bigint) $function$;

-- What the stock keeps of a quantity: six decimals.
create or replace function public.stock_kept(p_quantity numeric)
 returns numeric language sql immutable set search_path to 'public'
as $function$ select round(p_quantity, 6) $function$;

-- How much of a component leaves the stock when p_waste percent of it are lost.
create or replace function public.part_with_waste(p_quantity numeric, p_waste numeric)
 returns numeric language sql immutable set search_path to 'public'
as $function$ select p_quantity * (100 + p_waste) / 100 $function$;

-- A whole number of a draft; null when it is none.
create or replace function public.item_example_whole(p_value jsonb)
 returns bigint language sql immutable set search_path to 'public'
as $function$ select case when p_value #>> '{}' ~ '^[0-9]{1,15}$' then (p_value #>> '{}')::bigint end $function$;

-- restates 1266
CREATE OR REPLACE FUNCTION public.item_unit_price_from(p_workspace_id uuid, p_item_id uuid, p_unit text, p_price bigint, p_own boolean)
 RETURNS bigint
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inventory text;
  v_own bigint;
  v_num bigint;
  v_den bigint;
begin
  select s.inventory_unit into v_inventory
    from public.services s where s.id = p_item_id and s.workspace_id = p_workspace_id;
  if v_inventory is null then
    raise exception 'unknown item' using errcode = 'DKG04';
  end if;
  if btrim(coalesce(p_unit, '')) = '' or p_unit = v_inventory then
    return p_price;
  end if;
  if p_own then
    select i.price_cents into v_own from public.item_units i where i.item_id = p_item_id and i.unit = p_unit;
    if v_own is not null then
      return v_own;
    end if;
    select g.sale_price into v_own from public.item_group_unit_values(p_item_id) g where g.sale_unit = p_unit;
    if v_own is not null then
      return v_own;
    end if;
  end if;
  select f.num, f.den into v_num, v_den from public.unit_factor(p_workspace_id, p_item_id, p_unit, v_inventory) f;
  if v_num is null then
    raise exception 'no conversion from % to % is defined for this item', p_unit, v_inventory using errcode = 'DKG02';
  end if;
  return public.pack_price(p_price, null, v_num, v_den);
end;
$function$;

-- restates 0968
CREATE OR REPLACE FUNCTION public.unit_convert(p_workspace_id uuid, p_item_id uuid, p_from text, p_to text, p_quantity numeric)
 RETURNS numeric
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_num bigint;
  v_den bigint;
begin
  select f.num, f.den into v_num, v_den from public.unit_factor(p_workspace_id, p_item_id, p_from, p_to) f;
  if v_num is null then
    raise exception 'no conversion from % to % is defined for this item', p_from, p_to using errcode = 'DKG02';
  end if;
  return public.unit_quantity(p_quantity, v_num, v_den);
end;
$function$;

-- restates 1424
CREATE OR REPLACE FUNCTION public.item_parts_of_one(p_item_id uuid, p_variant_id uuid, p_day date DEFAULT NULL::date)
 RETURNS TABLE(item_id uuid, variant_id uuid, quantity numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- the items of the level, each once, with the revision it is made by
  v_level jsonb;
  v_goods jsonb := '[]'::jsonb;
  v_depth integer := 0;
begin
  v_level := jsonb_build_array(jsonb_build_object('i', p_item_id, 'v', p_variant_id, 'q', 1,
    'c', (select c.id from public.item_composition_in_use(p_item_id, p_variant_id, p_day) c)));
  loop
    v_goods := v_goods || coalesce((select jsonb_agg(e) from jsonb_array_elements(v_level) e where e ->> 'c' is null), '[]'::jsonb);
    exit when not exists (select 1 from jsonb_array_elements(v_level) e where e ->> 'c' is not null);
    v_depth := v_depth + 1;
    if v_depth > public.item_composition_levels_max() then
      raise exception 'item %: its composition has more than % levels', p_item_id, public.item_composition_levels_max() using errcode = 'XX000';
    end if;
    select jsonb_agg(jsonb_build_object('i', n.i, 'v', n.v, 'q', n.q, 'c', (select c.id from public.item_composition_in_use(n.i, n.v, p_day) c)))
      into v_level
      from (select p.component_item_id as i, p.component_variant_id as v,
                   sum(l.q * public.part_with_waste(public.stock_to_inventory(p.component_item_id, p.unit, p.quantity), p.waste_percent)) as q
              from jsonb_to_recordset(v_level) as l(q numeric, c uuid)
              join public.item_composition_parts p on p.composition_id = l.c
             group by p.component_item_id, p.component_variant_id) n;
  end loop;
  return query select g.i, g.v, sum(g.q) from jsonb_to_recordset(v_goods) as g(i uuid, v uuid, q numeric) group by g.i, g.v;
end;
$function$;

-- restates 1424
CREATE OR REPLACE FUNCTION public.item_parts_on_day(p_item_id uuid, p_variant_id uuid, p_quantity numeric, p_day date)
 RETURNS TABLE(item_id uuid, variant_id uuid, quantity numeric, composition_id uuid, composition_revision integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select o.item_id, o.variant_id, public.stock_kept(o.quantity * p_quantity), c.id, c.revision
    from public.item_parts_of_one(p_item_id, p_variant_id, p_day) o
    left join public.item_composition_in_use(p_item_id, p_variant_id, p_day) c on true
   order by o.item_id, o.variant_id nulls first
$function$;

-- What a unit of a draft holds, looked up in the order of unit_factor: the packs of the draft, the units its group gives, the
-- conversions of the business. No row where nothing says it.
create or replace function public.item_example_factor(p_workspace_id uuid, p_draft jsonb, p_followed jsonb, p_unit text)
 returns table(num bigint, den bigint)
 language sql stable security definer set search_path to 'public'
as $function$
  select f.num, f.den
    from (select 0 as place, 0::bigint as ord, 1::bigint as num, 1::bigint as den where p_unit = p_draft ->> 'inventory_unit'
          union all
          select 1, u.ord, public.item_example_whole(u.e -> 'factor_num'), public.item_example_whole(u.e -> 'factor_den')
            from jsonb_array_elements(p_draft -> 'units') with ordinality u (e, ord) where u.e ->> 'unit' = p_unit
          union all
          select 2, g.ord, (g.e ->> 'num')::bigint, (g.e ->> 'den')::bigint
            from jsonb_array_elements(p_followed) with ordinality g (e, ord) where g.e ->> 'unit' = p_unit and g.e ->> 'num' is not null
          union all
          select 3, 0, c.num, c.den from public.unit_factor(p_workspace_id, null, p_unit, p_draft ->> 'inventory_unit') c) f
   order by f.place, f.ord limit 1
$function$;

-- The fields of a draft that cannot be read, by the names the form knows them by; what is not said at all is no mistake.
-- An id or a unit counts only when it is this business's own, and a size only when it is one of the item it stands with.
create or replace function public.item_example_unreadable(p_workspace_id uuid, p_draft jsonb)
 returns jsonb language sql stable security definer set search_path to 'public'
as $function$
  select coalesce(jsonb_agg(x.field order by x.place, x.ord), '[]'::jsonb)
    from (select 1 as place, 0::bigint as ord, 'price' as field
           where coalesce(p_draft ->> 'price_cents', '0') !~ '^[0-9]{1,15}$'
          union all
          select 2, 0, 'variant.price' where coalesce(p_draft #>> '{variant,price_cents}', '0') !~ '^[0-9]{1,15}$'
          union all
          select 3, u.ord, format('units[%s].%s', u.ord - 1, k.name)
            from jsonb_array_elements(p_draft -> 'units') with ordinality u (e, ord)
           cross join (values ('factor_num'), ('factor_den'), ('price_cents')) k (name)
           where coalesce(u.e ->> 'unit', '') <> ''
             and case when k.name = 'price_cents' then coalesce(u.e ->> k.name, '0') !~ '^[0-9]{1,15}$'
                      else coalesce(public.item_example_whole(u.e -> k.name), 0) = 0 end
          union all
          select 4, 0, 'cost' where jsonb_typeof(p_draft -> 'cost') = 'object'
             and (public.item_example_whole(p_draft #> '{cost,minor}') is null
                  or coalesce(public.item_example_whole(p_draft #> '{cost,num}'), 0) = 0
                  or coalesce(public.item_example_whole(p_draft #> '{cost,den}'), 0) = 0)
             and public.has_permission(p_workspace_id, 'viewFinances')
          union all
          select 5, 0, 'vat_rate_id' where nullif(p_draft ->> 'vat_rate_id', '') is not null
             and not exists (select 1 from public.vat_rates r where r.workspace_id = p_workspace_id and r.id::text = p_draft ->> 'vat_rate_id')
          union all
          select 6, c.ord, format('components[%s]', c.ord - 1)
            from jsonb_array_elements(p_draft -> 'components') with ordinality c (e, ord)
           where coalesce(c.e ->> 'quantity', '') !~ '^[0-9]{1,12}(\.[0-9]{1,6})?$'
              or coalesce(c.e ->> 'waste_percent', '0') !~ '^[0-9]{1,3}(\.[0-9]{1,6})?$'
              or c.e ->> 'item_id' = p_draft ->> 'item_id'
              -- the ids are compared as text: one that is no uuid is unreadable, not an error
              or not exists (select 1 from public.services s
                              where s.workspace_id = p_workspace_id and s.id::text = c.e ->> 'item_id'
                                and (coalesce(c.e ->> 'variant_id', '') = ''
                                     or exists (select 1 from public.item_variants v where v.workspace_id = p_workspace_id
                                                   and v.item_id = s.id and v.id::text = c.e ->> 'variant_id'))
                                and exists (select 1 from public.unit_factor(p_workspace_id, s.id, nullif(c.e ->> 'unit', ''), s.inventory_unit)))
          union all
          select 7, 0, 'group_id' where coalesce(p_draft ->> 'group_id', '') <> ''
             and not exists (select 1 from public.item_groups g where g.workspace_id = p_workspace_id and g.id::text = p_draft ->> 'group_id')
          union all
          select 8, 0, 'variant' where coalesce(p_draft #>> '{variant,id}', '') <> ''
             and not exists (select 1 from public.item_variants v where v.workspace_id = p_workspace_id
                                and v.item_id::text = p_draft ->> 'item_id' and v.id::text = p_draft #>> '{variant,id}')
          union all
          select 9, n.ord, n.field
            from (select k.ord, k.name as field, p_draft ->> k.name as code
                    from (values (1::bigint, 'inventory_unit'), (2, 'sale_unit'), (3, 'purchase_unit')) k (ord, name)
                  union all
                  select 3 + u.ord, format('units[%s].unit', u.ord - 1), u.e ->> 'unit'
                    from jsonb_array_elements(p_draft -> 'units') with ordinality u (e, ord)) n
           where coalesce(n.code, '') <> ''
             and not exists (select 1 from public.workspace_units w where w.workspace_id = p_workspace_id and w.code = n.code)) x
$function$;

-- What leaves the stock when one of a draft made of other items is sold: its components, and theirs, as a sale takes them.
create or replace function public.item_example_parts(p_workspace_id uuid, p_draft jsonb)
 returns jsonb language sql stable security definer set search_path to 'public'
as $function$
  select coalesce(jsonb_agg(jsonb_build_object('name', public.item_part_name(n.item_id, n.variant_id),
           'quantity', trim_scale(public.stock_kept(n.quantity))::text, 'unit', s.inventory_unit) order by n.first, s.name, s.id), '[]'::jsonb)
    from (select o.item_id, o.variant_id, min(c.ord) as first,
                 sum(o.quantity * public.part_with_waste(
                   public.stock_to_inventory((c.e ->> 'item_id')::uuid, nullif(c.e ->> 'unit', ''), (c.e ->> 'quantity')::numeric),
                   coalesce(c.e ->> 'waste_percent', '0')::numeric)) as quantity
            from jsonb_array_elements(p_draft -> 'components') with ordinality c (e, ord)
           cross join lateral public.item_parts_of_one((c.e ->> 'item_id')::uuid, nullif(c.e ->> 'variant_id', '')::uuid,
                                                       public.workspace_today(p_workspace_id)) o
           group by o.item_id, o.variant_id) n
    join public.services s on s.id = n.item_id
$function$;

-- What buying and selling an item will do to the stock and the money, for the draft p_draft of its form: lines in order, hints by
-- code, and what leaves the stock of other items. It stores nothing and says no sentence. A field it cannot read is named.
create or replace function public.item_example_v1(p_workspace_id uuid, p_draft jsonb)
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $function$
declare
  v_draft jsonb;
  v_finances boolean := public.has_permission(p_workspace_id, 'viewFinances');
  v_item public.services;
  v_own_price boolean;
  v_followed jsonb;
  v_unreadable jsonb;
  v_inventory text;
  v_kept boolean;
  v_made boolean;
  v_price bigint;
  v_promo bigint;
  v_percent numeric;
  v_unit text;
  v_num bigint;
  v_den bigint;
  v_stock numeric := 0;
  v_took numeric;
  v_amount bigint;
  v_singles bigint;
  v_net bigint;
  v_cost bigint;
  v_lines jsonb := '[]'::jsonb;
  v_hints jsonb := '[]'::jsonb;
  r record;
begin
  -- whoever may save a part of the form, never an assistant
  if public.mcp_is_delegated() or not (public.is_owner_of(p_workspace_id)
       or public.has_permission(p_workspace_id, 'manageServices') or public.has_permission(p_workspace_id, 'manageStock')) then
    raise exception 'not allowed to set up an item' using errcode = 'DKN01';
  end if;
  if coalesce(jsonb_typeof(p_draft), '') <> 'object' or coalesce(p_draft ->> 'inventory_unit', '') = '' then
    raise exception 'the draft is malformed' using errcode = 'DKG11';
  end if;
  v_draft := p_draft || jsonb_build_object(
    'units', case when jsonb_typeof(p_draft -> 'units') = 'array' then p_draft -> 'units' else '[]'::jsonb end,
    'components', case when jsonb_typeof(p_draft -> 'components') = 'array' then p_draft -> 'components' else '[]'::jsonb end);
  v_inventory := v_draft ->> 'inventory_unit';
  v_kept := coalesce((v_draft ->> 'stockable')::boolean, false);
  v_made := jsonb_array_length(v_draft -> 'components') > 0;
  select * into v_item from public.services s where s.workspace_id = p_workspace_id and s.id::text = v_draft ->> 'item_id';
  if v_item.id is null and coalesce(v_draft ->> 'item_id', '') <> '' then
    raise exception 'not an item of this business' using errcode = 'DKG04';
  end if;

  v_unreadable := public.item_example_unreadable(p_workspace_id, v_draft);
  -- what the group of the draft gives, each value from the nearest group that has it, in the order unit_factor asks
  select jsonb_build_array(
           jsonb_build_object('unit', coalesce(nullif(v_draft ->> 'sale_unit', ''), n.default_sale_unit, q.default_sale_unit),
             'num', coalesce(n.default_sale_factor_num, q.default_sale_factor_num),
             'den', coalesce(n.default_sale_factor_den, q.default_sale_factor_den, 1),
             'price', coalesce(n.default_sale_price_cents, q.default_sale_price_cents)),
           jsonb_build_object('unit', coalesce(nullif(v_draft ->> 'purchase_unit', ''), n.default_purchase_unit, q.default_purchase_unit),
             'num', coalesce(n.default_purchase_factor_num, q.default_purchase_factor_num),
             'den', coalesce(n.default_purchase_factor_den, q.default_purchase_factor_den, 1)),
           jsonb_build_object('unit', coalesce(n.default_receive_unit, q.default_receive_unit),
             'num', coalesce(n.default_receive_factor_num, q.default_receive_factor_num),
             'den', coalesce(n.default_receive_factor_den, q.default_receive_factor_den, 1)))
    into v_followed
    from (select 1) one
    left join public.item_groups n on n.workspace_id = p_workspace_id and n.id::text = v_draft ->> 'group_id'
    left join public.item_groups q on q.id = n.parent_id;

  v_unit := case when v_kept and not v_made and coalesce((v_draft ->> 'bought')::boolean, true)
                 then nullif(v_followed #>> '{1,unit}', v_inventory) end;
  if v_unit is not null and v_unreadable = '[]'::jsonb then
    select f.num, f.den into v_num, v_den from public.item_example_factor(p_workspace_id, v_draft, v_followed, v_unit) f;
    if v_num is null then
      v_unreadable := '["purchase_unit"]'::jsonb;
    end if;
  end if;
  if v_unreadable <> '[]'::jsonb then
    return jsonb_build_object('unreadable', v_unreadable, 'lines', '[]'::jsonb, 'hints', '[]'::jsonb, 'parts', '[]'::jsonb);
  end if;

  if v_kept and not v_made then
    v_stock := case when v_unit is null then 10 else public.stock_kept(public.unit_quantity(2, v_num, v_den)) end;
    v_lines := jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('kind', 'arrives',
      'quantity', case when v_unit is null then '10' else '2' end, 'unit', coalesce(v_unit, v_inventory),
      'holds', case when v_unit is not null then trim_scale(public.stock_kept(public.unit_quantity(1, v_num, v_den)))::text end,
      'stock', trim_scale(v_stock)::text)));
  end if;

  -- a size with its own price is sold for it, and then no pack has a price of its own (document_line_price)
  v_own_price := v_draft #>> '{variant,price_cents}' is null;
  v_promo := case when v_own_price and v_item.id is not null then public.item_promo_price(v_item) end;
  v_price := case when v_own_price then coalesce(v_promo, public.item_example_whole(v_draft -> 'price_cents'))
                  else public.item_example_whole(v_draft #> '{variant,price_cents}') end;
  if not public.workspace_charges_vat(p_workspace_id) then
    v_percent := 0;
  else
    select t.percent into v_percent from public.vat_rates t
     where t.workspace_id = p_workspace_id and t.id::text = v_draft ->> 'vat_rate_id';
  end if;

  if coalesce((v_draft ->> 'sold')::boolean, false) then
    for r in
      select 0::bigint as ord, v_inventory as unit, null::bigint as own, 1::bigint as num, 1::bigint as den
      union all
      -- the unit it is sold in by its group, or by a conversion of the business, stands in no row of the form: it is the first pack
      select 1, g.unit, case when v_own_price then g.price end, f.num, f.den
        from (select v_followed #>> '{0,unit}' as unit, (v_followed #>> '{0,price}')::bigint as price) g
       cross join lateral public.item_example_factor(p_workspace_id, v_draft, v_followed, g.unit) f
       where v_kept and g.unit <> v_inventory
         and not exists (select 1 from jsonb_array_elements(v_draft -> 'units') u (e) where u.e ->> 'unit' = g.unit)
      union all
      -- a service, and goods not kept in stock, have one price; the unit it only arrives in is not offered as a pack
      (select u.ord + 1, u.e ->> 'unit', case when v_own_price then coalesce(public.item_example_whole(u.e -> 'price_cents'),
                case when u.e ->> 'unit' = v_followed #>> '{0,unit}' then (v_followed #>> '{0,price}')::bigint end) end,
              public.item_example_whole(u.e -> 'factor_num'), public.item_example_whole(u.e -> 'factor_den')
         from jsonb_array_elements(v_draft -> 'units') with ordinality u (e, ord)
        where v_kept and coalesce(u.e ->> 'unit', '') not in ('', v_inventory)
          and (u.e ->> 'unit' is distinct from v_unit or u.e ->> 'price_cents' is not null or u.e ->> 'unit' = v_followed #>> '{0,unit}')
        order by u.ord limit 3)
      order by 1 limit 4
    loop
      v_amount := case when r.ord = 0 then v_price else public.pack_price(v_price, r.own, r.num, r.den) end;
      v_took := public.stock_kept(public.unit_quantity(1, r.num, r.den));
      -- more than arrived is not taken: the line then says the money alone
      if v_kept and not v_made and v_took <= v_stock then
        v_stock := v_stock - v_took;
      else
        v_took := null;
      end if;
      v_net := null;
      v_cost := null;
      if v_finances and v_percent is not null and jsonb_typeof(v_draft -> 'cost') = 'object' then
        v_net := public.vat_split_net(v_amount, v_percent);
        v_cost := round(public.unit_quantity(1, r.num, r.den) * public.item_example_whole(v_draft #> '{cost,minor}')
                        * public.item_example_whole(v_draft #> '{cost,den}') / public.item_example_whole(v_draft #> '{cost,num}'))::bigint;
      end if;
      v_lines := v_lines || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('kind', 'sold', 'quantity', '1', 'unit', r.unit,
        'stock', case when v_took is not null then trim_scale(v_stock)::text end, 'amount_minor', v_amount, 'earned_minor', v_net - v_cost)));
      v_singles := public.pack_price(v_price, null, r.num, r.den);
      if r.ord > 0 and v_amount > v_singles then
        v_hints := v_hints || jsonb_build_array(jsonb_build_object('code', 'pack_dearer', 'unit', r.unit, 'amount_minor', v_amount, 'other_minor', v_singles));
      end if;
      if v_net < v_cost then
        v_hints := v_hints || jsonb_build_array(jsonb_build_object('code', 'under_cost', 'unit', r.unit, 'amount_minor', v_net, 'other_minor', v_cost));
      end if;
    end loop;
    if v_promo is not null then
      v_hints := v_hints || jsonb_build_array(jsonb_build_object('code', 'promotion'));
    end if;
  end if;
  if v_kept then
    select v_hints || coalesce(jsonb_agg(jsonb_build_object('code', 'remainder', 'unit', u.e ->> 'unit',
             'num', public.item_example_whole(u.e -> 'factor_num'), 'den', public.item_example_whole(u.e -> 'factor_den')) order by u.ord), '[]'::jsonb)
      into v_hints
      from jsonb_array_elements(v_draft -> 'units') with ordinality u (e, ord)
     where coalesce(u.e ->> 'unit', '') <> ''
       and public.item_example_whole(u.e -> 'factor_num') % public.item_example_whole(u.e -> 'factor_den') <> 0;
  end if;
  return jsonb_build_object('unreadable', '[]'::jsonb, 'lines', v_lines, 'hints', v_hints,
    'parts', case when v_made and coalesce((v_draft ->> 'sold')::boolean, false) then public.item_example_parts(p_workspace_id, v_draft) else '[]'::jsonb end);
exception when numeric_value_out_of_range then
  -- too large to count with is as good as unreadable
  return jsonb_build_object('unreadable', '["price"]'::jsonb, 'lines', '[]'::jsonb, 'hints', '[]'::jsonb, 'parts', '[]'::jsonb);
end;
$function$;

revoke execute on function public.item_unit_price_from(uuid, uuid, text, bigint, boolean) from public, anon;
revoke execute on function public.unit_convert(uuid, uuid, text, text, numeric) from public, anon;
revoke execute on function public.item_parts_of_one(uuid, uuid, date) from public, anon;
revoke execute on function public.item_parts_on_day(uuid, uuid, numeric, date) from public, anon;
revoke execute on function public.unit_quantity(numeric, bigint, bigint) from public, anon, authenticated;
revoke execute on function public.pack_price(bigint, bigint, bigint, bigint) from public, anon, authenticated;
revoke execute on function public.stock_kept(numeric) from public, anon, authenticated;
revoke execute on function public.part_with_waste(numeric, numeric) from public, anon, authenticated;
revoke execute on function public.item_example_whole(jsonb) from public, anon, authenticated;
revoke execute on function public.item_example_factor(uuid, jsonb, jsonb, text) from public, anon, authenticated;
revoke execute on function public.item_example_unreadable(uuid, jsonb) from public, anon, authenticated;
revoke execute on function public.item_example_parts(uuid, jsonb) from public, anon, authenticated;
revoke execute on function public.item_example_v1(uuid, jsonb) from public, anon;
grant execute on function public.item_example_v1(uuid, jsonb) to authenticated;

select public.set_deskilo_schema_version(1519);
