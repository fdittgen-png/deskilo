-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.template_customizations(p_workspace_id uuid, p_template workspace_templates, p_groups jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_set jsonb;
  v_changed text[];
  v_group jsonb;
  v_item jsonb;
  v_items jsonb;
  v_out jsonb := '[]'::jsonb;
  v_any boolean;
  v_key text;
begin
  -- What the applications set: entity + key → after, the later one last. What stayed out was never set.
  select jsonb_object_agg((i.value->>'entity') || '|' || coalesce(i.value->>'key', ''), i.value->'after'
                          order by a.applied_at, a.template_version, a.id)
    into v_set
    from public.workspace_template_applications a
    cross join lateral jsonb_array_elements(a.change_set) g
    cross join lateral jsonb_array_elements(coalesce(g.value->'items', '[]'::jsonb)) i
   where a.workspace_id = p_workspace_id
     and (a.template_id = p_template.id or a.template_key = p_template.key)
     and jsonb_typeof(a.change_set) = 'array'
     and coalesce(i.value->>'reason', '') not in ('clash', 'unlinked', 'currency', 'changed_here')
     and not exists (select 1 from jsonb_path_query(a.result, 'lax $.refused[*] ? (@.code == "feature")') r where r->>'entity' = i.value->>'entity');
  if v_set is null then
    return p_groups;
  end if;
  v_changed := public.configuration_rows_changed_here(p_workspace_id, p_template.configuration->'tables');
  if jsonb_path_exists(p_groups, '$[*].items[*] ? (@.entity == "floor_plan" && @.op == "add")') then
    v_changed := v_changed || public.configuration_places_changed_here(p_workspace_id, public.strip_template_plan(p_template.floor_plan), v_set);
  end if;

  for v_group in select value from jsonb_array_elements(p_groups) loop
    v_items := '[]'::jsonb;
    v_any := false;
    for v_item in select value from jsonb_array_elements(coalesce(v_group->'items', '[]'::jsonb)) loop
      v_key := (v_item->>'entity') || '|' || coalesce(v_item->>'key', '');
      if v_key = any (v_changed) or v_item->>'reason' = 'changed_here'
         or v_set ? v_key and public.configuration_value_changed(v_set->v_key, v_item->'before') then
        v_item := v_item || jsonb_build_object('customized', true);
        v_any := true;
      end if;
      v_items := v_items || v_item;
    end loop;
    v_out := v_out || (v_group || jsonb_build_object('items', v_items, 'customized', v_any));
  end loop;
  return v_out;
end;
$function$
