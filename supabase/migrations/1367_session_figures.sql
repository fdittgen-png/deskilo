-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (the registry restated with five more figures, the batch patched, new functions beside them; nothing stored changes.
-- An app of the last release asks for none of the five and reads every other answer as before)
--
-- How full the classes were and who came, for an exact period: sessions.fill_rate, sessions.attendance,
-- sessions.no_shows, sessions.late_cancellations and sessions.waiting_length, whole or cut by service, room, day of the
-- week, hour or teacher, and the classes behind each figure.
--
-- What is counted. A class held: over (or completed), never called off, a draft or an appointment. An appointment offers
-- one person one hour and is made when somebody asks for it, so it has no places that could stay empty.
--
-- What proves each count, always at the moment the class began:
--   offered            sessions.capacity
--   taken              a place standing at the start: the booking's state booked, held, attended or no_show; and one the
--                      business took back only afterwards (cancelled_at at or after the start, cancelled_side business,
--                      with a cancel_deadline, which only a place that was given has). Besides these every late
--                      cancellation whose place nobody took.
--   came, not come     state attended, state no_show. Until somebody marks a place it is neither, and counted as open.
--   late cancellation  cancelled_late with cancelled_at. It is refilled by a place given in the same class after it, one
--                      for one in the order of time. A place was given when it was asked for (created_datetime); for a
--                      person who moved up from the waiting list, when the place they got was cancelled: the answer kept
--                      with that cancellation (session_requests.outcome) names them.
--   waiting            state waiting, which nothing changes after the start; and who left the list only afterwards
--                      (cancelled without ever having had a cancel_deadline).
-- Not recorded: when somebody moved up because a place held for another person lapsed, or because the class got more
-- places. Then the class itself decides: places taken and late cancellations together never exceed the places offered.
--
-- More people than places happens only by hand, when a class is made smaller after it was booked. Then taken is above
-- offered and the class is more than full: the figure says what was, and is not cut to 100 %.
--
-- Teachers. The figure of one teacher is a figure about a person: it asks for viewPersonalData, and the teacher needs as
-- many different customers in the period as the registry's min_cohort says. Teachers below that are put together as
-- "others", with the next smallest until there are two of them and enough customers. That is decided once for the whole
-- period, whatever the cut or the filter, so the others cannot be told apart by asking differently.
--
-- Refusals: 42501 for a reader without the right and for an assistant's token; DKN01 while the business has no classes,
-- and for a teacher's figure without viewPersonalData, which the batch refuses with its own 42501; DKO14 for a period, a
-- cut or a filter that does not exist.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- ── the registry ────────────────────────────────────────────────────────────────────────────────────────
-- restates 1361: five more figures
create or replace function public.kpi_registry()
returns jsonb language sql immutable set search_path = public as $$
  select '{"capacity.seat_utilisation":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"reservation_time","coverage":"recorded_history","disclosure":"aggregate_operational","permissions":["viewAnalytics"]},"finance.invoiced":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.collected":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"payment_matched_at","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.ap_outstanding":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"period_end","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.member_reimbursements_due":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"period_end","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.pending_reviews":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.recorded_outflows":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"payment_reported_paid","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.operating_costs":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"assets.acquisitions":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.recorded_contribution":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"assets.book_depreciation":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"book_value_period","coverage":"confirmed_values","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.contribution_after_depreciation":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"confirmed_values","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.unbilled_commitments":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"occurrence_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"finance.cost_allocation":{"version":2,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.forecast_outflows":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"period_end","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"people.active_memberships_current":{"version":2,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics"]},"sales.overdue_receivables":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"operations.pending_actions_current":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics"]},"sessions.places_booked_ahead":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewRoster"]},"sessions.passes_ending":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics","manageServices"]},"sessions.fill_rate":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"session_time","coverage":"recorded_history","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewRoster"],"min_cohort":5},"sessions.attendance":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"session_time","coverage":"recorded_history","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewRoster"],"min_cohort":5},"sessions.no_shows":{"version":1,"unit":"count","aggregation":"sum","date_basis":"session_time","coverage":"recorded_history","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewRoster"],"min_cohort":5},"sessions.late_cancellations":{"version":1,"unit":"count","aggregation":"sum","date_basis":"session_time","coverage":"recorded_history","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewRoster"],"min_cohort":5},"sessions.waiting_length":{"version":1,"unit":"count","aggregation":"sum","date_basis":"session_time","coverage":"recorded_history","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewRoster"],"min_cohort":5},"customers.payment_behaviour":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"invoice_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"customers.dunning_load":{"version":1,"unit":"count","aggregation":"sum","date_basis":"invoice_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"customers.credit_and_writeoff":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"customers.concentration":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.spend":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.category_spend":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.payment_punctuality":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"payable_due","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.billing_lag":{"version":1,"unit":"days","aggregation":"ratio_of_sums","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"vendors.delivery":{"version":1,"unit":"percent","aggregation":"ratio_of_sums","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.revenue_by_kind":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.revenue_by_service":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.room_margin":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"items.unit_prices":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"items.product_margin":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"invoice_month","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"items.vendor_margin":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"document_date","coverage":"current_records","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.bank_inflows":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"bank_booking_date","coverage":"statement_periods","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.bank_outflows":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"bank_booking_date","coverage":"statement_periods","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"cash.bank_unallocated":{"version":1,"unit":"currency_minor","aggregation":"sum","date_basis":"bank_booking_date","coverage":"statement_periods","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.open_receivables":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.counter_today":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sales.open_quotes":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"purchases.open_payables":{"version":1,"unit":"currency_minor","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"financial","permissions":["viewAnalytics","viewFinances"]},"sessions.appointments_ahead":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewRoster"]},"stock.below_minimum":{"version":1,"unit":"count","aggregation":"last_at_cutoff","date_basis":"current_state","coverage":"current_state_only","disclosure":"aggregate_operational","permissions":["viewAnalytics","viewStock"]}}'::jsonb;
