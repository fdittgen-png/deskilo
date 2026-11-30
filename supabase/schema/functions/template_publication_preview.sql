-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.template_publication_preview(p_workspace_id uuid, p_groups text[] DEFAULT NULL::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rules jsonb := public.template_publication_rules();
  v_entity jsonb;
  v_rule jsonb;
  v_published jsonb := '[]'::jsonb;
  v_never jsonb := '[]'::jsonb;
  v_names jsonb := '[]'::jsonb;
begin
  if auth.uid() is null or not public.is_owner_of(p_workspace_id) then
    raise exception 'only an owner publishes a template from a workspace';
  end if;
  for v_entity in select value from jsonb_array_elements(public.deployable_entities()) loop
    v_rule := v_rules -> (v_entity->>'key');
    if v_rule is null or not coalesce((v_rule->>'allowed')::boolean, false) then
      v_never := v_never || jsonb_build_object(
        'entity', v_entity->>'key', 'group', v_entity->>'group',
        'reason', coalesce(v_rule->>'reason', 'not classified for publication'));
    elsif p_groups is null or (v_entity->>'group') = any (p_groups) then
      v_published := v_published || jsonb_build_object(
        'entity', v_entity->>'key', 'group', v_entity->>'group',
        'stripped', coalesce(v_rule->'strip_keys', '[]'::jsonb));
    end if;
  end loop;

  if exists (select 1 from jsonb_array_elements(v_published) p where p.value->>'entity' = 'floor_plan') then
    select coalesce(jsonb_agg(n order by n), '[]'::jsonb) into v_names
      from (select distinct regexp_replace(r.key, '^.*[:/]', '') as n
              from public.floor_plan_rows(public.export_floor_plan(p_workspace_id)) r
             where r.key !~ '^I:' and r.key !~ 'xy:[^/]*$') names
     where n <> '';
  end if;

  return jsonb_build_object('published', v_published,
                            'never_published', v_never,
                            'plan_names', v_names);
end $function$
