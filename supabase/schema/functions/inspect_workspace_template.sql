-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.inspect_workspace_template(p_template_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tpl public.workspace_templates;
  v_registry jsonb := public.template_field_registry();
  v_rules jsonb := public.template_publication_rules();
  v_compat jsonb;
  v_walk jsonb;
  v_fields jsonb := '[]'::jsonb;
  v_problems jsonb := '[]'::jsonb;
  v_required jsonb := '[]'::jsonb;
  v_exclusions jsonb := '[]'::jsonb;
  v_applicable text[];
  v_declared text[];
  v_publishable text[];
  v_present_ids text[] := '{}';
  v_present_rows text[] := '{}';
  v_item jsonb;
  v_spec jsonb;
  v_disp text;
  v_value jsonb;
  v_ok boolean;
  v_row_prefix text;
  v_column text;
  v_pattern text;
  v_labels text[];
  v_names text[];
  v_head jsonb;
  v_status text := 'ok';
  v_profile text;
  v_digest text;
  v_absent int := 0;
  v_present int := 0;
begin
  if auth.uid() is null then
    raise exception 'not authenticated';
  end if;
  if not public.workspace_template_readable(p_template_id) then
    raise exception 'unknown template';
  end if;
  select * into v_tpl from public.workspace_templates where id = p_template_id;
  v_declared := v_tpl.entities;
  select array_agg(k) into v_publishable from jsonb_each(v_rules) r(k, v) where (v->>'allowed')::boolean;
  v_compat := public.template_compatibility(v_tpl, null);

  v_head := jsonb_build_object(
    'template', jsonb_build_object(
      'id', v_tpl.id, 'key', v_tpl.key, 'name', v_tpl.name, 'description', v_tpl.description,
      'visibility', v_tpl.visibility, 'tags', to_jsonb(v_tpl.tags), 'entities', to_jsonb(v_tpl.entities),
      'schema_version', v_tpl.schema_version, 'template_version', v_tpl.template_version,
      'owner_workspace_id', v_tpl.owner_workspace_id),
    'supported_schema_versions', to_jsonb(public.template_supported_schema_versions()),
    'registry_revision', left(md5(v_registry::text), 12),
    'schema_revision', public.deskilo_schema_version(),
    'compatibility', v_compat->>'status',
    'compatibility_reason', v_compat->'reason',
    'outline', coalesce((
      select jsonb_agg(jsonb_build_object('group', s.grp, 'entities', s.keys) order by s.first_ord)
        from (select e.value->>'group' as grp, jsonb_agg(e.value->>'key' order by e.ord) as keys, min(e.ord) as first_ord
                from jsonb_array_elements(public.deployable_entities()) with ordinality e(value, ord)
               where (e.value->>'key') in (select jsonb_array_elements_text(v_compat->'selected'))
               group by e.value->>'group') s), '[]'::jsonb));

  if not v_tpl.schema_version = any (public.template_supported_schema_versions()) then
    return v_head || jsonb_build_object('status', 'unsupported_version', 'profile', 'unknown',
      'digest', null, 'fields', '[]'::jsonb, 'problems', jsonb_build_array(jsonb_build_object(
        'path', 'template.schema_version', 'problem', 'unsupported_version', 'value', v_tpl.schema_version)),
      'required_inputs', '[]'::jsonb, 'exclusions', '[]'::jsonb,
      'coverage', jsonb_build_object('registered', 0, 'present', 0, 'absent', 0, 'unknown', 0));
  end if;

  v_walk := public.template_walk_payload(v_tpl.configuration, v_tpl.floor_plan);
  select array_agg(l->>'label') into v_labels from jsonb_array_elements(coalesce(v_tpl.configuration->'tables'->'vat_rates', '[]'::jsonb)) l;
  select array_agg(a->>'name') into v_names from jsonb_array_elements(coalesce(v_tpl.configuration->'tables'->'accessories', '[]'::jsonb)) a;

  for v_item in select value from jsonb_array_elements(v_walk) loop
    if v_item ? 'problem' then
      v_problems := v_problems || (v_item - 'id');
      continue;
    end if;
    if v_item ? 'container' then
      v_present_ids := v_present_ids || (v_item->>'id');
      continue;
    end if;
    select value into v_spec from jsonb_array_elements(v_registry) r where r.value->>'id' = v_item->>'id';
    v_value := v_item->'value';
    v_disp := case v_spec->>'portability'
      when 'never' then 'excluded' when 'unsupported' then 'unsupported'
      when 'reference' then 'reference' else 'present' end;
    if v_disp = 'excluded' then
      -- What the stripper leaves behind is empty; a value that is not is a
      -- problem — and rejects, unless it sits in the plan, which
      -- `template_snapshot` strips again on every read (legacy templates).
      if v_value is null or v_value in ('null'::jsonb, '""'::jsonb, '[]'::jsonb, '{}'::jsonb, '0'::jsonb, 'false'::jsonb) then
        v_disp := 'stripped';
      else
        v_problems := v_problems || jsonb_build_object('path', v_item->>'path',
          'problem', case when (v_item->>'path') like 'floor_plan%' then 'legacy_excluded' else 'carries_excluded' end,
          'reason', v_spec->>'reason');
      end if;
      v_fields := v_fields || jsonb_build_object('path', v_item->>'path', 'id', v_item->>'id', 'disposition', v_disp, 'reason', v_spec->>'reason');
      continue;
    end if;
    if v_value is not null and jsonb_typeof(v_value) <> 'null' then
      v_ok := true;
      if jsonb_typeof(v_value) = 'array' then
        if (v_spec->>'type') <> 'list' then v_ok := false; end if;
        if v_spec ? 'values' and not (v_spec->'values' @> v_value) then v_ok := false; end if;
        if exists (select 1 from jsonb_array_elements(v_value) e where jsonb_typeof(e.value) = 'number'
                    and ((v_spec ? 'min' and (e.value::text)::numeric < (v_spec->>'min')::numeric)
                      or (v_spec ? 'max' and (e.value::text)::numeric > (v_spec->>'max')::numeric))) then v_ok := false; end if;
      else
        if v_spec ? 'values' and not (v_spec->'values' @> jsonb_build_array(v_value)) then v_ok := false; end if;
        if jsonb_typeof(v_value) = 'number' and v_spec ? 'min' and (v_value::text)::numeric < (v_spec->>'min')::numeric then v_ok := false; end if;
        if jsonb_typeof(v_value) = 'number' and v_spec ? 'max' and (v_value::text)::numeric > (v_spec->>'max')::numeric then v_ok := false; end if;
        if (v_spec->>'type') = 'boolean' and jsonb_typeof(v_value) <> 'boolean' then v_ok := false; end if;
        if (v_spec->>'type') in ('integer', 'minutes', 'cents', 'percent', 'decimal') and jsonb_typeof(v_value) <> 'number' then v_ok := false; end if;
        if (v_spec->>'type') = 'list' then v_ok := false; end if;
      end if;
      if not v_ok then
        v_problems := v_problems || jsonb_build_object('path', v_item->>'path', 'problem', 'out_of_range', 'value', v_value);
      end if;
    end if;
    if v_disp = 'reference' then
      v_ok := case
        when (v_spec->'bindings'->>0) = 'vat_rates.label' then v_value is null or v_value = 'null'::jsonb or (v_value #>> '{}') = any (coalesce(v_labels, '{}'))
        when (v_spec->'bindings'->>0) = 'accessories.name' then jsonb_typeof(v_value) <> 'array' or not exists (
          select 1 from jsonb_array_elements_text(v_value) n where not n = any (coalesce(v_names, '{}')))
        else true end;
      if not v_ok then
        v_required := v_required || jsonb_build_object('path', v_item->>'path', 'id', v_item->>'id',
          'binding', v_spec->'bindings'->>0, 'value', v_value, 'reason', 'not defined in this template');
      end if;
    end if;
    v_present_ids := v_present_ids || (v_item->>'id');
    if position('[' in v_item->>'path') > 0 then
      v_present_rows := v_present_rows || regexp_replace(v_item->>'path', '\.[^.\[\]]+$', '');
    end if;
    v_present := v_present + 1;
    v_fields := v_fields || (jsonb_build_object('path', v_item->>'path', 'id', v_item->>'id', 'disposition', v_disp)
      || case when v_item ? 'value' then jsonb_build_object('value', v_value) else jsonb_build_object('shape', v_item->>'shape') end);
  end loop;

  -- Every applicable record the payload does not carry, with what its
  -- absence means; row fields per row the payload does carry.
  v_applicable := array(select r->>'id' from jsonb_array_elements(v_registry) r
    where (r->>'entity') = any (v_declared || array['workspace', 'template'])
      and (r->>'portability') in ('literal', 'reference', 'local_binding')
      and position('{locale}' in r->>'id') = 0);
  for v_spec in select value from jsonb_array_elements(v_registry) r where (r.value->>'id') = any (v_applicable) loop
    if (v_spec->>'portability') = 'local_binding' then
      v_required := v_required || jsonb_build_object('path', v_spec->>'id', 'id', v_spec->>'id',
        'binding', 'target', 'reason', v_spec->>'reason');
      continue;
    end if;
    if position('[]' in v_spec->>'id') > 0 then
      v_column := regexp_replace(v_spec->>'id', '^.*\.', '');
      v_pattern := '^' || regexp_replace(regexp_replace(regexp_replace(v_spec->>'id', '\.[^.\[\]]+$', ''), '\.', '\\.', 'g'), '\[\]', '\\[[^\\]]*\\]', 'g') || '$';
      for v_row_prefix in select distinct p from unnest(v_present_rows) p where p ~ v_pattern loop
        if not exists (select 1 from jsonb_array_elements(v_fields) f where f.value->>'path' = v_row_prefix || '.' || v_column) then
          v_absent := v_absent + 1;
          v_fields := v_fields || jsonb_build_object('path', v_row_prefix || '.' || v_column,
            'id', v_spec->>'id', 'disposition', 'absent', 'absent', v_spec->>'absent');
        end if;
      end loop;
    elsif not (v_spec->>'id') = any (v_present_ids) then
      v_absent := v_absent + 1;
      v_fields := v_fields || jsonb_build_object('path', v_spec->>'id', 'id', v_spec->>'id',
        'disposition', 'absent', 'absent', v_spec->>'absent');
    end if;
  end loop;

  v_exclusions := coalesce((select jsonb_agg(jsonb_build_object('id', r->>'id', 'portability', r->>'portability', 'reason', r->>'reason') order by r->>'id')
    from jsonb_array_elements(v_registry) r
    where (r->>'portability') in ('never', 'unsupported')
      and (r->>'entity') = any (v_declared || array['workspace', 'template'])), '[]'::jsonb);

  if exists (select 1 from jsonb_array_elements(v_problems) p
              where p.value->>'problem' in ('unknown_field', 'duplicate_key', 'carries_excluded', 'too_deep')) then
    v_status := 'rejected';
  end if;
  v_profile := case
    when v_status = 'rejected' then 'rejected'
    when coalesce(v_tpl.configuration, '{}'::jsonb) = '{}'::jsonb and v_declared <@ array['floor_plan'] then 'legacy'
    when v_declared @> v_publishable then 'full'
    else 'partial' end;
  v_fields := coalesce((select jsonb_agg(f order by f->>'path') from jsonb_array_elements(v_fields) f), '[]'::jsonb);
  v_digest := md5(v_tpl.schema_version::text || '|' || array_to_string(v_declared, ',') || E'\n' ||
    coalesce((select string_agg((f->>'path') || '=' || coalesce((f->'value')::text, f->>'shape', ''), E'\n' order by f->>'path')
      from jsonb_array_elements(v_fields) f where f->>'disposition' in ('present', 'reference', 'unsupported')), ''));

  return v_head || jsonb_build_object(
    'status', v_status, 'profile', v_profile, 'digest', v_digest,
    'fields', v_fields,
    'problems', coalesce((select jsonb_agg(p order by p->>'path') from jsonb_array_elements(v_problems) p), '[]'::jsonb),
    'required_inputs', coalesce((select jsonb_agg(r order by r->>'path') from jsonb_array_elements(v_required) r), '[]'::jsonb),
    'exclusions', v_exclusions,
    'coverage', jsonb_build_object('registered', cardinality(v_applicable), 'present', v_present,
      'absent', v_absent, 'unknown', (select count(*) from jsonb_array_elements(v_problems) p where p.value->>'problem' = 'unknown_field'),
      'required_inputs', jsonb_array_length(v_required)));
end $function$