$$;
revoke execute on function public.kpi_registry() from public, anon;
grant execute on function public.kpi_registry() to authenticated;

-- ── one row per class held ──────────────────────────────────────────────────────────────────────────────
-- Every figure and every list of rows reads this and nothing else. `people` are the customers behind the counts: they
-- are here to count how many there were, and never leave the server.
create or replace function public.session_kpi_facts(p_workspace_id uuid, p_from timestamptz, p_to timestamptz)
returns table (session_id uuid, service_id uuid, room_id uuid, starts_at timestamptz, ends_at timestamptz, weekday int, hour int,
               teachers uuid[], offered int, taken int, came int, not_come int, attendance_open int, late_not_refilled int,
               waiting int, people uuid[])
language sql stable security definer set search_path = public as $$
  with held as materialized (
    select s.id, s.service_id, s.room_id, s.starts_at, s.ends_at, s.capacity,
           s.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC') as local_start
      from public.sessions s join public.workspaces w on w.id = s.workspace_id
     where s.workspace_id = p_workspace_id and s.starts_at >= p_from and s.starts_at < p_to and s.origin <> 'appointment'
       and (s.state = 'completed' or (s.state = 'scheduled' and s.ends_at <= now()))
  ), booked as materialized (
    select b.id, b.session_id, b.member_id, b.state, b.cancelled_at, b.created_datetime,
           case when b.state in ('booked', 'held', 'attended', 'no_show') then 'standing'
                when b.state = 'waiting' then 'waiting'
                when b.state <> 'cancelled' then null
                when b.cancelled_late then 'late'
                when b.cancelled_at < h.starts_at or b.created_datetime >= h.starts_at then null
                when b.cancel_deadline is null then 'waiting'
                when b.cancelled_side = 'business' then 'standing' end as part
      from held h join public.session_bookings b on b.workspace_id = p_workspace_id and b.session_id = h.id
  ), moved_up as (
    -- the cancellation that made room, and who got the place
    select r.outcome ->> 'promoted' as booking_id, min(c.cancelled_at) as at
      from booked c join public.session_requests r
        on r.workspace_id = p_workspace_id and r.operation = 'cancel' and r.outcome ->> 'booking_id' = c.id::text
     where c.state = 'cancelled' and r.outcome ->> 'promoted' is not null
     group by 1
  ), steps as (
    -- a late cancellation leaves a place, a place given takes one back; of the places given only those still in the count
    select b.session_id, b.cancelled_at as at, 1 as step from booked b where b.part = 'late'
    union all
    select b.session_id, coalesce(m.at, b.created_datetime), -1
      from booked b left join moved_up m on m.booking_id = b.id::text where b.part in ('standing', 'late')
  ), running as (
    -- of one moment the cancellation comes first: who moves up does so in the same moment
    select x.session_id, x.step, sum(x.step) over (partition by x.session_id order by x.at, x.step desc rows unbounded preceding) as level
      from steps x
  ), left_empty as (
    -- what is left of the late cancellations when each place given took one back if there was one
    select r.session_id, sum(r.step) - least(0, min(r.level)) as places from running r group by 1
  )
  select h.id, h.service_id, h.room_id, h.starts_at, h.ends_at, extract(isodow from h.local_start)::int, extract(hour from h.local_start)::int,
         array(select g.practitioner_id from public.session_given_by(h.id) g order by g.position),
         h.capacity, c.standing + l.late, c.came, c.not_come, c.attendance_open, l.late, c.waiting, c.people
    from held h
    cross join lateral (
      select count(*) filter (where b.part = 'standing')::int as standing,
             count(*) filter (where b.state = 'attended')::int as came,
             count(*) filter (where b.state = 'no_show')::int as not_come,
             count(*) filter (where b.state in ('booked', 'held'))::int as attendance_open,
             count(*) filter (where b.part = 'waiting')::int as waiting,
             coalesce(array_agg(distinct b.member_id) filter (where b.part is not null), '{}') as people
        from booked b where b.session_id = h.id) c
    left join left_empty e on e.session_id = h.id
    cross join lateral (select least(coalesce(e.places, 0), greatest(h.capacity - c.standing, 0))::int as late) l
