-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (one more argument with a default, two more choices of one setting and its new default. An app of the last release goes on
--  calling the function without the argument, and shows a type it does not know as the first one it knows)
--
-- One yes sets up the business: its kind, its further kinds, the type of shop and the features go in one request.
--   * apply_business_kind_v1 takes the type of shop and stores it in the same write. It does not ask for
--     configurableSettings: the type is part of the answer to "What kind of business is it?", not a setting somebody
--     edits. A type the registry does not offer refuses the whole request.
--   * Two more types: wholesale and other. A new shop starts as "other", so nobody is called a grocery by default.
--   * A shop that is there today and never stored a type was shown as a grocery: that is stored for it, so it reads the same
--     words after this file.

-- the shops of today, before the default moves
do $$
declare w record;
begin
  for w in
    select ws.id from public.workspaces ws
     where (public.setting_value(ws.id, 'business.kind') #>> '{}' = 'shop'
            or 'shop' = any (string_to_array(coalesce(public.setting_value(ws.id, 'business.more_kinds') #>> '{}', ''), ',')))
       and not exists (select 1 from public.setting_values s
                        where s.workspace_id = ws.id and s.key = 'business.shop_type' and s.valid_to is null)
  loop
    perform public.store_setting(w.id, 'business.shop_type', '"grocery"'::jsonb, 'the type shown before a shop starts as "other"', null);
  end loop;
end $$;

-- BEGIN GENERATED REVISION (dart run tool/build_settings_seed.dart)
update public.setting_definitions
   set choices = '["grocery","bakery","butcher","florist","corner_shop","wholesale","other"]'::jsonb, default_value = '"other"'::jsonb
 where key = 'business.shop_type'
   and (choices is distinct from '["grocery","bakery","butcher","florist","corner_shop","wholesale","other"]'::jsonb or default_value is distinct from '"other"'::jsonb);
-- END GENERATED REVISION

drop function if exists public.apply_business_kind_v1(uuid, uuid, text, text, integer, text, jsonb, jsonb);
-- restates 1170: 30 of 131 lines change
CREATE OR REPLACE FUNCTION public.apply_business_kind_v1(p_workspace uuid, p_request_id uuid, p_kind text, p_more_kinds text, p_reviewed_version integer, p_reviewed_digest text, p_flags jsonb DEFAULT '{}'::jsonb, p_expected jsonb DEFAULT NULL::jsonb, p_shop_type text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
  v_left_off text[] := '{}';
  v_type_before text;
  v_type_stored boolean := false;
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
  -- a type of shop the registry does not offer refuses the whole request, before anything is written
  if p_shop_type is not null and not exists (select 1 from public.setting_definitions d
      where d.key = 'business.shop_type' and d.choices ? p_shop_type) then
    perform public.refuse('DKX11', jsonb_build_object('problem', 'shop_type', 'shop_type', p_shop_type), 'unknown type of shop');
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
  -- a till the country has no rules for is part of the proposal and stays off
  if not public.country_has_till((select w.country_code from public.workspaces w where w.id = p_workspace)) then
    select coalesce(array_agg(e.key order by e.key), '{}'::text[]) into v_left_off
      from jsonb_each(coalesce(p_flags, '{}'::jsonb)) e
     where e.key in ('counterReceipts', 'counterTillSessions') and e.value = 'true'::jsonb;
    p_flags := p_flags - v_left_off;
  end if;
  v_before := public.setting_value(p_workspace, 'business.kind') #>> '{}';
  select coalesce(feature_flags, '{}'::jsonb) into v_flags_before from public.workspaces where id = p_workspace;
  -- #3713 -- the kind and the features together: a refused feature write rolls the kind back with it
  begin
    v_kind := public.set_business_kind(p_workspace, p_kind, p_more_kinds);
    -- the type of shop belongs to the kind: it is stored with it, whether or not the business edits its settings itself
    if p_shop_type is not null then
      v_type_before := public.setting_value(p_workspace, 'business.shop_type') #>> '{}';
      v_type_stored := public.store_setting(p_workspace, 'business.shop_type', to_jsonb(p_shop_type), '', auth.uid());
      if v_type_stored then
        insert into public.database_authority_audit (installation_id, action, actor, detail)
        values (public.installation_id(), 'setting_set', 'member:' || auth.uid(),
                jsonb_build_object('key', 'business.shop_type', 'workspace_id', p_workspace, 'value', to_jsonb(p_shop_type)));
      end if;
    end if;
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
  v_kind_outcome := case when v_kind ->> 'status' = 'saved' or v_type_stored then 'applied' else 'no_change' end;
  v_after := p_kind;
  insert into public.configuration_choice_events
    (workspace_id, request_id, stage, outcome, actor_user_id, source, changed, target_fingerprint)
  values (p_workspace, p_request_id, 'kind', v_kind_outcome, auth.uid(), v_source,
    case when v_kind_outcome = 'applied'
         then jsonb_build_object('business.kind', jsonb_build_object('before', to_jsonb(v_before), 'after', to_jsonb(v_after)),
                                 'business.more_kinds', jsonb_build_object('after', to_jsonb(v_kind ->> 'more_kinds')))
              || case when v_type_stored
                      then jsonb_build_object('business.shop_type', jsonb_build_object('before', to_jsonb(v_type_before), 'after', to_jsonb(p_shop_type)))
                      else '{}'::jsonb end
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
    'kind_stage', v_kind_outcome, 'flags_stage', v_flags_outcome, 'left_off', to_jsonb(v_left_off));
end;
$function$;
revoke execute on function public.apply_business_kind_v1(uuid, uuid, text, text, integer, text, jsonb, jsonb, text) from public, anon;
grant execute on function public.apply_business_kind_v1(uuid, uuid, text, text, integer, text, jsonb, jsonb, text) to authenticated;

select public.set_deskilo_schema_version(1334);
