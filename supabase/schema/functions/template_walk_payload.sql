-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.template_walk_payload(p_configuration jsonb, p_floor_plan jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_ids text[] := array(select r->>'id' from jsonb_array_elements(public.template_field_registry()) r);
  v_queue jsonb := '[]'::jsonb;
  v_out jsonb := '[]'::jsonb;
  v_item jsonb;
  v_node jsonb;
  v_id text;
  v_path text;
  v_key text;
  v_child_id text;
  v_row_key text;
  v_table text;
  v_seen text[];
  v_i int;
  v_elem jsonb;
  v_depth int;
begin
  for v_key in select jsonb_object_keys(coalesce(p_configuration, '{}'::jsonb)) loop
    v_queue := v_queue || jsonb_build_object(
      'id', case v_key when 'workspace' then 'workspace' when 'tables' then 'tables'
                       when 'holidays' then 'template.holidays' else null end,
      'path', v_key, 'node', p_configuration->v_key, 'depth', 1);
  end loop;
  if p_floor_plan is not null and jsonb_typeof(p_floor_plan) = 'array' then
    v_queue := v_queue || jsonb_build_object('id', 'floor_plan', 'path', 'floor_plan',
      'node', p_floor_plan, 'depth', 1);
  end if;

  while jsonb_array_length(v_queue) > 0 loop
    v_item := v_queue->0;
    v_queue := v_queue - 0;
    v_id := v_item->>'id';
    v_path := v_item->>'path';
    v_node := v_item->'node';
    v_depth := (v_item->>'depth')::int;

    -- A seat's fields sit at depth 9 (plan, level, offices, office, desks,
    -- desk, seats, seat, field); nothing registered goes past 12.
    if v_depth > 12 then
      v_out := v_out || jsonb_build_object('path', v_path, 'id', null, 'problem', 'too_deep');
      continue;
    end if;
    if v_id is null then
      v_out := v_out || jsonb_build_object('path', v_path, 'id', null, 'problem', 'unknown_field');
      continue;
    end if;

    if jsonb_typeof(v_node) = 'object'
       and (v_id in ('workspace', 'tables') or exists (select 1 from unnest(v_ids) i where i like v_id || '.%')) then
      if v_id not in ('workspace', 'tables') and v_id = any (v_ids) then
        v_out := v_out || jsonb_build_object('path', v_path, 'id', v_id, 'container', true);
      end if;
      for v_key in select jsonb_object_keys(v_node) order by 1 loop
        if v_id || '.' || v_key = any (v_ids)
           or exists (select 1 from unnest(v_ids) i where i like v_id || '.' || v_key || '.%' or i like v_id || '.' || v_key || '[]%') then
          v_child_id := v_id || '.' || v_key;
        elsif v_key ~ '^[a-z]{2}(-[A-Z]{2})?$'
              and exists (select 1 from unnest(v_ids) i where i like v_id || '.{locale}%') then
          v_child_id := v_id || '.{locale}';
        else
          v_child_id := null;
        end if;
        v_queue := v_queue || jsonb_build_object('id', v_child_id, 'path', v_path || '.' || v_key,
          'node', v_node->v_key, 'depth', v_depth + 1);
      end loop;
      continue;
    end if;

    if jsonb_typeof(v_node) = 'array'
       and exists (select 1 from unnest(v_ids) i where i like v_id || '[]%') then
      v_table := case when v_id like 'tables.%' and position('[' in v_id) = 0 then substr(v_id, 8) else null end;
      v_seen := '{}';
      v_i := 0;
      for v_elem in select value from jsonb_array_elements(v_node) loop
        if jsonb_typeof(v_elem) <> 'object' then
          v_out := v_out || jsonb_build_object('path', v_path || '[' || v_i || ']', 'id', null, 'problem', 'unknown_field');
        else
          v_row_key := case when v_table is not null then public.entity_row_key(v_table, v_elem)
                            when v_elem ? 'name' then v_elem->>'name'
                            when v_elem ? 'key' then v_elem->>'key'
                            else v_i::text end;
          v_row_key := coalesce(v_row_key, v_i::text);
          if v_row_key = any (v_seen) then
            v_out := v_out || jsonb_build_object('path', v_path || '[' || v_row_key || ']', 'id', v_id || '[]', 'problem', 'duplicate_key');
          end if;
          v_seen := v_seen || v_row_key;
          v_queue := v_queue || jsonb_build_object('id', v_id || '[]', 'path', v_path || '[' || v_row_key || ']',
            'node', v_elem, 'depth', v_depth + 1);
        end if;
        v_i := v_i + 1;
      end loop;
      continue;
    end if;

    -- A leaf: the registry knows it as a value (scalar, a list of scalars,
    -- or a map it classifies whole). A map or a list of maps the registry
    -- has no children for is reported by shape, never copied.
    if v_id = any (v_ids) then
      if jsonb_typeof(v_node) in ('object')
         or (jsonb_typeof(v_node) = 'array'
             and exists (select 1 from jsonb_array_elements(v_node) e where jsonb_typeof(e.value) in ('object', 'array'))) then
        v_out := v_out || jsonb_build_object('path', v_path, 'id', v_id, 'shape', jsonb_typeof(v_node));
      else
        v_out := v_out || jsonb_build_object('path', v_path, 'id', v_id, 'value', v_node);
      end if;
    else
      v_out := v_out || jsonb_build_object('path', v_path, 'id', null, 'problem', 'unknown_field');
    end if;
  end loop;
  return v_out;
end $function$