$$;
comment on function public.session_kpi_facts(uuid, timestamptz, timestamptz) is
  'One row per class held that starts in the period: places offered and taken, who came, who waited. The one source of the figures on classes.';
revoke execute on function public.session_kpi_facts(uuid, timestamptz, timestamptz) from public, anon, authenticated;

-- ── the same rows, filtered, with the teachers as a reader may see them ─────────────────────────────────
create or replace function public.session_kpi_scope(p_workspace_id uuid, p_from timestamptz, p_to timestamptz, p_filter_by text, p_filter_value text)
returns table (session_id uuid, service_id uuid, room_id uuid, starts_at timestamptz, ends_at timestamptz, weekday int, hour int,
               teachers uuid[], teacher_keys text[], offered int, taken int, came int, not_come int, attendance_open int,
               late_not_refilled int, waiting int)
language sql stable security definer set search_path = public as $$
  with f as materialized (
    select * from public.session_kpi_facts(p_workspace_id, p_from, p_to)
  ), rule as (
    select (public.kpi_registry() #>> '{sessions.fill_rate,min_cohort}')::int as smallest
  ), customers as (
    select t.id as teacher, p.id as person from f cross join unnest(f.teachers) t(id) left join lateral unnest(f.people) p(id) on true
  ), ranked as (
    select c.teacher, count(distinct c.person) as people, row_number() over (order by count(distinct c.person), c.teacher) as n
      from customers c group by c.teacher
  ), few as (
    select count(*) filter (where r.people < rule.smallest) as n, count(*) as teachers from rule left join ranked r on true
  ), together as (
    -- how many of the smallest stand as "others": none, or at least two with enough customers between them, or everybody
    select case when few.n = 0 then 0 else coalesce((
             select min(r.n) from ranked r where r.n >= few.n
                and (select count(distinct c.person) from customers c join ranked q on q.teacher = c.teacher where q.n <= r.n) >= rule.smallest),
             few.teachers) end as n
      from few cross join rule
  ), named as (
    select f.*, coalesce((select array_agg(distinct case when r.n > together.n then r.teacher::text else 'others' end)
                            from ranked r cross join together where r.teacher = any (f.teachers)), array['none']) as teacher_keys
      from f
  )
  select n.session_id, n.service_id, n.room_id, n.starts_at, n.ends_at, n.weekday, n.hour, n.teachers, n.teacher_keys,
         n.offered, n.taken, n.came, n.not_come, n.attendance_open, n.late_not_refilled, n.waiting
    from named n
   where p_filter_by is null
      or p_filter_value = any (case p_filter_by when 'service' then array[n.service_id::text]
                                                when 'room' then array[coalesce(n.room_id::text, 'none')]
                                                when 'weekday' then array[n.weekday::text]
                                                when 'hour' then array[n.hour::text]
                                                when 'practitioner' then n.teacher_keys end)
$$;
comment on function public.session_kpi_scope(uuid, timestamptz, timestamptz, text, text) is
  'The classes held in the period under one filter; teachers with too few customers stand together as "others".';
revoke execute on function public.session_kpi_scope(uuid, timestamptz, timestamptz, text, text) from public, anon, authenticated;

-- ── who may ask, and what can be asked ──────────────────────────────────────────────────────────────────
create or replace function public.require_session_figures(p_workspace_id uuid, p_from timestamptz, p_to timestamptz, p_cut text, p_filter_by text, p_filter_value text)
returns void language plpgsql stable security definer set search_path = public as $$
declare
  c_dimensions constant text[] := array['service', 'room', 'weekday', 'hour', 'practitioner'];
  v_month constant text := to_char(now(), 'YYYY-MM');
  -- the longest exact period is the one of the figure on places
  v_days constant int := (public.setting_value(null, 'kpi.capacity_range_days') #>> '{}')::int;
begin
  -- the reader and the Overview, as every figure of the Overview asks for them; the month is only there to be a valid one
  perform public.kpi_overview_scope(p_workspace_id, 'sessions.' || k, v_month, v_month)
     from unnest(array['fill_rate', 'attendance', 'no_shows', 'late_cancellations', 'waiting_length']) k;
  perform public.require_class_figure(p_workspace_id, 'sessions.fill_rate');
  if 'practitioner' in (coalesce(p_cut, ''), coalesce(p_filter_by, ''))
     and public.has_permission(p_workspace_id, 'viewPersonalData') is not true then
    perform public.refuse('DKN01', null, 'the figures of a teacher ask for the right to the people');
  end if;
  if p_from is null or p_to is null or p_to <= p_from then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'a period is [from, to) with from < to');
  end if;
  if p_to - p_from > make_interval(days => v_days) then
    perform public.refuse('DKO14', jsonb_build_object('reason', 'span', 'max', v_days), 'the period is too long');
  end if;
  if p_cut <> all (c_dimensions) or p_filter_by <> all (c_dimensions) or (p_filter_by is null) <> (p_filter_value is null) then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb,
                          'the figures on classes are cut and filtered by service, room, weekday, hour or practitioner');
  end if;
