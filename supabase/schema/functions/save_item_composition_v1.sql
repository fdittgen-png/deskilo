-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_item_composition_v1(p_workspace_id uuid, p_item_id uuid, p_variant_id uuid, p_expected_revision integer, p_request_id uuid, p_parts jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done jsonb;
  v_item public.services;
  v_revision integer;
  v_held numeric;
  v_part jsonb;
  v_no integer := 0;
  v_above integer;
  v_key text;
  v_seen text[] := array[]::text[];
  v_id uuid;
  v_today date := public.workspace_today(p_workspace_id);
  v_result jsonb;
begin
  perform public.item_composition_actor(p_workspace_id, true);
  if p_request_id is null or p_item_id is null or p_expected_revision is null or coalesce(jsonb_typeof(p_parts), '') <> 'array' then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  if jsonb_array_length(p_parts) > 200 then perform public.stock_config_refuse('parts', 'malformed'); end if;
  v_digest := md5(jsonb_build_array(p_item_id, p_variant_id, p_expected_revision, p_parts)::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'item_composition_save', v_digest);
  if v_done is not null then return v_done || jsonb_build_object('replayed', true); end if;

  -- one save at a time in a business: two items put into each other at the same moment would both look free of a circle
  perform pg_advisory_xact_lock(hashtextextended('item_compositions|' || p_workspace_id::text, 0));
  select * into v_item from public.services where id = p_item_id and workspace_id = p_workspace_id for update;
  if v_item.id is null then raise exception 'not an item of this business' using errcode = 'DKG04'; end if;
  if not v_item.stockable then perform public.stock_config_refuse('item_id', 'item_not_stocked'); end if;
  if p_variant_id is not null and not exists (select 1 from public.item_variants v where v.id = p_variant_id and v.item_id = p_item_id) then
    perform public.stock_config_refuse('variant_id', 'variant_unknown');
  end if;
  select coalesce(max(c.revision), 0) into v_revision
    from public.item_compositions c where c.item_id = p_item_id and c.variant_id is not distinct from p_variant_id;
  if v_revision <> p_expected_revision then
    raise exception 'the composition of this item changed since it was read' using errcode = 'DKG10';
  end if;

  if jsonb_array_length(p_parts) = 0 then
    if not exists (select 1 from public.item_composition_parts p join public.item_compositions c on c.id = p.composition_id
                    where c.item_id = p_item_id and c.variant_id is not distinct from p_variant_id and c.revision = v_revision) then
      perform public.stock_config_refuse('parts', 'malformed');
    end if;
  else
    v_above := public.item_composition_levels(p_item_id, true);
    for v_part in select value from jsonb_array_elements(p_parts) loop
      perform public.item_composition_part_check(p_workspace_id, p_item_id, v_above, v_no, v_part);
      v_key := (v_part ->> 'item_id')::uuid || '|' || coalesce(nullif(v_part ->> 'variant_id', '')::uuid::text, '');
      if v_key = any (v_seen) then
        perform public.stock_config_refuse(format('parts[%s].item_id', v_no), 'composition_twice');
      end if;
      v_seen := v_seen || v_key;
      v_no := v_no + 1;
    end loop;
    -- a composed item is never stocked: what is there would be sold by nobody
    select sum(b.quantity) into v_held
      from public.stock_balances b
      join public.stock_locations l on l.id = b.location_id
      join public.stock_location_kinds k on k.key = l.kind
     where b.item_id = p_item_id and (p_variant_id is null or b.variant_id = p_variant_id) and not k.virtual and b.quantity <> 0;
    if v_held is not null then
      raise exception 'an item with stock of its own is not made of others' using errcode = 'DKG11',
        detail = jsonb_build_object('field', 'item_id', 'reason', 'composition_has_stock', 'unit', v_item.inventory_unit,
          'quantity', case when public.item_composition_sees_stock(p_workspace_id) then trim_scale(v_held)::text end)::text;
    end if;
  end if;

  insert into public.item_compositions (workspace_id, item_id, variant_id, revision, valid_from)
  values (p_workspace_id, p_item_id, p_variant_id, v_revision + 1, v_today)
  returning id into v_id;
  insert into public.item_composition_parts (workspace_id, composition_id, position, component_item_id, component_variant_id,
                                             quantity, unit, waste_percent)
  select p_workspace_id, v_id, (e.no - 1)::integer, s.id, nullif(e.part ->> 'variant_id', '')::uuid, (e.part ->> 'quantity')::numeric,
         coalesce(nullif(btrim(e.part ->> 'unit'), ''), s.inventory_unit), coalesce(nullif(e.part ->> 'waste_percent', '')::numeric, 0)
    from jsonb_array_elements(p_parts) with ordinality as e(part, no)
    join public.services s on s.id = (e.part ->> 'item_id')::uuid;
  -- its count: none while it is made of others, and nothing on hand when it is an ordinary item again
  perform set_config('deskilo.stock_count_edit', 'on', true);
  update public.services s set stock = case when public.item_is_composed(s.id) then null else 0 end
   where s.id = p_item_id and (public.item_is_composed(s.id) or s.stock is null and exists (select 1 from public.stock_movements m where m.item_id = s.id));
  perform set_config('deskilo.stock_count_edit', '', true);
  v_result := jsonb_build_object('item_id', p_item_id, 'variant_id', p_variant_id, 'revision', v_revision + 1,
                                 'valid_from', v_today, 'replayed', false);
  perform public.request_finish(p_workspace_id, p_request_id, 'item_composition_save', v_digest, v_result);
  return v_result;
end;
$function$
