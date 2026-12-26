-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (the first goal of the setup guide gets two more keys, and may name no goal: an app of the last release shows none then)
--
-- The owner says what the business does first; the kind of the business only suggests it.
--
--   * New setting business.first_goal: the code of a goal; empty = the suggestion; "none" = the guide names no goal. It is
--     written by set_setting like every other, by whoever configures the business.
--   * setup_goal_choose_v1(business, goal): the same choice made in the guide. The guide needs no function of the settings
--     editor (configurableSettings), so the choice has its own door; it stores with store_setting and leaves the audit line
--     of set_setting. Refusals: DKN01 without manageConfiguration and for an assistant; DKX11 with the problem "goal"
--     (there is no such goal) or "goal_off" (its function is off).
--   * setup_first_goal: the chosen goal counts while its function is on; while it is off the suggestion counts and the
--     choice stays stored. "choices" are the goals whose function is on, those of the kind first; "chosen" is true for the
--     owner's own choice. No goal, but something to choose from: "goal" is null. "next", once the goal has happened: the
--     first of the choices that has not; null before, and when each of them has.
--   * Two goals more. "quote": what the invoice asks for, since sending a quote runs the issue of an invoice on trial.
--     "time": a project that is open and has begun; no step of the guide leads to it.
--   * A choice switches no function on.

-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('business.first_goal', 'enum', '""'::jsonb, null, null, '', 'business', array['workspace'], 'manageConfiguration', null, true, '["","invoice","class_booking","appointment","place_booking","membership_fee","quote","time","none"]'::jsonb, 'setup guide', 'What the business wants to have done first, which the setup guide then leads to. Empty = the goal its kind suggests; none = the guide names no goal. A goal whose function is off waits: until the function is on, the suggestion counts.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- the goals, their steps and functions, and their order for each kind of business
-- restates 1383
create or replace function public.setup_goal_table()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"steps":{"invoice":["legal_identity","payment_methods"],"class_booking":["session_services","session_timetable"],"appointment":["session_services","session_practitioners"],"place_booking":["places","pricing"],"membership_fee":["pricing","invite"],"quote":["legal_identity"],"time":[]},"needs":{"invoice":"invoicing","class_booking":"sessions","appointment":"sessionAppointments","place_booking":"placeBooking","membership_fee":"subscriptionInvoices","quote":"customerQuotes","time":"projectTime"},"order":{"coworking":["place_booking","membership_fee","invoice"],"studio":["class_booking","appointment","invoice"],"practice":["appointment","class_booking","invoice"],"salon":["appointment","class_booking","invoice"],"freelancer":["invoice","quote","time"],"shop":["invoice"],"service":["invoice","quote","time"],"association":["membership_fee","invoice","place_booking"]},"usual_order":["place_booking","class_booking","appointment","invoice","membership_fee"],"all":["invoice","class_booking","appointment","place_booking","membership_fee","quote","time"]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_goal_table() from public, anon, authenticated;

-- every piece that can be missing, with the step of the setup that repairs it
-- restates 1421
create or replace function public.setup_goal_missing_steps()
returns jsonb language sql immutable set search_path = public as $$
  select '{
    "no_class": "session_timetable",
    "class_full": "session_timetable",
    "no_teacher": "session_practitioners",
    "no_room": "session_rooms",
    "no_service": "session_services",
    "nobody_offers": "session_practitioners",
    "no_hours": "session_practitioners",
    "nothing_free": "session_practitioners",
    "no_place": "places",
    "no_open_day": "hours",
    "no_price": "pricing",
    "no_fee": "pricing",
    "nobody_on_fee": "invite",
    "no_identity": "legal_identity",
    "no_vat": "legal_identity",
    "no_customer": null,
    "no_project": null,
    "no_open_project": null
  }'::jsonb
$$;
revoke execute on function public.setup_goal_missing_steps() from public, anon, authenticated;

