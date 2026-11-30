-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_workspace_field(p_workspace_id uuid, p_key text, p_type text, p_labels jsonb, p_required boolean DEFAULT NULL::boolean, p_personal_data boolean DEFAULT NULL::boolean, p_visibility text DEFAULT NULL::text, p_contexts text[] DEFAULT NULL::text[], p_group_key text DEFAULT NULL::text, p_sort_order integer DEFAULT NULL::integer, p_validation jsonb DEFAULT NULL::jsonb, p_active boolean DEFAULT NULL::boolean)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
  v_default_locale text;
  v_locale text;
  v_context text;
  v_rule text;
  v_existing text;
begin
  if auth.uid() is null or not public.is_owner_of(p_workspace_id) then
    raise exception 'only an owner defines the questions of a workspace';
  end if;
  if not public.feature_effective(p_workspace_id, 'customFields') then
    raise exception 'custom fields are off in this workspace';
  end if;
  if p_key !~ '^[a-z][a-z0-9_]{1,40}$' then
    raise exception 'a field key is lower-case letters, digits and underscores';
  end if;
  if p_type not in ('text', 'long_text', 'integer', 'decimal', 'date',
                    'boolean', 'single_choice', 'multi_choice') then
    raise exception 'unknown field type %', p_type;
  end if;
  if p_visibility not in ('self', 'managers', 'members') then
    raise exception 'unknown visibility %', p_visibility;
  end if;

  -- A key is a promise: values already point at it, so the answer type
  -- may not change underneath them (#1288 — a type change with values is
  -- a conflict, never a silent reinterpretation).
  select d.type into v_existing from public.workspace_field_definitions d
   where d.workspace_id = p_workspace_id and d.key = p_key;
  if v_existing is not null and v_existing <> p_type
     and exists (select 1 from public.workspace_field_values v
                   join public.workspace_field_definitions d on d.id = v.definition_id
                  where d.workspace_id = p_workspace_id and d.key = p_key) then
    raise exception 'the type of % cannot change while it has answers', p_key;
  end if;

  foreach v_context in array coalesce(p_contexts, '{}'::text[]) loop
    if not (v_context = any(public.field_contexts())) then
      raise exception 'unknown context %', v_context;
    end if;
  end loop;
  if p_contexts is not null and coalesce(array_length(p_contexts, 1), 0) = 0 then
    raise exception 'a question with no context is asked nowhere';
  end if;

  for v_rule in select jsonb_object_keys(coalesce(p_validation, '{}'::jsonb)) loop
    if not (v_rule = any(public.field_validation_keys())) then
      raise exception 'unknown validation rule %', v_rule;
    end if;
  end loop;
  if p_validation ? 'named'
     and not (p_validation->>'named' = any(public.field_named_validators())) then
    raise exception 'unknown validator %', p_validation->>'named';
  end if;

  select w.default_locale into v_default_locale
    from public.workspaces w where w.id = p_workspace_id;
  -- A workspace that never chose one stores the empty string, not null.
  v_default_locale := coalesce(nullif(btrim(v_default_locale), ''), 'en');
  if not (coalesce(p_labels, '{}'::jsonb) ? v_default_locale) then
    raise exception 'the workspace reads % and the question has no label in it',
      v_default_locale;
  end if;
  for v_locale in select jsonb_object_keys(p_labels) loop
    if v_locale not in ('en', 'fr', 'de', 'es', 'it') then
      raise exception 'unsupported locale %', v_locale;
    end if;
    if jsonb_typeof(p_labels->v_locale) <> 'string'
       or btrim(p_labels->>v_locale) = '' then
      raise exception 'the label for % is empty', v_locale;
    end if;
  end loop;

  insert into public.workspace_field_definitions
    (workspace_id, key, type, required, personal_data, visibility, contexts, group_key, sort_order, validation, active)
  values (p_workspace_id, p_key, p_type, coalesce(p_required, false), coalesce(p_personal_data, true),
          coalesce(p_visibility, 'self'), coalesce(p_contexts, array['profile']::text[]), coalesce(p_group_key, 'general'),
          coalesce(p_sort_order, 0), coalesce(p_validation, '{}'::jsonb), coalesce(p_active, true))
  on conflict (workspace_id, key) do update
    set type = excluded.type,
        required = coalesce(p_required, public.workspace_field_definitions.required),
        personal_data = coalesce(p_personal_data, public.workspace_field_definitions.personal_data),
        visibility = coalesce(p_visibility, public.workspace_field_definitions.visibility),
        contexts = coalesce(p_contexts, public.workspace_field_definitions.contexts),
        group_key = coalesce(p_group_key, public.workspace_field_definitions.group_key),
        sort_order = coalesce(p_sort_order, public.workspace_field_definitions.sort_order),
        validation = coalesce(p_validation, public.workspace_field_definitions.validation),
        active = coalesce(p_active, public.workspace_field_definitions.active)
  returning id into v_id;

    -- the labels are upserted by locale: the help text of a label the save names is kept; a locale it does not name goes
  delete from public.workspace_field_labels where definition_id = v_id and not (locale in (select jsonb_object_keys(p_labels)));
  insert into public.workspace_field_labels (workspace_id, definition_id, locale, label)
  select p_workspace_id, v_id, k, p_labels->>k from jsonb_object_keys(p_labels) k
  on conflict (definition_id, locale) do update set label = excluded.label;

  return v_id;
end $function$
