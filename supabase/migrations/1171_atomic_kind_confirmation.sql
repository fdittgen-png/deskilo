-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: breaks the wording of a confirmation refused for moved features from apps below 1171; floor unchanged
-- (restates apply_business_kind_v1 (0835) whole; the guarded writers it calls,
-- set_business_kind (0710) and set_feature_flags (0765), are not changed, and no
-- table changes)
--
-- #3713 (slice 1) -- a kind's confirmation is written whole or not at all.
--
-- Until now the confirmation saved the kind, then wrote the confirmed features
-- against the read-set they were planned on; when that read-set had moved, the
-- features were refused while the kind stayed saved: a documented half-result
-- (a saved kind is not an applied recipe). The kind and the features are now one
-- subtransaction: when the features are refused (DK409), the kind is rolled back
-- with them, both stages are recorded as refused (`flags_moved`), and the answer
-- names the features that moved as data (`moved`), read under the row lock the
-- writer itself takes. A profile that is no longer the one reviewed is refused
-- before anything, as before. The same request answers what it recorded and
-- writes nothing again, as before. The signature is unchanged: an app that reads
-- `kind_stage` still reads a refused confirmation as not saved (an app before 1171
-- says the profile changed and asks for a new review, which writes nothing either).
-- The actor goes through command_actor (0948) and the refusals carry mapped codes:
-- not allowed DKN01 (was 42501), a missing request or an unknown kind DKX11 (was 22023).
-- restates 0835: 40 of 102 lines change
create or replace function public.apply_business_kind_v1(
  p_workspace uuid, p_request_id uuid, p_kind text, p_more_kinds text,
  p_reviewed_version integer, p_reviewed_digest text,
  p_flags jsonb default '{}'::jsonb, p_expected jsonb default null)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_row public.business_kinds;
  v_source jsonb;
  v_kind jsonb;
  v_flags_before jsonb;
  v_flags_after jsonb;
  v_kind_outcome text;
  v_flags_outcome text := 'none';
  v_changed jsonb := '{}'::jsonb;
  v_key text;
  v_before text;
  v_after text;
  v_prior jsonb;
  v_moved text[];
