-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.preview_workspace_configuration(p_workspace_id uuid, p_configuration jsonb, p_mode text DEFAULT 'merge'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_fence jsonb; v_entities text[]; v_set jsonb; v_done jsonb; v_why text;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageConfiguration') then
    perform public.refuse('DKN01', null, 'only someone who configures this business previews a configuration');
  end if;
  if p_mode not in ('mirror', 'merge') then perform public.refuse('DKN02', '{"field": "import_mode"}'::jsonb, 'unknown import mode'); end if;
  v_fence := public.configuration_source_fence(p_workspace_id, p_configuration)->'configuration';
  select coalesce(array_agg(e.value->>'key' order by e.ordinality), '{}') into v_entities
    from jsonb_array_elements(public.deployable_entities()) with ordinality e
   where exists (select 1 from jsonb_array_elements_text(e.value->'tables') t where v_fence->'tables' ? t)
      or exists (select 1 from jsonb_array_elements_text(e.value->'workspace_keys') k where v_fence->'workspace' ? k);
  v_set := public.configuration_change_set(p_workspace_id, v_fence, v_entities, p_mode);
  begin
    v_done := public.import_workspace_configuration(p_workspace_id, p_configuration, p_mode);
    perform public.refuse('DKG11', '{"reason": "preview_taken_back"}'::jsonb, 'a preview changes nothing');
  exception when sqlstate 'DKG11' then
    -- a refusal of the import itself is the answer of the preview as well
    get stacked diagnostics v_why = pg_exception_detail;
    if v_why is distinct from '{"reason": "preview_taken_back"}'::jsonb::text then raise; end if;
  end;
  return jsonb_build_object('entities', v_set->'entities', 'refused', coalesce(v_done->'refused', '[]'::jsonb));
end;
$function$
