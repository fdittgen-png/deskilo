-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_workspace_field_options(p_definition_id uuid, p_options jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  d public.workspace_field_definitions;
  v_option jsonb;
  v_key text;
  v_locale text;
  v_id uuid;
  v_keys text[] := '{}';
begin
  select * into d from public.workspace_field_definitions
   where id = p_definition_id;
  if not found then raise exception 'no such question'; end if;
  if auth.uid() is null or not public.is_owner_of(d.workspace_id) then
    raise exception 'only an owner defines the questions of a workspace';
  end if;
  if d.type not in ('single_choice', 'multi_choice') then
    raise exception '% is not a question with choices', d.key;
  end if;

  for v_option in select jsonb_array_elements(coalesce(p_options, '[]'::jsonb)) loop
    v_key := v_option->>'key';
    if v_key is null or v_key !~ '^[a-z0-9][a-z0-9_]{0,40}$' then
      raise exception 'a choice key is lower-case letters, digits and underscores';
    end if;
    v_keys := v_keys || v_key;
  end loop;

  -- An option somebody has already chosen may not simply vanish.
  if exists (
    select 1 from public.workspace_field_options o
      join public.workspace_field_value_options vo on vo.option_id = o.id
     where o.definition_id = d.id and not (o.key = any(v_keys))) then
    raise exception 'a choice that has been made cannot be removed; '
      'deactivate it instead';
  end if;

  -- a single choice is stored as the text of its key: a choice an answer holds is retired, never removed or renamed
  if exists (select 1 from public.workspace_field_options o
              join public.workspace_field_values fv on fv.definition_id = d.id and fv.text_value = o.key
             where o.definition_id = d.id and not (o.key = any(v_keys))) then
    raise exception 'a choice that has been made cannot be removed or renamed, retire it instead' using errcode = 'DKW01', detail = jsonb_build_object('reason', 'choice_in_use')::text;
  end if;
  delete from public.workspace_field_options o
   where o.definition_id = d.id and not (o.key = any(v_keys));

  for v_option in select jsonb_array_elements(coalesce(p_options, '[]'::jsonb)) loop
    insert into public.workspace_field_options
      (workspace_id, definition_id, key, sort_order, active)
    values (d.workspace_id, d.id, v_option->>'key',
            coalesce((v_option->>'sort_order')::int, 0),
            coalesce((v_option->>'active')::boolean, true))
    on conflict (definition_id, key) do update
      set sort_order = excluded.sort_order, active = excluded.active
    returning id into v_id;

    delete from public.workspace_field_option_labels where option_id = v_id;
    for v_locale in
      select jsonb_object_keys(coalesce(v_option->'labels', '{}'::jsonb)) loop
      if v_locale not in ('en', 'fr', 'de', 'es', 'it') then
        raise exception 'unsupported locale %', v_locale;
      end if;
      insert into public.workspace_field_option_labels
        (workspace_id, option_id, locale, label)
      values (d.workspace_id, v_id, v_locale,
              v_option->'labels'->>v_locale);
    end loop;
  end loop;
end $function$
