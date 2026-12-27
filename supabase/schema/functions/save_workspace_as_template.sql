-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_workspace_as_template(p_workspace_id uuid, p_key text, p_name text, p_description text DEFAULT ''::text, p_visibility text DEFAULT 'private'::text, p_tags text[] DEFAULT '{}'::text[], p_groups text[] DEFAULT NULL::text[])
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_plan jsonb := '[]'::jsonb;
  v_config jsonb;
  v_publishable text[];
  v_id uuid;
begin
  if auth.uid() is null or not public.is_owner_of(p_workspace_id) then
    raise exception 'only an owner publishes a template from a workspace';
  end if;
  perform public.require_feature(p_workspace_id, 'workspaceLibrary');
  if p_visibility not in ('private', 'shared', 'public') then
    raise exception 'a workspace cannot publish a % template', p_visibility;
  end if;
  if p_key !~ '^[a-z][a-z0-9_]{0,39}$' then
    raise exception 'a template key is lower-case letters, digits and underscores';
  end if;
  if coalesce(trim(p_name), '') = '' then
    raise exception 'a template needs a name';
  end if;

  select array_agg(r.k) into v_publishable
    from jsonb_each(public.template_publication_rules()) r(k, v)
   where (r.v->>'allowed')::boolean
     and (not coalesce((r.v->>'opt_in')::boolean, false)
          or 'invitation_texts' = any (coalesce(p_groups, '{}')))
     and (p_groups is null or exists (
           select 1 from jsonb_array_elements(public.deployable_entities()) e
            where e.value->>'key' = r.k and (e.value->>'group') = any (p_groups)));
  if v_publishable is null then
    raise exception 'the chosen groups carry nothing that may be published';
  end if;

  if 'floor_plan' = any (v_publishable) then
    v_plan := public.strip_template_plan(public.export_floor_plan(p_workspace_id));
  end if;
  v_config := public.strip_template_configuration(
    public.export_entities(p_workspace_id, v_publishable), v_publishable);
  if jsonb_array_length(v_plan) = 0 then
    v_config := jsonb_set(v_config, '{entities}',
      coalesce((select jsonb_agg(e) from jsonb_array_elements_text(v_config->'entities') e
                 where e <> 'floor_plan'), '[]'::jsonb));
  end if;
  perform public.configuration_text_check(p_workspace_id, v_config || jsonb_build_object('floor_plan', v_plan) || jsonb_build_object('template',
    jsonb_build_object('name', p_name, 'description', coalesce(p_description, ''), 'tags', array_to_string(coalesce(p_tags, '{}'), ' '))));
  if 'invitations' = any (v_publishable) then
    perform public.template_wording_check(p_workspace_id, v_config);
  end if;
  if jsonb_array_length(v_config->'entities') = 0 then
    raise exception 'the chosen groups carry nothing that may be published';
  end if;

  insert into public.workspace_templates
    (key, name, description, visibility, owner_workspace_id, floor_plan,
     configuration, entities, tags)
  values
    (p_key, left(trim(p_name), 80), left(coalesce(p_description, ''), 400),
     p_visibility, p_workspace_id, v_plan,
     v_config - 'entities',
     array(select jsonb_array_elements_text(v_config->'entities')),
     coalesce(p_tags, '{}'))
  on conflict (owner_workspace_id, key) where owner_workspace_id is not null
  do update set name             = excluded.name,
                description      = excluded.description,
                visibility       = excluded.visibility,
                floor_plan       = excluded.floor_plan,
                configuration    = excluded.configuration,
                entities         = excluded.entities,
                tags             = excluded.tags,
                template_version = public.workspace_templates.template_version + 1
  returning id into v_id;
  return v_id;
end $function$
