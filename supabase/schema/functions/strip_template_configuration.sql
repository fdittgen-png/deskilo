-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.strip_template_configuration(p_export jsonb, p_entities text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_rules jsonb := public.template_publication_rules();
  v_ws jsonb := '{}'::jsonb;
  v_tables jsonb := '{}'::jsonb;
  v_kept text[] := '{}';
  v_entity jsonb;
  v_key text;
  v_rule jsonb;
begin
  for v_entity in select value from jsonb_array_elements(public.deployable_entities()) loop
    v_key := v_entity->>'key';
    if not v_key = any (coalesce(p_entities, '{}')) then continue; end if;
    v_rule := v_rules -> v_key;
    -- Unclassified is denied: a new entity is unpublishable until decided.
    if v_rule is null or not coalesce((v_rule->>'allowed')::boolean, false) then
      continue;
    end if;
    v_kept := v_kept || v_key;
    if v_key = 'floor_plan' then continue; end if;
    for v_key in select jsonb_array_elements_text(v_entity->'workspace_keys') loop
      if (p_export->'workspace') ? v_key
         and not coalesce(v_rule->'strip_keys', '[]'::jsonb) ? v_key then
        v_ws := v_ws || jsonb_build_object(v_key, p_export->'workspace'->v_key);
      end if;
    end loop;
    for v_key in select jsonb_array_elements_text(v_entity->'tables') loop
      if (p_export->'tables') ? v_key then
        v_tables := v_tables || jsonb_build_object(v_key, p_export->'tables'->v_key);
      end if;
    end loop;
  end loop;
  return jsonb_build_object('entities', to_jsonb(v_kept),
                            'workspace', v_ws, 'tables', v_tables);
end;
$function$
