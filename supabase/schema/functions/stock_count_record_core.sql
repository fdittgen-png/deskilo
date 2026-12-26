-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_count_record_core(p_workspace_id uuid, p_request_id uuid, p_count_id uuid, p_scope jsonb, p_observed text, p_reason text, p_member uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := p_member;
  v_item public.services;
  v_loc public.stock_locations;
  v_var uuid;
  v_lot uuid;
  v_obs numeric;
  v_digest text;
  v_done jsonb;
  v_first public.stock_counts;
  v_base numeric;
  v_moves integer;
  v_result jsonb;
  v_uuid constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
begin
  if not public.feature_effective(p_workspace_id, 'stockCounts') then
    raise exception 'counts are off in this business' using errcode = 'DKG01';
  end if;
  if p_request_id is null or p_count_id is null or coalesce(jsonb_typeof(p_scope), '') <> 'object'
     or coalesce(p_observed, '') !~ '^[0-9]{1,12}(\.[0-9]{1,6})?$' or char_length(coalesce(p_reason, '')) > 300
     or coalesce(p_scope ->> 'item_id', '') !~ v_uuid or coalesce(p_scope ->> 'location_id', '') !~ v_uuid
     or (nullif(p_scope ->> 'variant_id', '') is not null and (p_scope ->> 'variant_id') !~ v_uuid)
     or (nullif(p_scope ->> 'lot_id', '') is not null and (p_scope ->> 'lot_id') !~ v_uuid) then
    raise exception 'a count has an identity, a scope (item, place, and a variant or a lot where it has them), a quantity and at most 300 characters of reason'
      using errcode = 'DKG07';
  end if;
  v_obs := p_observed::numeric(18, 6);
  v_var := nullif(p_scope ->> 'variant_id', '')::uuid;
  v_lot := nullif(p_scope ->> 'lot_id', '')::uuid;
  v_digest := md5(jsonb_build_array(p_count_id, p_scope ->> 'item_id', v_var, v_lot, p_scope ->> 'location_id', v_obs, coalesce(p_reason, ''))::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'stock_count', v_digest);
  if v_done is not null then return v_done; end if;
  perform pg_advisory_xact_lock(hashtextextended('stock_count:' || p_workspace_id::text || ':' || p_count_id::text, 0));
  select * into v_first from public.stock_counts where workspace_id = p_workspace_id and count_id = p_count_id;
  if v_first.id is not null then
    if v_first.digest <> v_digest then
      raise exception 'this count was already recorded with other content' using errcode = 'DKG16';
    end if;
    return public.purchase_request_end(p_workspace_id, p_request_id, 'stock_count', v_digest, jsonb_build_object(
      'count_id', v_first.count_id, 'state', v_first.state, 'baseline', v_first.baseline_quantity::text,
      'observed', v_first.observed_quantity::text, 'difference', (v_first.observed_quantity - v_first.baseline_quantity)::text));
  end if;

  -- the item first (as every stock command), then what the scope holds
  select * into v_item from public.services
   where id = (p_scope ->> 'item_id')::uuid and workspace_id = p_workspace_id and stockable for update;
  if v_item.id is null then raise exception 'not a stock item of this business' using errcode = 'DKG04'; end if;
  if exists (select 1 from public.item_composition_in_use(v_item.id, v_var)) then
    perform public.stock_config_refuse('item_id', 'composition_not_stocked');
  end if;
  select * into v_loc from public.stock_locations
   where id = (p_scope ->> 'location_id')::uuid and workspace_id = p_workspace_id and active;
  if v_loc.id is null or public.stock_place_is_virtual(v_loc.id) or v_loc.id = public.stock_transit_place(p_workspace_id) then
    raise exception 'a count is taken at a real place of this business' using errcode = 'DKG05';
  end if;
  if v_var is not null and not exists (select 1 from public.item_variants x
       where x.id = v_var and x.workspace_id = p_workspace_id and x.item_id = v_item.id and x.active) then
    raise exception 'not a variant of this item' using errcode = 'DKG04';
  end if;
  if v_var is null and exists (select 1 from public.item_variants x where x.item_id = v_item.id and x.active) then
    raise exception 'this item has variants: name which one' using errcode = 'DKG12';
  end if;
  if v_lot is not null and not exists (select 1 from public.stock_lots l
       where l.id = v_lot and l.workspace_id = p_workspace_id and l.item_id = v_item.id and l.variant_id is not distinct from v_var) then
    raise exception 'the lot is not of this item' using errcode = 'DKG06';
  end if;
  if v_item.tracking <> 'none' and v_lot is null then
    raise exception 'this item is tracked by lot: a count names the lot' using errcode = 'DKG06';
  end if;
  v_base := public.stock_scope_on_hand(p_workspace_id, v_item.id, v_var, v_lot, v_loc.id);
  v_moves := public.stock_scope_moves(p_workspace_id, v_item.id, v_var, v_lot, v_loc.id);
  insert into public.stock_counts (workspace_id, count_id, item_id, variant_id, lot_id, location_id, observed_quantity,
                                   baseline_quantity, baseline_moves, reason, author_member_id, request_id, digest)
  values (p_workspace_id, p_count_id, v_item.id, v_var, v_lot, v_loc.id, v_obs, v_base, v_moves, coalesce(p_reason, ''), v_me, p_request_id, v_digest);
  v_result := jsonb_build_object('count_id', p_count_id, 'state', 'recorded', 'baseline', v_base::text,
    'observed', v_obs::text, 'difference', (v_obs - v_base)::text);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'stock_count', v_digest, v_result);
end;
$function$
