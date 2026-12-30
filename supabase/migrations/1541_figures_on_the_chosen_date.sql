-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- Figures, overviews, waiting lists and what is left of a test business follow its chosen date: what "this month", "up to today", "overdue"
-- or "not over yet" means is asked for the time of the business, and an overview of several businesses takes for each line the time of
-- that business. For a business without a chosen date business_now is now(), so nothing of it changes.

-- What a function asks for: every now() of it becomes the time of its business. The number of places is part of the line: a function
-- that somebody changed meanwhile stops here instead of being changed in half. p_once: asked once for a query over many rows.
create or replace function pg_temp.figures_time(p_moment text, p_functions text, p_once boolean) returns void language plpgsql as $fn$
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
    execute replace(v_def, 'now()', case when p_once then '(select public.business_now(' || p_moment || '))' else 'public.business_now(' || p_moment || ')' end);
  end loop;
end
$fn$;
revoke execute on function pg_temp.figures_time(text, text, boolean) from public, anon;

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

-- Puts the day of the business where a function read the real moment of the row p_alias.
create or replace function pg_temp.happened(p_function text, p_alias text, p_places integer, p_column text default null) returns void language plpgsql as $fn$
declare
  v text;
  v_old text := '\m' || p_alias || '\.created_datetime\M';
begin
  select pg_get_functiondef(p.oid) into strict v from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = p_function and p.prosrc ~ v_old;
  if (select count(*) from regexp_matches(v, v_old, 'g')) <> p_places then
    raise exception '%: not % places that read the moment of %', p_function, p_places, p_alias using errcode = 'DKG11';
  end if;
  execute regexp_replace(v, v_old, case when p_column is null then format('coalesce(%1$s.happened_at, %1$s.created_datetime)', p_alias) else p_alias || '.' || p_column end, 'g');
end
$fn$;
revoke execute on function pg_temp.happened(text, text, integer, text) from public, anon;

-- ── 1. the figures ───────────────────────────────────────────────────────────────────────────────────────────────────
do $figures$
declare r record;
begin
  for r in select * from (values
    ('p_workspace_id', 'kpi_bank_movements 2, kpi_capacity_open 1, kpi_class_places 1, kpi_cost_allocation 2, kpi_costs_summary 3, kpi_customer_quality 4, kpi_finance_summary 2, kpi_item_margins 2, kpi_memberships_current 1, kpi_overdue_receivables 2, kpi_overview_scope 1, kpi_passes_ending 1, kpi_pending_actions_current 1, kpi_project_hours 1, kpi_project_margin 1, kpi_purchases_summary 2, kpi_sales_quality 2, kpi_seat_capacity 3, kpi_session_sales 2, kpi_sessions 2, kpi_vendor_quality 3, small_business_turnover_of 1', false),
    ('p_workspace_id', 'calendar_items 1, ensure_usage_records 1, site_figures_v1 3, usage_records_read_v1 1', true),
    ('w', 'project_overview 1', true),
    ('v_rec.workspace_id', 'apply_usage_correction 1, request_usage_correction 1, request_usage_record_delete 1', false),
    -- each line of an overview of several businesses by the date of its own business
    ('v_ws.id', 'my_businesses_summary_v1 2', false)
  ) t(moment, functions, once) loop
    perform pg_temp.figures_time(r.moment, r.functions, r.once);
  end loop;
end
$figures$;
-- The figure that several overviews build on knows no business; what it is counted for says at what time.
select pg_temp.patch('kpi_overview_scope', array[[$a$'currency', upper(coalesce(v_currency, '')), 'timezone', v_tz,$a$, $a$'at', public.business_now(p_workspace_id), 'currency', upper(coalesce(v_currency, '')), 'timezone', v_tz,$a$]]);
select pg_temp.patch('overview_count_figure', array[[$a$'computed_at', now())$a$, $a$'computed_at', coalesce((p_scope ->> 'at')::timestamptz, now())) -- real time: a count for no business$a$]]);
-- A sum over the houses of an organisation is of the latest day of those in it, the answer as a whole of the day of the head.
select pg_temp.patch('organisation_overview_v1', array[
  [$a$'as_of', now()))$a$, $a$'as_of', coalesce((select max((h -> 'figures' -> 'overdue' ->> 'as_of')::timestamptz) from jsonb_array_elements(v_houses) h where h ->> 'currency' = t.key), public.business_now(v_head))))$a$],
  [$a$'computed_at', now());$a$, $a$'computed_at', public.business_now(v_head));$a$]]);

