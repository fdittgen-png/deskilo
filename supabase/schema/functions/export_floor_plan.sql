-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.export_floor_plan(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select jsonb_agg(jsonb_build_object(
    'name', l.name, 'sort_order', l.sort_order,
    'bookable_as_whole', coalesce(l.bookable_as_whole, false), 'price_cents', coalesce(l.price_cents, 0),
    'background_path', coalesce(l.background_path, ''),
    'site', (select s.name from public.sites s where s.id = l.site_id),
    'images', coalesce((select jsonb_agg(jsonb_build_object('x', i.x, 'y', i.y, 'w', i.w, 'h', i.h, 'storage_path', i.storage_path,
                'kind', i.kind, 'quarter_turns', i.quarter_turns)
                order by coalesce(i.storage_path, i.kind), i.x, i.y) from public.plan_images i where i.level_id = l.id), '[]'::jsonb),
    'offices', coalesce((select jsonb_agg(jsonb_build_object(
      'name', o.name, 'color', o.color, 'bookable_as_whole', o.bookable_as_whole, 'price_cents', coalesce(o.price_cents, 0),
      'area_kind', o.area_kind,
      'x', o.x, 'y', o.y, 'w', o.w, 'h', o.h,
      'desks', coalesce((select jsonb_agg(jsonb_build_object(
        'name', d.name, 'x', d.x, 'y', d.y, 'w', d.w, 'h', d.h,
        'bookable_as_whole', coalesce(d.bookable_as_whole, false), 'price_cents', coalesce(d.price_cents, 0),
        'seats', coalesce((select jsonb_agg(jsonb_build_object(
          'name', st.name, 'x', st.x, 'y', st.y, 'orientation', st.orientation, 'chair', st.chair,
          'amenities', to_jsonb(st.amenities),
          'resource_kind', st.resource_kind, 'capacity', st.capacity,
          'parking_kind', st.parking_kind, 'slot_minutes', st.slot_minutes,
          'station', (select jsonb_build_object(
                        'name', cs.name, 'connector', cs.connector, 'power_kw', cs.power_kw,
                        'active', cs.active,
                        'accessory', (select a.name from public.accessories a where a.id = cs.accessory_id))
                      from public.charging_stations cs where cs.seat_id = st.id),
          'accessories', coalesce((select jsonb_agg(a.name order by a.name) from public.seat_accessories sa
                                    join public.accessories a on a.id = sa.accessory_id where sa.seat_id = st.id), '[]'::jsonb))
          order by st.name, st.x, st.y) from public.seats st where st.desk_id = d.id), '[]'::jsonb))
        order by d.name, d.x, d.y) from public.desks d where d.office_id = o.id), '[]'::jsonb))
      order by o.name, o.x, o.y) from public.offices o where o.level_id = l.id), '[]'::jsonb))
    order by l.sort_order, l.name) from public.levels l where l.workspace_id = p_workspace_id), '[]'::jsonb);
$function$
