-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- Bookings, classes and appointments of a test business follow its chosen date: whether a check-in is open, a place is offered, a hold
-- ends, a cancelling is late or a time has passed is asked for the time of the business. For a business without a chosen date
-- business_now is now(), so nothing of it changes.

-- What a function asks for: every now() of it becomes the time of its business. The number of places is part of the line: a function
-- that somebody changed meanwhile stops here instead of being changed in half. Of two functions with one name the one that asks is meant.
create or replace function pg_temp.on_business_time(p_moment text, p_functions text) returns void language plpgsql as $fn$
declare
  f text;
  v_name text;
  v_places integer;
  v_def text;
begin
  foreach f in array string_to_array(p_functions, ', ') loop
    v_name := split_part(f, ' ', 1);
    v_places := split_part(f, ' ', 2)::integer;
    select pg_get_functiondef(p.oid) into strict v_def from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = v_name and p.prosrc like '%now()%';
    if (length(v_def) - length(replace(v_def, 'now()', ''))) <> v_places * length('now()') then
      raise exception '%: not % places that ask for the time', v_name, v_places using errcode = 'DKG11';
    end if;
    execute replace(v_def, 'now()', 'public.business_now(' || p_moment || ')');
  end loop;
end
$fn$;
revoke execute on function pg_temp.on_business_time(text, text) from public, anon;

-- The same for one function by its lines: each anchor stands there exactly once.
create or replace function pg_temp.patch(p_function text, p_pairs text[]) returns void language plpgsql as $fn$
declare
  v text;
begin
  select pg_get_functiondef(p.oid) into strict v from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = p_function;
  for i in 1 .. array_length(p_pairs, 1) loop
    if (length(v) - length(replace(v, p_pairs[i][1], ''))) <> length(p_pairs[i][1]) then
      raise exception '%: anchor % is not there exactly once', p_function, i using errcode = 'DKG11';
    end if;
    v := replace(v, p_pairs[i][1], p_pairs[i][2]);
  end loop;
  execute v;
end
$fn$;
revoke execute on function pg_temp.patch(text, text[]) from public, anon;


-- Both kinds of time in one function, told apart by the line: a line with the pattern keeps real time and says why.
create or replace function pg_temp.by_line(p_function text, p_moment text, p_business integer, p_pattern text, p_real integer, p_reason text) returns void language plpgsql as $fn$
declare
  v text;
  v_lines text[];
  v_real integer := 0;
  v_business integer := 0;
begin
  select pg_get_functiondef(p.oid) into strict v from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = p_function;
  v_lines := string_to_array(v, E'\n');
  for i in 1 .. array_length(v_lines, 1) loop
    if v_lines[i] !~ '(now|clock_timestamp)\(\)' then continue; end if;
    if v_lines[i] ~ p_pattern then
      v_lines[i] := v_lines[i] || ' -- real time: ' || p_reason;
      v_real := v_real + 1;
    else
      v_business := v_business + (length(v_lines[i]) - length(replace(v_lines[i], 'now()', ''))) / length('now()');
      v_lines[i] := replace(v_lines[i], 'now()', 'public.business_now(' || p_moment || ')');
    end if;
  end loop;
  if v_real <> p_real or v_business <> p_business then
    raise exception '%: % lines keep real time and % places change', p_function, v_real, v_business using errcode = 'DKG11';
  end if;
  execute array_to_string(v_lines, E'\n');
end
$fn$;
revoke execute on function pg_temp.by_line(text, text, integer, text, integer, text) from public, anon;

