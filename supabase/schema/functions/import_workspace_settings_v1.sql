-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.import_workspace_settings_v1(p_workspace_id uuid, p_request_id uuid, p_country text, p_currency text, p_timezone text, p_payment_instructions jsonb, p_flags jsonb, p_answers jsonb DEFAULT NULL::jsonb, p_levels jsonb DEFAULT NULL::jsonb, p_expected_version integer DEFAULT NULL::integer, p_answer_sources jsonb DEFAULT NULL::jsonb, p_level_sources jsonb DEFAULT NULL::jsonb, p_undecided text[] DEFAULT NULL::text[], p_catalogue_version integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
  if p_flags is not null and p_flags <> '{}'::jsonb and not public.has_permission(p_workspace_id, 'manageConfiguration') then
    perform public.refuse('DKN01', '{"field": "feature_flags"}'::jsonb, 'only an owner changes the features');
  end if;
  update public.workspaces
     set country_code = upper(p_country),
         currency_code = upper(p_currency),
         timezone = p_timezone
   where id = p_workspace_id;
  if p_flags is not null and p_flags <> '{}'::jsonb then
    perform public.feature_flags_write(p_workspace_id, p_flags, null, '{"source": "file"}'::jsonb, p_request_id);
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
$function$
