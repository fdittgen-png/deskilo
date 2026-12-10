-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (the additions added to the assistant's setup levels; a call without them plans as before; the planner's refusals
-- carry DKS02, which the assistant receives as invalid_arguments, exactly as before)
--
-- #3704 (configuration C3, part 2) -- the assistant switches the additions beside the levels. Each addition is an
-- optional true/false argument of the preview and the apply of setup levels, named by its id (door_tablet,
-- payment_reminders, carnets, guest_passes, report_design, stock): it is switched whole after the levels, so a level's
-- earlier meaning stays and an addition can still be left out of it ("measured without the tablet"). One whose process
-- stays below the level it needs is a gap, never applied. The list of setup levels says each addition's state.

-- On, off, or partial (some of its features on, kept as it is until the owner or an assistant switches it).
create or replace function public.setup_current_additions(p_flags jsonb, p_country text)
returns jsonb
language sql
stable
set search_path to 'public'
as $fn$
  select coalesce(jsonb_agg(jsonb_build_object('addition', a->>'addition', 'state',
    case when s.total = 0 or s.on_count = 0 then 'off' when s.on_count = s.total then 'on' else 'partial' end)
    order by ai), '[]'::jsonb)
    from jsonb_array_elements(public.setup_level_catalogue()->'additions') with ordinality q(a, ai)
    cross join lateral (
      select count(*) as total, count(*) filter (where public.feature_raw(p_flags, f)) as on_count
        from jsonb_array_elements_text(a->'features') f
       where public.feature_available_in(p_country, f)) s;
$fn$;
revoke execute on function public.setup_current_additions(jsonb, text) from public, anon, authenticated;

-- restates 0555 (pg_get_functiondef on dev)
create or replace function public.setup_level_arguments()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $fn$
  select array['workspace_id', 'request_id', 'preset']
         || array(select p->>'process' from jsonb_array_elements(public.setup_level_catalogue()->'processes') p)
         -- #3704 each addition by its id, true or false
         || array(select a->>'addition' from jsonb_array_elements(public.setup_level_catalogue()->'additions') a);
$fn$;