-- ── 2. since when a seat and the opening hours are as they are ───────────────────────────────────────────────────────
create trigger a0_business_time before insert on public.analytics_history for each row when (coalesce(current_setting('deskilo.clock', true), '') <> '-') execute function public.business_time_stamp('since');
-- A chosen date also goes back. What was kept for later days then gives way to what is true from now on; without that two spans of one
-- seat would lie over each other, and the seat could not be saved.
select pg_temp.patch('analytics_seat_reopen', array[
  [E'AS $function$\nbegin\n', E'AS $function$\ndeclare\n  v_business uuid := coalesce((select s.workspace_id from public.seats s where s.id = p_seat_id), (select h.workspace_id from public.seat_history h where h.seat_id = p_seat_id limit 1));\n  v_now timestamptz := public.business_now(v_business);\n  v_dated boolean := public.workspace_was_dated(v_business);\nbegin\n'],
  ['upper_inf(valid) and lower(valid) >= now()', '(upper_inf(valid) or v_dated) and lower(valid) >= v_now'],
  ['tstzrange(lower(valid), now(), ', 'tstzrange(lower(valid), v_now, '],
  ['and upper_inf(valid);', 'and (upper_inf(valid) or v_dated and upper(valid) > v_now);'],
  ['tstzrange(now(), null', 'tstzrange(v_now, null']]);
select pg_temp.patch('analytics_workspace_changed', array[
  ['  v_new record; v_old record;', E'  v_new record; v_old record;\n  v_now timestamptz := public.business_now(new.id);\n  v_dated boolean := public.workspace_was_dated(new.id);'],
  ['(new.id, now())', '(new.id, v_now)'],
  ['upper_inf(valid) and lower(valid) >= now()', '(upper_inf(valid) or v_dated) and lower(valid) >= v_now'],
  ['tstzrange(lower(valid), now(), ', 'tstzrange(lower(valid), v_now, '],
  ['and upper_inf(valid);', 'and (upper_inf(valid) or v_dated and upper(valid) > v_now);'],
  ['tstzrange(now(), null', 'tstzrange(v_now, null']]);

-- ── 3. members, waiting lists and decisions ──────────────────────────────────────────────────────────────────────────
do $rest$
declare r record;
begin
  for r in select * from (values
    -- the examples of a business and the public holidays of a template begin with the day of the business they are for
    ('p_workspace_id', 'business_first_run 1, create_sample_data 4, sweep_pending_events 8, template_snapshot 1'),
    ('new.workspace_id', 'member_left_requests_go_on 1'),
    ('v_c.workspace_id', 'member_term_changes_decided 2'),
    ('e.workspace_id', 'my_waiting_v1 1')
  ) t(moment, functions) loop
    perform pg_temp.figures_time(r.moment, r.functions, false);
  end loop;
end
$rest$;
-- It runs with the rights of who reads: the time of the business comes from the function every member may ask.
select pg_temp.patch('workspace_waiting_v1', array[
  ['b.offered_until > now()', $a$b.offered_until > (select (public.workspace_clock_v1(p_workspace_id) ->> 'now')::timestamptz)$a$],
  [$a$'since', min(m.created_datetime),$a$, $a$'since', min(case when c.dated then m.joined_at else m.created_datetime end),$a$],
  ['jsonb_object_agg(m.id, m.created_datetime)', 'jsonb_object_agg(m.id, case when c.dated then m.joined_at else m.created_datetime end)'],
  [$a$from public.members m
           where m.workspace_id = p_workspace_id and m.status = 'pending'$a$, $a$from public.members m, (select (public.workspace_clock_v1(p_workspace_id) ->> 'stays_test')::boolean offset 0) c(dated)
           where m.workspace_id = p_workspace_id and m.status = 'pending'$a$]]);
-- The calendar of a person is read by a phone or another program that stands on the real day; each entry carries the day of its business.
select pg_temp.patch('me_calendar_feed_read_v1', array[
  ['make_interval(days => 60);', 'make_interval(days => 60); -- real time: the calendar that reads it stands on the real day'],
  ['make_interval(days => 300);', 'make_interval(days => 300); -- real time: the calendar that reads it stands on the real day']]);

