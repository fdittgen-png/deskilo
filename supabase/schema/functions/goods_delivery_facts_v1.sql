-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_delivery_facts_v1(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_lines jsonb;
begin
  -- one of the two rights is enough, as for the deliveries' own tables
  perform public.command_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'issueInvoices') then 'issueInvoices' else 'viewFinances' end,
    'goodsDelivery', 'not allowed to read the deliveries', 'goods deliveries are not switched on in this business', 'DKJ01');
  v_lines := coalesce((select jsonb_agg(x) from jsonb_array_elements(
                         public.goods_delivery_source_lines(p_workspace_id, p_source_kind, p_source_id)) x
                        where x ->> 'supply' = 'goods'), '[]'::jsonb);
  return jsonb_build_object(
    'today', public.workspace_today(p_workspace_id),
    'since', public.goods_delivery_since(p_workspace_id, p_source_kind, p_source_id),
    'sale_place', (select jsonb_build_object('id', sl.id, 'code', sl.code, 'name', sl.name)
                     from public.invoice_sale_place(p_workspace_id) p join public.stock_locations sl on sl.id = p.place_id),
    'places', coalesce((select jsonb_agg(jsonb_build_object('id', y.id, 'code', y.code, 'name', y.name, 'lines', y.lines) order by y.code, y.id)
      from (select sl.id, sl.code, sl.name, jsonb_agg(distinct x #>> '{commercial,line_id}') as lines
              from jsonb_array_elements(v_lines) x
              join public.stock_balances b on b.workspace_id = p_workspace_id and b.item_id::text = x #>> '{stock,item_id}'
               and b.variant_id::text is not distinct from x #>> '{stock,variant_id}' and b.quantity > 0
              join public.stock_locations sl on sl.id = b.location_id
             where public.invoice_sale_place_eligible(p_workspace_id, sl.id)
             group by sl.id, sl.code, sl.name) y), '[]'::jsonb),
    'lines', coalesce((select jsonb_object_agg(x #>> '{commercial,line_id}', jsonb_strip_nulls(jsonb_build_object(
        'item_id', s.id, 'variant_id', x #>> '{stock,variant_id}', 'mode', s.tracking,
        'by_piece', public.goods_delivery_by_piece(p_workspace_id, s),
        -- how many pieces one of the line's unit is
        'pieces_per_unit', trim_scale(public.stock_to_inventory(s.id, nullif(x #>> '{commercial,unit,code}', ''), 1))::text,
        'named', case when x #>> '{stock,lot_id}' is not null or jsonb_typeof(x #> '{stock,units}') = 'array' then true end)))
      from jsonb_array_elements(v_lines) x
      join public.services s on s.workspace_id = p_workspace_id and s.id::text = x #>> '{stock,item_id}'
     where s.tracking <> 'none'
       -- a composed item has no lots or pieces to name
       and not exists (select 1 from public.item_composition_in_use(s.id, nullif(x #>> '{stock,variant_id}', '')::uuid))), '{}'::jsonb),
    'delivered', public.goods_delivery_tracking(p_workspace_id, p_source_kind, p_source_id),
    -- how much of a line was credited before it left: it is not left to deliver
    'credited', coalesce((select jsonb_object_agg(a.line_id, trim_scale(a.quantity)::text)
                            from public.goods_credited_ahead(p_workspace_id, p_source_kind, p_source_id) a), '{}'::jsonb))
    || public.goods_delivery_unit_codes_json(p_workspace_id, p_source_kind, p_source_id);
end
$function$
