-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_list_columns(p_workspace_id uuid, p_spec jsonb, p_row jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_out jsonb; r record; v_place record;
begin
  select coalesce(jsonb_object_agg(key, value), '{}'::jsonb) into v_out from jsonb_each(p_row) where p_spec->'columns' ? key;
  for r in select key, value #>> '{}' as col from jsonb_each(coalesce(p_spec->'vat', '{}'::jsonb)) where p_row ? key loop
    v_out := v_out || jsonb_build_object(r.col, public.import_vat_rate_id(p_workspace_id, p_row->>r.key));
  end loop;
  for r in select key, value->>0 as target, value->>1 as col from jsonb_each(coalesce(p_spec->'refs', '{}'::jsonb)) where p_row ? key loop
    v_out := v_out || jsonb_build_object(r.col, case when r.key = 'values' then to_jsonb((
        select string_agg(x.dimension_id::text || ':' || x.id::text, ',' order by x.dimension_id::text) from public.item_dimension_values x
         where x.workspace_id = p_workspace_id and x.id in (select public.configuration_row_find(p_workspace_id, r.target, k) from jsonb_array_elements_text(p_row->'values') k)))
      else to_jsonb(public.configuration_row_find(p_workspace_id, r.target, p_row->>r.key)) end);
  end loop;
  if p_spec ? 'place' and p_row ? 'place' then
    select p.kind, p.id into v_place from public.configuration_places(p_workspace_id) p where p.path = p_row->>'place';
    v_out := v_out || jsonb_build_object('office_id', case when v_place.kind = 'office' then v_place.id end);
    if p_spec->>'table' <> 'price_rule_fallbacks' then v_out := v_out || jsonb_build_object('level_id', case when v_place.kind = 'level' then v_place.id end); end if;
    if p_spec->>'table' <> 'space_rental_fees' then
      v_out := v_out || jsonb_build_object('desk_id', case when v_place.kind = 'desk' then v_place.id end, 'seat_id', case when v_place.kind = 'seat' then v_place.id end);
    end if;
  end if;
  return v_out;
end;
$function$
