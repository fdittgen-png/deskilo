-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_supplier_item_mapping_v1(p_workspace_id uuid, p_mapping_id uuid, p_expected_revision integer, p_request_id uuid, p_mapping jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done public.purchase_requests;
  v_old public.supplier_item_mappings;
  v_supplier uuid;
  v_item uuid;
  v_variant uuid;
  v_ref text;
  v_unit text;
  v_active boolean;
  v_pref boolean;
  v_desc text;
  v_price bigint;
  v_currency text;
  v_min numeric;
  v_multiple numeric;
  v_lead bigint;
  v_id uuid;
  v_rev int;
  v_result jsonb;
begin
  perform public.stock_config_actor(p_workspace_id);
  if p_request_id is null or coalesce(jsonb_typeof(p_mapping), '') <> 'object'
     or (p_mapping_id is null) <> (p_expected_revision is null) then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  v_digest := md5('supplier_item_mapping_save|' || coalesce(p_mapping_id::text, '') || '|'
                  || coalesce(p_expected_revision::text, '') || '|' || p_mapping::text);
  perform pg_advisory_xact_lock(
    hashtextextended('purchase_request:' || p_workspace_id::text || p_request_id::text, 0));
  select * into v_done from public.purchase_requests
   where workspace_id = p_workspace_id and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.operation <> 'supplier_item_mapping_save' or v_done.digest <> v_digest then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG07';
    end if;
    return v_done.result || jsonb_build_object('replayed', true);
  end if;
  if p_mapping_id is not null then
    select * into v_old from public.supplier_item_mappings
     where id = p_mapping_id and workspace_id = p_workspace_id for update;
    if v_old.id is null then raise exception 'not a mapping of this business' using errcode = 'DKG04'; end if;
    if v_old.revision <> p_expected_revision then
      raise exception 'this mapping changed since it was read' using errcode = 'DKG10';
    end if;
  end if;
  v_supplier := coalesce(nullif(p_mapping ->> 'supplier_id', '')::uuid, v_old.supplier_id);
  v_item := coalesce(nullif(p_mapping ->> 'item_id', '')::uuid, v_old.item_id);
  v_variant := case when p_mapping ? 'variant_id' then nullif(p_mapping ->> 'variant_id', '')::uuid else v_old.variant_id end;
  v_ref := btrim(coalesce(p_mapping ->> 'article_ref', v_old.article_ref, ''));
  v_unit := case when p_mapping ? 'purchase_unit' then nullif(btrim(coalesce(p_mapping ->> 'purchase_unit', '')), '') else v_old.purchase_unit end;
  v_active := coalesce((p_mapping ->> 'active')::boolean, v_old.active, true);
  v_pref := public.stock_config_bool(p_mapping, 'preferred', 'preferred', coalesce(v_old.preferred, false));
  v_desc := case when p_mapping ? 'purchase_description' then nullif(btrim(coalesce(p_mapping ->> 'purchase_description', '')), '') else v_old.purchase_description end;
  v_price := public.stock_config_whole(p_mapping, 'net_price_cents', 'net_price_cents', v_old.net_price_cents);
  v_currency := case when p_mapping ? 'price_currency' then nullif(btrim(coalesce(p_mapping ->> 'price_currency', '')), '') else v_old.price_currency end;
  v_min := public.stock_config_number(p_mapping, 'min_order_quantity', 'min_order_quantity', v_old.min_order_quantity);
  v_multiple := public.stock_config_number(p_mapping, 'order_multiple', 'order_multiple', v_old.order_multiple);
  v_lead := public.stock_config_whole(p_mapping, 'lead_days', 'lead_days', v_old.lead_days);

  if v_supplier is null or not exists (select 1 from public.suppliers s where s.id = v_supplier and s.workspace_id = p_workspace_id) then
    perform public.stock_config_refuse('supplier_id', 'supplier_foreign');
  end if;
  if v_item is null or not exists (select 1 from public.services s where s.id = v_item and s.workspace_id = p_workspace_id) then
    perform public.stock_config_refuse('item_id', 'item_foreign');
  end if;
  if v_variant is not null and not exists (select 1 from public.item_variants x
       where x.id = v_variant and x.item_id = v_item and x.workspace_id = p_workspace_id) then
    perform public.stock_config_refuse('variant_id', 'variant_unknown');
  end if;
  if char_length(v_ref) not between 1 and 80 then perform public.stock_config_refuse('article_ref', 'code_malformed'); end if;
  if v_unit is not null and not exists (select 1 from public.item_units u where u.item_id = v_item and u.unit = v_unit) then
    perform public.stock_config_refuse('purchase_unit', 'unit_not_of_item');
  end if;
  if exists (select 1 from public.supplier_item_mappings m where m.supplier_id = v_supplier and m.article_ref = v_ref
              and m.id is distinct from p_mapping_id) then
    perform public.stock_config_refuse('article_ref', 'mapping_duplicate');
  end if;

  if v_desc is not null and char_length(v_desc) > 200 then perform public.stock_config_refuse('purchase_description', 'out_of_range'); end if;
  if v_price is not null and v_price < 0 then perform public.stock_config_refuse('net_price_cents', 'out_of_range'); end if;
  if v_currency is not null and not exists (select 1 from public.currency_reference c where c.code = v_currency) then
    perform public.stock_config_refuse('price_currency', 'currency_unknown');
  end if;
  if v_price is not null and v_currency is null then perform public.stock_config_refuse('price_currency', 'price_needs_currency'); end if;
  if v_min is not null and v_min <= 0 then perform public.stock_config_refuse('min_order_quantity', 'out_of_range'); end if;
  if v_multiple is not null and v_multiple <= 0 then perform public.stock_config_refuse('order_multiple', 'out_of_range'); end if;
  if v_min is not null and v_multiple is not null and mod(v_min, v_multiple) <> 0 then
    perform public.stock_config_refuse('min_order_quantity', 'not_a_multiple');
  end if;
  if v_lead is not null and v_lead not between 0 and 365 then perform public.stock_config_refuse('lead_days', 'out_of_range'); end if;

  -- one preferred article per item and variant
  if v_pref and v_active and exists (select 1 from public.supplier_item_mappings m
       where m.item_id = v_item and m.variant_id is not distinct from v_variant and m.preferred and m.active
         and m.id is distinct from p_mapping_id) then
    perform public.stock_config_refuse('preferred', 'preferred_twice');
  end if;
  if p_mapping_id is null then
    insert into public.supplier_item_mappings (workspace_id, supplier_id, item_id, variant_id, article_ref, purchase_unit, active, preferred,
      purchase_description, net_price_cents, price_currency, min_order_quantity, order_multiple, lead_days)
    values (p_workspace_id, v_supplier, v_item, v_variant, v_ref, v_unit, v_active, v_pref,
      v_desc, v_price, v_currency, v_min, v_multiple, v_lead::integer)
    returning id, revision into v_id, v_rev;
  else
    update public.supplier_item_mappings
       set supplier_id = v_supplier, item_id = v_item, variant_id = v_variant, article_ref = v_ref,
           purchase_unit = v_unit, active = v_active, preferred = v_pref,
           purchase_description = v_desc, net_price_cents = v_price, price_currency = v_currency,
           min_order_quantity = v_min, order_multiple = v_multiple, lead_days = v_lead::integer, revision = revision + 1
     where id = p_mapping_id returning id, revision into v_id, v_rev;
  end if;
  v_result := jsonb_build_object('mapping_id', v_id, 'revision', v_rev, 'replayed', false);
  insert into public.purchase_requests (workspace_id, request_id, operation, digest, result)
  values (p_workspace_id, p_request_id, 'supplier_item_mapping_save', v_digest, v_result);
  return v_result;
end;
$function$
