-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_rows_lost(p_workspace_id uuid, p_tables jsonb, p_mode text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_out jsonb := '[]'::jsonb; v_spec jsonb; v_known jsonb; v_table text; v_row jsonb; v_d jsonb; v_missing jsonb; v_taken uuid[];
begin
  for v_spec in select value from jsonb_array_elements(public.configuration_row_spec()) loop
    v_table := v_spec->>'table';
    continue when not public.configuration_rows_keyed(p_tables->v_table);
    v_known := v_spec || jsonb_build_object(
      'refs', coalesce(v_spec->'refs', '{}'::jsonb) || case v_table
        when 'services' then '{"activity": ["service_categories"], "group": ["item_groups"]}'::jsonb
        when 'service_categories' then '{"rooms": ["session_rooms"]}'::jsonb
        when 'session_entitlement_products' then '{"activities": ["service_categories"], "service": ["services"]}'::jsonb
        else '{}'::jsonb end,
      'units', coalesce(v_spec->'units', '[]'::jsonb) || case v_table when 'services' then '["inventory_unit"]'::jsonb else '[]'::jsonb end);
    v_taken := public.configuration_rows_taken(p_workspace_id, v_table, p_tables->v_table);
    for v_row in select value from jsonb_array_elements(p_tables->v_table) loop
      v_d := public.configuration_row_decide(p_workspace_id, v_table, v_row, p_mode, v_taken);
      if v_d->>'id' is not null then v_taken := v_taken || (v_d->>'id')::uuid; end if;
      continue when v_d->>'op' in ('clash', 'refuse');
      -- a price nobody stated is something to do here, and the answer afterwards says it
      select coalesce(jsonb_agg(m), '[]'::jsonb) into v_missing from jsonb_array_elements_text(v_d->'missing') m
       where m <> 'no_price' and not case when m in ('vat_rate', 'purchase_vat_rate') then public.configuration_vat_rate_usable(p_workspace_id, p_tables, v_row->>m)
                      else public.configuration_row_promised(v_known || jsonb_build_object('must', jsonb_build_array(m)), v_row, jsonb_build_array(m), p_tables) end;
      v_out := v_out || public.configuration_row_lost(p_workspace_id, v_spec->>'entity',
        coalesce(v_row->>(v_spec->>'name'), public.configuration_row_title(p_workspace_id, v_spec, v_row, p_tables)), v_row->>'currency', v_d->>'op', v_missing);
    end loop;
  end loop;
  return v_out;
end;
$function$
