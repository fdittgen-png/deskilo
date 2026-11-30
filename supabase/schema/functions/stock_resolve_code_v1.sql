-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_resolve_code_v1(p_workspace_id uuid, p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_names boolean := public.mcp_is_delegated();
  v_code text := btrim(coalesce(p_code, ''));
  v_norm text;
  v_gtin text;
  v_sg jsonb;
  l public.stock_locations;
  c public.item_codes;
  x public.stock_lots;
  t public.stock_tags;
  s public.services;
  v_unit public.item_units;
  v_var public.item_variants;
  v_out jsonb;
  v_item uuid;
  v_known boolean := false;
  v_places jsonb;
begin
  if auth.uid() is null
     or not exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active')
     or not (public.has_permission(p_workspace_id, 'viewStock') or public.has_permission(p_workspace_id, 'manageStock')) then
    raise exception 'not allowed to read the stock' using errcode = 'DKN01';
  end if;
  if v_code = '' or char_length(v_code) > 200 then
    return jsonb_build_object('kind', 'unknown', 'matched_by', null, 'code', v_code);
  end if;
  -- a place: its barcode, then its code
  select * into l from public.stock_locations where workspace_id = p_workspace_id and barcode = v_code and active;
  if l.id is not null then
    return jsonb_build_object('kind', 'place', 'matched_by', 'place_barcode', 'code', v_code,
      'place', case when v_names then jsonb_build_object('code', l.code, 'name', l.name, 'kind', l.kind)
                    else jsonb_build_object('id', l.id, 'code', l.code, 'name', l.name, 'kind', l.kind) end);
  end if;
  -- a code several places carry is not one of them: the places are answered and the app asks which
  select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'code', p.code, 'name', p.name, 'kind', p.kind,
                                               'path', replace(p.address_path, chr(31), ' › ')) order by p.address_path), '[]'::jsonb)
    into v_places
    from public.stock_locations p
   where p.workspace_id = p_workspace_id and p.code = v_code and p.active and not public.stock_place_is_virtual(p.id);
  if jsonb_array_length(v_places) > 1 then
    return jsonb_build_object('kind', 'place', 'matched_by', 'place_code', 'code', v_code,
      'places', case when v_names then (select jsonb_agg(pl - 'id') from jsonb_array_elements(v_places) pl) else v_places end);
  end if;
  select * into l from public.stock_locations where workspace_id = p_workspace_id and code = v_code and active and not public.stock_place_is_virtual(id);
  if l.id is not null then
    return jsonb_build_object('kind', 'place', 'matched_by', 'place_code', 'code', v_code,
      'place', case when v_names then jsonb_build_object('code', l.code, 'name', l.name, 'kind', l.kind)
                    else jsonb_build_object('id', l.id, 'code', l.code, 'name', l.name, 'kind', l.kind) end);
  end if;
  -- an item, a variant or a package unit by its code, exactly as typed, then as a GTIN of any length
  select * into c from public.item_codes where workspace_id = p_workspace_id and code = v_code;
  if c.id is null and v_code ~ '^[0-9]{8,14}$' and public.stock_gtin_valid(v_code) then
    select * into c from public.item_codes where workspace_id = p_workspace_id and kind = 'gtin' and lpad(code, 14, '0') = lpad(v_code, 14, '0') limit 1;
  end if;
  if c.id is not null then
    select * into s from public.services where id = c.item_id;
    v_out := jsonb_build_object('code', v_code, 'matched_by', case when c.unit is not null then 'unit_code' when c.kind = 'gtin' then 'gtin' else 'own_code' end,
      'item', case when v_names then jsonb_build_object('name', s.name, 'unit', s.inventory_unit)
                   else jsonb_build_object('id', s.id, 'name', s.name, 'unit', s.inventory_unit) end);
    if c.variant_id is not null then
      select * into v_var from public.item_variants where id = c.variant_id;
      return v_out || jsonb_build_object('kind', 'variant', 'variant',
        case when v_names then jsonb_build_object('label', v_var.canonical) else jsonb_build_object('id', v_var.id, 'label', v_var.canonical) end);
    end if;
    if c.unit is not null and not v_names then
      select * into v_unit from public.item_units where item_id = c.item_id and unit = c.unit;
      v_out := v_out || jsonb_build_object('unit', jsonb_build_object('unit', c.unit, 'factor_num', v_unit.factor_num, 'factor_den', v_unit.factor_den));
    elsif c.unit is not null then
      v_out := v_out || jsonb_build_object('unit', jsonb_build_object('unit', c.unit));
    end if;
    return v_out || jsonb_build_object('kind', 'item');
  end if;
  -- a lot by its label
  select * into x from public.stock_lots where workspace_id = p_workspace_id and label_code = v_code;
  if x.id is not null then
    select * into s from public.services where id = x.item_id;
    return jsonb_build_object('kind', 'lot', 'matched_by', 'lot_label', 'code', v_code,
      'item', case when v_names then jsonb_build_object('name', s.name, 'unit', s.inventory_unit)
                   else jsonb_build_object('id', s.id, 'name', s.name, 'unit', s.inventory_unit) end,
      'lot', case when v_names then jsonb_build_object('code', x.lot_code) else jsonb_build_object('id', x.id, 'code', x.lot_code, 'expires_on', x.expires_on) end);
  end if;
  -- a tag in force, or an SGTIN of a product the business knows
  v_norm := case when public.feature_effective(p_workspace_id, 'stockTags') then public.stock_tag_normalize(v_code) end;
  if v_norm is not null then
    -- a tag in force on a deactivated place or item stays bound (reactivating it restores the answer); until
    -- then the code resolves as not known, as a barcode of an inactive item does
    select g.* into t from public.stock_tags g where g.workspace_id = p_workspace_id and g.code = v_norm and g.state = 'active'
       and (case when g.owner_kind = 'place'
                 then exists (select 1 from public.stock_locations z where z.id = g.location_id and z.active)
                 else exists (select 1 from public.services z where z.id = g.item_id and z.active) end);
    v_sg := public.stock_sgtin96_decode(v_norm);
    if t.id is not null then
      v_out := jsonb_build_object('kind', 'tag', 'matched_by', 'tag', 'code', v_norm);
      if not v_names then
        v_out := v_out || jsonb_build_object('tag', jsonb_build_object('tag_kind', t.tag_kind, 'owner_kind', t.owner_kind, 'bound', true,
                 'gtin', v_sg ->> 'gtin14', 'serial', v_sg ->> 'serial'));
      end if;
      if t.owner_kind = 'place' then
        select * into l from public.stock_locations where id = t.location_id;
        return v_out || jsonb_build_object('place', case when v_names then jsonb_build_object('code', l.code, 'name', l.name, 'kind', l.kind)
                                                          else jsonb_build_object('id', l.id, 'code', l.code, 'name', l.name, 'kind', l.kind) end);
      end if;
      select * into s from public.services where id = t.item_id;
      v_out := v_out || jsonb_build_object('item', case when v_names then jsonb_build_object('name', s.name, 'unit', s.inventory_unit)
                                                          else jsonb_build_object('id', s.id, 'name', s.name, 'unit', s.inventory_unit) end);
      if t.owner_kind = 'lot' then
        select * into x from public.stock_lots where id = t.lot_id;
        v_out := v_out || jsonb_build_object('lot', case when v_names then jsonb_build_object('code', x.lot_code) else jsonb_build_object('id', x.id, 'code', x.lot_code, 'expires_on', x.expires_on) end);
      elsif t.owner_kind = 'variant' then
        select * into v_var from public.item_variants where id = t.variant_id;
        v_out := v_out || jsonb_build_object('variant', case when v_names then jsonb_build_object('label', v_var.canonical) else jsonb_build_object('id', v_var.id, 'label', v_var.canonical) end);
      elsif t.owner_kind = 'unit' and not v_names then
        select * into v_unit from public.item_units where item_id = t.item_id and unit = t.unit_code;
        v_out := v_out || jsonb_build_object('unit', jsonb_build_object('unit', t.unit_code, 'factor_num', v_unit.factor_num, 'factor_den', v_unit.factor_den));
      elsif t.owner_kind = 'piece' then
        select u.lot_id into x.id from public.stock_tagged_units u where u.id = t.piece_id;
        if x.id is not null then
          select * into x from public.stock_lots where id = x.id;
          v_out := v_out || jsonb_build_object('lot', case when v_names then jsonb_build_object('code', x.lot_code) else jsonb_build_object('id', x.id, 'code', x.lot_code, 'expires_on', x.expires_on) end);
        end if;
        select * into v_var from public.item_variants where id = (select u.variant_id from public.stock_tagged_units u where u.id = t.piece_id);
        if v_var.id is not null then
          v_out := v_out || jsonb_build_object('variant', case when v_names then jsonb_build_object('label', v_var.canonical) else jsonb_build_object('id', v_var.id, 'label', v_var.canonical) end);
        end if;
      end if;
      return v_out;
    end if;
    if v_sg is not null then
      v_gtin := v_sg ->> 'gtin14';
      select * into c from public.item_codes where workspace_id = p_workspace_id and kind = 'gtin' and lpad(code, 14, '0') = v_gtin limit 1;
      if c.id is not null then
        select * into s from public.services where id = c.item_id;
        v_out := jsonb_build_object('kind', case when c.variant_id is null then 'item' else 'variant' end, 'matched_by', 'sgtin', 'code', v_norm,
          'known_product', true,
          'item', case when v_names then jsonb_build_object('name', s.name, 'unit', s.inventory_unit) else jsonb_build_object('id', s.id, 'name', s.name, 'unit', s.inventory_unit) end);
        if not v_names then
          v_out := v_out || jsonb_build_object('tag', jsonb_build_object('tag_kind', public.stock_tag_kind(v_norm), 'bound', false,
                   'gtin', v_gtin, 'serial', v_sg ->> 'serial'));
        end if;
        if c.variant_id is not null then
          select * into v_var from public.item_variants where id = c.variant_id;
          v_out := v_out || jsonb_build_object('variant', case when v_names then jsonb_build_object('label', v_var.canonical) else jsonb_build_object('id', v_var.id, 'label', v_var.canonical) end);
        end if;
        return v_out;
      end if;
    end if;
  end if;
  return jsonb_build_object('kind', 'unknown', 'matched_by', null, 'code', v_code);
end;
$function$
