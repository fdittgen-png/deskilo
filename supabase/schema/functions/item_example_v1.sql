-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_example_v1(p_workspace_id uuid, p_draft jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
