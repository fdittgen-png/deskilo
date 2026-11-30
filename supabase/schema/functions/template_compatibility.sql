-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.template_compatibility(p_template workspace_templates, p_groups text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_unknown text[];
  v_selected text[];
begin
  if not p_template.schema_version = any (public.template_supported_schema_versions()) then
    return jsonb_build_object('status', 'not_supported', 'code', 'schema',
      'reason', format('template schema %s is newer than this server', p_template.schema_version),
      'selected', '[]'::jsonb);
  end if;
  select coalesce(array_agg(k), '{}') into v_unknown
    from unnest(p_template.entities) k
   where not exists (select 1 from jsonb_array_elements(public.deployable_entities()) e
                      where e.value->>'key' = k);
  if cardinality(v_unknown) > 0 and p_groups is null then
    return jsonb_build_object('status', 'not_supported', 'code', 'entity',
      'reason', format('this server has no entity %s', array_to_string(v_unknown, ', ')),
      'selected', '[]'::jsonb);
  end if;
  select coalesce(array_agg(e.value->>'key' order by e.ord), '{}') into v_selected
    from jsonb_array_elements(public.deployable_entities()) with ordinality e(value, ord)
   where (e.value->>'key') = any (p_template.entities)
     and (p_groups is null or (e.value->>'group') = any (p_groups));
  if cardinality(v_selected) = 0 then
    return jsonb_build_object('status', 'not_supported', 'code', 'empty',
      'reason', 'the template carries nothing in the chosen groups', 'selected', '[]'::jsonb);
  end if;
  return jsonb_build_object(
    'status', case when cardinality(v_unknown) > 0 then 'partial' else 'supported' end,
    'code', null,
    'reason', case when cardinality(v_unknown) > 0
                   then format('left out: this server has no entity %s', array_to_string(v_unknown, ', ')) end,
    'selected', to_jsonb(v_selected));
end $function$