-- restates 0761: 37 of 134 lines change (pg_get_functiondef on dev)
create or replace function public.setup_levels_plan(p_workspace_id uuid, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $fn$
declare
  v_cat jsonb := public.setup_level_catalogue();
  v_flags jsonb;
  v_country text;
  v_current jsonb;
  v_chosen jsonb;
  v_preset jsonb;
  v_changes jsonb := '[]'::jsonb;
  v_gaps jsonb := '[]'::jsonb;
  v_on text[] := '{}';
  v_off text[] := '{}';
  v_switch_on text[];
  v_switch_off text[];
  v_process text;
  v_changed boolean;
  v_rank int;
  -- #3704 the additions named in the arguments: switched whole, after the levels
  v_states jsonb;
  v_want boolean;
  v_add_on text[] := '{}';
  v_add_off text[] := '{}';
  a jsonb;
  p jsonb;
  l jsonb;
  i int;
begin
  perform public.mcp_setup_arguments(p_args, public.setup_level_arguments());
  select coalesce(feature_flags, '{}'::jsonb), country_code into v_flags, v_country
    from public.workspaces where id = p_workspace_id;
  if not found then
    perform public.refuse('DKS02', '{"reason": "workspace_unknown"}'::jsonb, 'unknown workspace');
  end if;
  select coalesce(jsonb_object_agg(e->>'process', e->>'level'), '{}'::jsonb) into v_current
    from jsonb_array_elements(public.setup_current_levels(v_flags, v_country)) e;
  v_chosen := v_current;
  if p_args ? 'preset' then
    select pr->'levels' into v_preset from jsonb_array_elements(v_cat->'presets') pr
     where pr->>'preset' = p_args->>'preset';
    if v_preset is null then
      perform public.refuse('DKS02', jsonb_build_object('reason', 'preset_unknown', 'preset', p_args->>'preset'),
        'unknown preset');
    end if;
    select v_chosen || coalesce(jsonb_object_agg(e->>'process', e->>'level'), '{}'::jsonb) into v_chosen
      from jsonb_array_elements(v_preset) e;
  end if;
  for p in select x from jsonb_array_elements(v_cat->'processes') x loop
    v_process := p->>'process';
    if p_args ? v_process then
      if public.setup_level_rank(v_process, p_args->>v_process) < 0 then
        perform public.refuse('DKS02', jsonb_build_object('reason', 'level_unknown', 'process', v_process,
          'level', p_args->>v_process), 'unknown level');
      end if;
      v_chosen := v_chosen || jsonb_build_object(v_process, p_args->>v_process);
    end if;
  end loop;
  for p in select x from jsonb_array_elements(v_cat->'processes') x loop
    v_process := p->>'process';
    v_rank := public.setup_level_rank(v_process, v_chosen->>v_process);
    v_changed := v_chosen->>v_process is distinct from v_current->>v_process;
    if v_changed then
      v_changes := v_changes || jsonb_build_array(jsonb_build_object(
        'process', v_process, 'from', v_current->>v_process, 'to', v_chosen->>v_process));
    end if;
    for l, i in select y.l, (y.o - 1)::int from jsonb_array_elements(p->'levels') with ordinality y(l, o) loop
      -- a level carries the needs of the levels below it: their features are on too
      if i <= v_rank then
        v_gaps := v_gaps || coalesce((
          select jsonb_agg(jsonb_build_object('process', v_process, 'level', l->>'level', 'needs', n))
            from jsonb_array_elements(l->'needs') n
           where public.setup_level_rank(n->>'process', v_chosen->>(n->>'process'))
                 < public.setup_level_rank(n->>'process', n->>'level')), '[]'::jsonb);
      end if;
      if v_changed then
        if i <= v_rank then
          v_on := v_on || array(select jsonb_array_elements_text(l->'features'));
        else
          v_off := v_off || array(select jsonb_array_elements_text(l->'features'));
        end if;
      end if;
    end loop;
  end loop;
  -- #3704 -- an addition named true or false is switched whole, whatever the levels carried; one already so is no
  -- change; one whose process stays below the level it needs is a gap, never applied; a value that is not a boolean
  -- is a gap too.
  select coalesce(jsonb_object_agg(e->>'addition', e->>'state'), '{}'::jsonb) into v_states
    from jsonb_array_elements(public.setup_current_additions(v_flags, v_country)) e;
  for a in select x from jsonb_array_elements(coalesce(v_cat->'additions', '[]'::jsonb)) x loop
    continue when not p_args ? (a->>'addition');
    if jsonb_typeof(p_args->(a->>'addition')) is distinct from 'boolean' then
      v_gaps := v_gaps || jsonb_build_array(jsonb_build_object('addition', a->>'addition', 'needs', 'true or false'));
      continue;
    end if;
    v_want := (p_args->>(a->>'addition'))::boolean;
    if v_want and public.setup_level_rank(a->>'process', v_chosen->>(a->>'process'))
                  < public.setup_level_rank(a->>'process', a->>'needs') then
      v_gaps := v_gaps || jsonb_build_array(jsonb_build_object('addition', a->>'addition',
        'needs', jsonb_build_object('process', a->>'process', 'level', a->>'needs')));
      continue;
    end if;
    if v_want then
      v_add_on := v_add_on || array(select jsonb_array_elements_text(a->'features'));
    else
      v_add_off := v_add_off || array(select jsonb_array_elements_text(a->'features'));
    end if;
  end loop;
  v_on := array(select f from unnest(v_on) f where not f = any (v_add_off)) || v_add_on;
  v_off := array(select f from unnest(v_off) f where not f = any (v_add_on)) || v_add_off;
  v_switch_on := array(select f from unnest(v_on) with ordinality u(f, o)
                        where not public.feature_raw(v_flags, f) and public.feature_available_in(v_country, f)
                        group by f order by min(o));
  v_switch_off := array(select f from unnest(v_off) with ordinality u(f, o)
                         where public.feature_raw(v_flags, f) and public.feature_available_in(v_country, f)
                         group by f order by min(o));
  return jsonb_build_object(
    'current', public.setup_current_levels(v_flags, v_country),
    'changes', v_changes,
    'switch_on', to_jsonb(v_switch_on),
    'switch_off', to_jsonb(v_switch_off),
    'gaps', v_gaps,
    'ready_to_apply', jsonb_array_length(v_gaps) = 0 and cardinality(v_switch_on) + cardinality(v_switch_off) > 0,
    -- off wins over on, as in the app's delta
    'flags', coalesce((select jsonb_object_agg(f, true) from unnest(v_switch_on) f), '{}'::jsonb)
             || coalesce((select jsonb_object_agg(f, false) from unnest(v_switch_off) f), '{}'::jsonb),
    'expected', coalesce((select jsonb_object_agg(f, public.feature_raw(v_flags, f))
                            from unnest(v_switch_on || v_switch_off) f), '{}'::jsonb),
    'revision', md5(v_flags::text));
end;
$fn$;

-- restates 0761 (pg_get_functiondef on dev)
create or replace function public.mcp_op_list_setup_levels(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $fn$
declare
  v_refusal jsonb := public.mcp_setup_refusal(c.workspace_id, p_args, array['workspace_id']);
begin
  if v_refusal is not null then return v_refusal; end if;
  return public.mcp_outcome('completed', public.setup_level_catalogue() || jsonb_build_object(
    'current', public.setup_current_levels(
      (select coalesce(feature_flags, '{}'::jsonb) from public.workspaces where id = c.workspace_id),
      (select country_code from public.workspaces where id = c.workspace_id)),
    -- #3704 each addition on, off or partial (some of its features on: kept until switched)
    'current_additions', public.setup_current_additions(
      (select coalesce(feature_flags, '{}'::jsonb) from public.workspaces where id = c.workspace_id),
      (select country_code from public.workspaces where id = c.workspace_id))));
end;
$fn$;

-- restates 1113: the assistant's catalogue with the additions' arguments (dart run tool/build_mcp_contract.dart)
create or replace function public.mcp_operation_catalogue()
returns jsonb
language sql
immutable
set search_path = public
as $catalogue$
  select $json${"version":1,"operations":{"list_workspaces":{"rpc":null,"dispatch":false,"authority":"self","permission":null,"features":[],"scope":"discovery","mutation":"read","confirmation":"none","output":["confirmation_id","expires_at","operations","reason","unchanged","workspace_id"],"optional":["name"]},"get_capabilities":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["afternoon","booking_periods","confirmation_id","currency","eligible_until","expires_at","from","full_day","granularity","half_boundary","morning","open_weekdays","opening_hours","operation","operations","reason","refused","target_ceiling","time_zone","to","unchanged","work_end","work_start"],"optional":[]},"get_availability":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["confirmation_id","desk_id","ends_at","expires_at","free","items","kind","label","level_id","next_cursor","not_checked","observed_at","office_id","reason","seat_id","starts_at","unchanged","window"],"optional":["name"]},"list_my_reservations":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","desk_id","ends_at","expires_at","items","label","level_id","next_cursor","office_id","reason","reservation_id","seat_id","starts_at","status","unchanged","unreadable"],"optional":[]},"get_place":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["amenities","average","bookable_as_whole","confirmation_id","count","desk_id","expires_at","favorite","image_available","image_requested","kind","label","level_id","mine","office_id","rating","reason","render","reservation_id","seat_id","seats","unchanged"],"optional":["name"]},"list_my_favorites":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"read","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","items","kind","label","mine","rating","reason","resource_id","unchanged"],"optional":[]},"get_my_statement":{"rpc":"member_statement","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","moneyTab"],"scope":"own","mutation":"read","confirmation":"none","output":["accessory_supplement_by_rate","accessory_supplement_cents","active","amount_cents","balance_cents","confirmation_id","credits_cents","currency","default_fee_cents","default_overage_fee_cents","desk_supplement_cents","discount_percent","expires_at","extra_half_days","fee_cents","granted_half_days","included_half_days","level_supplement_cents","negotiated","office_supplement_cents","open_days","overage_cents","overage_fee_cents","overage_policy","overage_rate_cents","period","reason","remaining_half_days","subscription_pct","unchanged","used_half_days","valid_from","vat_percent"],"optional":[]},"get_member_statement":{"rpc":"member_statement","dispatch":true,"authority":"permission","permission":"viewFinances","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"read","confirmation":"none","output":["accessory_supplement_by_rate","accessory_supplement_cents","active","amount_cents","balance_cents","confirmation_id","credits_cents","currency","default_fee_cents","default_overage_fee_cents","desk_supplement_cents","discount_percent","expires_at","extra_half_days","fee_cents","granted_half_days","included_half_days","level_supplement_cents","member_id","negotiated","office_supplement_cents","open_days","overage_cents","overage_fee_cents","overage_policy","overage_rate_cents","period","reason","remaining_half_days","subscription_pct","unchanged","used_half_days","valid_from","vat_percent"],"optional":[]},"list_my_invoices":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","invoicing"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","currency","expires_at","invoice_id","issued_at","items","kind","next_cursor","number","period","reason","total_cents","unchanged","voided"],"optional":[]},"create_reservation":{"rpc":"create_reservation_once","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"update_reservation":{"rpc":"update_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"check_in":{"rpc":"check_in_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"check_out":{"rpc":"check_out_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"cancel_reservation":{"rpc":"cancel_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"set_favorite":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"write","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","mine","reason","unchanged"],"optional":[]},"rate_place":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"write","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","mine","reason","unchanged"],"optional":[]},"request_reservation_deletion":{"rpc":"request_reservation_deletion","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"request","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","event_id","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"request_invoice_issue":{"rpc":"request_invoice_issue","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_invoice_void":{"rpc":"request_invoice_void","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_refund":{"rpc":"request_refund","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_member_status_change":{"rpc":"request_member_status_change","dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","event_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"request_subscription_change":{"rpc":"request_subscription_change","dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","event_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"list_member_term_changes":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["applied_on","change_id","confirmation_id","effective_on","expires_at","group_id","items","kind","member_id","reason","state","to_pct","to_status","unchanged"],"optional":[]},"schedule_member_share_change":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["change_id","confirmation_id","effective_on","event_id","expires_at","member_id","member_status","reason","replayed","state","subscription_pct","unchanged"],"optional":[]},"schedule_member_pause":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["bookings_in_free_months","change_id","confirmation_id","due","event_id","expires_at","first_free","member_id","member_status","reason","replayed","state","subscription_pct","unchanged"],"optional":[]},"cancel_member_term_change":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"write","confirmation":"native","output":["cancelled","change_id","confirmation_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"list_pending_validations":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","event_id","expires_at","items","mine","next_cursor","reason","requested_at","type","unchanged"],"optional":[]},"get_validation":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["can_respond","confirmation_id","decisions","event_id","expires_at","reason","requested_at","status","type","unchanged"],"optional":[]},"respond_to_validation":{"rpc":"respond_to_event","dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"decision","confirmation":"native","output":["confirmation_id","decision_recorded","effect_applied","event_id","event_status","expires_at","reason","unchanged"],"optional":[]},"get_setup_status":{"rpc":"workspace_setup_status","dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["actor","applies","assistant","blocked_by","confirmation_id","estimate_minutes","expires_at","group","level","levels","manual","milestone","milestones","next_milestone","next_step","process","reached","ready","reason","required","route","state","step","steps","unchanged"],"optional":[]},"list_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["confirmation_id","current","expires_at","features","level","levels","needs","preset","presets","process","processes","reason","unchanged"],"optional":[]},"explain_setup_step":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["actor","assistant","blocked_by","confirmation_id","depends_on","estimate_minutes","expires_at","feature","group","manual","milestone","reason","required","route","state","step","steps","takes_credentials","unchanged","unlocks"],"optional":[]},"preview_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["changes","confirmation_id","expires_at","from","gaps","level","needs","process","ready_to_apply","reason","switch_off","switch_on","to","unchanged"],"optional":[]},"apply_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","from","level","levels","process","reason","switch_off","switch_on","to","unchanged"],"optional":[]},"mark_setup_step":{"rpc":"acknowledge_setup_step","dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","expires_at","marked","reason","state","step","unchanged"],"optional":[]},"set_workspace_basics":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"set_member_permissions_preset":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageRoles","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"create_invitations":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","expires_at","invitation_id","reason","status","unchanged"],"optional":[]},"set_opening_hours":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"add_closure_days":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","day","days","expires_at","reason","unchanged"],"optional":[]},"set_number_sequence":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageBilling","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","journal","preview","reason","to","unchanged"],"optional":[]},"create_membership_plan":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageBilling","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","created","expires_at","percent","reason","unchanged"],"optional":[]},"set_payment_instructions":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageIntegrations","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changed","confirmation_id","expires_at","reason","unchanged"],"optional":[]},"list_sessions":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"read","confirmation":"none","output":["capacity","confirmation_id","ends_at","expires_at","items","reason","service","session_id","starts_at","taken","unchanged","waiting"],"optional":[]},"book_session":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","expires_at","reason","replayed","state","unchanged","waiting_position"],"optional":[]},"cancel_session_booking":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","confirmation_id","expires_at","late","reason","replayed","state","unchanged"],"optional":[]},"list_my_session_bookings":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"read","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","ends_at","expires_at","items","reason","service","session_id","starts_at","state","unchanged","waiting_position"],"optional":[]},"list_my_session_holdings":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionPasses"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","expires_at","holding_id","items","kind","product","reason","sessions_left","state","unchanged","valid_from","valid_until"],"optional":[]}}}$json$::jsonb
