-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_row_here(p_workspace_id uuid, p_table text, p_row jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row jsonb := p_row - 'row_key';
  v_missing text[] := '{}';
  v_ref record;
  v_k text; v_id uuid; v_keys jsonb;
begin
  if (select e.value ? 'list' from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = p_table) then
    return public.configuration_list_here(p_workspace_id, (select e.value from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = p_table), p_row);
  end if;
  if p_table in ('services', 'session_entitlement_products') then
    if upper(coalesce(v_row->>'currency', '')) is distinct from (select upper(currency_code) from public.workspaces where id = p_workspace_id) then
      if num_nonnulls(v_row->>'price_cents', v_row->>'price_minor', v_row->>'currency') > 0 then v_missing := v_missing || 'price'::text; end if;
      v_row := v_row - 'price_cents' - 'price_minor' - 'offer_fees_cents';
    end if;
    -- a price nobody stated is not a price of nothing
    if num_nonnulls(v_row->>'price_cents', v_row->>'price_minor') = 0 then
      v_row := v_row - 'price_cents' - 'price_minor';
      if not 'price' = any (v_missing) then v_missing := v_missing || 'no_price'::text; end if;
    end if;
    v_row := v_row - 'currency';
  end if;
  if p_table = 'services' and v_row->>'inventory_unit' is not null and not exists (select 1 from public.workspace_units u
       where u.workspace_id = p_workspace_id and u.code = v_row->>'inventory_unit' and not u.archived) then
    v_row := v_row - 'inventory_unit'; v_missing := v_missing || 'inventory_unit'::text;
  end if;
  if p_table = 'services' then
    if public.stock_initialized(p_workspace_id) then v_row := v_row - 'stock'; end if;
    if v_row->>'vat_rate' is not null and not exists (select 1 from public.vat_rates r
         where r.workspace_id = p_workspace_id and r.label = v_row->>'vat_rate' and r.active) then
      v_row := v_row - 'vat_rate'; v_missing := v_missing || 'vat_rate'::text;
    end if;
  end if;
  -- what a pass covers may name rows by id; such a restriction cannot be kept, so the pass waits to be looked at
  if p_table = 'session_entitlement_products' and coalesce(v_row->>'covers', '') ~* '[0-9a-f]{8}-[0-9a-f]{4}-' then
    v_row := v_row - 'covers'; v_missing := v_missing || 'covers'::text;
  end if;
  for v_ref in select * from (values ('service_categories', 'rooms', 'session_rooms'), ('services', 'activity', 'service_categories'), ('services', 'group', 'item_groups'),
      ('session_entitlement_products', 'activities', 'service_categories'), ('session_entitlement_products', 'service', 'services')) r(t, f, target)
      where r.t = p_table and v_row ? r.f loop
    if jsonb_typeof(v_row->v_ref.f) = 'array' then
      v_keys := '[]'::jsonb;
      for v_k in select jsonb_array_elements_text(v_row->v_ref.f) loop
        v_id := public.configuration_row_find(p_workspace_id, v_ref.target, v_k);
        if v_id is null then v_missing := v_missing || v_ref.f;
        else v_keys := v_keys || to_jsonb(public.configuration_row_key(v_ref.target, p_workspace_id, v_id)); end if;
      end loop;
      v_row := jsonb_set(v_row, array[v_ref.f], coalesce((select jsonb_agg(distinct k order by k) from jsonb_array_elements_text(v_keys) k), '[]'::jsonb));
    elsif jsonb_typeof(v_row->v_ref.f) = 'string' then
      v_id := public.configuration_row_find(p_workspace_id, v_ref.target, v_row->>v_ref.f);
      if v_id is null then
        v_row := v_row - v_ref.f; v_missing := v_missing || v_ref.f;
      else
        v_row := jsonb_set(v_row, array[v_ref.f], to_jsonb(public.configuration_row_key(v_ref.target, p_workspace_id, v_id)));
      end if;
    end if;
  end loop;
  return jsonb_build_object('row', v_row, 'missing', to_jsonb(array(select distinct m from unnest(v_missing) m order by m)));
end;
$function$
