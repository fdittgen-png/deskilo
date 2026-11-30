-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_item_variants_v1(p_workspace_id uuid, p_item_id uuid, p_expected_revision integer, p_request_id uuid, p_variants jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done public.purchase_requests;
  v_item public.services;
  e jsonb;
  i int := 0;
  v_vid uuid;
  v_values jsonb;
  v_canonical text;
  v_seen text[] := array[]::text[];
  v_pairs record;
  v_old text;
  v_used boolean;
  v_ids uuid[] := array[]::uuid[];
  v_new uuid;
  v_price int;
  v_result jsonb;
begin
  perform public.stock_config_actor(p_workspace_id);
  if p_request_id is null or p_expected_revision is null
     or coalesce(jsonb_typeof(p_variants), '') <> 'array' or jsonb_array_length(p_variants) > 500 then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  v_digest := md5('item_variants_save|' || p_item_id::text || '|' || p_expected_revision::text || '|' || p_variants::text);
  perform pg_advisory_xact_lock(
    hashtextextended('purchase_request:' || p_workspace_id::text || p_request_id::text, 0));
  select * into v_done from public.purchase_requests
   where workspace_id = p_workspace_id and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.operation <> 'item_variants_save' or v_done.digest <> v_digest then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG07';
    end if;
    return v_done.result || jsonb_build_object('replayed', true);
  end if;
  select * into v_item from public.services where id = p_item_id and workspace_id = p_workspace_id for update;
  if v_item.id is null then raise exception 'not an item of this business' using errcode = 'DKG04'; end if;
  if v_item.stock_revision <> p_expected_revision then
    raise exception 'the stock configuration of this item changed since it was read' using errcode = 'DKG10';
  end if;

  for e in select value from jsonb_array_elements(p_variants) loop
    i := i + 1;
    v_values := e -> 'values';
    if coalesce(jsonb_typeof(v_values), '') <> 'object' or v_values = '{}'::jsonb then
      perform public.stock_config_refuse(format('variants[%s].values', i - 1), 'variant_values_missing');
    end if;
    v_price := nullif(e ->> 'price_cents', '')::int;
    if v_price is not null and v_price < 0 then
      perform public.stock_config_refuse(format('variants[%s].price_cents', i - 1), 'price_invalid');
    end if;
    -- every pair names a dimension and one of its values, of this business
    for v_pairs in select k as dimension_id, val as value_id from jsonb_each_text(v_values) as t(k, val) loop
      if not exists (select 1 from public.item_dimension_values x
           where x.id = v_pairs.value_id::uuid and x.dimension_id = v_pairs.dimension_id::uuid
             and x.workspace_id = p_workspace_id) then
        perform public.stock_config_refuse(format('variants[%s].values', i - 1), 'value_foreign');
      end if;
    end loop;
    select string_agg(k || ':' || val, ',' order by k) into v_canonical from jsonb_each_text(v_values) as t(k, val);
    if v_canonical = any (v_seen) then
      perform public.stock_config_refuse(format('variants[%s].values', i - 1), 'variant_combination_duplicate');
    end if;
    v_seen := v_seen || v_canonical;
    v_vid := nullif(e ->> 'id', '')::uuid;
    if v_vid is not null then
      select canonical into v_old from public.item_variants
       where id = v_vid and item_id = p_item_id and workspace_id = p_workspace_id;
      if v_old is null then
        perform public.stock_config_refuse(format('variants[%s].id', i - 1), 'variant_unknown');
      end if;
      if v_old <> v_canonical then
        select exists (select 1 from public.stock_movements where variant_id = v_vid)
            or exists (select 1 from public.stock_balances where variant_id = v_vid)
            or exists (select 1 from public.stock_lots where variant_id = v_vid)
            or exists (select 1 from public.item_codes where variant_id = v_vid)
          into v_used;
        if v_used then
          perform public.stock_config_refuse(format('variants[%s].values', i - 1), 'variant_in_use');
        end if;
      end if;
    end if;
    if exists (select 1 from public.item_variants x where x.item_id = p_item_id and x.canonical = v_canonical
                and x.id is distinct from v_vid) then
      perform public.stock_config_refuse(format('variants[%s].values', i - 1), 'variant_combination_duplicate');
    end if;
  end loop;

  -- a variant with stock stays active: deactivating one strands its stock
  if exists (select 1 from public.item_variants x
               join public.stock_balances b on b.variant_id = x.id and b.quantity <> 0
              where x.item_id = p_item_id and x.active
                and x.id not in (select nullif(y ->> 'id', '')::uuid from jsonb_array_elements(p_variants) y
                                  where nullif(y ->> 'id', '') is not null
                                    and coalesce((y ->> 'active')::boolean, true))) then
    perform public.stock_config_refuse('variants', 'variant_has_stock');
  end if;
  -- an item with active variants is never moved without one: stock that has
  -- none is counted out first and received per variant
  if exists (select 1 from jsonb_array_elements(p_variants) y where coalesce((y ->> 'active')::boolean, true))
     and exists (select 1 from public.stock_balances b where b.item_id = p_item_id and b.variant_id is null and b.quantity <> 0) then
    perform public.stock_config_refuse('variants', 'stock_without_variant');
  end if;

  i := 0;
  for e in select value from jsonb_array_elements(p_variants) loop
    i := i + 1;
    v_values := e -> 'values';
    select string_agg(k || ':' || val, ',' order by k) into v_canonical from jsonb_each_text(v_values) as t(k, val);
    v_vid := nullif(e ->> 'id', '')::uuid;
    if v_vid is null then
      insert into public.item_variants (workspace_id, item_id, canonical, price_cents, active)
      values (p_workspace_id, p_item_id, v_canonical, nullif(e ->> 'price_cents', '')::int, coalesce((e ->> 'active')::boolean, true))
      returning id into v_new;
    else
      update public.item_variants set canonical = v_canonical, price_cents = nullif(e ->> 'price_cents', '')::int,
             active = coalesce((e ->> 'active')::boolean, true)
       where id = v_vid returning id into v_new;
      delete from public.item_variant_values where variant_id = v_new;
    end if;
    insert into public.item_variant_values (workspace_id, variant_id, dimension_id, value_id)
    select p_workspace_id, v_new, k::uuid, val::uuid from jsonb_each_text(v_values) as t(k, val);
    v_ids := v_ids || v_new;
  end loop;
  update public.item_variants set active = false
   where item_id = p_item_id and not (id = any (v_ids));
  update public.services set stock_revision = stock_revision + 1 where id = p_item_id;
  v_result := jsonb_build_object('item_id', p_item_id, 'revision', p_expected_revision + 1, 'replayed', false);
  insert into public.purchase_requests (workspace_id, request_id, operation, digest, result)
  values (p_workspace_id, p_request_id, 'item_variants_save', v_digest, v_result);
  return v_result;
end;
$function$