end
$$;
comment on function public.require_session_figures(uuid, timestamptz, timestamptz, text, text, text) is
  'Refuses a question on the classes held: the reader''s rights, the functions of the business, the period, the cut and the filter.';
revoke execute on function public.require_session_figures(uuid, timestamptz, timestamptz, text, text, text) from public, anon, authenticated;

-- Whether a filter names a teacher, or the others, whose group is too small to be answered alone.
create or replace function public.session_kpi_withheld(p_workspace_id uuid, p_from timestamptz, p_to timestamptz, p_filter_by text, p_filter_value text)
returns boolean language sql stable security definer set search_path = public as $$
  select p_filter_by is not distinct from 'practitioner' and coalesce((
    select case when p_filter_value = 'others' then bool_and(s.teacher_keys <@ array['others', 'none'])
                else bool_or(p_filter_value = any (s.teachers::text[]) and not p_filter_value = any (s.teacher_keys)) end
      from public.session_kpi_scope(p_workspace_id, p_from, p_to, null, null) s), false)
$$;
comment on function public.session_kpi_withheld(uuid, timestamptz, timestamptz, text, text) is
  'Whether the group a filter names is too small to be answered.';
revoke execute on function public.session_kpi_withheld(uuid, timestamptz, timestamptz, text, text) from public, anon, authenticated;

-- The five figures of a group of classes, each as what is above and what is below the line. Below is 0 where there is
-- nothing to speak of: that is "none", not 0. The three counts stand over the classes they were counted in.
create or replace function public.session_kpi_figures(p_sessions bigint, p_offered bigint, p_taken bigint, p_came bigint, p_not_come bigint,
                                                      p_marked bigint, p_late bigint, p_waiting bigint)