$catalogue$;

-- #3704 -- the planner's refusals carry DKS02 (an assistant's setup choice that is no choice); the dispatcher reads
-- it exactly as it read 22023: invalid_arguments on a call, on a confirmation, and a changed target on its acknowledgement.
-- restates 1104 (pg_get_functiondef on dev)
create or replace function public.mcp_outcome_of(p_sqlstate text, p_message text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $fn$
  select case
    when p_sqlstate = '22023' and p_message ilike '%not in this workspace%'
      then public.mcp_outcome('not_found', null, 'not_found')
    -- #3704 DKS02: an assistant's setup choice that is no choice
    when p_sqlstate in ('22023', '22P02', '22007', '22008', 'DKS02')
      then public.mcp_outcome('validation_error', null, 'invalid_arguments')
    -- #4647
    when p_sqlstate in ('DKP03', 'DKP04', 'DKP05', 'DKP06', 'DKP07', 'DKP08')
      then public.mcp_outcome('validation_error', null, case p_sqlstate
        when 'DKP03' then 'iban_shape' when 'DKP04' then 'iban_check_digits' when 'DKP05' then 'bic_shape'
        when 'DKP06' then 'qr_iban_range' when 'DKP07' then 'bank_code_shape' else 'paypal_space' end)
    else public.mcp_outcome('conflict',
           jsonb_build_object('reason', case when p_sqlstate = 'P0001' or p_sqlstate like 'DKK%'
      or p_sqlstate in ('DKI01', 'DKI03', 'DKI04', 'DKI05', 'DKI06', 'DKI07', 'DKD01', 'DKN01') then left(p_message, 200) end), 'refused')
  end;
$fn$;

-- restates 1104 (pg_get_functiondef on dev)
create or replace function public.mcp_execute_v1(p_installation_id uuid, p_workspace_id uuid, p_operation text, p_arguments jsonb, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $fn$
declare
  c public.mcp_call_context;
  v_args jsonb := coalesce(p_arguments, '{}'::jsonb);
  v_read boolean;
  v_digest text;
  v_stop jsonb;
  v_retry integer;
  v_out jsonb;
  v_envelope jsonb;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = 'DKN01'; end if;
  c := public.mcp_authorize(p_installation_id, p_workspace_id, p_operation);
  c.request_id := p_request_id;
  if c.refusal is null and to_regprocedure(
       format('public.%I(public.mcp_call_context, jsonb)', 'mcp_op_' || p_operation)) is null then
    c.refusal := 'unknown_operation';
  end if;
  if c.refusal is not null then
    return public.mcp_usage_note(c.spec, public.mcp_envelope(p_request_id, p_operation, p_workspace_id,
      case when c.refusal = 'unknown_operation' then 'validation_error' else 'denied' end, null, c.refusal));
  end if;
  v_read := c.spec->>'mutation' = 'read';
  if not v_read then
    if p_request_id is null then
      return public.mcp_usage_note(c.spec, public.mcp_envelope(p_request_id, p_operation, p_workspace_id,
        'validation_error', null, 'invalid_arguments', jsonb_build_object('request_id', 'required')));
    end if;
    v_digest := md5(p_workspace_id::text || '|' || p_operation || '|' || (v_args - 'request_id')::text);
    v_stop := public.mcp_idempotent(c, p_request_id, v_digest);
    if v_stop is not null then return v_stop; end if;
  end if;
  -- #1630 — limited once authorised (a replay is not a new call), before work.
  v_retry := public.mcp_limit_retry_after(p_workspace_id, c.client_id, not v_read);
  if v_retry is not null then
    return public.mcp_usage_note(c.spec, public.mcp_envelope(p_request_id, p_operation, p_workspace_id,
      'rate_limited', null, 'rate_limited') || jsonb_build_object('data', jsonb_build_object('retry_after', v_retry)));
  end if;
  if not v_read and c.spec->>'confirmation' = 'native' then
    v_stop := public.mcp_confirm(c, p_request_id, v_digest, v_args);
    if v_stop is not null then return v_stop; end if;
  end if;
  begin
    execute format('select public.%I($1, $2)', 'mcp_op_' || p_operation) into v_out using c, v_args;
  exception
    when invalid_parameter_value or invalid_text_representation or invalid_datetime_format
      -- #3704: an assistant's setup choice that is no choice (DKS02) is invalid_arguments, as 22023 was
      or sqlstate 'DKS02' then
      v_out := public.mcp_outcome_of(sqlstate, sqlerrm);
    when raise_exception or check_violation or exclusion_violation or unique_violation
      -- #3810: a booking refusal carries its DKK code (0739).
      or sqlstate 'DKK01' or sqlstate 'DKK02' or sqlstate 'DKK03' or sqlstate 'DKK04' or sqlstate 'DKK05' or sqlstate 'DKK06' or sqlstate 'DKK07' or sqlstate 'DKK08' or sqlstate 'DKK09' or sqlstate 'DKK10' or sqlstate 'DKK11' or sqlstate 'DKK12' or sqlstate 'DKK13' or sqlstate 'DKK15' or sqlstate 'DKK16' or sqlstate 'DKK17' or sqlstate 'DKK18' or sqlstate 'DKK19' or sqlstate 'DKK20' or sqlstate 'DKK21' or sqlstate 'DKK22' or sqlstate 'DKK23' or sqlstate 'DKK25' or sqlstate 'DKK26' or sqlstate 'DKK27' or sqlstate 'DKK28' or sqlstate 'DKK29' or sqlstate 'DKK30' or sqlstate 'DKK31' or sqlstate 'DKK32' or sqlstate 'DKK33' or sqlstate 'DKK34' or sqlstate 'DKK35' or sqlstate 'DKK36'
      -- #3811: an invoicing refusal carries its code (0742).
      or sqlstate 'DKI01' or sqlstate 'DKI03' or sqlstate 'DKI04' or sqlstate 'DKI05' or sqlstate 'DKI06' or sqlstate 'DKI07' or sqlstate 'DKD01'
      -- #3821: a permission refusal carries its code (0745).
      or sqlstate 'DKN01'
      -- #4647: a payment detail refusal carries its code (1104).
      or sqlstate 'DKP03' or sqlstate 'DKP04' or sqlstate 'DKP05' or sqlstate 'DKP06' or sqlstate 'DKP07' or sqlstate 'DKP08' then
      if v_read then raise; end if;
      v_out := public.mcp_outcome_of(sqlstate, sqlerrm);
  end;
  v_envelope := public.mcp_envelope(p_request_id, p_operation, p_workspace_id, v_out->>'status',
    case when v_out->>'status' = 'validation_error' then null else v_out->'data' end, v_out->>'code', v_out->'fields');
  if not v_read and v_out->>'status' <> 'validation_error' then
    insert into public.mcp_idempotency (installation_id, local_user_id, client_id, request_id,
      workspace_id, operation, args_digest, status, outcome)
    values (public.installation_id(), auth.uid(), c.client_id, p_request_id, p_workspace_id, p_operation, v_digest,
            case when v_out->>'status' in ('completed', 'pending_validation') then 'applied' else 'refused' end,
            v_envelope);
  end if;
  return public.mcp_usage_note(c.spec, v_envelope);
end;
$fn$;

-- restates 1104 (pg_get_functiondef on dev)
create or replace function public.mcp_confirm(c mcp_call_context, p_request_id uuid, p_digest text, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $fn$
declare
  v_confirmation public.mcp_action_confirmations;
  v_target jsonb;
begin
  select * into v_confirmation from public.mcp_action_confirmations
   where installation_id = public.installation_id() and local_user_id = auth.uid()
     and client_id = c.client_id and request_id = p_request_id
   for update;
  begin
    v_target := public.mcp_target_of(c.workspace_id, c.operation, p_args);
  exception
    when sqlstate 'DKS01' then
      return public.mcp_usage_note(c.spec, public.mcp_envelope(p_request_id, c.operation, c.workspace_id,
        'denied', null, 'secret_in_app_only'));
    when insufficient_privilege then
      return public.mcp_usage_note(c.spec, public.mcp_envelope(p_request_id, c.operation, c.workspace_id,
        'denied', null, 'not_exposed'));
    when sqlstate 'DKT01' then
      return public.mcp_usage_note(c.spec, public.mcp_envelope(p_request_id, c.operation, c.workspace_id,
        'conflict', jsonb_build_object('reason', left(sqlerrm, 200)), 'refused'));
    -- #4647 -- a payment detail refused by its name
    when sqlstate 'DKP03' or sqlstate 'DKP04' or sqlstate 'DKP05' or sqlstate 'DKP06' or sqlstate 'DKP07' or sqlstate 'DKP08' then
      return public.mcp_usage_note(c.spec, public.mcp_envelope(p_request_id, c.operation, c.workspace_id,
        'validation_error', null, public.mcp_outcome_of(sqlstate, sqlerrm)->>'code'));
    when invalid_parameter_value or invalid_text_representation or sqlstate 'DKS02' then
      return public.mcp_usage_note(c.spec, public.mcp_envelope(p_request_id, c.operation, c.workspace_id,
        'validation_error', null, 'invalid_arguments'));
  end;
  if v_target is null then
    return public.mcp_usage_note(c.spec, public.mcp_envelope(p_request_id, c.operation, c.workspace_id,
      'not_found', null, 'not_found'));
  end if;
  if v_confirmation.id is null then
    insert into public.mcp_action_confirmations (installation_id, local_user_id, client_id,
      workspace_id, eligibility_grant_id, operation, request_id, args_digest, target_revision, preview)
    values (public.installation_id(), auth.uid(), c.client_id, c.workspace_id, c.grant_id,
            c.operation, p_request_id, p_digest, coalesce(v_target->>'revision', ''),
            jsonb_build_object('arguments', p_args - 'request_id', 'target', v_target - 'revision'))
    returning * into v_confirmation;
    return public.mcp_usage_note(c.spec, public.mcp_envelope(p_request_id, c.operation, c.workspace_id,
      'requires_confirmation',
      jsonb_build_object('confirmation_id', v_confirmation.id, 'expires_at', v_confirmation.expires_at)));
  end if;
  if v_confirmation.workspace_id <> c.workspace_id or v_confirmation.operation <> c.operation
     or v_confirmation.args_digest <> p_digest then
    return public.mcp_usage_note(c.spec, public.mcp_envelope(p_request_id, c.operation, c.workspace_id,
      'conflict', null, 'request_id_reused'));
  end if;
  if v_confirmation.eligibility_grant_id <> c.grant_id
     or coalesce(v_target->>'revision', '') <> v_confirmation.target_revision then
    update public.mcp_action_confirmations set status = 'revoked'
     where id = v_confirmation.id and status in ('pending', 'acknowledged');
    return public.mcp_usage_note(c.spec, public.mcp_envelope(p_request_id, c.operation, c.workspace_id,
      'conflict', null, 'confirmation_stale'));
  end if;
  if v_confirmation.status = 'pending' and v_confirmation.expires_at > now() then
    return public.mcp_usage_note(c.spec, public.mcp_envelope(p_request_id, c.operation, c.workspace_id,
      'requires_confirmation',
      jsonb_build_object('confirmation_id', v_confirmation.id, 'expires_at', v_confirmation.expires_at)));
  end if;
  if v_confirmation.status <> 'acknowledged' or v_confirmation.expires_at <= now() then
    return public.mcp_usage_note(c.spec, public.mcp_envelope(p_request_id, c.operation, c.workspace_id,
      'denied', null,
      case when v_confirmation.status = 'declined' then 'confirmation_declined' else 'confirmation_expired' end));
  end if;
  update public.mcp_action_confirmations set status = 'consumed', consumed_at = now()
   where id = v_confirmation.id;
  return null;
end;
$fn$;

-- restates 1104 (pg_get_functiondef on dev)
create or replace function public.mcp_confirm_action(p_confirmation_id uuid, p_accept boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $fn$
declare
  v_c public.mcp_action_confirmations;
  v_spec jsonb;
  v_target jsonb;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = 'DKN01'; end if;
  if auth.jwt() ? 'client_id' then raise exception 'confirmations are answered in the Deskilo app' using errcode = 'DKN01'; end if;
  select * into v_c from public.mcp_action_confirmations
   where id = p_confirmation_id and local_user_id = auth.uid() for update;
  if v_c.id is null then return jsonb_build_object('status', 'not_found'); end if;
  if v_c.status <> 'pending' then return jsonb_build_object('status', v_c.status); end if;
  if v_c.expires_at <= now() then
    update public.mcp_action_confirmations set status = 'expired' where id = v_c.id;
    return jsonb_build_object('status', 'expired');
  end if;
  if not p_accept then
    update public.mcp_action_confirmations set status = 'declined' where id = v_c.id;
    return jsonb_build_object('status', 'declined');
  end if;
  -- Everything the action will need is checked again now.
  if not exists (select 1 from public.mcp_eligibility_grants
                  where id = v_c.eligibility_grant_id and status = 'active' and expires_at > now()) then
    update public.mcp_action_confirmations set status = 'revoked' where id = v_c.id;
    return jsonb_build_object('status', 'revoked');
  end if;
  perform public.my_active_member(v_c.workspace_id);
  v_spec := public.mcp_operation_catalogue()->'operations'->v_c.operation;
  if v_spec->>'authority' = 'permission'
     and not public.has_permission(v_c.workspace_id, v_spec->>'permission') then
    update public.mcp_action_confirmations set status = 'revoked' where id = v_c.id;
    return jsonb_build_object('status', 'revoked');
  end if;
  -- A target that can no longer be read (its operation now refuses the
  -- arguments) has changed as far as this confirmation is concerned.
  begin
    v_target := public.mcp_target_of(v_c.workspace_id, v_c.operation, v_c.preview->'arguments');
  exception when sqlstate 'DKS01' or insufficient_privilege or invalid_parameter_value
                 or invalid_text_representation or sqlstate 'DKS02'
                 -- #4647 -- arguments now refused: the target has changed
                 or sqlstate 'DKP03' or sqlstate 'DKP04' or sqlstate 'DKP05' or sqlstate 'DKP06' or sqlstate 'DKP07' or sqlstate 'DKP08' then
    v_target := null;
  end;
  if coalesce(v_target->>'revision', '') <> v_c.target_revision then
    update public.mcp_action_confirmations set status = 'revoked' where id = v_c.id;
    return jsonb_build_object('status', 'target_changed');
  end if;
  update public.mcp_action_confirmations set status = 'acknowledged', acknowledged_at = now()
   where id = v_c.id;
  return jsonb_build_object('status', 'acknowledged');
end;
$fn$;

-- the restated functions keep the grants they had (0555, 0761, 1113)
revoke execute on function public.setup_level_arguments() from public, anon, authenticated;
revoke execute on function public.setup_levels_plan(uuid, jsonb) from public, anon, authenticated;
revoke execute on function public.mcp_op_list_setup_levels(public.mcp_call_context, jsonb) from public, anon, authenticated;
revoke execute on function public.mcp_operation_catalogue() from public, anon;
grant execute on function public.mcp_operation_catalogue() to authenticated;
revoke execute on function public.mcp_outcome_of(text, text) from public, anon, authenticated;
revoke execute on function public.mcp_execute_v1(uuid, uuid, text, jsonb, uuid) from public, anon;
grant execute on function public.mcp_execute_v1(uuid, uuid, text, jsonb, uuid) to authenticated;
revoke execute on function public.mcp_confirm(public.mcp_call_context, uuid, text, jsonb) from public, anon, authenticated;
revoke execute on function public.mcp_confirm_action(uuid, boolean) from public, anon;
grant execute on function public.mcp_confirm_action(uuid, boolean) to authenticated;

select public.set_deskilo_schema_version(1140);
