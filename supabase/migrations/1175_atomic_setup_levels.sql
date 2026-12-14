-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new function; the guarded writers it calls, set_feature_flags (0765) and setup_journey_write (1137), are not
-- changed)
--
-- #3713 (slice 2) -- the levels the owner applies are written whole or not at all.
--
-- Until now the levels screen wrote the features, then saved the journey: when another configurer had saved the
-- journey meanwhile, the features stayed applied while the answers were refused, a documented half-result.
-- apply_setup_levels_v1 writes both in one subtransaction under manageConfiguration: the features against the
-- read-set they were planned on, then the answers and levels against the journey version the screen read. When the
-- features moved (DK409) or the journey moved (40001), nothing is written and the answer says which, the moved
-- features named as data, read under the writer's own lock. A request repeated with the same identifier is answered
-- by the guarded writers' own replay rules. An app that does not know this function keeps its two calls.
create or replace function public.apply_setup_levels_v1(
  p_workspace_id uuid,
  p_flags jsonb,
  p_expected jsonb,
  p_answers jsonb,
  p_levels jsonb,
  p_expected_version int,
  p_request_id uuid,
  p_answer_sources jsonb default null,
  p_level_sources jsonb default null,
  p_undecided text[] default null,
  p_catalogue_version int default null
) returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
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
      perform public.set_feature_flags(p_workspace_id, p_flags, p_expected);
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
$fn$;
revoke execute on function public.apply_setup_levels_v1(uuid, jsonb, jsonb, jsonb, jsonb, int, uuid, jsonb, jsonb, text[], int)
  from public, anon;
grant execute on function public.apply_setup_levels_v1(uuid, jsonb, jsonb, jsonb, jsonb, int, uuid, jsonb, jsonb, text[], int)
  to authenticated;

select public.set_deskilo_schema_version(1175);