returns jsonb language sql immutable set search_path = public as $$
  select jsonb_build_object(
    'sessions', p_sessions,
    'figures', jsonb_build_object(
      'sessions.fill_rate', jsonb_build_object('numerator', coalesce(p_taken, 0), 'denominator', coalesce(p_offered, 0)),
      'sessions.attendance', jsonb_build_object('numerator', coalesce(p_came, 0), 'denominator', coalesce(p_came + p_not_come, 0)),
      'sessions.no_shows', jsonb_build_object('numerator', coalesce(p_not_come, 0), 'denominator', p_marked),
      'sessions.late_cancellations', jsonb_build_object('numerator', coalesce(p_late, 0), 'denominator', p_sessions),
      'sessions.waiting_length', jsonb_build_object('numerator', coalesce(p_waiting, 0), 'denominator', p_sessions)))
$$;
comment on function public.session_kpi_figures(bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint) is
  'The five figures of a group of classes, each with its numerator and denominator.';
revoke execute on function public.session_kpi_figures(bigint, bigint, bigint, bigint, bigint, bigint, bigint, bigint) from public, anon, authenticated;

-- ── the figures ─────────────────────────────────────────────────────────────────────────────────────────
create or replace function public.kpi_sessions(p_workspace_id uuid, p_from timestamptz, p_to timestamptz, p_cut text default null,
                                               p_filter_by text default null, p_filter_value text default null)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_withheld boolean;
  v_answer jsonb; v_whole jsonb; v_parts jsonb; v_others jsonb;
  v_open bigint; v_overlap boolean;
  v_quality text[] := '{}'; v_reasons text[] := '{}';
begin
  perform public.require_session_figures(p_workspace_id, p_from, p_to, p_cut, p_filter_by, p_filter_value);
  v_answer := jsonb_build_object(
    'kpi', 'sessions.held', 'version', 1, 'from', p_from, 'to', p_to,
    'timezone', (select coalesce(nullif(w.timezone, ''), 'UTC') from public.workspaces w where w.id = p_workspace_id),
    'cut', p_cut, 'filter_by', p_filter_by, 'filter_value', p_filter_value, 'computed_at', now());
  v_withheld := public.session_kpi_withheld(p_workspace_id, p_from, p_to, p_filter_by, p_filter_value);
  if v_withheld then
    return v_answer || '{"sessions": null, "figures": {}, "parts": [], "others": null, "parts_overlap": false,
                         "quality": ["unavailable"], "reasons": ["group_too_small"]}'::jsonb;
  end if;
  with s as materialized (
    select x.*, x.came + x.not_come > 0 or x.attendance_open = 0 as marked
      from public.session_kpi_scope(p_workspace_id, p_from, p_to, p_filter_by, p_filter_value) x
  ), placed as (
    select k.key, s.* from s cross join lateral unnest(
      case p_cut when 'service' then array[s.service_id::text]
                 when 'room' then array[coalesce(s.room_id::text, 'none')]
                 when 'weekday' then array[s.weekday::text]
                 when 'hour' then array[s.hour::text]
                 when 'practitioner' then s.teacher_keys end) k(key)
  ), parts as (
    select p.key,
           case p_cut when 'service' then (select v.name from public.services v where v.workspace_id = p_workspace_id and v.id::text = p.key)
                      when 'room' then (select r.name from public.session_rooms r where r.workspace_id = p_workspace_id and r.id::text = p.key)
                      when 'practitioner' then (select t.display_name from public.session_practitioners t where t.workspace_id = p_workspace_id and t.id::text = p.key)
           end as name,
           public.session_kpi_figures(count(*), sum(p.offered), sum(p.taken), sum(p.came), sum(p.not_come),
                                      count(*) filter (where p.marked), sum(p.late_not_refilled), sum(p.waiting)) as figures
      from placed p group by p.key
  )
  select (select public.session_kpi_figures(count(*), sum(s.offered), sum(s.taken), sum(s.came), sum(s.not_come),
                                            count(*) filter (where s.marked), sum(s.late_not_refilled), sum(s.waiting)) from s),
         (select coalesce(sum(s.attendance_open), 0) from s),
         (select coalesce(jsonb_agg(jsonb_build_object('key', q.key, 'name', coalesce(q.name, '')) || q.figures
                                    order by case when p_cut in ('weekday', 'hour') then q.key::int end, q.name nulls last, q.key), '[]'::jsonb)
            from parts q where q.key <> 'others'),
         (select q.figures from parts q where q.key = 'others'),
         p_cut is not distinct from 'practitioner' and exists (select 1 from s where cardinality(s.teacher_keys) > 1)
    into v_whole, v_open, v_parts, v_others, v_overlap;
  if (v_whole ->> 'sessions')::int = 0 then
    v_quality := v_quality || 'not_applicable'::text;
    v_reasons := v_reasons || 'nothing_offered'::text;
  end if;
  if v_open > 0 then
    v_quality := v_quality || 'partial'::text;
    v_reasons := v_reasons || 'attendance_open'::text;
  end if;
  if p_to > now() then
    v_quality := case when 'partial' = any (v_quality) then v_quality else v_quality || 'partial'::text end;
    v_reasons := v_reasons || 'period_not_over'::text;
  end if;
  if v_others is not null then
    v_reasons := v_reasons || 'group_too_small'::text;
    -- everybody stands among the others: then "others" would be one small group under another name
    if public.session_kpi_withheld(p_workspace_id, p_from, p_to, 'practitioner', 'others') then
      v_others := null;
    end if;
  end if;
  return v_answer || v_whole || jsonb_build_object('parts', v_parts, 'others', v_others, 'parts_overlap', v_overlap,
    'quality', to_jsonb(v_quality), 'reasons', to_jsonb(v_reasons));
