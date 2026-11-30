-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.standalone_invoice_goods_input(p_workspace_id uuid, p_line jsonb, p_index integer, p_seller_country text, p_buyer_country text, p_treatment text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_pre text := 'line_' || p_index || '_';
  v_uuid constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
  v_missing text[] := '{}';
  v_item public.services;
  v_var uuid;
  v_units jsonb := p_line -> 'units';
  v_in jsonb := p_line;
begin
  if not public.feature_effective(p_workspace_id, 'stockManagement') then
    return jsonb_build_object('input', null, 'missing', jsonb_build_array(v_pre || 'goods_off'));
  end if;
  if coalesce(p_line ->> 'item_id', '') ~ v_uuid then
    select * into v_item from public.services s
     where s.id = (p_line ->> 'item_id')::uuid and s.workspace_id = p_workspace_id and s.active and s.stockable;
  end if;
  if v_item.id is null then
    return jsonb_build_object('input', null, 'missing', jsonb_build_array(v_pre || 'item'));
  end if;
  -- an intra-community supply of goods or an export has its own rules: not read as a domestic sale
  if upper(btrim(coalesce(p_seller_country, ''))) <> upper(btrim(coalesce(p_buyer_country, '')))
     or coalesce(p_treatment, 'auto') not in ('auto', 'domestic') then
    v_missing := v_missing || (v_pre || 'goods_cross_border');
  end if;
  if nullif(p_line ->> 'variant_id', '') is not null then
    if (p_line ->> 'variant_id') !~ v_uuid
       or not exists (select 1 from public.item_variants x
                       where x.id = (p_line ->> 'variant_id')::uuid and x.workspace_id = p_workspace_id
                         and x.item_id = v_item.id and x.active) then
      v_missing := v_missing || (v_pre || 'variant');
    else
      v_var := (p_line ->> 'variant_id')::uuid;
    end if;
  elsif exists (select 1 from public.item_variants x where x.item_id = v_item.id and x.active) then
    v_missing := v_missing || (v_pre || 'variant');
  end if;
  if nullif(p_line ->> 'lot_id', '') is not null
     and ((p_line ->> 'lot_id') !~ v_uuid
          or not exists (select 1 from public.stock_lots x
                          where x.id = (p_line ->> 'lot_id')::uuid and x.workspace_id = p_workspace_id
                            and x.item_id = v_item.id and x.variant_id is not distinct from v_var)) then
    v_missing := v_missing || (v_pre || 'lot');
  end if;
  if v_units is not null
     and (jsonb_typeof(v_units) <> 'array' or jsonb_array_length(v_units) not between 1 and 200
          or exists (select 1 from jsonb_array_elements(v_units) x
                      where jsonb_typeof(x) <> 'object'
                         or (coalesce(x ->> 'piece_id', '') !~ v_uuid and public.stock_tag_normalize(x ->> 'tag') is null))) then
    v_missing := v_missing || (v_pre || 'units');
  end if;
  begin
    perform public.stock_to_inventory(v_item.id, nullif(p_line #>> '{unit,code}', ''), 1);
  exception when sqlstate 'DKG02' or sqlstate 'DKG04' then
    v_missing := v_missing || (v_pre || 'unit');
  end;
  if cardinality(v_missing) > 0 then
    return jsonb_build_object('input', null, 'missing', to_jsonb(v_missing));
  end if;
  if nullif(p_line ->> 'vat_rate_id', '') is null
     and coalesce(v_item.vat_rate_id, public.item_rate_in_force(p_workspace_id, v_item.id, 'vat_rate_id')) is not null then
    v_in := v_in || jsonb_build_object('vat_rate_id', coalesce(v_item.vat_rate_id, public.item_rate_in_force(p_workspace_id, v_item.id, 'vat_rate_id')));
  end if;
  return jsonb_build_object('input', v_in, 'missing', '[]'::jsonb);
end
$function$
