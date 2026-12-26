-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.apply_setup_levels_v1(p_workspace_id uuid, p_flags jsonb, p_expected jsonb, p_answers jsonb, p_levels jsonb, p_expected_version integer, p_request_id uuid, p_answer_sources jsonb DEFAULT NULL::jsonb, p_level_sources jsonb DEFAULT NULL::jsonb, p_undecided text[] DEFAULT NULL::text[], p_catalogue_version integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_saved jsonb;
  v_moved text[];
begin
  perform public.command_actor(p_workspace_id, 'manageConfiguration', null,
    'not allowed to change this setting', 'not allowed to change this setting');
  if p_request_id is null then
    perform public.refuse('DKX11', '{"problem": "request"}'::jsonb, 'applying levels names its request');
  end if;
  begin
    if p_flags is not null and p_flags <> '{}'::jsonb then
      perform public.feature_flags_write(p_workspace_id, p_flags, p_expected, '{"source": "setup"}'::jsonb, p_request_id);
    end if;
    v_saved := public.setup_journey_write(p_workspace_id, p_answers, p_levels, p_expected_version, p_request_id,
                                          coalesce(p_answer_sources, '{}'::jsonb), coalesce(p_level_sources, '{}'::jsonb),
                                          coalesce(p_undecided, '{}'), p_catalogue_version);
  exception
    when sqlstate 'DK409' then
      -- the features moved since they were read: named under the writer's own lock
      select coalesce(array_agg(e.key order by e.key), '{}'::text[]) into v_moved
        from jsonb_each(coalesce(p_expected, '{}'::jsonb)) e,
             (select coalesce(feature_flags, '{}'::jsonb) as flags
                from public.workspaces where id = p_workspace_id for update) w
       where public.feature_raw(w.flags, e.key) is distinct from (e.value)::boolean;
      return jsonb_build_object('status', 'refused', 'refusal', 'flags_moved', 'moved', to_jsonb(v_moved));
    when sqlstate '40001' then
      -- another configurer saved the journey meanwhile: their answers stand, and these features are not written
      return jsonb_build_object('status', 'refused', 'refusal', 'journey_moved', 'moved', '[]'::jsonb);
  end;
  return jsonb_build_object('status', 'applied', 'version', v_saved -> 'version', 'updated_at', v_saved -> 'updated_at');
end;
$function$