-- ── 1. what a row fills in by itself ─────────────────────────────────────────────────────────────────────────────────
-- Before every other trigger of its table, as with the columns of money: a moment that is handed in stays as it is.
do $stamps$
declare r record;
begin
  for r in select * from (values
    ('guest_participations', 'requested_at'),
    ('member_term_changes', 'released_at'),
    ('members', 'joined_at'),
    ('quota_extensions', 'created_at'),
    ('reservations', 'created_at'),
    ('session_notices', 'due_at'),
    ('session_sale_allocations', 'written_at'),
    ('session_teacher_placements', 'placed_at'),
    ('session_withdrawal_notices', 'received_at'),
    ('usage_records', 'created_at')
  ) t(tab, col) loop
    execute format('create trigger a0_business_time before insert on public.%I for each row when (coalesce(current_setting(''deskilo.clock'', true), '''') <> ''-'') execute function public.business_time_stamp(%L)', r.tab, r.col);
  end loop;
end
$stamps$;

-- ── 2. bookings, guests and the kiosk ────────────────────────────────────────────────────────────────────────────────
do $bookings$
declare r record;
begin
  for r in select * from (values
  ('p_workspace_id', 'create_reservation 5, enforce_booking_rules 3, kiosk_act 20, request_guest_visit 1, revoke_guest_pass 2, set_level_kind_v1 1, sweep_day_end 3'),
  ('r.workspace_id', 'assert_reservation_limit 1'),
  ('v.workspace_id', 'cancel_my_guest_visit 2, decide_guest_visit 1'),
  ('p.workspace_id', 'guest_participation_self_view 1'),
  ('new.id', 'stamp_accessory_supplements_since 1'),
  ('v_res.workspace_id', 'cancel_reservation 1, check_in_reservation 8, complete_check_out 2, move_reservation 1, request_reservation_deletion 2, update_reservation 1')
  ) t(moment, functions) loop
    perform pg_temp.on_business_time(r.moment, r.functions);
  end loop;
end
$bookings$;
select pg_temp.by_line('till_terminal_kiosk_v1', 'v_row.workspace_id', 4, 'last_seen_at', 1, 'when the device was last heard');
select pg_temp.by_line('till_terminal_seat_v1', 'v_row.workspace_id', 4, 'last_seen_at', 1, 'when the device was last heard');
-- It asks for the time of the business now, which only the server may: whoever changes the settings of a business may not ask it directly.
alter function public.stamp_accessory_supplements_since() security definer;

-- ── 3. classes, appointments and their notices ───────────────────────────────────────────────────────────────────────
do $classes$
declare r record;
begin
  for r in select * from (values
  ('p_workspace_id', 'absence_extend_v1 2, absence_leads 1, absence_report_v1 2, absence_request_v1 1, absence_return_v1 4, absence_withdraw_v1 1, appointment_book_core 1, appointment_reassign_v1 1, cancel_session_room_reservation_v1 2, client_record_access_of 2, move_session_room_reservation_v1 1, reschedule_appointment_once 2, session_book_core 4, session_book_for_client_options_v2 1, session_book_for_client_v1 1, session_cancel_core 3, session_change_set_publish 1, session_check_in_core 4, session_check_in_door_v1 2, session_client_place_v1 1, session_clients_core 1, session_course_cancel_v1 2, session_course_deduct_minor 1, session_course_enrol_core 6, session_course_series_save 1, session_courses_v1 3, session_deposit_reconcile_v1 2, session_engagement_open_v1 1, session_entitlement_give_back 1, session_entitlement_give_back_v1 2, session_entry_save 1, session_fee_statement_confirm_v1 1, session_free_times_core 2, session_join_request_decide_v1 2, session_join_request_send_core 1, session_join_request_withdraw_core 1, session_join_requests_v1 1, session_kpi_facts 1, session_mark_attendance_core 1, session_move_booking_v1 3, session_prices_follow 1, session_promote_first 2, session_room_hire_freeze 1, session_room_hire_quote_v1 1, session_room_hire_v1 1, session_room_reservation_check 3, session_sale_facts 1, session_sale_take_back 1, session_sale_used 1, session_substitute_request_v1 1, setup_goal_appointment_missing 1, setup_goal_class_missing 2, setup_goal_place_missing 2, workspace_setup_status 1'),
  ('p_workspace', 'class_publish_v1 1, class_reserve_v1 1, records_join_plan 1'),
  ('s.workspace_id', 'class_feed_v1 1, class_passes_v1 1, class_visible_v1 1, my_sessions_page_v1 2, session_entries_lock 1'),
  ('x.workspace_id', 'client_record_disposal_judge 1'),
  ('workspace_id', 'absence_unask 1'),
  ('p_host_workspace_id', 'party_link_hours_v1 1'),
  ('p_statement.workspace_id', 'session_fee_sessions 1'),
  ('new.workspace_id', 'member_roles_released 1, session_bookings_notices 1, session_room_reservation_decided 1, session_teacher_placed 2'),
  ('p_s.workspace_id', 'session_booked_call_off 1, session_practitioner_notice 1'),
  ('p_deposit.workspace_id', 'session_deposit_compensation_issue 1, session_deposit_indemnity_issue 1'),
  ('v_d.workspace_id', 'session_deposit_conclude 1, session_deposit_lapse 4, session_deposit_release 2, session_deposit_remainder 1, session_deposits_follow_settlement 1'),
  ('(select d.workspace_id from public.session_deposits d where d.id = p_deposit)', 'session_deposit_late 1'),
  ('(select d.workspace_id from public.session_place_purchases d where d.id = p_purchase)', 'session_place_purchase_late 1'),
  ('v_e.workspace_id', 'session_enrolment_end 3, session_pass_endings_queue 1'),
  ('e.workspace_id', 'session_generate 4'),
  ('p_r.workspace_id', 'session_join_audit 1, session_join_notice 1, session_join_request_sessions 1'),
  ('p_b.workspace_id', 'session_notice 1, session_reminder_enqueue 1'),
  ('p_n.workspace_id', 'session_notice_drop_reason 5, session_room_notice_drop_reason 1'),
  ('v_pp.workspace_id', 'session_place_purchase_lapse 3, session_place_purchases_follow 2'),
  ('h.workspace_id', 'session_room_hire_deadline_kept 1, session_room_hire_late_open 1'),
  ('r.workspace_id', 'session_room_notice 1'),
  ('v_r.workspace_id', 'session_room_reservation_release 2'),
  ('v_n.workspace_id', 'session_withdrawal_follow 1')
  ) t(moment, functions) loop
    perform pg_temp.on_business_time(r.moment, r.functions);
  end loop;
end
$classes$;
-- Only the three functions that write the timetable ask for the horizon, no app does: like the day of a business it is the server's to ask.
select pg_temp.patch('session_horizon', array[['(now() at time zone w.timezone)::date', 'public.workspace_today(p_workspace_id)']]);
revoke execute on function public.session_horizon(uuid) from public, anon, authenticated;
select pg_temp.by_line('class_buy_v1', 'p_workspace', 2, 'gen_random_uuid\(\), actor, actor', 1, 'a link of access');
-- the answer of a provider is waited for in real time
select pg_temp.by_line('session_notice_answers', '', 0, 'now\(\)', 2, 'the sending by a provider');
-- Who asks from outside keeps the answer for some seconds and is counted by the minute; only what is past is a question to the business.
select pg_temp.patch('public_availability_read', array[
  [$a$v_now timestamptz := now();$a$, $a$v_now timestamptz := now(); -- real time: how long an answer counts, and who asks how often$a$],
  [$a$p_from < v_now - $a$, $a$p_from < public.business_now(p_workspace) - $a$]]);
-- A moment that the caller leaves out: the row knows whose it is.
select pg_temp.patch('session_sale_called_off', array[['DEFAULT now()', 'DEFAULT NULL::timestamp with time zone']]);
select pg_temp.patch('session_sale_row', array[
  ['DEFAULT now()', 'DEFAULT NULL::timestamp with time zone'],
  ['p_basis, p_at', 'p_basis, coalesce(p_at, public.business_now(p_workspace_id))'],
  ['(p_at at time zone', '(coalesce(p_at, public.business_now(p_workspace_id)) at time zone']]);

select public.set_deskilo_schema_version(1539);