end
$$;
comment on function public.kpi_sessions(uuid, timestamptz, timestamptz, text, text, text) is
  'How full the classes held in an exact period were and who came, whole or by service, room, day of the week, hour or teacher.';
revoke execute on function public.kpi_sessions(uuid, timestamptz, timestamptz, text, text, text) from public, anon;
grant execute on function public.kpi_sessions(uuid, timestamptz, timestamptz, text, text, text) to authenticated;

-- ── the classes behind a figure ─────────────────────────────────────────────────────────────────────────
-- In the order of time, page by page. No customer stands in it; a teacher only for who may read the people, and never one
-- who stands among the others.
create or replace function public.kpi_session_rows_v1(p_workspace_id uuid, p_from timestamptz, p_to timestamptz, p_filter_by text default null,
                                                      p_filter_value text default null, p_after_starts timestamptz default null,
                                                      p_after_id uuid default null, p_limit int default 100)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_limit int := least(greatest(coalesce(p_limit, 100), 1), 200);
  v_people boolean;
  v_rows jsonb;
  v_next jsonb;
begin
  perform public.require_session_figures(p_workspace_id, p_from, p_to, null, p_filter_by, p_filter_value);
  if (p_after_starts is null) <> (p_after_id is null) then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'a page goes on after a start and an id');
  end if;
  if public.session_kpi_withheld(p_workspace_id, p_from, p_to, p_filter_by, p_filter_value) then
    return '{"rows": [], "next": null, "withheld": true}'::jsonb;
  end if;
  v_people := coalesce(public.has_permission(p_workspace_id, 'viewPersonalData'), false);
  with page as (
    select s.*, row_number() over (order by s.starts_at, s.session_id) as n
      from public.session_kpi_scope(p_workspace_id, p_from, p_to, p_filter_by, p_filter_value) s
     where p_after_starts is null or (s.starts_at, s.session_id) > (p_after_starts, p_after_id)
     order by s.starts_at, s.session_id limit v_limit + 1
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'session_id', p.session_id, 'starts_at', p.starts_at, 'ends_at', p.ends_at,
           'service_id', p.service_id, 'service', coalesce(v.name, ''), 'room_id', p.room_id, 'room', coalesce(r.name, ''),
           'offered', p.offered, 'taken', p.taken, 'came', p.came, 'not_come', p.not_come, 'attendance_open', p.attendance_open,
           'late_cancellations', p.late_not_refilled, 'waiting', p.waiting)
           || case when v_people then jsonb_build_object(
                'teachers', (select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'name', t.display_name) order by o.n), '[]'::jsonb)
                               from unnest(p.teachers) with ordinality o(id, n)
                               join public.session_practitioners t on t.workspace_id = p_workspace_id and t.id = o.id
                              where t.id::text = any (p.teacher_keys)),
                'teachers_withheld', 'others' = any (p.teacher_keys)) else '{}'::jsonb end
           order by p.n) filter (where p.n <= v_limit), '[]'::jsonb),
         case when count(*) > v_limit then
           (jsonb_agg(jsonb_build_object('starts_at', p.starts_at, 'id', p.session_id)) filter (where p.n = v_limit)) -> 0 end
    into v_rows, v_next
    from page p
    left join public.services v on v.workspace_id = p_workspace_id and v.id = p.service_id
    left join public.session_rooms r on r.workspace_id = p_workspace_id and r.id = p.room_id;
  return jsonb_build_object('rows', v_rows, 'next', v_next, 'withheld', false);
