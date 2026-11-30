-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_goods_parts(p_workspace_id uuid, p_item_id uuid, p_variant_id uuid, p_from uuid, p_quantity text, p_unit text, p_input jsonb, p_taken jsonb DEFAULT '{}'::jsonb)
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
  b record;
begin
  select * into v_item from public.services where id = p_item_id and workspace_id = p_workspace_id;
  -- as before: the line as it was named, for the stock path to check
  if v_item.id is null or (coalesce(jsonb_typeof(v_units), '') <> 'array' and (v_named or v_item.tracking = 'none'))
     or coalesce(p_quantity, '') !~ '^[0-9]{1,12}(\.[0-9]{1,6})?$' then
    v_lot := case when coalesce(p_input ->> 'lot_id', '') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
                  then (p_input ->> 'lot_id')::uuid end;
    -- a named lot counts for the next line as what it takes, when its unit is one of the item's
    if v_item.id is not null and v_lot is not null and coalesce(p_quantity, '') ~ '^[0-9]{1,12}(\.[0-9]{1,6})?$' then
      begin
        v_qty := public.stock_to_inventory(p_item_id, p_unit, p_quantity::numeric);
      exception when sqlstate 'DKG02' then
        v_qty := null;
      end;
    end if;
    return jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
      'quantity', p_quantity, 'unit', p_unit, 'lot_id', nullif(p_input ->> 'lot_id', ''), 'units', v_units,
      'taken', trim_scale(v_qty)::text)));
  end if;
  v_qty := public.stock_to_inventory(p_item_id, p_unit, p_quantity::numeric);
  if jsonb_typeof(v_units) = 'array' then
    if jsonb_array_length(v_units) <> v_qty then
      raise exception 'name the pieces: % named for a quantity of %', jsonb_array_length(v_units), trim_scale(v_qty)
        using errcode = 'DKG25';
    end if;
    v_lot := case when coalesce(p_input ->> 'lot_id', '') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
                  then (p_input ->> 'lot_id')::uuid end;
    -- each piece goes with its own lot (a lot the line names wins, and the stock path checks it)
    select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
             'quantity', g.n::text, 'unit', v_item.inventory_unit, 'lot_id', g.lot, 'units', g.units, 'taken', g.n::text))
             order by g.first), '[]'::jsonb)
      into v_parts
      from (select p.lot, count(*) n, jsonb_agg(p.u order by p.ord) units, min(p.ord) first
              from (select x.u, x.ord,
                           coalesce(v_lot,
                             (select pc.lot_id from public.stock_tagged_units pc
                               where pc.workspace_id = p_workspace_id
                                 and pc.id::text = lower(coalesce(x.u ->> 'piece_id', ''))),
                             (select pc.lot_id from public.stock_tags t join public.stock_tagged_units pc on pc.id = t.piece_id
                               where t.workspace_id = p_workspace_id and t.owner_kind = 'piece' and t.state = 'active'
                                 and coalesce(x.u ->> 'piece_id', '') = ''
                                 and t.code = public.stock_tag_normalize(x.u ->> 'tag'))) lot
                      from jsonb_array_elements(v_units) with ordinality x (u, ord)) p
             group by p.lot) g;
    return v_parts;
  end if;
  -- a lot-tracked item, no lot named: the lots on hand less what this sale already takes, the first to expire first
  v_left := v_qty;
  for b in
    select s.lot_id, s.quantity - coalesce((p_taken ->> (p_from::text || ':' || s.lot_id::text))::numeric, 0) quantity
      from public.stock_balances s
      join public.stock_lots l on l.id = s.lot_id
     where s.workspace_id = p_workspace_id and s.item_id = p_item_id and s.variant_id is not distinct from p_variant_id
       and s.location_id = p_from and s.quantity > 0 and not public.stock_lot_expired(l.id, v_today)
     order by l.expires_on nulls last, l.created_datetime, l.id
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
    v_parts := v_parts || jsonb_build_array(jsonb_build_object(
      'quantity', trim_scale(v_entered)::text, 'unit', v_unit, 'lot_id', b.lot_id, 'taken', trim_scale(v_take)::text));
  end loop;
  if v_left > 0 then
    -- what is past its date here, less what this sale already takes of it (nothing: an expired lot is never planned)
    select coalesce(sum(s.quantity), 0) into v_expired
      from public.stock_balances s
      join public.stock_lots l on l.id = s.lot_id
     where s.workspace_id = p_workspace_id and s.item_id = p_item_id and s.variant_id is not distinct from p_variant_id
       and s.location_id = p_from and s.quantity > 0 and public.stock_lot_expired(l.id, v_today);
    raise exception 'not that much on hand at this place' using errcode = 'DKG03',
      detail = jsonb_build_object('scope', 'lots', 'reason', case when v_expired > 0 then 'expired' else 'not_enough' end,
        'item_id', p_item_id, 'asked', trim_scale(v_qty)::text, 'held', trim_scale(v_qty - v_left)::text,
        'expired', trim_scale(v_expired)::text)::text;
  end if;
  return v_parts;
end;
$function$
