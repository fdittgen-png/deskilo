-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_stock_home_v1(p_workspace_id uuid, p_item_id uuid, p_variant_id uuid, p_location_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done public.purchase_requests;
  v_result jsonb;
begin
  perform public.stock_config_actor(p_workspace_id);
  if p_request_id is null or p_item_id is null then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  v_digest := md5('stock_home_set|' || p_item_id::text || '|' || coalesce(p_variant_id::text, '') || '|'
                  || coalesce(p_location_id::text, ''));
  perform pg_advisory_xact_lock(
    hashtextextended('purchase_request:' || p_workspace_id::text || p_request_id::text, 0));
  select * into v_done from public.purchase_requests
   where workspace_id = p_workspace_id and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.operation <> 'stock_home_set' or v_done.digest <> v_digest then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG07';
    end if;
    return v_done.result || jsonb_build_object('replayed', true);
  end if;
  if not exists (select 1 from public.services s
                  where s.id = p_item_id and s.workspace_id = p_workspace_id and s.stockable) then
    raise exception 'not an item of this business' using errcode = 'DKG04';
  end if;
  if p_variant_id is null then
    update public.services set home_location_id = p_location_id
     where id = p_item_id and workspace_id = p_workspace_id;
  else
    if not exists (select 1 from public.item_variants v
                    where v.id = p_variant_id and v.item_id = p_item_id and v.workspace_id = p_workspace_id) then
      raise exception 'not a variant of this item' using errcode = 'DKG04';
    end if;
    update public.item_variants set home_location_id = p_location_id
     where id = p_variant_id and workspace_id = p_workspace_id;
  end if;
  v_result := jsonb_build_object('item_id', p_item_id, 'variant_id', p_variant_id,
                                 'home_location_id', p_location_id, 'replayed', false);
  insert into public.purchase_requests (workspace_id, request_id, operation, digest, result)
  values (p_workspace_id, p_request_id, 'stock_home_set', v_digest, v_result);
  return v_result;
end;
$function$
