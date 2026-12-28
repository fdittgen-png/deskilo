-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_setup_import(p_workspace_id uuid, p_rows jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_item jsonb := public.configuration_setup_items(p_workspace_id, p_rows)->0; j public.workspace_setup_journeys; v_code text;
begin
  if v_item is null then return '[]'::jsonb; end if;
  v_code := case when v_item->>'reason' = 'kept_here' then 'kept_here'
                 when not public.has_permission(p_workspace_id, 'manageConfiguration') then 'permission' end;
  if v_code is not null then
    return jsonb_build_array(jsonb_build_object('entity', 'setup_answers', 'code', v_code, 'name', 'setup_answers', 'reason', 'the answers of the setup stay as they are here'));
  end if;
  insert into public.workspace_setup_journeys as w (workspace_id, answers, levels, answer_sources, level_sources, undecided_answers, catalogue_version, updated_by)
  select p_workspace_id, a, l, (select coalesce(jsonb_object_agg(k, 'earlier'), '{}'::jsonb) from jsonb_object_keys(a) k),
         (select coalesce(jsonb_object_agg(k, 'earlier'), '{}'::jsonb) from jsonb_object_keys(l) k), '{}', (v_item->'after'->>'catalogue_version')::int, auth.uid()
    from (select coalesce(v_item->'after'->'answers', '{}'::jsonb) as a, coalesce(v_item->'after'->'levels', '{}'::jsonb) as l) x
  on conflict on constraint workspace_setup_journeys_key do update
    set answers = excluded.answers, levels = excluded.levels, answer_sources = excluded.answer_sources, level_sources = excluded.level_sources,
        undecided_answers = excluded.undecided_answers, catalogue_version = excluded.catalogue_version, version = w.version + 1,
        last_request_id = null, updated_by = excluded.updated_by, updated_at = now()
  returning * into j;
  insert into public.configuration_row_origins (workspace_id, row_table, row_key, row_id, brought, applied)
  values (p_workspace_id, 'workspace_setup_journeys', public.configuration_row_key('workspace_setup_journeys', p_workspace_id, p_workspace_id), j.id, true,
          jsonb_build_object('answers', j.answers, 'levels', j.levels, 'answer_sources', j.answer_sources, 'level_sources', j.level_sources))
  on conflict (workspace_id, row_table, row_key) do update set row_id = excluded.row_id, applied = excluded.applied;
  return '[]'::jsonb;
end;
$function$