-- What is missing before somebody can record time: a project, then one that is open and has begun. Time on a closed project
-- is refused, and so is a member's time on a day still to come.
create or replace function public.setup_goal_time_missing(p_workspace_id uuid)
returns text language sql stable security definer set search_path = public as $$
  select case when count(*) = 0 then 'no_project'
              when not bool_or(p.closed_on is null and p.starts <= public.workspace_today(p_workspace_id)) then 'no_open_project' end
    from public.freelance_projects p
   where p.workspace_id = p_workspace_id
     and not public.is_sample_record('freelance_projects', p.id) and not public.is_sample_record('members', p.customer)
$$;
revoke execute on function public.setup_goal_time_missing(uuid) from public, anon, authenticated;

-- whether [p_goal] can be done now, or the one piece that is missing
-- restates 1421
create or replace function public.setup_goal_ready(p_workspace_id uuid, p_goal text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $fn$
declare
  v_missing text;
begin
  begin
    -- a goal without a check here is a fault and ends as unknown, never as ready
    case p_goal
      when 'class_booking' then v_missing := public.setup_goal_class_missing(p_workspace_id);
      when 'appointment' then v_missing := public.setup_goal_appointment_missing(p_workspace_id);
      when 'place_booking' then v_missing := public.setup_goal_place_missing(p_workspace_id);
      when 'membership_fee' then v_missing := public.setup_goal_fee_missing(p_workspace_id);
      -- a quote is sent only when the invoice it would become is complete
      when 'invoice', 'quote' then v_missing := public.setup_goal_customer_missing(p_workspace_id);
      when 'time' then v_missing := public.setup_goal_time_missing(p_workspace_id);
    end case;
  exception
    -- Whole classes by their first name: a fault or a refusal (any DK code) from inside the check. The reader has been
    -- judged before, so the rest of the guide goes on. What stops the whole server, or the time limit, is not caught.
    when plpgsql_error or case_not_found or cardinality_violation or data_exception
      or syntax_error_or_access_rule_violation or sqlstate 'DK000' then
      raise warning 'whether % can be done in % was not checked: % (%)', p_goal, p_workspace_id, sqlerrm, sqlstate;
      return jsonb_build_object('goal', p_goal, 'state', 'unknown', 'missing', null, 'step', null);
  end;
  return jsonb_build_object('goal', p_goal, 'state', case when v_missing is null then 'ready' else 'missing' end,
    'missing', v_missing, 'step', public.setup_goal_missing_steps() -> v_missing);
end;
$fn$;
revoke execute on function public.setup_goal_ready(uuid, text) from public, anon, authenticated;

-- whether [p_goal] has happened; a sample record is no first time
-- restates 1383
create or replace function public.setup_goal_reached(p_workspace_id uuid, p_goal text, p_steps jsonb)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $fn$
  select case p_goal
    -- a draft is kept elsewhere, so every row is an issued document; a credit note is no first invoice
    when 'invoice' then exists (
      select 1 from public.invoices i
       where i.workspace_id = p_workspace_id and i.credit_of_invoice_id is null
         and not coalesce(public.is_sample_record('members', i.member_id), false))
    when 'membership_fee' then exists (
      select 1 from public.invoices i cross join lateral jsonb_array_elements(i.lines) l
       where i.workspace_id = p_workspace_id and i.credit_of_invoice_id is null and i.member_id is not null
         and l ->> 'kind' = 'subscription' and (l ->> 'amount_cents')::bigint > 0
         and not coalesce(public.is_sample_record('members', i.member_id), false))
    when 'place_booking' then exists (
      select 1 from jsonb_array_elements(p_steps) s where s ->> 'step' = 'first_booking' and s ->> 'state' = 'ready')
    when 'class_booking' then public.setup_session_booked(p_workspace_id, false)
    when 'appointment' then public.setup_session_booked(p_workspace_id, true)
    when 'quote' then exists (
      select 1 from public.customer_quote_revisions r join public.customer_quotes q on q.id = r.quote_id
       where q.workspace_id = p_workspace_id and r.status = 'sent'
         and not public.is_sample_record('customer_quotes', q.id) and not public.is_sample_record('members', q.subject_member_id))
    when 'time' then exists (
      select 1 from public.project_entries e join public.freelance_projects p on p.id = e.project
       where e.workspace_id = p_workspace_id and e.kind = 'Time'
         and not public.is_sample_record('project_entries', e.id) and not public.is_sample_record('freelance_projects', p.id)
         and not public.is_sample_record('members', p.customer))
    else false end
$fn$;
revoke execute on function public.setup_goal_reached(uuid, text, jsonb) from public, anon, authenticated;

-- The first goal of the business: the owner's choice while its function is on, otherwise the first of its kind that is on
-- and has a step that applies. Null when there is nothing to choose from either.
-- restates 1421
create or replace function public.setup_first_goal(p_workspace_id uuid, p_steps jsonb)
returns jsonb language sql stable security definer set search_path = public as $$
  with facts as materialized (
    select t.v, coalesce(t.v -> 'order' -> public.setup_main_kind(p_workspace_id), t.v -> 'usual_order') as usual,
           public.setting_value(p_workspace_id, 'business.first_goal') #>> '{}' as wish
      from (select public.setup_goal_table() as v) t
  ), choices as materialized (
    select g.goal, g.usual, g.rank, f.wish,
           jsonb_array_length(f.v -> 'steps' -> g.goal) as listed,
           (select jsonb_agg(s -> 'step' order by x.i) from jsonb_array_elements_text(f.v -> 'steps' -> g.goal) with ordinality x(id, i)
              join jsonb_array_elements(p_steps) s on s ->> 'step' = x.id and s ->> 'state' <> 'not_applicable') as steps
      from facts f
     cross join lateral (
       select u.goal, true as usual, u.i as rank from jsonb_array_elements_text(f.usual) with ordinality u(goal, i)
       union all
       select a.goal, false, 100 + a.i from jsonb_array_elements_text(f.v -> 'all') with ordinality a(goal, i) where not f.usual ? a.goal
     ) g
     where public.feature_effective(p_workspace_id, f.v -> 'needs' ->> g.goal)
  ), first as materialized (
    select c.goal, coalesce(c.steps, '[]'::jsonb) as steps, c.goal = c.wish as chosen from choices c
     where c.wish <> 'none' and (c.goal = c.wish or c.usual and (c.steps is not null or c.listed = 0))
     order by c.goal = c.wish desc, c.rank limit 1
  )
  select jsonb_build_object('goal', g.goal, 'steps', coalesce(g.steps, '[]'::jsonb),
           'done', (select count(*) from jsonb_array_elements(p_steps) s where g.steps ? (s ->> 'step') and s ->> 'value' = 'set'),
           'reached', r.reached,
           'can', case when g.goal is not null and not r.reached then public.setup_goal_ready(p_workspace_id, g.goal) - 'goal' end,
           'choices', a.codes,
           'chosen', coalesce(g.chosen, a.wish = 'none'),
           -- in order, so that no goal after the one found is asked for
           'next', case when r.reached then (
             select c.goal from (select o.goal from choices o order by o.rank offset 0) c
              where not public.setup_goal_reached(p_workspace_id, c.goal, p_steps) limit 1) end)
    from (select jsonb_agg(c.goal order by c.rank) as codes, max(c.wish) as wish from choices c) a
    left join first g on true
   cross join lateral (select public.setup_goal_reached(p_workspace_id, g.goal, p_steps) as reached offset 0) r
   where a.codes is not null
$$;
revoke execute on function public.setup_first_goal(uuid, jsonb) from public, anon, authenticated;

-- The owner chooses in the guide what the business does first: a goal whose function is on, '' for the suggestion of the
-- kind, 'none' for no goal. The same choice again changes nothing and leaves no line.
create or replace function public.setup_goal_choose_v1(p_workspace uuid, p_goal text)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_needs text := public.setup_goal_table() -> 'needs' ->> p_goal;
  v_changed boolean;
begin
  perform public.command_actor(p_workspace, 'manageConfiguration', null, 'not allowed to choose what this business does first');
  if p_goal is null or v_needs is null and p_goal not in ('', 'none') then
    perform public.refuse('DKX11', jsonb_build_object('problem', 'goal', 'goal', p_goal), 'this goal does not exist');
  end if;
  if v_needs is not null and not public.feature_effective(p_workspace, v_needs) then
    perform public.refuse('DKX11', jsonb_build_object('problem', 'goal_off', 'goal', p_goal), 'the function of this goal is off');
  end if;
  v_changed := public.store_setting(p_workspace, 'business.first_goal', to_jsonb(p_goal), '', auth.uid());
  if v_changed then
    insert into public.database_authority_audit (installation_id, action, actor, detail)
    values (public.installation_id(), 'setting_set', 'member:' || auth.uid(),
            jsonb_build_object('key', 'business.first_goal', 'workspace_id', p_workspace, 'value', to_jsonb(p_goal)));
  end if;
  return jsonb_build_object('status', case when v_changed then 'saved' else 'unchanged' end, 'goal', p_goal);
end;
$fn$;
revoke execute on function public.setup_goal_choose_v1(uuid, text) from public, anon;
grant execute on function public.setup_goal_choose_v1(uuid, text) to authenticated;

-- the assistants' get_setup_status names the three new keys
-- restates 1421
create or replace function public.mcp_operation_catalogue()
returns jsonb
language sql
immutable
set search_path = public
as $catalogue$
  select $json${"version":1,"operations":{"list_workspaces":{"rpc":null,"dispatch":false,"authority":"self","permission":null,"features":[],"scope":"discovery","mutation":"read","confirmation":"none","output":["confirmation_id","expires_at","operations","reason","unchanged","workspace_id"],"optional":["name"]},"get_capabilities":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["afternoon","booking_periods","confirmation_id","currency","eligible_until","expires_at","from","full_day","granularity","half_boundary","morning","open_weekdays","opening_hours","operation","operations","reason","refused","target_ceiling","time_zone","to","unchanged","work_end","work_start"],"optional":[]},"get_availability":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["confirmation_id","desk_id","ends_at","expires_at","free","items","kind","label","level_id","next_cursor","not_checked","observed_at","office_id","reason","seat_id","starts_at","unchanged","window"],"optional":["name"]},"list_my_reservations":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","desk_id","ends_at","expires_at","items","label","level_id","next_cursor","office_id","reason","reservation_id","seat_id","starts_at","status","unchanged","unreadable"],"optional":[]},"get_place":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["amenities","average","bookable_as_whole","confirmation_id","count","desk_id","expires_at","favorite","image_available","image_requested","kind","label","level_id","mine","office_id","rating","reason","render","reservation_id","seat_id","seats","unchanged"],"optional":["name"]},"list_my_favorites":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"read","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","items","kind","label","mine","rating","reason","resource_id","unchanged"],"optional":[]},"get_my_statement":{"rpc":"member_statement","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","moneyTab"],"scope":"own","mutation":"read","confirmation":"none","output":["accessory_supplement_by_rate","accessory_supplement_cents","active","amount_cents","balance_cents","confirmation_id","credits_cents","currency","default_fee_cents","default_overage_fee_cents","desk_supplement_cents","discount_percent","expires_at","extra_half_days","fee_cents","granted_half_days","included_half_days","level_supplement_cents","negotiated","office_supplement_cents","open_days","overage_cents","overage_fee_cents","overage_policy","overage_rate_cents","period","reason","remaining_half_days","subscription_pct","unchanged","used_half_days","valid_from","vat_percent"],"optional":[]},"get_member_statement":{"rpc":"member_statement","dispatch":true,"authority":"permission","permission":"viewFinances","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"read","confirmation":"none","output":["accessory_supplement_by_rate","accessory_supplement_cents","active","amount_cents","balance_cents","confirmation_id","credits_cents","currency","default_fee_cents","default_overage_fee_cents","desk_supplement_cents","discount_percent","expires_at","extra_half_days","fee_cents","granted_half_days","included_half_days","level_supplement_cents","member_id","negotiated","office_supplement_cents","open_days","overage_cents","overage_fee_cents","overage_policy","overage_rate_cents","period","reason","remaining_half_days","subscription_pct","unchanged","used_half_days","valid_from","vat_percent"],"optional":[]},"list_my_invoices":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","invoicing"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","currency","expires_at","invoice_id","issued_at","items","kind","next_cursor","number","period","reason","total_cents","unchanged","voided"],"optional":[]},"create_reservation":{"rpc":"create_reservation_once","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"update_reservation":{"rpc":"update_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"check_in":{"rpc":"check_in_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"check_out":{"rpc":"check_out_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"cancel_reservation":{"rpc":"cancel_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"set_favorite":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"write","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","mine","reason","unchanged"],"optional":[]},"rate_place":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"write","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","mine","reason","unchanged"],"optional":[]},"request_reservation_deletion":{"rpc":"request_reservation_deletion","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"request","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","event_id","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"request_invoice_issue":{"rpc":"request_invoice_issue","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_invoice_void":{"rpc":"request_invoice_void","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_refund":{"rpc":"request_refund","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_member_status_change":{"rpc":"request_member_status_change","dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","event_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"request_subscription_change":{"rpc":"request_subscription_change","dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","event_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"list_member_term_changes":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["applied_on","change_id","confirmation_id","effective_on","expires_at","group_id","items","kind","member_id","reason","state","to_pct","to_status","unchanged"],"optional":[]},"schedule_member_share_change":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["change_id","confirmation_id","effective_on","event_id","expires_at","member_id","member_status","reason","replayed","state","subscription_pct","unchanged"],"optional":[]},"schedule_member_pause":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["bookings_in_free_months","change_id","confirmation_id","due","event_id","expires_at","first_free","member_id","member_status","reason","replayed","state","subscription_pct","unchanged"],"optional":[]},"cancel_member_term_change":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"write","confirmation":"native","output":["cancelled","change_id","confirmation_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"list_pending_validations":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","event_id","expires_at","items","mine","next_cursor","reason","requested_at","type","unchanged"],"optional":[]},"get_validation":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["can_respond","confirmation_id","decisions","event_id","expires_at","reason","requested_at","status","type","unchanged"],"optional":[]},"respond_to_validation":{"rpc":"respond_to_event","dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"decision","confirmation":"native","output":["confirmation_id","decision_recorded","effect_applied","event_id","event_status","expires_at","reason","unchanged"],"optional":[]},"get_setup_status":{"rpc":"workspace_setup_status","dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["actor","applies","assistant","blocked_by","can","choices","chosen","confirmation_id","done","estimate_minutes","expires_at","first_goal","goal","group","level","levels","manual","milestone","milestones","missing","next","next_milestone","next_step","process","reached","ready","reason","required","route","state","step","steps","unchanged","value"],"optional":[]},"list_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["addition","additions","confirmation_id","current","current_additions","expires_at","features","for_places","level","levels","needs","or_feature","preset","presets","process","processes","reason","state","unchanged"],"optional":[]},"explain_setup_step":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["actor","assistant","blocked_by","confirmation_id","depends_on","estimate_minutes","expires_at","feature","group","manual","milestone","reason","required","route","state","step","steps","takes_credentials","unchanged","unlocks"],"optional":[]},"preview_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["addition","changes","confirmation_id","expires_at","feature","from","gaps","level","needs","process","ready_to_apply","reason","switch_off","switch_on","to","unchanged"],"optional":[]},"apply_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","from","level","levels","process","reason","switch_off","switch_on","to","unchanged"],"optional":[]},"mark_setup_step":{"rpc":"acknowledge_setup_step","dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","expires_at","marked","reason","state","step","unchanged"],"optional":[]},"set_workspace_basics":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"set_member_permissions_preset":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageRoles","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"create_invitations":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","expires_at","invitation_id","reason","status","unchanged"],"optional":[]},"set_opening_hours":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"add_closure_days":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","day","days","expires_at","reason","unchanged"],"optional":[]},"set_number_sequence":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageBilling","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","journal","preview","reason","to","unchanged"],"optional":[]},"create_membership_plan":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageBilling","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","created","expires_at","percent","reason","unchanged"],"optional":[]},"set_payment_instructions":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageIntegrations","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changed","confirmation_id","expires_at","reason","unchanged"],"optional":[]},"list_sessions":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"read","confirmation":"none","output":["capacity","confirmation_id","ends_at","expires_at","items","reason","service","session_id","starts_at","taken","unchanged","waiting"],"optional":[]},"book_session":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","expires_at","reason","replayed","state","unchanged","waiting_position"],"optional":[]},"cancel_session_booking":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","confirmation_id","expires_at","late","reason","replayed","state","unchanged"],"optional":[]},"list_my_session_bookings":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"read","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","ends_at","expires_at","items","reason","service","session_id","starts_at","state","unchanged","waiting_position"],"optional":[]},"list_my_session_holdings":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionPasses"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","expires_at","holding_id","items","kind","product","reason","sessions_left","state","unchanged","valid_from","valid_until"],"optional":[]},"book_appointment":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionAppointments"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","duration_minutes","ends_at","expires_at","held_until","next","practitioner_id","reason","replayed","service","service_id","services","starts_at","state","unchanged"],"optional":[]},"list_roster_sessions":{"rpc":null,"dispatch":true,"authority":"permission","permission":"viewRoster","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"read","confirmation":"none","output":["attended","booked","capacity","confirmation_id","ends_at","expires_at","items","reason","room","service","session_id","starts_at","state","unchanged"],"optional":[]},"get_session_roster":{"rpc":null,"dispatch":true,"authority":"permission","permission":"viewRoster","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"read","confirmation":"none","output":["booking_id","capacity","checked_in_at","checked_in_via","closes_at","confirmation_id","ends_at","expires_at","member_id","places","reason","room","service","session_id","starts_at","state","unchanged"],"optional":["name"]},"check_in_participant":{"rpc":null,"dispatch":true,"authority":"permission","permission":"checkInSessions","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"write","confirmation":"none","output":["booking_id","checked_in_at","confirmation_id","expires_at","reason","replayed","state","unchanged"],"optional":[]},"mark_not_come":{"rpc":null,"dispatch":true,"authority":"permission","permission":"checkInSessions","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"write","confirmation":"none","output":["booking_id","confirmation_id","expires_at","reason","replayed","state","unchanged"],"optional":[]},"add_walk_in":{"rpc":null,"dispatch":true,"authority":"permission","permission":"checkInSessions","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"write","confirmation":"none","output":["booking_id","checked_in_at","confirmation_id","expires_at","member_id","reason","replayed","state","unchanged"],"optional":["name"]},"find_clients":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess","sessions"],"scope":"workspace","mutation":"read","confirmation":"none","output":["confirmation_id","expires_at","items","last_with_me","member_id","reason","unchanged"],"optional":["name"]},"book_appointment_for_client":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess","sessionAppointments"],"scope":"workspace","mutation":"write","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","ends_at","expires_at","held_until","member_id","next","reason","replayed","starts_at","state","unchanged"],"optional":["name"]},"create_client":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess","sessions"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","created","expires_at","member_id","reason","unchanged"],"optional":["name"]},"request_to_join_session":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionRequests"],"scope":"own","mutation":"write","confirmation":"none","output":["confirmation_id","expires_at","hours","join_request_id","lapses_at","reason","replayed","state","unchanged"],"optional":[]},"withdraw_join_request":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionRequests"],"scope":"own","mutation":"write","confirmation":"none","output":["confirmation_id","expires_at","join_request_id","reason","replayed","state","unchanged"],"optional":[]},"reserve_room":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess","sessionRoomReservations"],"scope":"own","mutation":"write","confirmation":"native","output":["by","confirmation_id","days","ends_at","expires_at","from","max","minutes","pending","purpose","reason","replayed","reservation_id","room","starts_at","state","unchanged","until"],"optional":[]}}}$json$::jsonb
$catalogue$;
revoke execute on function public.mcp_operation_catalogue() from public, anon;
grant execute on function public.mcp_operation_catalogue() to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1425);
