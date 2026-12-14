-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new function; the writers it calls, set_feature_flags (0765) and setup_journey_write (1137), are not changed)
--
-- #3713 (slice 3) -- the settings a workspace file brings are written whole or not at all.
--
-- Until now the import of a workspace file wrote its settings one after the other -- the country, currency and time
-- zone, the payment instructions, the features, then the setup journey of its profile -- and said "partly applied"
-- when one of them failed after another had been written. import_workspace_settings_v1 writes them in one
-- transaction under workspaceSettings (the payment instructions under the owner or manageIntegrations, as on the direct
-- path, and only while money is on): a part that is refused (a currency that is not a code, a journey saved
-- meanwhile, a right the person does not hold) leaves every other part as it was. The same request again writes the
-- same values once more: every write here sets a value, and the journey answers its first write for the same request.
-- The floor plan and the brand colour keep their own steps (#916, #1289); an app that does not know this function
-- keeps its calls.
create or replace function public.import_workspace_settings_v1(
  p_workspace_id uuid,
  p_request_id uuid,
  p_country text,
  p_currency text,
  p_timezone text,
  p_payment_instructions jsonb,
  p_flags jsonb,
  p_answers jsonb default null,
  p_levels jsonb default null,
  p_expected_version int default null,
  p_answer_sources jsonb default null,
  p_level_sources jsonb default null,
  p_undecided text[] default null,
  p_catalogue_version int default null
) returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_saved jsonb;
begin
  perform public.command_actor(p_workspace_id, 'workspaceSettings', null,
    'not allowed to change this setting', 'not allowed to change this setting');
  if p_request_id is null then
    perform public.refuse('DKX11', '{"problem": "request"}'::jsonb, 'an import names its request');
  end if;
  -- the column rule a client's own update meets (0361, workspaces_delegated_columns) does not hold a definer's
  -- update: applied here. The locale needs workspaceSettings (command_actor above); the payment instructions need the
  -- owner or manageIntegrations, as on the direct path.
  if p_payment_instructions is not null
     and p_payment_instructions is distinct from
         (select payment_instructions from public.workspaces where id = p_workspace_id)
     and not public.is_owner_of(p_workspace_id)
     and not coalesce(public.has_permission(p_workspace_id, 'manageIntegrations'), false) then
    perform public.refuse('DKN01', '{"field": "payment_instructions"}'::jsonb,
      'only the owner or someone who manages integrations changes the payment instructions');
  end if;
  update public.workspaces
     set country_code = upper(p_country),
         currency_code = upper(p_currency),
         timezone = p_timezone
   where id = p_workspace_id;
  if p_flags is not null and p_flags <> '{}'::jsonb then
    perform public.set_feature_flags(p_workspace_id, p_flags, null);
  end if;
  -- the money gate of the direct path (0640, workspaces_money_feature_guard) holds a client's update only: applied
  -- here, after the features, so a file that switches money on brings its payment instructions in the same change
  if p_payment_instructions is not null
     and p_payment_instructions is distinct from
         (select payment_instructions from public.workspaces where id = p_workspace_id) then
    if not public.feature_effective(p_workspace_id, 'moneyTab') then
      raise exception 'money is switched off in this space' using errcode = '55000';
    end if;
    update public.workspaces set payment_instructions = p_payment_instructions where id = p_workspace_id;
  end if;
  if p_answers is not null then
    v_saved := public.setup_journey_write(p_workspace_id, p_answers, coalesce(p_levels, '{}'::jsonb),
                                          p_expected_version, p_request_id,
                                          coalesce(p_answer_sources, '{}'::jsonb), coalesce(p_level_sources, '{}'::jsonb),
                                          coalesce(p_undecided, '{}'), p_catalogue_version);
  end if;
  return jsonb_build_object('status', 'applied', 'journey_version', v_saved -> 'version');
end;
$fn$;
revoke execute on function public.import_workspace_settings_v1(uuid, uuid, text, text, text, jsonb, jsonb, jsonb, jsonb, int, jsonb, jsonb, text[], int)
  from public, anon;
grant execute on function public.import_workspace_settings_v1(uuid, uuid, text, text, text, jsonb, jsonb, jsonb, jsonb, int, jsonb, jsonb, text[], int)
  to authenticated;

select public.set_deskilo_schema_version(1181);
