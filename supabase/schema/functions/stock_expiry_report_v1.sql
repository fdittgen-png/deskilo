-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_expiry_report_v1(p_workspace_id uuid, p_on date DEFAULT NULL::date, p_scope text DEFAULT 'both'::text, p_horizon_days integer DEFAULT NULL::integer, p_location_id uuid DEFAULT NULL::uuid, p_group_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT 50, p_after jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_zero constant uuid := '00000000-0000-0000-0000-000000000000';
  v_on date;
  v_horizon int;
  v_exp date; v_code text; v_loc uuid; v_item uuid; v_var uuid; v_lot uuid; v_piece uuid;
  v_rows jsonb; v_n int; v_last jsonb;
begin
  perform public.stock_page_reader(p_workspace_id, p_limit);
  if not public.feature_effective(p_workspace_id, 'stockExpiryReport') then
    return jsonb_build_object('rows', '[]'::jsonb, 'complete', true, 'next', null, 'as_of', null);
  end if;
  if p_scope is null or p_scope not in ('expired', 'expiring', 'both') then
    raise exception 'invalid scope' using errcode = 'DKG09';
  end if;
  if p_horizon_days is not null and (p_horizon_days < 1 or p_horizon_days > 3650) then
    raise exception 'invalid horizon' using errcode = 'DKG09';
  end if;
  v_on := coalesce(p_on, public.workspace_today(p_workspace_id));
  v_horizon := coalesce(p_horizon_days, (public.setting_value(p_workspace_id, 'stock.expiry_horizon_days') #>> '{}')::int);
  if p_after is not null then
    begin
      if p_after->>'version' is distinct from '1' then raise exception 'invalid cursor' using errcode = 'DKG09'; end if;
      v_exp := (p_after->>'expires_on')::date;
      v_code := p_after->>'location_code';
      v_loc := (p_after->>'location_id')::uuid;
      v_item := (p_after->>'item_id')::uuid;
      v_var := coalesce((p_after->>'variant_id')::uuid, v_zero);
      v_lot := coalesce((p_after->>'lot_id')::uuid, v_zero);
      v_piece := coalesce((p_after->>'piece_id')::uuid, v_zero);
      if v_exp is null or v_code is null or v_loc is null or v_item is null then raise exception 'invalid cursor' using errcode = 'DKG09'; end if;
    exception when invalid_text_representation or invalid_datetime_format or datetime_field_overflow then
      raise exception 'invalid cursor' using errcode = 'DKG09';
    end;
  end if;
  with src as (
    -- what a lot holds at a real place (an item tracked piece by piece is read by piece, below)
    select b.item_id, b.variant_id, b.lot_id, null::uuid as piece_id, b.location_id, b.quantity, t.expires_on, null::text as tag
      from public.stock_balances b
      join public.services s on s.id = b.item_id
      join public.stock_lots t on t.id = b.lot_id
     where b.workspace_id = p_workspace_id and b.quantity > 0 and t.expires_on is not null and s.tracking is distinct from 'serial'
    union all
    select u.item_id, u.variant_id, u.lot_id, u.id, u.location_id, 1::numeric, t.expires_on,
           (select g.code from public.stock_tags g where g.workspace_id = p_workspace_id and g.piece_id = u.id and g.state = 'active'
             order by g.created_datetime, g.id limit 1)
      from public.stock_tagged_units u
      join public.stock_lots t on t.id = u.lot_id
     where u.workspace_id = p_workspace_id and u.state = 'in_stock' and t.expires_on is not null
  ), page as (
    select x.item_id, x.variant_id, x.lot_id, x.piece_id, x.location_id, x.quantity, x.expires_on, x.tag,
           s.name as item_name, s.inventory_unit as unit, l.code as location_code, l.name as location_name, t.lot_code
      from src x
      join public.services s on s.id = x.item_id
      join public.stock_locations l on l.id = x.location_id
      join public.stock_location_kinds k on k.key = l.kind
      join public.stock_lots t on t.id = x.lot_id
     where not k.virtual
       and (p_location_id is null or x.location_id = p_location_id)
       and (p_group_id is null or s.group_id = p_group_id
            or s.group_id in (select g.id from public.item_groups g where g.workspace_id = p_workspace_id and g.parent_id = p_group_id))
       and ((p_scope in ('expired', 'both') and x.expires_on < v_on)
         or (p_scope in ('expiring', 'both') and x.expires_on >= v_on and x.expires_on <= v_on + v_horizon))
       and (p_after is null
            or (x.expires_on, l.code, x.location_id, x.item_id, coalesce(x.variant_id, v_zero), coalesce(x.lot_id, v_zero), coalesce(x.piece_id, v_zero))
             > (v_exp, v_code, v_loc, v_item, v_var, v_lot, v_piece))
     order by x.expires_on, l.code, x.location_id, x.item_id, coalesce(x.variant_id, v_zero), coalesce(x.lot_id, v_zero), coalesce(x.piece_id, v_zero)
     limit p_limit + 1)
  select count(*), coalesce(jsonb_agg(jsonb_build_object(
           'item_id', item_id, 'item_name', item_name, 'variant_id', variant_id, 'variant_label', public.stock_variant_label(variant_id),
           'lot_id', lot_id, 'lot_code', lot_code, 'piece_id', piece_id, 'tag', tag,
           'expires_on', expires_on, 'days', expires_on - v_on,
           'quantity', quantity::text, 'unit', unit,
           'location_id', location_id, 'location_code', location_code, 'location_name', location_name)
           order by expires_on, location_code, location_id, item_id, coalesce(variant_id, v_zero), coalesce(lot_id, v_zero), coalesce(piece_id, v_zero)), '[]'::jsonb)
    into v_n, v_rows from page;
  if v_n > p_limit then
    v_rows := v_rows - p_limit;                     -- drop the look-ahead row
    v_last := v_rows -> (p_limit - 1);
    return jsonb_build_object('rows', v_rows, 'complete', false, 'as_of', v_on, 'next', jsonb_build_object(
      'version', 1, 'expires_on', v_last -> 'expires_on', 'location_code', v_last -> 'location_code', 'location_id', v_last -> 'location_id',
      'item_id', v_last -> 'item_id', 'variant_id', v_last -> 'variant_id', 'lot_id', v_last -> 'lot_id', 'piece_id', v_last -> 'piece_id'));
  end if;
  return jsonb_build_object('rows', v_rows, 'complete', true, 'as_of', v_on, 'next', null);
end;
$function$
