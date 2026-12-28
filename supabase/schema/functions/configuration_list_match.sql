-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_list_match(p_workspace_id uuid, p_spec jsonb, p_row jsonb, p_taken uuid[], p_except uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_id uuid; v_want jsonb; v_table text := p_spec->>'table';
begin
  select public.configuration_list_columns(p_workspace_id, p_spec, jsonb_object_agg(m, coalesce(p_row->m, 'null'))) into v_want from jsonb_array_elements_text(p_spec->'match') m;
  if v_table = 'price_rule_lines' then v_want := v_want || '{"practitioner_id": null}'::jsonb; end if;
  execute format('select t.id from public.%I t where t.workspace_id = $1 and t.id is distinct from $4 and (lower(to_jsonb(t)::text)::jsonb @> lower($2::text)::jsonb%s)
      order by t.id = any ($3), %s t.created_datetime, t.id limit 1', v_table,
    -- a conversion is the same one in either direction
    case v_table when 'unit_conversions' then ' or t.from_unit = $2->>''to_unit'' and t.to_unit = $2->>''from_unit''' else '' end,
    case v_table when 'price_rule_lines' then 'not t.active,' else '' end) into v_id using p_workspace_id, v_want, p_taken, p_except;
  return v_id;
end;
$function$
