-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_label_items_v1(p_workspace_id uuid, p_item_ids uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_out jsonb := '[]'::jsonb;
  s public.services;
  v_eff jsonb;
  v_unit text;
  v_price bigint;
  v_lost text;
begin
  perform public.command_actor(p_workspace_id, 'viewStock', 'stockLabels',
    'only who may read the stock prints its labels', 'labels are not printed in this business');
  if coalesce(cardinality(p_item_ids), 0) > 500 then
    perform public.refuse('DKL02', '{"reason": "too_many"}'::jsonb, 'at most 500 items print in one go');
  end if;
  for s in
    select x.* from public.services x
     where x.workspace_id = p_workspace_id and x.id = any (coalesce(p_item_ids, array[]::uuid[]))
     order by x.name, x.id
  loop
    v_eff := public.item_effective_core(s.id) -> 'parameters';
    v_unit := nullif(v_eff #>> '{default_sale_unit,value}', '');
    begin
      v_price := public.item_unit_price(p_workspace_id, s.id, coalesce(v_unit, s.inventory_unit));
    exception when sqlstate 'DKG02' then
      -- handled: the sale unit has no conversion; the label prints the stock unit's price
      v_unit := null;
      v_price := s.price_cents;
    end;
    v_lost := s.label_template_lost;
    if v_lost is null and s.label_template is null and s.group_id is not null then
      select coalesce(n.label_template_lost, case when n.label_template is null then q.label_template_lost end) into v_lost
        from public.item_groups n left join public.item_groups q on q.id = n.parent_id
       where n.id = s.group_id;
    end if;
    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'item_id', s.id,
      'name', s.name,
      'price_minor', v_price,
      'inventory_unit', s.inventory_unit,
      'sale_unit', v_unit,
      'sale_factor_num', case when v_unit is not null then (v_eff #>> '{default_sale_factor_num,value}')::bigint end,
      'sale_factor_den', case when v_unit is not null then (v_eff #>> '{default_sale_factor_den,value}')::bigint end,
      'format', v_eff #>> '{label_template,value}',
      'format_lost', v_lost,
      'codes', coalesce((select jsonb_agg(jsonb_build_object('kind', c.kind, 'code', c.code) order by (c.kind <> 'gtin'), c.created_datetime, c.id)
                           from public.item_codes c where c.workspace_id = p_workspace_id and c.item_id = s.id and c.variant_id is null), '[]'::jsonb)));
  end loop;
  return v_out;
end;
$function$
