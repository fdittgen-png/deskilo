-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_composition_part_check(p_workspace_id uuid, p_item_id uuid, p_above integer, p_no integer, p_part jsonb)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_at text := format('parts[%s].', p_no);
  v_item public.services;
  v_variant uuid;
  v_quantity numeric;
  v_waste numeric;
begin
  if coalesce(jsonb_typeof(p_part), '') <> 'object' then
    perform public.stock_config_refuse(v_at || 'item_id', 'malformed');
  end if;
  select * into v_item from public.services s
   where s.id = public.stock_config_uuid(p_part, 'item_id', v_at || 'item_id') and s.workspace_id = p_workspace_id;
  if v_item.id is null then perform public.stock_config_refuse(v_at || 'item_id', 'item_foreign'); end if;
  if not v_item.stockable then perform public.stock_config_refuse(v_at || 'item_id', 'composition_service'); end if;
  if public.item_composition_reaches(v_item.id, p_item_id) then
    perform public.stock_config_refuse(v_at || 'item_id', 'composition_inside_itself');
  end if;
  if p_above + 1 + public.item_composition_levels(v_item.id, false) > public.item_composition_levels_max() then
    raise exception 'this component would nest the items too deep' using errcode = 'DKG11',
      detail = jsonb_build_object('field', v_at || 'item_id', 'reason', 'composition_depth', 'levels', public.item_composition_levels_max())::text;
  end if;
  v_variant := public.stock_config_uuid(p_part, 'variant_id', v_at || 'variant_id');
  if v_variant is null then
    -- goods with variants never move without one
    if exists (select 1 from public.item_variants v where v.item_id = v_item.id and v.active) then
      perform public.stock_config_refuse(v_at || 'variant_id', 'variant_required');
    end if;
  elsif not exists (select 1 from public.item_variants v where v.id = v_variant and v.item_id = v_item.id) then
    perform public.stock_config_refuse(v_at || 'variant_id', 'variant_unknown');
  end if;
  -- NaN is above every number, so the upper bound refuses it too
  v_quantity := public.stock_config_number(p_part, 'quantity', v_at || 'quantity', null);
  if v_quantity is null or v_quantity <= 0 or v_quantity >= 1000000000000 then
    perform public.stock_config_refuse(v_at || 'quantity', 'composition_quantity');
  end if;
  v_waste := coalesce(public.stock_config_number(p_part, 'waste_percent', v_at || 'waste_percent', 0), 0);
  if v_waste < 0 or v_waste >= 100 then
    perform public.stock_config_refuse(v_at || 'waste_percent', 'composition_waste');
  end if;
  if not exists (select 1 from public.unit_factor(p_workspace_id, v_item.id,
                   coalesce(nullif(btrim(p_part ->> 'unit'), ''), v_item.inventory_unit), v_item.inventory_unit) f where f.num is not null) then
    perform public.stock_config_refuse(v_at || 'unit', 'composition_unit_factor');
  end if;
end;
$function$
