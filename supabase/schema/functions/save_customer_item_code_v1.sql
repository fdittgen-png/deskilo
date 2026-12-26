-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_customer_item_code_v1(p_workspace_id uuid, p_code_id uuid, p_expected_revision integer, p_request_id uuid, p_code jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text;
  v_done jsonb;
  v_old public.customer_item_codes;
  v_customer uuid;
  v_item uuid;
  v_variant uuid;
  v_unit text;
  v_kind text;
  v_text text;
  v_preferred boolean;
  v_active boolean;
  v_per_unit boolean;
  v_id uuid;
  v_revision integer;
  v_result jsonb;
begin
  perform public.stock_config_actor(p_workspace_id);
  if not public.billing_customers_readable(p_workspace_id) then
    raise exception 'a customer''s code is saved by whoever may read the customers too' using errcode = 'DKN01';
  end if;
  if not public.customer_item_codes_on(p_workspace_id) then
    raise exception 'the codes of customers are off in this business' using errcode = 'DKG01';
  end if;
  if p_request_id is null or coalesce(jsonb_typeof(p_code), '') <> 'object'
     or (p_code_id is null) <> (p_expected_revision is null) then
    perform public.stock_config_refuse('request', 'malformed');
  end if;
  v_digest := md5('customer_item_code_save|' || coalesce(p_code_id::text, '') || '|'
                  || coalesce(p_expected_revision::text, '') || '|' || p_code::text);
  v_done := public.request_begin(p_workspace_id, p_request_id, 'customer_item_code_save', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  if p_code_id is not null then
    select * into v_old from public.customer_item_codes c
     where c.id = p_code_id and c.workspace_id = p_workspace_id for update;
    if v_old.id is null then raise exception 'not a customer''s code of this business' using errcode = 'DKG04'; end if;
    if v_old.revision <> p_expected_revision then
      raise exception 'this code changed since it was read' using errcode = 'DKG10';
    end if;
  end if;
  v_customer := public.customer_item_code_id(p_code, 'customer_id', v_old.customer_id);
  v_item := public.customer_item_code_id(p_code, 'item_id', v_old.item_id);
  v_variant := public.customer_item_code_id(p_code, 'variant_id', v_old.variant_id);
  v_unit := case when p_code ? 'unit' then nullif(btrim(coalesce(p_code ->> 'unit', '')), '') else v_old.unit end;
  v_kind := coalesce(p_code ->> 'kind', v_old.kind, 'barcode');
  v_text := btrim(coalesce(p_code ->> 'code', v_old.code, ''));
  v_preferred := public.stock_config_bool(p_code, 'preferred', 'preferred', coalesce(v_old.preferred, false));
  v_active := public.stock_config_bool(p_code, 'active', 'active', coalesce(v_old.active, true));
  v_per_unit := public.stock_config_bool(p_code, 'per_unit', 'per_unit', coalesce(v_old.per_unit, false));

  -- a customer put away since keeps the codes it has, and they can still be corrected; it gets no new one
  perform 1 from public.members m
   where m.id = v_customer and m.workspace_id = p_workspace_id
     and (public.customer_record_kept(m) or m.id is not distinct from v_old.customer_id) for no key update;
  if not found then perform public.stock_config_refuse('customer_id', 'unknown_reference'); end if;
  if v_item is null or not exists (select 1 from public.services s where s.id = v_item and s.workspace_id = p_workspace_id) then
    perform public.stock_config_refuse('item_id', 'item_foreign');
  end if;
  if v_variant is not null and not exists (select 1 from public.item_variants x
       where x.id = v_variant and x.item_id = v_item and x.workspace_id = p_workspace_id) then
    perform public.stock_config_refuse('variant_id', 'variant_unknown');
  end if;
  if v_unit is not null and not exists (select 1 from public.item_units u where u.item_id = v_item and u.unit = v_unit) then
    perform public.stock_config_refuse('unit', 'unit_not_of_item');
  end if;
  if v_kind not in ('barcode', 'rfid', 'reference') then perform public.stock_config_refuse('kind', 'unknown'); end if;
  if v_kind = 'rfid' then v_text := coalesce(public.stock_tag_normalize(v_text), ''); end if;
  if char_length(v_text) not between 1 and 96 then perform public.stock_config_refuse('code', 'code_malformed'); end if;
  if exists (select 1 from public.customer_item_codes c where c.customer_id = v_customer and c.kind = v_kind and c.code = v_text
              and c.id is distinct from p_code_id) then
    perform public.stock_config_refuse('code', 'code_duplicate');
  end if;
  -- only the preferred code is looked up for a line, so only that one can ask for a code on each unit
  if v_per_unit and not v_preferred then perform public.stock_config_refuse('per_unit', 'needs_preferred'); end if;
  if v_preferred and v_active and exists (select 1 from public.customer_item_codes c
       where c.customer_id = v_customer and c.item_id = v_item and c.variant_id is not distinct from v_variant
         and c.unit is not distinct from v_unit and c.preferred and c.active and c.id is distinct from p_code_id) then
    perform public.stock_config_refuse('preferred', 'preferred_twice');
  end if;

  if p_code_id is null then
    insert into public.customer_item_codes (workspace_id, customer_id, item_id, variant_id, unit, code, kind, preferred, active, per_unit)
    values (p_workspace_id, v_customer, v_item, v_variant, v_unit, v_text, v_kind, v_preferred, v_active, v_per_unit)
    returning id, revision into v_id, v_revision;
  else
    update public.customer_item_codes
       set customer_id = v_customer, item_id = v_item, variant_id = v_variant, unit = v_unit, code = v_text, kind = v_kind,
           preferred = v_preferred, active = v_active, per_unit = v_per_unit, revision = revision + 1
     where id = p_code_id returning id, revision into v_id, v_revision;
  end if;
  v_result := jsonb_build_object('code_id', v_id, 'revision', v_revision, 'replayed', false);
  perform public.request_finish(p_workspace_id, p_request_id, 'customer_item_code_save', v_digest, v_result);
  return v_result;
end;
$function$
