-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_rates_fence(p_workspace_id uuid, p_ws jsonb, p_tables jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_refused jsonb := '[]'::jsonb; v_table text; v_row jsonb; v_rows jsonb; v_held uuid;
begin
  -- rows that carry a key are looked at one by one where they are written
  foreach v_table in array array['packages', 'credit_products', 'accessories', 'services'] loop
    continue when coalesce(jsonb_typeof(p_tables->v_table), '') <> 'array' or public.configuration_rows_keyed(p_tables->v_table);
    v_rows := '[]'::jsonb;
    for v_row in select value from jsonb_array_elements(p_tables->v_table) loop
      if nullif(btrim(coalesce(v_row->>'vat_rate', '')), '') is not null then
        execute format('select t.vat_rate_id from public.%I t where t.workspace_id = $1 and t.name = $2 order by t.created_at limit 1', v_table)
          into v_held using p_workspace_id, v_row->>'name';
        if not public.configuration_vat_rate_usable(p_workspace_id, p_tables, v_row->>'vat_rate', v_held) then
          v_refused := v_refused || jsonb_build_object('entity', v_table, 'code', 'vat_rate', 'name', v_row->>'name', 'field', 'vat_rate',
            'reason', 'this business has no such tax rate');
          v_row := v_row - 'vat_rate';
        end if;
      end if;
      v_rows := v_rows || jsonb_build_array(v_row);
    end loop;
    p_tables := p_tables || jsonb_build_object(v_table, v_rows);
  end loop;
  if nullif(btrim(coalesce(p_ws->>'subscription_vat_rate', '')), '') is not null
     and not public.configuration_vat_rate_usable(p_workspace_id, p_tables, p_ws->>'subscription_vat_rate',
           (select w.subscription_vat_rate_id from public.workspaces w where w.id = p_workspace_id)) then
    v_refused := v_refused || jsonb_build_object('entity', 'vat', 'code', 'vat_rate', 'name', p_ws->>'subscription_vat_rate', 'field', 'subscription_vat_rate',
      'reason', 'this business has no such tax rate');
    p_ws := p_ws - 'subscription_vat_rate';
  end if;
  return jsonb_build_object('workspace', p_ws, 'tables', p_tables, 'refused', v_refused);
end;
$function$