begin
  perform public.command_actor(p_workspace, 'manageConfiguration', null,
    'not allowed to change this setting', 'not allowed to change this setting');
  if p_request_id is null or p_kind is null then
    perform public.refuse('DKX11', '{"problem": "request"}'::jsonb, 'a kind confirmation names its request and its kind');
  end if;
  -- the same request answers what it recorded and writes nothing again
  select jsonb_object_agg(e.stage, e.outcome) into v_prior
    from public.configuration_choice_events e
   where e.workspace_id = p_workspace and e.request_id = p_request_id;
  if v_prior is not null then
    return jsonb_build_object('request_id', p_request_id, 'replayed', true,
      'kind_stage', v_prior ->> 'kind', 'flags_stage', coalesce(v_prior ->> 'flags', 'none'));
  end if;
  select * into v_row from public.business_kinds k where k.code = p_kind and k.active;
  if v_row.code is null then
    perform public.refuse('DKX11', jsonb_build_object('problem', 'kind', 'kind', p_kind), 'unknown business kind');
  end if;
  v_source := jsonb_build_object('source', 'business_kind', 'kind', v_row.code,
    'profile_version', v_row.profile_version, 'profile_digest', v_row.profile_digest);
  -- a profile that is no longer the one the owner reviewed: nothing is written
  if v_row.profile_version is distinct from p_reviewed_version
     or v_row.profile_digest is distinct from p_reviewed_digest then
    insert into public.configuration_choice_events
      (workspace_id, request_id, stage, outcome, actor_user_id, source, refusal)
    values (p_workspace, p_request_id, 'kind', 'refused', auth.uid(), v_source, 'profile_changed');
    return jsonb_build_object('request_id', p_request_id, 'replayed', false,
      'kind_stage', 'refused', 'flags_stage', 'none', 'refusal', 'profile_changed');
  end if;
  v_before := public.setting_value(p_workspace, 'business.kind') #>> '{}';
  select coalesce(feature_flags, '{}'::jsonb) into v_flags_before from public.workspaces where id = p_workspace;
  -- #3713 -- the kind and the features together: a refused feature write rolls the kind back with it
  begin
    v_kind := public.set_business_kind(p_workspace, p_kind, p_more_kinds);
    if p_flags is not null and p_flags <> '{}'::jsonb then
      perform public.set_feature_flags(p_workspace, p_flags, p_expected);
    end if;
  exception when sqlstate 'DK409' then
    -- read again under the writer's own lock: the features that moved since they were read
    select coalesce(array_agg(e.key order by e.key), '{}'::text[]) into v_moved
      from jsonb_each(coalesce(p_expected, '{}'::jsonb)) e,
           (select coalesce(feature_flags, '{}'::jsonb) as flags
              from public.workspaces where id = p_workspace for update) w
     where public.feature_raw(w.flags, e.key) is distinct from (e.value)::boolean;
    insert into public.configuration_choice_events
      (workspace_id, request_id, stage, outcome, actor_user_id, source, refusal)
    values (p_workspace, p_request_id, 'kind', 'refused', auth.uid(), v_source, 'flags_moved'),
           (p_workspace, p_request_id, 'flags', 'refused', auth.uid(), v_source, 'DK409');
    return jsonb_build_object('request_id', p_request_id, 'replayed', false,
      'kind_stage', 'refused', 'flags_stage', 'refused', 'refusal', 'flags_moved',
      'moved', to_jsonb(v_moved));
  end;
  -- both written: each stage recorded with what it changed
  v_kind_outcome := case when v_kind ->> 'status' = 'saved' then 'applied' else 'no_change' end;
  v_after := p_kind;
  insert into public.configuration_choice_events
    (workspace_id, request_id, stage, outcome, actor_user_id, source, changed, target_fingerprint)
  values (p_workspace, p_request_id, 'kind', v_kind_outcome, auth.uid(), v_source,
    case when v_kind_outcome = 'applied'
         then jsonb_build_object('business.kind', jsonb_build_object('before', to_jsonb(v_before), 'after', to_jsonb(v_after)),
                                 'business.more_kinds', jsonb_build_object('after', to_jsonb(v_kind ->> 'more_kinds')))
         else '{}'::jsonb end,
    md5(v_kind::text));
  if p_flags is not null and p_flags <> '{}'::jsonb then
    select coalesce(feature_flags, '{}'::jsonb) into v_flags_after from public.workspaces where id = p_workspace;
    for v_key in select jsonb_object_keys(p_flags) loop
      if public.feature_raw(v_flags_before, v_key) is distinct from public.feature_raw(v_flags_after, v_key)
         or (v_flags_before -> v_key) is distinct from (v_flags_after -> v_key) then
        v_changed := v_changed || jsonb_build_object(v_key, jsonb_build_object(
          'before', v_flags_before -> v_key, 'before_present', v_flags_before ? v_key,
          'after', v_flags_after -> v_key, 'after_present', v_flags_after ? v_key));
      end if;
    end loop;
    v_flags_outcome := case when v_changed = '{}'::jsonb then 'no_change' else 'applied' end;
    insert into public.configuration_choice_events
      (workspace_id, request_id, stage, outcome, actor_user_id, source, changed, target_fingerprint)
    values (p_workspace, p_request_id, 'flags', v_flags_outcome, auth.uid(), v_source, v_changed,
            md5(v_flags_after::text));
  end if;
  return jsonb_build_object('request_id', p_request_id, 'replayed', false,
    'kind_stage', v_kind_outcome, 'flags_stage', v_flags_outcome);
end;
$fn$;
revoke execute on function public.apply_business_kind_v1(uuid, uuid, text, text, integer, text, jsonb, jsonb) from public, anon;
grant execute on function public.apply_business_kind_v1(uuid, uuid, text, text, integer, text, jsonb, jsonb) to authenticated;

select public.set_deskilo_schema_version(1171);
