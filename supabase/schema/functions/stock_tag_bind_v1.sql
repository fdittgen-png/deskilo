-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_tag_bind_v1(p_workspace_id uuid, p_request_id uuid, p_tag jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_code text;
  o jsonb;
  v_kind text;
  v_item uuid;
  v_var uuid;
  v_lot uuid;
  v_unit text;
  v_loc uuid;
  v_digest text;
  v_done jsonb;
  v_have public.stock_tags;
  v_grace int := coalesce((public.setting_value(p_workspace_id, 'stock.tag_rebind_grace_days') #>> '{}')::int, 30);
  v_mode text;
  v_row public.stock_tags;
  v_result jsonb;
begin
  v_me := public.stock_tag_actor(p_workspace_id);
  if p_request_id is null or coalesce(jsonb_typeof(p_tag), '') <> 'object' or coalesce(jsonb_typeof(p_tag -> 'owner'), '') <> 'object' then
    perform public.stock_config_refuse('tag', 'malformed');
  end if;
  v_code := public.stock_tag_normalize(p_tag ->> 'code');
  if v_code is null then
    perform public.stock_config_refuse('code', 'tag_malformed');
  end if;
  o := p_tag -> 'owner';
  v_kind := o ->> 'kind';
  if v_kind is null or v_kind not in ('item', 'variant', 'lot', 'unit', 'place') then
    perform public.stock_config_refuse('owner', 'tag_owner_unknown');
  end if;
  begin
    v_item := nullif(o ->> 'item_id', '')::uuid;
    v_var := nullif(o ->> 'variant_id', '')::uuid;
    v_lot := nullif(o ->> 'lot_id', '')::uuid;
    v_loc := nullif(o ->> 'location_id', '')::uuid;
  exception when others then
    perform public.stock_config_refuse('owner', 'malformed');
  end;
  v_unit := nullif(btrim(coalesce(o ->> 'unit', '')), '');
  v_digest := md5(jsonb_build_array(v_code, v_kind, v_item, v_var, v_lot, v_unit, v_loc)::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'stock_tag_bind', v_digest);
  if v_done is not null then return v_done; end if;
  -- the owner is of this business
  if v_kind = 'place' then
    if v_loc is null or not exists (select 1 from public.stock_locations l where l.id = v_loc and l.workspace_id = p_workspace_id)
       or public.stock_place_is_virtual(v_loc) then
      perform public.stock_config_refuse('owner', 'tag_owner_unknown');
    end if;
    if not exists (select 1 from public.stock_locations l where l.id = v_loc and l.active) then
      perform public.stock_config_refuse('owner', 'tag_owner_inactive');
    end if;
  else
    if v_item is null or not exists (select 1 from public.services s where s.id = v_item and s.workspace_id = p_workspace_id and s.stockable) then
      perform public.stock_config_refuse('owner', 'tag_owner_unknown');
    end if;
    if not exists (select 1 from public.services s where s.id = v_item and s.active) then
      perform public.stock_config_refuse('owner', 'tag_owner_inactive');
    end if;
    if (v_kind = 'variant' and not exists (select 1 from public.item_variants x where x.id = v_var and x.item_id = v_item))
       or (v_kind = 'lot' and not exists (select 1 from public.stock_lots x where x.id = v_lot and x.item_id = v_item and x.workspace_id = p_workspace_id))
       or (v_kind = 'unit' and not exists (select 1 from public.item_units x where x.item_id = v_item and x.unit = v_unit)) then
      perform public.stock_config_refuse('owner', 'tag_owner_unknown');
    end if;
  end if;
  -- one tag, one owner, in the whole business; the item row is taken before the code, in the order a receipt takes them
  if v_kind <> 'place' then
    perform 1 from public.services s where s.id = v_item for update;
  end if;
  perform pg_advisory_xact_lock(hashtextextended('stock_tag:' || p_workspace_id::text || ':' || v_code, 0));
  select * into v_have from public.stock_tags where workspace_id = p_workspace_id and code = v_code and state = 'active';
  if v_have.id is not null then
    if v_have.owner_kind = v_kind and v_have.item_id is not distinct from v_item and v_have.variant_id is not distinct from
       (case when v_kind = 'variant' then v_var end) and v_have.lot_id is not distinct from (case when v_kind = 'lot' then v_lot end)
       and v_have.unit_code is not distinct from (case when v_kind = 'unit' then v_unit end)
       and v_have.location_id is not distinct from (case when v_kind = 'place' then v_loc end) then
      v_result := jsonb_build_object('tag_id', v_have.id, 'code', v_code, 'tag_kind', v_have.tag_kind, 'owner_kind', v_kind, 'replayed', true);
      return public.purchase_request_end(p_workspace_id, p_request_id, 'stock_tag_bind', v_digest, v_result);
    end if;
    raise exception 'tag % is already on %', v_code, public.stock_tag_owner_text(v_have) using errcode = 'DKG22',
      detail = jsonb_build_object('code', v_code, 'owner', public.stock_tag_owner_text(v_have))::text;
  end if;
  if exists (select 1 from public.stock_tags t where t.workspace_id = p_workspace_id and t.code = v_code and t.state = 'retired'
              and t.retired_at > public.business_now(p_workspace_id) - make_interval(days => v_grace)) then
    raise exception 'tag % was retired lately and may be bound again after % days', v_code, v_grace using errcode = 'DKG23',
      detail = jsonb_build_object('code', v_code, 'days', v_grace)::text;
  end if;
  -- what a tag on an item names is the item's tag mode: batches here, pieces by the movement path
  if v_kind <> 'place' then
    v_mode := public.item_effective_core(v_item) #>> '{parameters,tag_mode,value}';
    if v_mode = 'per_unit' then
      perform public.stock_config_refuse('owner', 'tag_per_unit_item');
    elsif v_mode is distinct from 'per_batch' then
      perform public.stock_config_refuse('owner', 'tag_mode_none');
    end if;
    update public.services set tag_mode = 'per_batch', stock_revision = stock_revision + 1
     where id = v_item and tag_mode is distinct from 'per_batch';
  end if;
  insert into public.stock_tags (workspace_id, code, tag_kind, owner_kind, item_id, variant_id, lot_id, unit_code, location_id, bound_by_member_id)
  values (p_workspace_id, v_code, public.stock_tag_kind(v_code), v_kind, case when v_kind <> 'place' then v_item end,
          case when v_kind = 'variant' then v_var end, case when v_kind = 'lot' then v_lot end,
          case when v_kind = 'unit' then v_unit end, case when v_kind = 'place' then v_loc end, v_me)
  returning * into v_row;
  v_result := jsonb_build_object('tag_id', v_row.id, 'code', v_code, 'tag_kind', v_row.tag_kind, 'owner_kind', v_kind, 'replayed', false);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'stock_tag_bind', v_digest, v_result);
end;
$function$
