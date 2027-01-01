-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.preview_workspace_template(p_workspace_id uuid, p_template_id uuid, p_groups text[] DEFAULT NULL::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tpl public.workspace_templates;
  v_compat jsonb;
  v_head jsonb;
  v_snapshot jsonb;
  v_set jsonb;
begin
  if auth.uid() is null
     or not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'only someone who configures this workspace applies a template';
  end if;
  if not public.workspace_template_readable(p_template_id) then
    raise exception 'unknown template';
  end if;
  select * into v_tpl from public.workspace_template_read(p_template_id, p_workspace_id);
  v_compat := public.template_compatibility(v_tpl, p_groups);
  v_head := jsonb_build_object(
    'compatibility', v_compat->>'status',
    'reason', v_compat->'reason',
    'schema_version', v_tpl.schema_version,
    'template_version', v_tpl.template_version,
    'entities', v_compat->'selected');
  if v_compat->>'status' = 'not_supported' then
    return v_head || jsonb_build_object('groups', '[]'::jsonb, 'refused', '[]'::jsonb);
  end if;
  v_snapshot := public.template_snapshot(v_tpl, p_workspace_id);
  v_set := public.configuration_change_set(p_workspace_id, v_snapshot, array(select jsonb_array_elements_text(v_compat->'selected')), 'merge');
  -- what the answer after it will name, each with the part it belongs to
  return v_head || jsonb_build_object('refused', (select coalesce(jsonb_agg(r.value || jsonb_build_object('group', e.value->'group') order by r.ordinality), '[]'::jsonb)
      from jsonb_array_elements(case when v_compat->'selected' ? 'closure_days' then v_snapshot->'refused' else '[]'::jsonb end || (v_set->'refused') || (v_set->'lost')) with ordinality r
      left join jsonb_array_elements(public.deployable_entities()) e on e.value->>'key' = r.value->>'entity'),
    'groups', public.template_customizations(p_workspace_id, v_tpl, public.configuration_group_states(
    v_set)));
end $function$
