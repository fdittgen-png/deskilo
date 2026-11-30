-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.field_definitions_import(p_workspace_id uuid, p_definitions jsonb, p_mode text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  e jsonb;
  o jsonb;
  v_id uuid;
  v_locale text;
  v_conflicts jsonb;
begin
  if p_definitions is null then return; end if;

  v_conflicts := public.field_definition_conflicts(p_workspace_id, p_definitions);
  if jsonb_array_length(v_conflicts) > 0 then
    raise exception 'the answers already given do not fit: %', v_conflicts;
  end if;

  for e in select jsonb_array_elements(p_definitions) loop
    insert into public.workspace_field_definitions
      (workspace_id, key, type, required, personal_data, visibility, contexts,
       group_key, sort_order, validation, active)
    values (p_workspace_id, e->>'key', e->>'type',
            coalesce((e->>'required')::boolean, false),
            coalesce((e->>'personal_data')::boolean, true),
            coalesce(e->>'visibility', 'self'),
            coalesce((select array_agg(value) from jsonb_array_elements_text(e->'contexts')),
                     array['profile']::text[]),
            coalesce(e->>'group_key', 'general'),
            coalesce((e->>'sort_order')::int, 0),
            coalesce(e->'validation', '{}'::jsonb),
            coalesce((e->>'active')::boolean, true))
    on conflict (workspace_id, key) do update
      set type = excluded.type, required = excluded.required,
          personal_data = excluded.personal_data, visibility = excluded.visibility,
          contexts = excluded.contexts, group_key = excluded.group_key,
          sort_order = excluded.sort_order, validation = excluded.validation,
          active = excluded.active
    returning id into v_id;

    delete from public.workspace_field_labels where definition_id = v_id;
    for v_locale in select jsonb_object_keys(coalesce(e->'labels', '{}'::jsonb)) loop
      insert into public.workspace_field_labels
        (workspace_id, definition_id, locale, label, help_text)
      values (p_workspace_id, v_id, v_locale,
              e->'labels'->v_locale->>'label',
              coalesce(e->'labels'->v_locale->>'help_text', ''));
    end loop;

    for o in select jsonb_array_elements(coalesce(e->'options', '[]'::jsonb)) loop
      insert into public.workspace_field_options
        (workspace_id, definition_id, key, sort_order, active)
      values (p_workspace_id, v_id, o->>'key',
              coalesce((o->>'sort_order')::int, 0),
              coalesce((o->>'active')::boolean, true))
      on conflict (definition_id, key) do update
        set sort_order = excluded.sort_order, active = excluded.active;
      delete from public.workspace_field_option_labels ol
       using public.workspace_field_options po
       where po.id = ol.option_id and po.definition_id = v_id and po.key = o->>'key';
      for v_locale in select jsonb_object_keys(coalesce(o->'labels', '{}'::jsonb)) loop
        insert into public.workspace_field_option_labels
          (workspace_id, option_id, locale, label)
        select p_workspace_id, po.id, v_locale, o->'labels'->>v_locale
          from public.workspace_field_options po
         where po.definition_id = v_id and po.key = o->>'key';
      end loop;
    end loop;
  end loop;

  if p_mode = 'mirror' then
    update public.workspace_field_definitions d set active = false
     where d.workspace_id = p_workspace_id
       and not exists (select 1 from jsonb_array_elements(p_definitions) e
                        where e.value->>'key' = d.key);
  end if;
end $function$
