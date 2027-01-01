-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.deploy_entities(p_from uuid, p_to uuid, p_entities text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_direction text; v_preview jsonb; v_snapshot jsonb; v_before jsonb; v_id uuid; v_pair uuid; v_name text;
  v_jobs jsonb := '[]'::jsonb; v_refused jsonb;
begin
  if p_entities is null or array_length(p_entities, 1) is null then
    perform public.refuse('DKG11', '{"field": "entities", "reason": "missing"}'::jsonb, 'nothing to deploy');
  end if;
  v_direction := public.deployment_direction(p_from, p_to);
  if not public.may_deploy(p_from, p_to) then
    perform public.refuse('DKN01', null, 'not allowed to deploy in this direction');
  end if;
  perform public.require_feature(p_to, 'deployments');
  perform set_config('deskilo.deploying', p_from::text || ':' || p_to::text, true);
  v_preview := public.preview_deployment(p_from, p_to, p_entities);
  v_before := public.deployment_state(p_to, p_entities);
  v_snapshot := public.deployment_state(p_from, p_entities);
  v_refused := public.import_workspace_configuration(p_to, v_snapshot - 'tables' || jsonb_build_object('plan_follows', 'floor_plan' = any (p_entities)) || jsonb_build_object('tables', (v_snapshot->'tables') - 'floor_plan'), 'mirror')->'refused';
  if 'floor_plan' = any (p_entities) then
    v_jobs := public.merge_floor_plan(p_to, v_snapshot->'tables'->'floor_plan')->'copy_jobs';
    v_refused := coalesce(v_refused, '[]'::jsonb) || public.configuration_lists_import(p_to, v_snapshot->'tables', 'mirror', true);
  end if;
  -- #1010 — the designs' images: one copy job per file under report/.
  if 'document_design' = any (p_entities) then
    v_jobs := v_jobs || coalesce((select jsonb_agg(jsonb_build_object('from', o.name, 'to', regexp_replace(o.name, '^[^/]+', p_to::text)))
      from storage.objects o where o.bucket_id = 'floor-plans' and o.name like p_from::text || '/report/%'), '[]'::jsonb);
  end if;
  select pair_id into v_pair from public.workspaces where id = p_from;
  select coalesce(display_name, '') into v_name from public.profiles where id = auth.uid();
  insert into public.deployments (workspace_id, pair_id, from_workspace_id, to_workspace_id, direction, entities, snapshot, before, summary, actor_user_id, actor_name)
  values (p_to, v_pair, p_from, p_to, v_direction, p_entities, v_snapshot #- '{tables,workspace_setup_journeys}', v_before #- '{tables,workspace_setup_journeys}', v_preview->'entities', auth.uid(), v_name)
  returning id into v_id;
  return jsonb_build_object('id', v_id, 'direction', v_direction, 'entities', v_preview->'entities', 'copy_jobs', v_jobs, 'refused', coalesce(v_refused, '[]'::jsonb));
end;
$function$
