-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.create_service_v1(p_workspace_id uuid, p_request_id uuid, p_service jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_allowed constant text[] := array['name', 'price_cents', 'vat_rate_id', 'supply_class', 'description',
                                     'duration_minutes', 'category', 'category_id', 'is_public'];
  v_key text;
  v_name text;
  v_digest text;
  v_done jsonb;
  v_row public.services;
  v_result jsonb;
begin
  if auth.uid() is null or public.mcp_is_delegated() or not public.has_permission(p_workspace_id, 'manageServices') then
    raise exception 'not allowed to create a service' using errcode = 'DKN01';
  end if;
  if p_request_id is null or coalesce(jsonb_typeof(p_service), '') <> 'object' then
    raise exception 'a service is created with a request id and its fields' using errcode = '22023';
  end if;
  for v_key in select jsonb_object_keys(p_service) loop
    if not (v_key = any (v_allowed)) then
      raise exception 'a service has no field called %', v_key using errcode = '22023';
    end if;
  end loop;
  v_name := btrim(coalesce(p_service ->> 'name', ''));
  if v_name = '' then
    raise exception 'a service needs a name' using errcode = '22023';
  end if;
  -- a service's VAT rate belongs to its business: an active rate of p_workspace_id
  if nullif(p_service ->> 'vat_rate_id', '') is not null
     and not exists (select 1 from public.vat_rates r
                      where r.id = nullif(p_service ->> 'vat_rate_id', '')::uuid and r.workspace_id = p_workspace_id and r.active) then
    perform public.stock_config_refuse('vat_rate_id', 'vat_rate_unknown');
  end if;
  v_digest := md5(p_service::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'service_create', v_digest);
  if v_done is not null then
    return v_done;
  end if;
  if not public.feature_effective(p_workspace_id, 'purchaseOrders') then
    perform public.require_feature(p_workspace_id, 'services');
  end if;
  insert into public.services (workspace_id, name, price_cents, vat_rate_id, supply_class, description,
                               duration_minutes, category, category_id, is_public)
  values (p_workspace_id, v_name, coalesce((p_service ->> 'price_cents')::int, 0),
          nullif(p_service ->> 'vat_rate_id', '')::uuid,
          coalesce(nullif(p_service ->> 'supply_class', ''), 'property'),
          nullif(p_service ->> 'description', ''), (p_service ->> 'duration_minutes')::int,
          nullif(p_service ->> 'category', ''), nullif(p_service ->> 'category_id', '')::uuid, coalesce((p_service ->> 'is_public')::boolean, false))
  returning * into v_row;
  select jsonb_object_agg(e.key, e.value) into v_result
    from jsonb_each(to_jsonb(v_row)) e
   where e.key = any (array['id', 'workspace_id', 'name', 'price_cents', 'active', 'vat_rate_id', 'stock', 'supply_class',
                            'description', 'duration_minutes', 'category', 'category_id', 'is_public', 'sort_order'] || public.system_column_names());
  return public.purchase_request_end(p_workspace_id, p_request_id, 'service_create', v_digest, v_result);
end;
$function$
