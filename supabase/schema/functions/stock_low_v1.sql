-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_low_v1(p_workspace_id uuid, p_site_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.stock_reorder_reader(p_workspace_id);
  return jsonb_build_object('rows', coalesce((
    select jsonb_agg(jsonb_build_object(
             'point_id', r.point_id, 'item_id', r.item_id, 'item_name', r.item_name, 'unit', r.unit,
             'variant_id', r.variant_id, 'site_id', r.site_id, 'site_code', r.site_code,
             'on_hand', r.on_hand::text, 'reorder_point', r.reorder_point::text,
             'proposed', r.proposed::text, 'since', r.since,
             'on_order', r.on_order::text, 'in_drafts', r.in_drafts::text, 'promised', r.promised::text,
             'projected', r.projected::text, 'all_places', r.all_places, 'unread', r.unread))
      from public.stock_low_rows(p_workspace_id, p_site_id) r), '[]'::jsonb));
end;
$function$
