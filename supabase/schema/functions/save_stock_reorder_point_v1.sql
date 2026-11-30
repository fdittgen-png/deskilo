-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_stock_reorder_point_v1(p_workspace_id uuid, p_point_id uuid, p_expected_revision integer, p_request_id uuid, p_point jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done public.purchase_requests;
  v_old public.stock_reorder_points;
  v_item uuid;
  v_variant uuid;
  v_site uuid;
  v_point numeric;
  v_qty numeric;
  v_target numeric;
  v_active boolean;
  v_id uuid;
  v_rev int;
  v_result jsonb;
begin
  perform public.stock_config_actor(p_workspace_id);
  if not public.feature_effective(p_workspace_id, 'stockReorder') then
    raise exception 'reorder points are off in this business' using errcode = 'DKG01';
  end if;
  if p_request_id is null or coalesce(jsonb_typeof(p_point), '') <> 'object'
     or (p_point_id is null) <> (p_expected_revision is null) then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  v_digest := md5('stock_reorder_point_save|' || coalesce(p_point_id::text, '') || '|'
                  || coalesce(p_expected_revision::text, '') || '|' || p_point::text);
  perform pg_advisory_xact_lock(
    hashtextextended('purchase_request:' || p_workspace_id::text || p_request_id::text, 0));
  select * into v_done from public.purchase_requests
   where workspace_id = p_workspace_id and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.operation <> 'stock_reorder_point_save' or v_done.digest <> v_digest then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG07';
    end if;
    return v_done.result || jsonb_build_object('replayed', true);
  end if;
  if p_point_id is not null then
    select * into v_old from public.stock_reorder_points
     where id = p_point_id and workspace_id = p_workspace_id for update;
    if v_old.id is null then raise exception 'not a reorder point of this business' using errcode = 'DKG04'; end if;
    if v_old.revision <> p_expected_revision then
      raise exception 'this reorder point changed since it was read' using errcode = 'DKG10';
    end if;
  end if;
  v_item := coalesce(public.stock_config_uuid(p_point, 'item_id', 'item_id'), v_old.item_id);
  v_variant := case when p_point ? 'variant_id' then public.stock_config_uuid(p_point, 'variant_id', 'variant_id') else v_old.variant_id end;
  v_site := coalesce(public.stock_config_uuid(p_point, 'site_id', 'site_id'), v_old.site_id);
  v_point := public.stock_reorder_quantity(p_point, 'reorder_point', v_old.reorder_point);
  v_qty := public.stock_reorder_quantity(p_point, 'reorder_quantity', v_old.reorder_quantity);
  v_target := public.stock_reorder_quantity(p_point, 'target_quantity', v_old.target_quantity);
  v_active := public.stock_config_bool(p_point, 'active', 'active', coalesce(v_old.active, true));

  if v_item is null or not exists (select 1 from public.services s
       where s.id = v_item and s.workspace_id = p_workspace_id and s.stockable) then
    perform public.stock_config_refuse('item_id', 'item_foreign');
  end if;
  if v_variant is not null and not exists (select 1 from public.item_variants x
       where x.id = v_variant and x.item_id = v_item and x.workspace_id = p_workspace_id) then
    perform public.stock_config_refuse('variant_id', 'variant_unknown');
  end if;
  if v_site is null or public.stock_real_site(v_site) is distinct from v_site
     or not exists (select 1 from public.stock_locations l where l.id = v_site and l.workspace_id = p_workspace_id) then
    perform public.stock_config_refuse('site_id', 'site_unknown');
  end if;
  if p_point_id is not null and (v_item is distinct from v_old.item_id or v_variant is distinct from v_old.variant_id
                                 or v_site is distinct from v_old.site_id) then
    perform public.stock_config_refuse('item_id', 'point_fixed');
  end if;
  if v_point is null then perform public.stock_config_refuse('reorder_point', 'quantity_invalid'); end if;
  if v_qty is not null and v_target is not null then
    perform public.stock_config_refuse('target_quantity', 'quantity_and_target');
  end if;
  if v_target is not null and v_target <= v_point then
    perform public.stock_config_refuse('target_quantity', 'target_below_point');
  end if;
  if exists (select 1 from public.stock_reorder_points x
              where x.item_id = v_item and x.variant_id is not distinct from v_variant and x.site_id = v_site
                and x.id is distinct from p_point_id) then
    perform public.stock_config_refuse('item_id', 'point_twice');
  end if;

  if p_point_id is null then
    insert into public.stock_reorder_points (workspace_id, item_id, variant_id, site_id, reorder_point, reorder_quantity, target_quantity, active)
    values (p_workspace_id, v_item, v_variant, v_site, v_point, v_qty, v_target, v_active)
    returning id, revision into v_id, v_rev;
  else
    update public.stock_reorder_points
       set reorder_point = v_point, reorder_quantity = v_qty, target_quantity = v_target, active = v_active,
           revision = revision + 1
     where id = p_point_id returning id, revision into v_id, v_rev;
  end if;
  -- the point may already be crossed (or no longer be): the alert follows
  perform public.stock_reorder_check(v_id);
  v_result := jsonb_build_object('point_id', v_id, 'revision', v_rev, 'replayed', false);
  insert into public.purchase_requests (workspace_id, request_id, operation, digest, result)
  values (p_workspace_id, p_request_id, 'stock_reorder_point_save', v_digest, v_result);
  return v_result;
end;
$function$
