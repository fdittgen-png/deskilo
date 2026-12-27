-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_setup_items(p_workspace_id uuid, p_rows jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_in jsonb; v_local jsonb := public.configuration_setup_export(p_workspace_id)->0; j public.workspace_setup_journeys; v_own boolean;
  v_reads boolean := public.has_permission(p_workspace_id, 'manageConfiguration');
begin
  if jsonb_typeof(p_rows) is distinct from 'array' or jsonb_array_length(p_rows) = 0 then return '[]'::jsonb; end if;
  v_in := jsonb_build_object('answers', coalesce(p_rows->0->'answers', '{}'::jsonb), 'levels', coalesce(p_rows->0->'levels', '{}'::jsonb));
  if jsonb_array_length(p_rows) > 1 or jsonb_typeof(v_in->'answers') <> 'object' or jsonb_typeof(v_in->'levels') <> 'object'
     or coalesce(p_rows->0->>'catalogue_version', '1') !~ '^[1-9][0-9]{0,5}$' then
    perform public.refuse('DKG11', '{"field": "workspace_setup_journeys"}'::jsonb, 'the answers of a setup are one row of answers and levels');
  end if;
  if exists (select 1 from jsonb_each(v_in->'answers') a where jsonb_typeof(a.value) <> 'boolean' or a.key !~ '^[a-z][a-z_]{0,62}$')
     or exists (select 1 from jsonb_each(v_in->'levels') l where jsonb_typeof(l.value) <> 'string' or l.key !~ '^[a-z][a-z_]{0,62}$' or (l.value #>> '{}') !~ '^[a-z][a-z_]{0,62}$') then
    perform public.refuse('DKG11', '{"field": "workspace_setup_journeys"}'::jsonb, 'an answer of the setup is yes or no, and a level is its name');
  end if;
  -- without the right to read them, not even that the arriving answers are the ones of here is said
  if v_in = '{"answers": {}, "levels": {}}'::jsonb or v_reads and v_in = v_local - 'catalogue_version' then return '[]'::jsonb; end if;
  select * into j from public.workspace_setup_journeys where workspace_id = p_workspace_id;
  v_own := found and (j.answers <> '{}'::jsonb or j.levels <> '{}'::jsonb) and not exists (
    select 1 from public.configuration_row_origins o where o.workspace_id = p_workspace_id and o.row_table = 'workspace_setup_journeys' and o.row_id = j.id
       and o.applied = jsonb_build_object('answers', j.answers, 'levels', j.levels, 'answer_sources', j.answer_sources, 'level_sources', j.level_sources));
  return jsonb_build_array(jsonb_build_object('scope', 'row', 'op', case when v_local is null and not v_own then 'add' else 'change' end, 'key', 'setup_answers',
    'before', case when v_reads then v_local end, 'after', case when not v_own then p_rows->0 when v_reads then v_local end, 'attention', v_own)
    || case when v_own then '{"reason": "kept_here"}'::jsonb else '{}'::jsonb end);
end;
$function$
