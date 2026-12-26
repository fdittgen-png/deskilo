-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_goods_parts(p_workspace_id uuid, p_item_id uuid, p_variant_id uuid, p_from uuid, p_quantity text, p_unit text, p_input jsonb, p_taken jsonb DEFAULT '{}'::jsonb, p_below boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_item public.services;
  v_units jsonb := p_input -> 'units';
  v_named boolean := nullif(p_input ->> 'lot_id', '') is not null;
  v_lot uuid;
  v_qty numeric;
  v_left numeric;
  v_take numeric;
  v_entered numeric;
  v_unit text;
  v_expired numeric;
  v_parts jsonb := '[]'::jsonb;
  v_today date := public.workspace_today(p_workspace_id);
  -- the places the line may leave from, [p_from] first
  v_places uuid[] := array[p_from];
  v_plan jsonb := '[]'::jsonb;
  b record;
begin
  select * into v_item from public.services where id = p_item_id and workspace_id = p_workspace_id;
  if p_below then
    v_places := array(select t.id from public.stock_place_tree(p_workspace_id, p_from) with ordinality t (id, depth, ord) order by t.ord);
    if cardinality(v_places) = 0 then
      v_places := array[p_from];
    end if;
  end if;
  -- as before: the line as it was named, for the stock path to check
  if v_item.id is null or (coalesce(jsonb_typeof(v_units), '') <> 'array' and (v_named or v_item.tracking = 'none'))
     or coalesce(p_quantity, '') !~ '^[0-9]{1,12}(\.[0-9]{1,6})?$' then
    v_lot := case when coalesce(p_input ->> 'lot_id', '') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
                  then (p_input ->> 'lot_id')::uuid end;
    -- a named lot counts for the next line as what it takes, when its unit is one of the item's; over several places
    -- an untracked item is counted too
    if v_item.id is not null and (v_lot is not null or (cardinality(v_places) > 1 and not v_named))
       and coalesce(p_quantity, '') ~ '^[0-9]{1,12}(\.[0-9]{1,6})?$' then
      begin
        v_qty := public.stock_to_inventory(p_item_id, p_unit, p_quantity::numeric);
      exception when sqlstate 'DKG02' then
        v_qty := null;
      end;
    end if;
    -- over several places: from the places that hold it loose (what is packed in a unit is not taken loose), [p_from]
    -- first, less what this sale already takes there
    if cardinality(v_places) > 1 and coalesce(v_qty, 0) > 0 then
      v_left := v_qty;
      for b in
        select pl.id as place,
               coalesce((select sum(greatest(public.stock_hu_loose(p_workspace_id, p_item_id, p_variant_id, s.lot_id, pl.id), 0))
                           from public.stock_balances s
                          where s.workspace_id = p_workspace_id and s.item_id = p_item_id
                            and s.variant_id is not distinct from p_variant_id and s.location_id = pl.id and s.quantity > 0
                            and (v_lot is null or s.lot_id = v_lot)), 0)
               - coalesce((p_taken ->> (pl.id::text || ':' || coalesce(v_lot::text, '-' || p_item_id::text || coalesce(p_variant_id::text, ''))))::numeric, 0) as quantity
          from unnest(v_places) with ordinality pl (id, ord)
         order by pl.ord
      loop
        exit when v_left <= 0;
        continue when b.quantity <= 0;
        v_take := least(b.quantity, v_left);
        v_left := v_left - v_take;
        v_plan := v_plan || jsonb_build_array(jsonb_build_object('from', b.place, 'take', v_take));
      end loop;
      -- what no place here holds is asked of [p_from] itself: the stock path answers a shortage as it always did
      if v_left > 0 then
        if v_plan #>> '{0,from}' = p_from::text then
          v_plan := jsonb_set(v_plan, '{0,take}', to_jsonb((v_plan #>> '{0,take}')::numeric + v_left));
        else
          v_plan := jsonb_build_array(jsonb_build_object('from', p_from, 'take', v_left)) || v_plan;
        end if;
      end if;
      for b in select (x.e ->> 'from')::uuid as place, (x.e ->> 'take')::numeric as take
                 from jsonb_array_elements(v_plan) with ordinality x (e, ord) order by x.ord loop
        -- the sale unit, as below: the whole line from one place is the line as entered
        if b.take = v_qty then
          v_entered := p_quantity::numeric;
          v_unit := p_unit;
        else
          v_entered := round(b.take / public.stock_to_inventory(p_item_id, p_unit, 1), 6);
          v_unit := p_unit;
          if v_entered <= 0 or public.stock_to_inventory(p_item_id, p_unit, v_entered) <> b.take then
            v_entered := b.take;
            v_unit := v_item.inventory_unit;
          end if;
        end if;
        v_parts := v_parts || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
          'quantity', trim_scale(v_entered)::text, 'unit', v_unit, 'lot_id', nullif(p_input ->> 'lot_id', ''),
          'from', b.place, 'taken', trim_scale(b.take)::text)));
      end loop;
      return v_parts;
    end if;
    return jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
      'quantity', p_quantity, 'unit', p_unit, 'lot_id', nullif(p_input ->> 'lot_id', ''), 'units', v_units,
      'taken', case when v_lot is not null then trim_scale(v_qty)::text end)));
  end if;
  v_qty := public.stock_to_inventory(p_item_id, p_unit, p_quantity::numeric);
  if jsonb_typeof(v_units) = 'array' then
    if jsonb_array_length(v_units) <> v_qty then
      raise exception 'name the pieces: % named for a quantity of %', jsonb_array_length(v_units), trim_scale(v_qty)
        using errcode = 'DKG25';
    end if;
    v_lot := case when coalesce(p_input ->> 'lot_id', '') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
                  then (p_input ->> 'lot_id')::uuid end;
    -- each piece goes with its own lot (a lot the line names wins, and the stock path checks it) and, over several
    -- places, from the place it lies at when that is one of them
    select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
             'quantity', g.n::text, 'unit', v_item.inventory_unit, 'lot_id', g.lot, 'units', g.units, 'taken', g.n::text,
             'from', case when cardinality(v_places) > 1 then g.place end))
             order by g.first), '[]'::jsonb)
      into v_parts
      from (select p.lot, p.place, count(*) n, jsonb_agg(p.u order by p.ord) units, min(p.ord) first
              from (select x.u, x.ord, coalesce(v_lot, pc.lot_id) lot,
                           case when pc.location_id = any (v_places) then pc.location_id else p_from end place
                      from jsonb_array_elements(v_units) with ordinality x (u, ord)
                      left join lateral (
                        select q.lot_id, q.location_id from public.stock_tagged_units q
                         where q.workspace_id = p_workspace_id and q.id::text = lower(coalesce(x.u ->> 'piece_id', ''))
                        union all
                        select q.lot_id, q.location_id from public.stock_tags t join public.stock_tagged_units q on q.id = t.piece_id
                         where t.workspace_id = p_workspace_id and t.owner_kind = 'piece' and t.state = 'active'
                           and coalesce(x.u ->> 'piece_id', '') = ''
                           and t.code = public.stock_tag_normalize(x.u ->> 'tag')
                        limit 1) pc on true) p
             group by p.lot, p.place) g;
    return v_parts;
  end if;
  -- a lot-tracked item, no lot named: the lots on hand at these places less what this sale already takes, the first to
  -- expire first wherever it lies, [p_from] before the places below it
  v_left := v_qty;
  for b in
    select s.lot_id, s.location_id as place,
           -- over several places only what lies loose is planned: a unit packed at one of them never refuses a sale
           -- another place can serve; at one place alone the balance, as before
           case when cardinality(v_places) > 1
                then public.stock_hu_loose(p_workspace_id, p_item_id, p_variant_id, s.lot_id, s.location_id)
                else s.quantity end
           - coalesce((p_taken ->> (s.location_id::text || ':' || s.lot_id::text))::numeric, 0) quantity
      from public.stock_balances s
      join public.stock_lots l on l.id = s.lot_id
      join unnest(v_places) with ordinality pl (id, ord) on pl.id = s.location_id
     where s.workspace_id = p_workspace_id and s.item_id = p_item_id and s.variant_id is not distinct from p_variant_id
       and s.quantity > 0 and not public.stock_lot_expired(l.id, v_today)
     order by l.expires_on nulls last, l.created_datetime, l.id, pl.ord
  loop
    exit when v_left <= 0;
    continue when b.quantity <= 0;
    v_take := least(b.quantity, v_left);
    v_left := v_left - v_take;
    -- the sale unit: the whole line from one lot is the line as entered; a part is entered in the sale unit when it is
    -- an exact quantity of it, else in the inventory unit
    if v_take = v_qty then
      v_entered := p_quantity::numeric;
      v_unit := p_unit;
    else
      v_entered := round(v_take / public.stock_to_inventory(p_item_id, p_unit, 1), 6);
      v_unit := p_unit;
      if v_entered <= 0 or public.stock_to_inventory(p_item_id, p_unit, v_entered) <> v_take then
        v_entered := v_take;
        v_unit := v_item.inventory_unit;
      end if;
    end if;
    v_parts := v_parts || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
      'quantity', trim_scale(v_entered)::text, 'unit', v_unit, 'lot_id', b.lot_id, 'taken', trim_scale(v_take)::text,
      'from', case when cardinality(v_places) > 1 then b.place end)));
  end loop;
  if v_left > 0 then
    -- what is past its date here, less what this sale already takes of it (nothing: an expired lot is never planned)
    select coalesce(sum(s.quantity), 0) into v_expired
      from public.stock_balances s
      join public.stock_lots l on l.id = s.lot_id
     where s.workspace_id = p_workspace_id and s.item_id = p_item_id and s.variant_id is not distinct from p_variant_id
       and s.location_id = any (v_places) and s.quantity > 0 and public.stock_lot_expired(l.id, v_today);
    raise exception 'not that much on hand at this place' using errcode = 'DKG03',
      detail = jsonb_build_object('scope', 'lots', 'reason', case when v_expired > 0 then 'expired' else 'not_enough' end,
        'item_id', p_item_id, 'asked', trim_scale(v_qty)::text, 'held', trim_scale(v_qty - v_left)::text,
        'expired', trim_scale(v_expired)::text)::text;
  end if;
  return v_parts;
end;
$function$