-- ── 4. more rows that say when they happened ─────────────────────────────────────────────────────────────────────────
do $columns$
declare t text;
begin
  foreach t in array array['class_guest_keys', 'einvoice_inbox', 'level_sites', 'purchase_lines', 'session_bookings', 'session_entitlement_uses', 'session_join_requests', 'session_notes', 'session_place_purchases',
    'session_room_reservations', 'session_withdrawal_steps', 'stock_transfers'] loop
    execute format('alter table public.%I add column happened_at timestamptz', t);
    execute format('comment on column public.%I.happened_at is %L', t, 'When it happened by the chosen date of a test business. Empty in real time: then created_datetime says it.');
    execute format('create trigger a0_business_time_row before insert on public.%I for each row when (coalesce(current_setting(''deskilo.clock'', true), '''') <> ''-'') execute function public.business_moment_stamp()', t);
  end loop;
end
$columns$;
comment on column public.session_notes.happened_at is 'When it was last written by the chosen date of a test business. Empty in real time: then modified_datetime says it.';
create function public.business_moment_again() returns trigger
language plpgsql security definer set search_path to 'public' as $function$
declare
  v_moment timestamptz := public.business_now(new.workspace_id);
begin
  new.happened_at := case when v_moment <> now() then v_moment end; -- real time: the column is empty again
  return new;
end
$function$;
revoke execute on function public.business_moment_again() from public, anon, authenticated;
comment on function public.business_moment_again() is 'Says in a row that is written again when that was by the chosen date of its business; in real time it empties the column.';
create trigger a0_business_time_row_again before update of body on public.session_notes for each row execute function public.business_moment_again();
-- whether a teacher was linked before a booking is a question of the business: both days are of its date
create trigger a0_business_time before insert on public.session_practitioner_accounts for each row when (coalesce(current_setting('deskilo.clock', true), '') <> '-') execute function public.business_time_stamp('linked_at');

do $days$
declare r record;
begin
  for r in select * from (values
    ('class_purchase_terms', 'p_pp', 1), ('client_record_access_of', 'b', 2), ('floor_site_spans', 'h', 1), ('kpi_purchases_summary', 'a', 1), ('kpi_till_figures', 'f', 2),
    ('my_business_capacities_v1', 'k', 1), ('my_waiting_v1', 'i', 1), ('session_join_requests_v1', 'r', 2), ('session_notices_dispatch', 'b', 1), ('session_reminder_enqueue', 'p_b', 1),
    ('session_room_hire_quote_v1', 'v_moved', 1), ('session_room_hire_v1', 'v_r', 1), ('session_sales_earlier', 'u', 2), ('session_teacher_moved', 'b', 2), ('session_withdrawal_answer', 's', 1),
    ('workspace_waiting_v1', 't', 1)
  ) t(f, a, n) loop
    perform pg_temp.happened(r.f, r.a, r.n);
  end loop;
end
$days$;
select pg_temp.patch('kpi_item_margins', array[
  ['select l.id, l.created_datetime,', 'select l.id, coalesce(l.happened_at, l.created_datetime) as happened,'],
  [$a$'created', r.created_datetime$a$, $a$'created', r.happened$a$]]);
select pg_temp.patch('session_kpi_facts', array[
  ['b.cancelled_at, b.created_datetime,', 'b.cancelled_at, coalesce(b.happened_at, b.created_datetime) as happened,'],
  ['or b.created_datetime >= h.starts_at', 'or coalesce(b.happened_at, b.created_datetime) >= h.starts_at'],
  ['coalesce(m.at, b.created_datetime)', 'coalesce(m.at, b.happened)']]);
select pg_temp.patch('session_note_answer', array[['n.modified_datetime', 'coalesce(n.happened_at, n.modified_datetime)']]);
-- an invoice and a match have a date of the business already
select pg_temp.patch('kpi_finance_summary', array[
  ['max(i.modified_datetime)', 'case when public.workspace_was_dated(p_workspace_id) then max(i.issued_at) else max(i.modified_datetime) end'],
  ['max(mp.modified_datetime)', 'case when public.workspace_was_dated(p_workspace_id) then max(mp.matched_at) else max(mp.modified_datetime) end']]);
select pg_temp.patch('project_documents', array[
  ['o.status,o.created_datetime,', 'o.status,coalesce(o.happened_at, o.created_datetime) as happened,'],
  ['created_datetime as made', 'happened as made'],
  ['i.order_id,i.created_datetime,2', 'i.order_id,case when public.workspace_was_dated(w) then i.issued_at else i.created_datetime end,2'],
  ['i.id,n.created_datetime,3', 'i.id,case when public.workspace_was_dated(w) then n.issued_at else n.created_datetime end,3'],
  ['coalesce(o.sent_at,o.created_datetime)', 'coalesce(o.sent_at,coalesce(o.happened_at, o.created_datetime))'],
  ['null,o.created_datetime,1', 'null,coalesce(o.happened_at, o.created_datetime),1'],
  ['(d.created_datetime at time zone', '(coalesce(d.happened_at, d.created_datetime) at time zone'],
  ['end,d.created_datetime,2', 'end,coalesce(d.happened_at, d.created_datetime),2']]);

-- ── 5. what stopped a day ────────────────────────────────────────────────────────────────────────────────────────────
-- DKT06 says that a job stopped; beside it now stands the refusal of the job itself, by which a person can put the cause right.
-- audience: all row readers
alter table public.workspace_clock_days add column reason text;
comment on column public.workspace_clock_days.reason is 'The code of the job itself, where the code of the line only says that a job stopped.';
-- The record of the server keeps the kind of a failure only; a run for one business says its code as well.
select pg_temp.patch('maintenance_failure', array[
  ['public.maintenance_reason(p_sqlstate));', $a$public.maintenance_reason(p_sqlstate)) || case when public.business_job_for() is null then '{}'::jsonb else jsonb_build_object('code', p_sqlstate) end;$a$]]);
select pg_temp.patch('business_minute_run', array[
  [$a$f.e ->> 'reason' as reason into v_left$a$, $a$coalesce(f.e ->> 'code', f.e ->> 'reason') as reason into v_left$a$],
  ['select r.kind as item, r.code as reason into v_left', $a$select r.kind as item, case when r.code in ('refused', 'server_fault') then coalesce(r.detail, r.code) else r.code end as reason into v_left$a$],
  ['  v_message text;', E'  v_message text;\n  v_detail text;'],
  [$a$v_left.item, v_left.reason using errcode = 'DKT06'$a$, $a$v_left.item, v_left.reason using errcode = 'DKT06', detail = jsonb_build_object('reason', v_left.reason)::text$a$],
  ['v_message = message_text;', 'v_message = message_text, v_detail = pg_exception_detail;'],
  [$a$'at', v_at, 'code', v_code)$a$, $a$'at', v_at, 'code', v_code, 'own', case when v_code = 'DKT06' and v_detail like '{%' then v_detail::jsonb ->> 'reason' end)$a$]]);
select pg_temp.patch('workspace_day_job', array[
  ['select r.code, r.kind into v_left', $a$select r.code, r.kind, case when r.code in ('refused', 'server_fault') then coalesce(r.detail, r.code) else r.code end as own into v_left$a$],
  [$a$'code', v_left.code)$a$, $a$'code', v_left.code, 'own', v_left.own)$a$]]);
select pg_temp.patch('workspace_day_run', array[
  ['  v_detail text;', E'  v_detail text;\n  v_why text;'],
  [$a$    if v_code = 'DKT06' and v_detail like '{%' and v_detail::jsonb ? 'job' then$a$, $a$    if v_code = 'DKT06' and v_detail like '{%' then
      v_why := v_detail::jsonb ->> 'own';
    end if;
    if v_code = 'DKT06' and v_detail like '{%' and v_detail::jsonb ? 'job' then$a$],
  ['v_row.code := v_code;', 'v_row.code := v_code; v_row.reason := v_why;'],
  ['outcome, made, code, message, tries)', 'outcome, made, code, reason, message, tries)'],
  ['r.made, r.code, r.message,', 'r.made, r.code, r.reason, r.message,']]);
select pg_temp.patch('workspace_clock_v1', array[
  ['select d.day, d.job, d.code into v_stuck', 'select d.day, d.job, d.code, d.reason into v_stuck'],
  [$a$'job', v_stuck.job, 'code', v_stuck.code) end$a$, $a$'job', v_stuck.job, 'code', v_stuck.code) || case when v_stuck.reason is null then '{}'::jsonb else jsonb_build_object('reason', v_stuck.reason) end end$a$]]);

-- ── 6. a sale without a connection, and the date set back after it ───────────────────────────────────────────────────
-- Once the date of a business was changed, the time it is now says nothing about when a sale was made: the sale keeps the moment its
-- packet carries and belongs to its session. A business that never had a chosen date asks both questions as before.
select pg_temp.patch('counter_offline_sync_v1', array[
  ['  v_base numeric;', E'  v_base numeric;\n  v_dated boolean := public.workspace_was_dated(p_workspace_id);'],
  ['elsif v_at > public.business_now(p_workspace_id) then', 'elsif not v_dated and v_at > public.business_now(p_workspace_id) then'],
  ['elsif v_at < v_sess.opened_at or p_offline_since < v_sess.opened_at then', 'elsif not v_dated and (v_at < v_sess.opened_at or p_offline_since < v_sess.opened_at) then']]);

-- ── 7. what a moving business takes along ────────────────────────────────────────────────────────────────────────────
-- a guest whose row waits for the person to confirm keeps the day it was made
select pg_temp.patch('business_move_people_columns', array[[$a$array['workspace_id', 'account_id', 'member_id']$a$, $a$array['workspace_id', 'account_id', 'member_id', 'happened_at']$a$]]);

select public.set_deskilo_schema_version(1541);
