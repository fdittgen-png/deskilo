-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.template_customizations(p_workspace_id uuid, p_template workspace_templates, p_groups jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_last jsonb;
  v_set jsonb := '{}'::jsonb;
  v_group jsonb;
  v_item jsonb;
  v_items jsonb;
  v_out jsonb := '[]'::jsonb;
  v_any boolean;
  v_key text;
begin
  select a.change_set into v_last
    from public.workspace_template_applications a
   where a.workspace_id = p_workspace_id
     and (a.template_id = p_template.id or a.template_key = p_template.key)
     and a.change_set is not null
   order by a.applied_at desc
   limit 1;
  if v_last is null then
    return p_groups;
  end if;

  -- What the last application set: entity + key → after.
  for v_group in select value from jsonb_array_elements(v_last) loop
    for v_item in select value from jsonb_array_elements(coalesce(v_group->'items', '[]'::jsonb)) loop
      v_set := v_set || jsonb_build_object(
        (v_item->>'entity') || '|' || coalesce(v_item->>'key', ''), v_item->'after');
    end loop;
  end loop;

  for v_group in select value from jsonb_array_elements(p_groups) loop
    v_items := '[]'::jsonb;
    v_any := false;
    for v_item in select value from jsonb_array_elements(coalesce(v_group->'items', '[]'::jsonb)) loop
      v_key := (v_item->>'entity') || '|' || coalesce(v_item->>'key', '');
      if v_set ? v_key and (v_item->'before') is distinct from (v_set->v_key) then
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
