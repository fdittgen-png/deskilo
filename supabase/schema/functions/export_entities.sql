-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.export_entities(p_workspace_id uuid, p_entities text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_full jsonb;
  v_ws jsonb := '{}'::jsonb;
  v_t jsonb := '{}'::jsonb;
  v_e jsonb;
  v_k text;
begin
  v_full := public.export_workspace_configuration(p_workspace_id);
  for v_e in select value from jsonb_array_elements(public.deployable_entities()) loop
    if (v_e->>'key') = any (p_entities) then
      for v_k in select jsonb_array_elements_text(v_e->'workspace_keys') loop
        if v_full->'workspace' ? v_k then v_ws := v_ws || jsonb_build_object(v_k, v_full->'workspace'->v_k); end if;
      end loop;
      for v_k in select jsonb_array_elements_text(v_e->'tables') loop
        if v_full->'tables' ? v_k then v_t := v_t || jsonb_build_object(v_k, v_full->'tables'->v_k); end if;
      end loop;
    end if;
  end loop;
  -- #1004 — the plan is a tree of its own, not a table of the transfer.
  if 'floor_plan' = any (p_entities) then
    v_t := v_t || jsonb_build_object('floor_plan', public.export_floor_plan(p_workspace_id));
  end if;
  return jsonb_build_object('entities', to_jsonb(p_entities), 'workspace', v_ws, 'tables', v_t);
end;
$function$