end
$$;
comment on function public.kpi_session_rows_v1(uuid, timestamptz, timestamptz, text, text, timestamptz, uuid, int) is
  'The classes behind the figures of kpi_sessions, each with its counts, page by page.';
revoke execute on function public.kpi_session_rows_v1(uuid, timestamptz, timestamptz, text, text, timestamptz, uuid, int) from public, anon;
grant execute on function public.kpi_session_rows_v1(uuid, timestamptz, timestamptz, text, text, timestamptz, uuid, int) to authenticated;

-- ── through the batch ───────────────────────────────────────────────────────────────────────────────────
do $patch$
declare
  v_def text := pg_get_functiondef('public.bi_query_batch_v1(uuid, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$"stock.below_minimum": "kpi_stock_below_minimum"$o$, $n$"stock.below_minimum": "kpi_stock_below_minimum",
    "sessions.fill_rate": "kpi_sessions",
    "sessions.attendance": "kpi_sessions",
    "sessions.no_shows": "kpi_sessions",
    "sessions.late_cancellations": "kpi_sessions",
    "sessions.waiting_length": "kpi_sessions"$n$);
  -- a teacher's figure asks for a second right, judged with the first ones: before anything is computed
  v_def := pg_temp.anchor_replace(v_def, $o$    if public.mcp_is_delegated() or not public.kpi_readable(p_workspace_id, v_metric) then$o$,
    $n$    if public.mcp_is_delegated() or not public.kpi_readable(p_workspace_id, v_metric)
       or (public.has_permission(p_workspace_id, 'viewPersonalData') is not true
           and exists (select 1 from jsonb_array_elements(p_requests) e
                        where e ->> 'metric_id' = v_metric and e ->> 'function' = 'kpi_sessions'
                          and 'practitioner' in (coalesce(e ->> 'cut', ''), coalesce(e ->> 'filter_by', '')))) then$n$);
  -- an exact period like the figure on places, not whole months
  v_def := pg_temp.anchor_replace(v_def, $o$v_res := public.kpi_stock_below_minimum(p_workspace_id, r ->> 'from_month', r ->> 'to_month');$o$,
    $n$v_res := public.kpi_stock_below_minimum(p_workspace_id, r ->> 'from_month', r ->> 'to_month');
        when 'kpi_sessions' then
          v_res := public.kpi_sessions(
            p_workspace_id, (r ->> 'from')::timestamptz, (r ->> 'to')::timestamptz, nullif(r ->> 'cut', ''),
            nullif(r ->> 'filter_by', ''), nullif(r ->> 'filter_value', ''));$n$);
  if v_def is null then raise exception 'bi_query_batch_v1 is not as expected' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

-- ── a saved report may name what the five are cut and filtered by ────────────────────────────────────────
-- Read again with the reader's own rights whenever the report is opened: the name of a cut opens nothing.
-- restates 0588
create or replace function public.bi_report_dimensions()
returns text[] language sql immutable set search_path = public as $fn$
  select array['level', 'resource', 'service', 'room', 'weekday', 'hour', 'practitioner']::text[];
$fn$;
revoke execute on function public.bi_report_dimensions() from public, anon;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1367);
