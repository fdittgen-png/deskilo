-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_delivery_unit_codes_json(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_strip_nulls(jsonb_build_object(
    'unit_codes', (select jsonb_object_agg(a.line_id, jsonb_build_object(
                            'codes_per_unit', case when a.code_unit is not null then '1' else trim_scale(round(f.num::numeric / f.den, 6))::text end,
                            'unit', coalesce(a.code_unit, s.inventory_unit)))
                     from public.goods_delivery_unit_codes_asked(p_workspace_id, p_source_kind, p_source_id) a
                     join public.services s on s.id = a.item_id
                     left join lateral public.unit_factor(p_workspace_id, a.item_id, a.line_unit, s.inventory_unit) f on true
                    where a.code_unit is not null or f.num is not null),
    'delivered_unit_codes', (select jsonb_object_agg(z.line_id, z.entries)
      from (select y.line_id, jsonb_agg(jsonb_build_object('delivery_id', y.id, 'delivered_on', y.day, 'codes', y.codes)
                                        order by y.day, y.delivered_at, y.id) as entries
              from (select gl.line_id, d.id, d.delivered_at,
                           coalesce(d.delivered_on, (d.delivered_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date) as day,
                           jsonb_agg(k.code order by k.position) as codes
                      from public.goods_delivery_chain(p_workspace_id, p_source_kind, p_source_id) c
                      join public.goods_deliveries d on d.workspace_id = p_workspace_id and d.source_kind = c.kind and d.source_id = c.id
                      join public.workspaces w on w.id = d.workspace_id
                      join public.goods_delivery_lines gl on gl.workspace_id = d.workspace_id and gl.delivery_id = d.id
                      join public.goods_delivery_line_codes k on k.delivery_line_id = gl.id
                     group by gl.line_id, d.id, w.timezone) y
             group by y.line_id) z)))
$function$
