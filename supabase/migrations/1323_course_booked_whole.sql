-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- A course is set up with its timetable entry, booked whole, owed once and cancelled by the rules of a class.
--
--   * session_entry_save takes "course" (title, occurrences, price_minor) with an entry and makes or changes its series. All
--     sessions of a course are made at once, to its last one.
--   * session_course_enrol_core is the one step that books a course: for a person (session_course_book_v1, book_course_once)
--     and for an accepted request. It books every session still to come or none.
--   * The enrolment keeps the amount, the currency, the rules and the deadline it was agreed under. One made before this has
--     no amount and owes nothing.
--   * What is open, the roster, the settlement and the invoice answer for the enrolment: one amount, one invoice line.
--   * session_course_cancel_v1 gives up every session still to come; giving up or calling off the last one does the same.
--   * session_courses_v1 answers a person's courses. A session of a course is booked with its course.
--
-- Locks are taken in one order everywhere: the person, the sessions (by start), the bookings, the enrolment.

-- ── what a course and an enrolment keep ─────────────────────────────────────────────────────────────────────────────

-- audience: all row readers (the price of a course is as readable as its title)
alter table public.session_course_series
  add column price_minor bigint check (price_minor >= 0);

-- audience: all row readers (the person enrolled and whoever manages the services read what was agreed and how it was paid)
alter table public.session_enrolments
  add column price_minor bigint check (price_minor >= 0),
  add column currency text check (currency ~ '^[A-Z]{3}$'),
  add column rule_version int,
  add column cancel_deadline timestamptz,
  add column first_starts_at timestamptz,
  add column cancelled_at timestamptz,
  add column cancelled_by uuid,
  add column cancelled_late boolean,
  add column cancelled_side text check (cancelled_side in ('person', 'business')),
  add column price_kept boolean,
  add column paid_kind text check (char_length(paid_kind) between 1 and 40),
  add column paid_ref uuid,
  add constraint session_enrolments_price_whole check ((price_minor is null) = (currency is null)),
  add constraint session_enrolments_paid_whole check ((paid_kind is null) = (paid_ref is null)),
  add constraint session_enrolments_cancelled_whole check (cancelled_at is null or state = 'cancelled'),
  add constraint session_enrolments_cancelled_by_member foreign key (workspace_id, cancelled_by)
    references public.members (workspace_id, id) on delete set null (cancelled_by);
create index session_enrolments_member on public.session_enrolments (workspace_id, member_id, course_series_id);
create index session_bookings_enrolment on public.session_bookings (enrolment_id) where enrolment_id is not null;
-- the stamp trigger rebuilds a row from its compiled form; recompile it now that both tables have new columns
alter function public.system_columns_stamp() cost 100;

-- ── setting up ──────────────────────────────────────────────────────────────────────────────────────────────────────

-- The course an entry gives: checked to be of the business and of the service, made when there is none, and changed when
-- [p_course] carries a title, a number of sessions and a price (null: the price of the service). Answers its id.
create function public.session_course_series_save(p_workspace_id uuid, p_service_id uuid, p_series_id uuid, p_course jsonb)
returns uuid language plpgsql security definer set search_path = public as $function$
declare
  c public.session_course_series;
  v_title text;
  v_occurrences int;
  v_price bigint;
  v_held int;
begin
  if p_series_id is not null then
    -- no key update: a booking under way holds the sessions and still has to point its enrolment at this course
    select * into c from public.session_course_series t
     where t.workspace_id = p_workspace_id and t.id = p_series_id and t.service_id = p_service_id for no key update;
    if c.id is null then
      raise exception 'no such course of this service' using errcode = 'DKO01', detail = 'course_series_unknown';
    end if;
  end if;
  if p_course is null then
    return c.id;
  end if;
  if jsonb_typeof(p_course) <> 'object' then
    raise exception 'the course cannot be read' using errcode = 'DKO01', detail = 'course_malformed';
  end if;
  v_title := btrim(p_course ->> 'title');
  if coalesce(char_length(v_title), 0) not between 1 and 120 then
    raise exception 'a course has a title of at most 120 characters' using errcode = 'DKO01', detail = 'course_title';
  end if;
  -- read as a number only once it looks like one
  v_occurrences := case when p_course ->> 'occurrences' ~ '^[0-9]{1,3}$' then (p_course ->> 'occurrences')::int end;
  if coalesce(v_occurrences, 0) not between 1 and 200 then
    raise exception 'a course has between 1 and 200 sessions' using errcode = 'DKO01', detail = 'course_occurrences';
  end if;
  v_price := case when p_course ->> 'price_minor' ~ '^[0-9]{1,15}$' then (p_course ->> 'price_minor')::bigint end;
  if v_price is null and p_course ->> 'price_minor' is not null then
    raise exception 'the price of a course is an amount, or left out' using errcode = 'DKO01', detail = 'course_price';
  end if;
  if c.id is null then
    insert into public.session_course_series (workspace_id, service_id, title, occurrences, price_minor)
    values (p_workspace_id, p_service_id, v_title, v_occurrences, v_price) returning * into c;
    return c.id;
  end if;
  if v_occurrences < c.occurrences then
    select count(*)::int into v_held from public.sessions s
     where s.workspace_id = p_workspace_id and s.course_series_id = c.id and s.state in ('scheduled', 'completed')
       and (s.starts_at <= now()
            or exists (select 1 from public.session_bookings b where b.session_id = s.id and b.state <> 'cancelled'));
    if v_occurrences < v_held then
      raise exception 'the course has % sessions already held or booked', v_held using errcode = 'DKO01',
            detail = 'course_occurrences_held', hint = v_held::text;
    end if;
  end if;
  update public.session_course_series
     set title = v_title, occurrences = v_occurrences, price_minor = v_price
   where id = c.id;
  return c.id;
end;
$function$;
revoke execute on function public.session_course_series_save(uuid, uuid, uuid, jsonb) from public, anon, authenticated;

-- Saves a timetable entry and makes its sessions. An entry of a course names its series, or carries the course itself.
-- restates 1095: 16 of 103 lines change
CREATE OR REPLACE FUNCTION public.session_entry_save(p_workspace_id uuid, p_entry_id uuid, p_expected_revision integer, p_entry jsonb, p_booked text DEFAULT 'keep'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  e public.session_timetable_entries;
  v_service public.services;
  v_result jsonb;
  v_series uuid := (p_entry ->> 'course_series_id')::uuid;
  v_course jsonb := nullif(p_entry -> 'course', 'null'::jsonb);
begin
  perform public.session_timetable_guard(p_workspace_id);
  -- #3636 what becomes of the booked sessions the change touches: keep, move with it, or cancel (the people booked
  -- are told while the session notices are on)
  if coalesce(p_booked, 'keep') not in ('keep', 'move', 'cancel') then
    raise exception 'a booked session is kept, moved or cancelled' using errcode = 'DKO01', detail = 'booked_unknown';
  end if;
  if p_entry_id is not null then
    perform pg_advisory_xact_lock(hashtextextended('session_entry:' || p_entry_id::text, 0));
    select * into e from public.session_timetable_entries t where t.id = p_entry_id and t.workspace_id = p_workspace_id;
    if e.id is null then
      raise exception 'no such timetable entry' using errcode = 'DKO01', detail = 'entry_unknown';
    end if;
    if e.revision is distinct from p_expected_revision then
      raise exception 'the entry changed since it was read' using errcode = 'DKO05', detail = e.revision::text;
    end if;
  end if;
  select * into v_service from public.services s
   where s.id = (p_entry ->> 'service_id')::uuid and s.workspace_id = p_workspace_id;
  if v_service.id is null or v_service.offered_as is null then
    raise exception 'a timetable entry is of a service offered as a session' using errcode = 'DKO01',
          detail = 'service_not_offered';
  end if;
  if v_service.offered_as = 'appointment' then
    raise exception 'an appointment is found in free time, not on the timetable' using errcode = 'DKO01',
          detail = 'appointment_not_timetabled';
  end if;
  -- the title, the number of sessions and the price sent with an entry are those of the course it already gives
  if v_series is null and v_course is not null then
    select cs.id into v_series from public.session_course_series cs
     where cs.workspace_id = p_workspace_id and cs.id = e.course_series_id and cs.service_id = v_service.id;
  end if;
  if v_series is null and v_course is null and v_service.offered_as = 'course' then
    raise exception 'a course is timetabled as its series' using errcode = 'DKO01', detail = 'course_series_required';
  end if;
  if v_series is null and v_course is not null and v_service.offered_as <> 'course' then
    raise exception 'this service is not offered as a course' using errcode = 'DKO01', detail = 'course_not_offered';
  end if;
  if v_series is not null or v_course is not null then
    v_series := public.session_course_series_save(p_workspace_id, v_service.id, v_series, v_course);
  end if;
  -- a copy names the session it copies; one session is copied into one date once
  if p_entry_id is null and (p_entry ->> 'copied_from_entry_id') is not null then
    perform pg_advisory_xact_lock(hashtextextended('session_copy:' || (p_entry ->> 'copied_from_entry_id'), 0));
    if exists (select 1 from public.session_timetable_entries t
                where t.workspace_id = p_workspace_id and t.retired_at is null
                  and t.copied_from_entry_id = (p_entry ->> 'copied_from_entry_id')::uuid
                  and t.copied_from_date = (p_entry ->> 'copied_from_date')::date
                  and t.valid_from = (p_entry ->> 'valid_from')::date) then
      raise exception 'this session was already copied into that date' using errcode = 'DKO01', detail = 'already_copied',
            hint = p_entry ->> 'valid_from';
    end if;
  end if;

  if p_entry_id is null then
    insert into public.session_timetable_entries (workspace_id, service_id, practitioner_id, room_id, course_series_id, weekday,
      starts_local, duration_minutes, buffer_before_minutes, buffer_after_minutes, capacity, valid_from, valid_until, dst_policy,
      copied_from_entry_id, copied_from_date)
    values (p_workspace_id, v_service.id, (p_entry ->> 'practitioner_id')::uuid, (p_entry ->> 'room_id')::uuid,
      v_series, (p_entry ->> 'weekday')::int, (p_entry ->> 'starts_local')::time,
      coalesce((p_entry ->> 'duration_minutes')::int, v_service.duration_minutes),
      coalesce((p_entry ->> 'buffer_before_minutes')::int, 0), coalesce((p_entry ->> 'buffer_after_minutes')::int, 0),
      coalesce((p_entry ->> 'capacity')::int, v_service.usual_capacity), (p_entry ->> 'valid_from')::date,
      (p_entry ->> 'valid_until')::date, coalesce(p_entry ->> 'dst_policy', 'earlier'),
      (p_entry ->> 'copied_from_entry_id')::uuid, (p_entry ->> 'copied_from_date')::date)
    returning * into e;
  else
    update public.session_timetable_entries
       set service_id = v_service.id,
           practitioner_id = (p_entry ->> 'practitioner_id')::uuid,
           room_id = (p_entry ->> 'room_id')::uuid,
           course_series_id = v_series,
           weekday = (p_entry ->> 'weekday')::int,
           starts_local = (p_entry ->> 'starts_local')::time,
           duration_minutes = coalesce((p_entry ->> 'duration_minutes')::int, v_service.duration_minutes),
           buffer_before_minutes = coalesce((p_entry ->> 'buffer_before_minutes')::int, 0),
           buffer_after_minutes = coalesce((p_entry ->> 'buffer_after_minutes')::int, 0),
           capacity = coalesce((p_entry ->> 'capacity')::int, v_service.usual_capacity),
           valid_from = (p_entry ->> 'valid_from')::date,
           valid_until = (p_entry ->> 'valid_until')::date,
           dst_policy = coalesce(p_entry ->> 'dst_policy', 'earlier'),
           retired_at = case when coalesce((p_entry ->> 'retired')::boolean, false) then coalesce(retired_at, now()) end,
           revision = revision + 1
     where id = p_entry_id
    returning * into e;
  end if;

  v_result := public.session_generate(e.id, public.session_horizon(p_workspace_id), coalesce(p_booked, 'keep'));
  return jsonb_build_object('entry_id', e.id, 'revision', e.revision, 'sessions', v_result);
end;
$function$;
revoke execute on function public.session_entry_save(uuid, uuid, integer, jsonb, text) from public, anon;
grant execute on function public.session_entry_save(uuid, uuid, integer, jsonb, text) to authenticated;

-- A course is made to its last session, whatever the weeks made ahead; and an entry follows in every session it already
-- has, so that a course turned back into a class leaves none of its sessions behind.
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_generate(uuid, date, text)'::regprocedure);
  v_old text := $o$  if e.retired_at is null then$o$;
begin
  if (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old) <> 1 then
    raise exception 'session_generate anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute replace(v_def, v_old, $n$  -- the sessions of a course are locked first and by their start, as booking the course locks them: neither waits for the other
  -- while it holds what the other needs
  perform 1 from public.sessions t
   where t.workspace_id = e.workspace_id and t.state = 'scheduled' and t.starts_at > now()
     and ((t.entry_id = e.id and t.course_series_id is not null) or t.course_series_id = e.course_series_id)
   order by t.starts_at, t.id for update;
  -- a course ends after its sessions and the closed days it steps over; the loop below stops at its last session
  p_until := greatest(p_until,
    (select max(t.recurrence_date) from public.sessions t where t.entry_id = e.id and t.state = 'scheduled'),
    case when v_cap is not null then e.valid_from + 7 * (v_cap + (select count(*)::int from public.closure_days c
      where c.workspace_id = e.workspace_id and c.day >= e.valid_from)) end);
  if e.retired_at is null then$n$);
end
$patch$;

-- ── what an enrolment owes, and what paid it ────────────────────────────────────────────────────────────────────────

-- The invoice that paid an enrolment, in the shape session_place_paid_by answers for a class; null while nothing did, or
-- once that invoice is voided.
create function public.session_enrolment_paid_by(p_enrolment_id uuid)
returns jsonb language sql stable security definer set search_path = public as $function$
  select jsonb_build_object('kind', 'invoice', 'invoice_id', i.id, 'number', i.number,
                            'credited', i.total_cents + coalesce((select sum(c.total_cents) from public.invoices c
                              where c.workspace_id = i.workspace_id and c.credit_of_invoice_id = i.id
                                and c.voided_at is null), 0) <= 0)
    from public.session_enrolments e join public.invoices i on i.id = e.paid_ref
   where e.id = p_enrolment_id and e.paid_kind = 'invoice' and i.voided_at is null;
$function$;
revoke execute on function public.session_enrolment_paid_by(uuid) from public, anon, authenticated;

-- What an enrolment still owes: its amount while it is active, or after a cancellation that keeps the amount, until an
-- invoice settles it. Null when nothing is owed.
create function public.session_enrolment_open_minor(p_enrolment_id uuid)
returns bigint language sql stable security definer set search_path = public as $function$
  select e.price_minor from public.session_enrolments e
   where e.id = p_enrolment_id and e.price_minor > 0 and (e.state = 'active' or e.price_kept)
     and public.session_enrolment_paid_by(e.id) is null;
$function$;
revoke execute on function public.session_enrolment_open_minor(uuid) from public, anon, authenticated;

-- The session an enrolment is shown at: its first one that has a roster, or its first one when none has.
create function public.session_enrolment_session(p_enrolment_id uuid)
returns uuid language sql stable security definer set search_path = public as $function$
  select s.id from public.session_bookings b
    join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
   where b.enrolment_id = p_enrolment_id
   order by s.state in ('scheduled', 'completed') desc, s.starts_at, s.id limit 1;
$function$;
revoke execute on function public.session_enrolment_session(uuid) from public, anon, authenticated;

-- What the desk reads about the payment of a course, in the shape of session_place_payment with the title of the course.
create function public.session_enrolment_payment(p_enrolment_id uuid)
returns jsonb language sql stable security definer set search_path = public as $function$
  select jsonb_build_object('course', c.title, 'open_minor', public.session_enrolment_open_minor(e.id), 'currency', e.currency,
                            'paid_by', public.session_enrolment_paid_by(e.id), 'pass_held', false)
    from public.session_enrolments e join public.session_course_series c on c.id = e.course_series_id
   where e.id = p_enrolment_id;
$function$;
revoke execute on function public.session_enrolment_payment(uuid) from public, anon, authenticated;

-- The courses given up that are still owed and are shown at this session, as {"course_owed": [...]}, or {} when there is
-- none: their place is free, so the list of places does not name them.
create function public.session_course_owed(p_workspace_id uuid, p_session_id uuid)
returns jsonb language sql stable security definer set search_path = public as $function$
  select coalesce((
    select jsonb_build_object('course_owed', jsonb_agg(o.owed order by o.person, o.id))
      from (select b.id, p.person, public.session_enrolment_payment(e.id)
                   || jsonb_build_object('booking_id', b.id, 'member_id', b.member_id, 'person', p.person) as owed
              from public.session_bookings b
              join public.session_enrolments e on e.workspace_id = b.workspace_id and e.id = b.enrolment_id
              join public.members m on m.id = b.member_id,
                   lateral (select coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, '') as person) p
             where b.workspace_id = p_workspace_id and b.session_id = p_session_id and b.state = 'cancelled'
               and e.state = 'cancelled' and public.session_enrolment_open_minor(e.id) is not null
               and public.session_enrolment_session(e.id) = b.session_id) o
     having count(*) > 0), '{}'::jsonb);
$function$;
revoke execute on function public.session_course_owed(uuid, uuid) from public, anon, authenticated;

-- A place of a course owes nothing of its own: the enrolment does.
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_place_open_minor(uuid)'::regprocedure);
  v_old text := $o$     and public.session_place_paid_by(b.id) is null$o$;
begin
  if (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old) <> 1 then
    raise exception 'session_place_open_minor anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute replace(v_def, v_old, $n$     and public.session_place_paid_by(b.id) is null
     and not exists (select 1 from public.session_enrolments e where e.id = b.enrolment_id and e.price_minor is not null)$n$);
end
$patch$;

-- What the desk reads about the payment of a place: for a place of a course with an amount, that of the course.
-- restates 1297
CREATE OR REPLACE FUNCTION public.session_place_payment(p_booking_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when e.id is not null then public.session_enrolment_payment(e.id) else
         jsonb_build_object('open_minor', o.minor, 'currency', s.currency,
                            'paid_by', public.session_place_paid_by(b.id),
                            'pass_held', o.minor is not null and public.feature_effective(b.workspace_id, 'sessionPasses')
                                         and public.session_entitlement_covers(b.workspace_id, b.member_id, b.session_id)) end
    from public.session_bookings b join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
    left join public.session_enrolments e on e.id = b.enrolment_id and e.price_minor is not null,
         lateral (select public.session_place_open_minor(b.id) as minor) o
   where b.id = p_booking_id;
$function$;
revoke execute on function public.session_place_payment(uuid) from public, anon, authenticated;

-- The roster also names, to whoever reads the amounts, a course given up here that is still owed.
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_roster_core(uuid, uuid)'::regprocedure);
  v_old text := $o$         and b.state in ('booked', 'held', 'attended', 'no_show')), '[]'::jsonb));$o$;
begin
  if (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old) <> 1 then
    raise exception 'session_roster_core anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute replace(v_def, v_old, $n$         and b.state in ('booked', 'held', 'attended', 'no_show')), '[]'::jsonb))
    || case when v_money then public.session_course_owed(p_workspace_id, v_s.id) else '{}'::jsonb end;$n$);
end
$patch$;

-- The places and the courses of a business that are open, by currency: a course counts once, at its first session.
-- restates 1302
CREATE OR REPLACE FUNCTION public.session_open_places_v1(p_workspace_id uuid)
 RETURNS TABLE(currency text, places integer, open_minor bigint, oldest_session_id uuid, oldest_starts_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
#variable_conflict use_column
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'manageBilling') then
    perform public.refuse('DKN01', null, 'reading the open places is not allowed');
  end if;
  return query
    -- the places that may be open, without those a pass paid: they are most of a studio's past, and are not asked one by one
    with candidate as materialized (
      select b.id, s.id as session_id, s.starts_at, s.currency
        from public.session_bookings b
        join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
       where b.workspace_id = p_workspace_id and b.state in ('booked', 'attended', 'no_show')
         and s.offered_price_minor > 0 and s.state in ('scheduled', 'completed') -- the sessions that have a roster
         and not (b.paid_kind is not distinct from 'session_entitlement'
                  and exists (select 1 from public.session_entitlement_uses u where u.id = b.paid_ref))),
    owed as materialized (
      select k.session_id, k.starts_at, k.currency, public.session_place_open_minor(k.id) as minor from candidate k
      union all
      -- a course is one place, at its first session
      select s.id, s.starts_at, e.currency, public.session_enrolment_open_minor(e.id)
        from public.session_enrolments e join public.sessions s on s.id = public.session_enrolment_session(e.id)
       where e.workspace_id = p_workspace_id and e.price_minor > 0 and (e.state = 'active' or e.price_kept))
    select o.currency, count(*)::int, sum(o.minor)::bigint,
           (array_agg(o.session_id order by o.starts_at, o.session_id))[1], min(o.starts_at)
      from owed o
     where o.minor is not null
     group by o.currency
     order by o.currency;
end;
$function$;
revoke execute on function public.session_open_places_v1(uuid) from public, anon;
grant execute on function public.session_open_places_v1(uuid) to authenticated;

-- ── one invoice, and its credit note ────────────────────────────────────────────────────────────────────────────────

-- One invoice with one line for something of a service that a person booked: [p_label] at [p_price_minor], tax included,
-- supplied on the day of [p_starts_at]. Answers the invoice.
create function public.session_service_invoice(p_workspace_id uuid, p_request_id uuid, p_member_id uuid, p_service_id uuid,
  p_label text, p_price_minor bigint, p_currency text, p_starts_at timestamptz)
returns uuid language plpgsql security definer set search_path = public as $function$
declare
  v_sv public.services;
  v_w public.workspaces;
  v_draft jsonb;
begin
  select * into v_w from public.workspaces w where w.id = p_workspace_id;
  select * into v_sv from public.services sv where sv.workspace_id = p_workspace_id and sv.id = p_service_id;
  if p_currency is distinct from v_w.currency_code then
    perform public.refuse('DKO07', '{"reason": "currency"}'::jsonb, 'a class is invoiced in the business''s currency');
  end if;
  v_draft := public.save_standalone_invoice_draft_v1(p_workspace_id, null, null, p_member_id,
    (p_starts_at at time zone coalesce(nullif(v_w.timezone, ''), 'UTC'))::date, public.workspace_today(p_workspace_id), '', '',
    jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
      'description', p_label, 'quantity', '1',
      'unit_price', trim_scale(p_price_minor::numeric / power(10::numeric, public.currency_minor_digits(p_currency)))::text,
      'basis', 'gross', 'supply', 'general', 'base_quantity', '1',
      'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'H87'),
      'service_id', v_sv.id, 'vat_rate_id', v_sv.vat_rate_id))));
  -- the draft is new for each attempt, so its issue has a request id of its own, made from the settlement's
  return (public.issue_standalone_invoice_v1(p_workspace_id, (v_draft ->> 'draft_id')::uuid, (v_draft ->> 'revision')::int,
                                             md5('place_settle:' || p_request_id::text)::uuid) ->> 'invoice_id')::uuid;
end;
$function$;
revoke execute on function public.session_service_invoice(uuid, uuid, uuid, uuid, text, bigint, text, timestamptz) from public, anon, authenticated;

-- The invoice of one place in a class, at the price the class was offered at.
-- restates 1297
create or replace function public.session_place_invoice(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid)
returns uuid language sql security definer set search_path = public as $function$
  select public.session_service_invoice(p_workspace_id, p_request_id, b.member_id, s.service_id, sv.name, s.offered_price_minor,
                                        s.currency, s.starts_at)
    from public.session_bookings b join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
    join public.services sv on sv.workspace_id = s.workspace_id and sv.id = s.service_id
   where b.workspace_id = p_workspace_id and b.id = p_booking_id;
$function$;
revoke execute on function public.session_place_invoice(uuid, uuid, uuid) from public, anon, authenticated;

-- The invoice of a course: one line named after it, supplied on the day of the first session booked with it.
create function public.session_enrolment_invoice(p_workspace_id uuid, p_request_id uuid, p_enrolment_id uuid)
returns uuid language sql security definer set search_path = public as $function$
  select public.session_service_invoice(p_workspace_id, p_request_id, e.member_id, c.service_id, c.title, e.price_minor, e.currency,
                                        e.first_starts_at)
    from public.session_enrolments e join public.session_course_series c on c.id = e.course_series_id
   where e.workspace_id = p_workspace_id and e.id = p_enrolment_id;
$function$;
revoke execute on function public.session_enrolment_invoice(uuid, uuid, uuid) from public, anon, authenticated;

-- Credits an invoice whole, once. One whose credit note cannot be made (part of it was credited before, say) stays
-- as it is, and the answer says that the credit is still open.
create function public.session_invoice_credit(p_workspace_id uuid, p_invoice_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $function$
declare
  v_actor public.members;
begin
  select m.* into v_actor from public.invoices i join public.members m on m.id = i.issuer_member_id where i.id = p_invoice_id;
  return jsonb_build_object('given_back', true, 'credit_note_id',
    public.invoice_credit_note_whole_core(p_workspace_id, p_invoice_id, v_actor,
                                          md5('place_invoice_back:' || p_invoice_id::text)::uuid));
exception when raise_exception or integrity_constraint_violation or data_exception or sqlstate 'DKI01' or sqlstate 'DKI03'
            or sqlstate 'DKI04' then
  return jsonb_build_object('given_back', false, 'credit_open', true);
end;
$function$;
revoke execute on function public.session_invoice_credit(uuid, uuid) from public, anon, authenticated;

-- Whether the invoice of a place is part of what was paid for its course: it was taken off the amount of an enrolment that is
-- active, or that kept its amount. It is given back with the course, not with the place.
create function public.session_course_keeps_invoice(p_booking_id uuid)
returns boolean language sql stable security definer set search_path = public as $function$
  select exists (select 1 from public.session_bookings b join public.session_enrolments e on e.id = b.enrolment_id
                  where b.id = p_booking_id and b.paid_kind = 'invoice' and e.price_minor is not null
                    and (e.state = 'active' or e.price_kept));
$function$;
revoke execute on function public.session_course_keeps_invoice(uuid) from public, anon, authenticated;

-- Gives back what an invoice paid for one place, when the rules of the class say that the place costs nothing. An invoice
-- deducted from a course is given back with the course.
-- restates 1300
create or replace function public.session_place_invoice_back(p_workspace_id uuid, p_booking_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $function$
declare
  v_invoice uuid;
begin
  select i.id into v_invoice from public.session_bookings b join public.invoices i on i.id = b.paid_ref
    join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
    left join public.session_rule_versions r
      on r.workspace_id = b.workspace_id and r.service_id = s.service_id and r.version = b.rule_version
   where b.workspace_id = p_workspace_id and b.id = p_booking_id and b.paid_kind = 'invoice' and i.voided_at is null
     and case b.state
           when 'cancelled' then b.cancelled_side is distinct from 'person'
             or (b.cancelled_at < s.starts_at
                 and (not coalesce(b.cancelled_late, false) or coalesce(r.rules ->> 'late_cost', 'credit') = 'nothing'))
           when 'no_show' then coalesce(r.rules ->> 'no_show_cost', 'credit') = 'nothing'
           else false end;
  if v_invoice is null or public.session_course_keeps_invoice(p_booking_id)
     or (public.session_place_paid_by(p_booking_id) ->> 'credited')::boolean then
    return jsonb_build_object('given_back', false);
  end if;
  return public.session_invoice_credit(p_workspace_id, v_invoice);
end;
$function$;
revoke execute on function public.session_place_invoice_back(uuid, uuid) from public, anon, authenticated;

-- Settles one open place, or the course it belongs to, with a pass or an invoice. A course takes an invoice only, and one,
-- from whichever of its sessions it is settled.
-- restates 1297: 25 of 83 lines change
CREATE OR REPLACE FUNCTION public.session_place_settle_v1(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid, p_how text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_b public.session_bookings;
  v_paid jsonb;
  v_kind text;
  v_before boolean;
  v_invoice uuid;
  v_e public.session_enrolments;
begin
  -- the rights before any replay: a person who lost them learns nothing from a request they sent before
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not (public.has_permission(p_workspace_id, 'manageBilling') or public.has_permission(p_workspace_id, 'manageServices'))
     or (p_how = 'invoice' and not public.has_permission(p_workspace_id, 'issueInvoices')) then
    perform public.refuse('DKN01', null, 'settling this place is not allowed');
  end if;
  select * into v_b from public.session_bookings b where b.workspace_id = p_workspace_id and b.id = p_booking_id;
  if p_request_id is null or coalesce(p_how, '') not in ('pass', 'invoice') or v_b.id is null then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such place, or no such way to settle it');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'place_settle',
                                         md5(concat_ws('|', auth.uid(), p_booking_id, p_how)));
  if v_done is not null then
    return v_done;
  end if;
  -- the order a booking and a cancellation take: the person, the session, the place, the enrolment
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || v_b.member_id::text, 0));
  perform 1 from public.sessions s where s.workspace_id = p_workspace_id and s.id = v_b.session_id for update;
  -- read again under the locks: the person may have booked the course of this session meanwhile
  select * into v_b from public.session_bookings b where b.id = v_b.id for update;
  select * into v_e from public.session_enrolments e
   where e.workspace_id = p_workspace_id and e.id = v_b.enrolment_id and e.price_minor is not null for update;
  if v_e.id is not null then
    -- a place of a course: the course is owed and settled as one thing, from whichever of its sessions the desk opens
    if p_how = 'pass' then
      perform public.refuse('DKO14', jsonb_build_object('reason', 'course_no_pass', 'course',
        (select c.title from public.session_course_series c where c.id = v_e.course_series_id)), 'a course is settled by an invoice');
    end if;
    v_paid := public.session_enrolment_paid_by(v_e.id);
    v_before := v_paid is not null;
    if not v_before then
      if public.session_enrolment_open_minor(v_e.id) is null then
        perform public.refuse('DKO14', '{"reason": "nothing_open"}'::jsonb, 'this course owes nothing');
      end if;
      v_invoice := public.session_enrolment_invoice(p_workspace_id, p_request_id, v_e.id);
      update public.session_enrolments set paid_kind = 'invoice', paid_ref = v_invoice where id = v_e.id;
      v_paid := public.session_enrolment_paid_by(v_e.id);
    end if;
    return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('booking_id', v_b.id,
      'enrolment_id', v_e.id, 'paid_by', v_paid, 'replayed', v_before));
  end if;
  v_paid := public.session_place_paid_by(v_b.id);
  v_kind := v_paid ->> 'kind';
  v_before := v_paid is not null;
  if v_kind = 'purchase' then
    perform public.refuse('DKO14', '{"reason": "purchase_running"}'::jsonb, 'this place is being paid online');
  end if;
  if v_before and (v_kind = 'invoice') <> (p_how = 'invoice') then
    perform public.refuse('DKO14', jsonb_build_object('reason', 'settled', 'paid_by', v_kind), 'this place is settled already');
  end if;
  if not v_before then
    if public.session_place_open_minor(v_b.id) is null then
      perform public.refuse('DKO14', '{"reason": "nothing_open"}'::jsonb, 'this place owes nothing');
    end if;
    if p_how = 'invoice' then
      v_invoice := public.session_place_invoice(p_workspace_id, p_request_id, v_b.id);
      update public.session_bookings set paid_kind = 'invoice', paid_ref = v_invoice where id = v_b.id;
    elsif public.feature_effective(p_workspace_id, 'sessionPasses') then
      perform public.session_entitlement_take(p_workspace_id, v_b.id);
    else
      perform public.refuse('DKN01', null, 'the session passes are off');
    end if;
    v_paid := public.session_place_paid_by(v_b.id);
  end if;
  return public.session_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('booking_id', v_b.id, 'paid_by', v_paid, 'replayed', v_before));
end;
$function$;
revoke execute on function public.session_place_settle_v1(uuid, uuid, uuid, text) from public, anon;
grant execute on function public.session_place_settle_v1(uuid, uuid, uuid, text) to authenticated;

-- ── booking a course ────────────────────────────────────────────────────────────────────────────────────────────────

-- Books one place in one session. Inside a course being booked (deskilo.session_course_enrolling holds the course, for this
-- transaction only) the window, the number of places and the payment are the course's; everything else is judged as ever.
-- restates 1297: 31 of 129 lines change
CREATE OR REPLACE FUNCTION public.session_book_core(p_workspace_id uuid, p_session_id uuid, p_member_id uuid, p_may_wait boolean, p_at_door boolean DEFAULT false, p_hold_until timestamp with time zone DEFAULT NULL::timestamp with time zone, p_may_owe boolean DEFAULT false)
 RETURNS session_bookings
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.sessions;
  v_version public.session_rule_versions;
  v_rules jsonb;
  v_live int;
  v_held int;
  v_b public.session_bookings;
  v_with_course boolean;
begin
  -- the person's lock first, then the session's, in that order for every booking: two bookings of one person (another
  -- session at the same hour, one place too many) are judged one after the other; the session's lock gives its last
  -- place to one person
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || p_member_id::text, 0));
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = p_session_id for update;
  if v_s.id is null or v_s.state <> 'scheduled' then
    perform public.refuse('DKO08', '{"reason": "not_bookable"}'::jsonb, 'this session cannot be booked');
  end if;
  -- the course this session belongs to is being booked in this transaction, and has judged what concerns it as a whole
  v_with_course := v_s.course_series_id is not null
    and v_s.course_series_id::text = coalesce(current_setting('deskilo.session_course_enrolling', true), '');
  -- a place held for this person: accepting it is paying for it
  select * into v_b from public.session_bookings b
   where b.workspace_id = p_workspace_id and b.session_id = v_s.id and b.member_id = p_member_id and b.state = 'offered'
   for update;
  if v_b.id is not null then
    if now() > v_b.offered_until then
      perform public.refuse('DKO08', '{"reason": "offer_expired"}'::jsonb, 'the place held for this person has gone');
    end if;
    -- bought rather than paid from what the person holds: the offer becomes a hold until the purchase is settled
    if p_hold_until is not null then
      update public.session_bookings set state = 'held', held_until = p_hold_until, offered_until = null
       where id = v_b.id returning * into v_b;
      return v_b;
    end if;
    if coalesce(v_s.offered_price_minor, 0) > 0 then
      perform public.session_place_take(p_workspace_id, v_b.id, p_may_owe);
    end if;
    update public.session_bookings set state = 'booked', offered_until = null where id = v_b.id returning * into v_b;
    return v_b;
  end if;
  -- it left its course with people in it, who owe nothing more: its price comes when the last of them has gone
  if v_s.left_course_booked and v_s.course_series_id is null and v_s.offered_price_minor is null
     and exists (select 1 from public.services sv where sv.workspace_id = p_workspace_id and sv.id = v_s.service_id
                                                    and sv.offered_as = 'class' and sv.price_cents > 0) then
    perform public.refuse('DKO08', '{"reason": "not_bookable"}'::jsonb, 'this session has no price yet');
  end if;
  -- a session of a course is booked with its course: whoever books for others and the door may book it alone, and an accepted
  -- request may. A course joined on request answers below with the way in, which is the request.
  if v_s.course_series_id is not null and not p_at_door and not v_with_course
     and public.session_join_mode(v_s) is distinct from 'request'
     and coalesce(current_setting('deskilo.session_join_accepting', true), '') <> 'on'
     and not public.session_books_for_anyone(p_workspace_id) then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'course_only', 'course_series_id', v_s.course_series_id,
      'course', (select c.title from public.session_course_series c where c.id = v_s.course_series_id)),
      'this session is booked with its course');
  end if;
  if not p_at_door and public.session_join_mode(v_s) = 'request'
     and coalesce(current_setting('deskilo.session_join_accepting', true), '') <> 'on'
     and not public.session_books_for_anyone(p_workspace_id) then
    perform public.refuse('DKO08', '{"reason": "request_needed"}'::jsonb, 'This class takes requests — send a request');
  end if;
  v_version := public.session_rule_version(p_workspace_id, v_s.service_id);
  v_rules := v_version.rules;
  -- the booking window is for bookings made ahead; a person added at the door is judged by the check-in window, and a course
  -- by the window of its first session to come
  if not p_at_door and not v_with_course and now() < v_s.starts_at - make_interval(days => (v_rules ->> 'opens_days')::int) then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'not_open',
      'opens_at', v_s.starts_at - make_interval(days => (v_rules ->> 'opens_days')::int)), 'booking is not open yet');
  end if;
  if not p_at_door and not v_with_course and now() >= v_s.starts_at - make_interval(mins => (v_rules ->> 'closes_minutes')::int) then
    perform public.refuse('DKO08', '{"reason": "closed"}'::jsonb, 'booking this session is closed');
  end if;
  -- the same person in another session at the same time
  if exists (select 1 from public.session_bookings b join public.sessions o on o.workspace_id = b.workspace_id and o.id = b.session_id
              where b.workspace_id = p_workspace_id and b.member_id = p_member_id and b.state in ('booked', 'held', 'offered')
                and o.id <> v_s.id and o.state = 'scheduled'
                and tstzrange(o.starts_at, o.ends_at) && tstzrange(v_s.starts_at, v_s.ends_at)) then
    perform public.refuse('DKO08', '{"reason": "clash"}'::jsonb, 'this person is booked in another session at that time');
  end if;
  if (v_rules ->> 'max_places')::int > 0 then
    -- a course is one place, however many sessions it has; its own sessions do not count while it is booked
    select count(distinct coalesce(b.enrolment_id, b.id))::int into v_held from public.session_bookings b join public.sessions o on o.workspace_id = b.workspace_id and o.id = b.session_id
     where b.workspace_id = p_workspace_id and b.member_id = p_member_id and b.state in ('booked', 'held', 'offered')
       and o.starts_at > now()
       and (not v_with_course or o.course_series_id is distinct from v_s.course_series_id);
    if v_held >= (v_rules ->> 'max_places')::int then
      perform public.refuse('DKO08', jsonb_build_object('reason', 'too_many', 'max', (v_rules ->> 'max_places')::int),
        'this person holds as many places as the business allows');
    end if;
  end if;
  -- a priced session without the session passes would be a debt nobody approved, unless the desk or the door books it
  if coalesce(v_s.offered_price_minor, 0) > 0 and not p_may_owe and not v_with_course
     and not public.feature_effective(p_workspace_id, 'sessionPasses') then
    perform public.refuse('DKO08', '{"reason": "payment_needed"}'::jsonb, 'this session is paid for and nothing here pays for it');
  end if;
  -- a person checked in holds their place: once people come in (from the check-in's opening on), they count
  v_live := public.session_places_taken(v_s.id);
  if v_live >= v_s.capacity then
    if not p_may_wait or not (v_rules ->> 'waiting_list')::boolean then
      perform public.refuse('DKO08', '{"reason": "full"}'::jsonb, 'this session is full');
    end if;
    -- waiting consumes nothing
    insert into public.session_bookings (workspace_id, session_id, member_id, state, waiting_position, rule_version)
    values (p_workspace_id, v_s.id, p_member_id, 'waiting',
            coalesce((select max(b.waiting_position) from public.session_bookings b
                       where b.workspace_id = p_workspace_id and b.session_id = v_s.id and b.state = 'waiting'), 0) + 1,
            v_version.version)
    returning * into v_b;
    return v_b;
  end if;
  -- a held place counts as taken from here on, so the session's lock gives a last place to one hold or one booking
  insert into public.session_bookings (workspace_id, session_id, member_id, state, held_until, rule_version, cancel_deadline)
  values (p_workspace_id, v_s.id, p_member_id, case when p_hold_until is null then 'booked' else 'held' end, p_hold_until,
          v_version.version, v_s.starts_at - make_interval(hours => (v_rules ->> 'cancel_hours')::int))
  returning * into v_b;
  -- what pays, in the same transaction: nothing to take refuses the whole booking (DKO03), or leaves the place open when
  -- the desk or the door books it; a held place is paid by its purchase once settled, a place of a course by the course
  if coalesce(v_s.offered_price_minor, 0) > 0 and p_hold_until is null and not v_with_course then
    perform public.session_place_take(p_workspace_id, v_b.id, p_may_owe);
  end if;
  return v_b;
end;
$function$;
revoke execute on function public.session_book_core(uuid, uuid, uuid, boolean, boolean, timestamptz, boolean) from public, anon, authenticated;

-- What single sessions of a course a person was already invoiced for take off its amount: what those invoices still charge.
create function public.session_course_deduct_minor(p_workspace_id uuid, p_course_series_id uuid, p_member_id uuid, p_currency text)
returns bigint language sql stable security definer set search_path = public as $function$
  select coalesce(sum(greatest(i.total_cents + coalesce((select sum(c.total_cents) from public.invoices c
           where c.workspace_id = i.workspace_id and c.credit_of_invoice_id = i.id and c.voided_at is null), 0), 0)), 0)::bigint
    from public.session_bookings b
    join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
    join public.invoices i on i.id = b.paid_ref and i.voided_at is null and i.currency = p_currency
   where b.workspace_id = p_workspace_id and b.member_id = p_member_id and b.paid_kind = 'invoice'
     and b.state in ('booked', 'attended', 'no_show')
     and s.course_series_id = p_course_series_id and s.state = 'scheduled' and s.starts_at > now()
     -- an earlier enrolment that kept its amount keeps the invoice too
     and not public.session_course_keeps_invoice(b.id);
$function$;
revoke execute on function public.session_course_deduct_minor(uuid, uuid, uuid, text) from public, anon, authenticated;

-- Whether an enrolment still holds the course: it is active, and has an amount or a place left. One without either is what
-- giving up every session one by one left of an enrolment made without an amount.
create function public.session_enrolment_holds(p_e public.session_enrolments)
returns boolean language sql stable security definer set search_path = public as $function$
  select p_e.state = 'active' and (p_e.price_minor is not null
    or exists (select 1 from public.session_bookings b where b.enrolment_id = p_e.id and b.state <> 'cancelled'));
$function$;
revoke execute on function public.session_enrolment_holds(public.session_enrolments) from public, anon, authenticated;

-- The one step that enrols a person in a course: every session still to come, or none. A place the person already has in one
-- of them is kept and belongs to the course; what a pass paid for it goes back to the pass, what an invoice charged comes off
-- the amount. [p_agreed_minor] is the price the person saw: another price now is refused (null: not asked). The caller has
-- checked who may book for whom; a course joined on request is let through for its acceptance and for the staff.
create function public.session_course_enrol_core(p_workspace_id uuid, p_course_series_id uuid, p_member_id uuid, p_agreed_minor bigint)
returns public.session_enrolments language plpgsql security definer set search_path = public as $function$
declare
  v_c public.session_course_series;
  v_price bigint;
  v_currency text;
  v_ids uuid[];
  v_id uuid;
  v_first public.sessions;
  v_s public.sessions;
  v_version public.session_rule_versions;
  v_b public.session_bookings;
  v_e public.session_enrolments;
begin
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || p_member_id::text, 0));
  select * into v_c from public.session_course_series c where c.workspace_id = p_workspace_id and c.id = p_course_series_id;
  -- all sessions first, in one order: two enrolments into one course wait for each other at its first session
  select array_agg(l.id order by l.starts_at, l.id) into v_ids
    from (select s.id, s.starts_at from public.sessions s
           where s.workspace_id = p_workspace_id and s.course_series_id = v_c.id and s.state = 'scheduled' and s.starts_at > now()
           order by s.starts_at, s.id for update) l;
  if v_ids is null then
    perform public.refuse('DKO08', '{"reason": "not_bookable"}'::jsonb, 'this course has no session to book');
  end if;
  if exists (select 1 from public.session_enrolments e
              where e.workspace_id = p_workspace_id and e.course_series_id = v_c.id and e.member_id = p_member_id
                and public.session_enrolment_holds(e)) then
    perform public.refuse('DKO08', '{"reason": "already_booked"}'::jsonb, 'this person already has a place in this course');
  end if;
  if coalesce(current_setting('deskilo.session_join_accepting', true), '') <> 'on'
     and not public.session_books_for_anyone(p_workspace_id)
     and exists (select 1 from public.sessions s where s.id = any (v_ids) and public.session_join_mode(s) = 'request') then
    perform public.refuse('DKO08', '{"reason": "request_needed"}'::jsonb, 'This class takes requests — send a request');
  end if;
  select coalesce(v_c.price_minor, sv.price_cents, 0), w.currency_code into v_price, v_currency
    from public.services sv join public.workspaces w on w.id = sv.workspace_id
   where sv.workspace_id = p_workspace_id and sv.id = v_c.service_id;
  if p_agreed_minor <> v_price then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'price_changed', 'price_minor', v_price, 'currency', v_currency),
      'the price of this course has changed');
  end if;
  -- the booking window is that of the first session to come: judged on each, a long course could never be booked
  select * into v_first from public.sessions s where s.id = v_ids[1];
  v_version := public.session_rule_version(p_workspace_id, v_c.service_id);
  if now() < v_first.starts_at - make_interval(days => (v_version.rules ->> 'opens_days')::int) then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'not_open',
      'opens_at', v_first.starts_at - make_interval(days => (v_version.rules ->> 'opens_days')::int)), 'booking is not open yet');
  end if;
  if now() >= v_first.starts_at - make_interval(mins => (v_version.rules ->> 'closes_minutes')::int) then
    perform public.refuse('DKO08', '{"reason": "closed"}'::jsonb, 'booking this course is closed');
  end if;
  -- an enrolment with no place left holds nothing and ends here
  update public.session_enrolments e set state = 'cancelled', cancelled_at = now(), cancelled_late = false, price_kept = false
   where e.workspace_id = p_workspace_id and e.course_series_id = v_c.id and e.member_id = p_member_id and e.state = 'active';
  insert into public.session_enrolments (workspace_id, course_series_id, member_id, price_minor, currency, rule_version,
                                         first_starts_at, cancel_deadline)
  values (p_workspace_id, v_c.id, p_member_id,
          greatest(v_price - public.session_course_deduct_minor(p_workspace_id, v_c.id, p_member_id, v_currency), 0), v_currency,
          v_version.version, v_first.starts_at,
          v_first.starts_at - make_interval(hours => (v_version.rules ->> 'cancel_hours')::int))
  returning * into v_e;
  -- the booking core leaves to the course what concerns it as a whole, until the loop is through
  perform set_config('deskilo.session_course_enrolling', v_c.id::text, true);
  foreach v_id in array v_ids loop
    select * into v_b from public.session_bookings b
     where b.workspace_id = p_workspace_id and b.session_id = v_id and b.member_id = p_member_id and b.state <> 'cancelled'
     for update;
    if v_b.state = 'held' then
      perform public.refuse('DKO08', '{"reason": "purchase_running"}'::jsonb, 'a place in this course is being paid online');
    end if;
    if v_b.id is null or v_b.state = 'waiting' then
      select * into v_s from public.sessions s where s.id = v_id;
      if public.session_places_taken(v_id) >= v_s.capacity then
        perform public.refuse('DKO08', jsonb_build_object('reason', 'full', 'starts_at', v_s.starts_at), 'a session of this course is full');
      end if;
      -- waiting is given up for the place that is free
      if v_b.id is not null then
        update public.session_bookings
           set state = 'cancelled', waiting_position = null, cancelled_at = now(), cancelled_late = false, cancelled_side = 'person'
         where id = v_b.id;
      end if;
      v_b := public.session_book_core(p_workspace_id, v_id, p_member_id, false);
    elsif v_b.state = 'offered' then
      if now() > v_b.offered_until then
        perform public.refuse('DKO08', jsonb_build_object('reason', 'offer_expired', 'starts_at',
          (select s.starts_at from public.sessions s where s.id = v_id)), 'the place held for this person has gone');
      end if;
      update public.session_bookings set state = 'booked', offered_until = null where id = v_b.id;
    elsif v_b.paid_kind = 'session_entitlement' then
      perform public.session_entitlement_give_back(p_workspace_id, v_b.id);
    end if;
    -- a place whose invoice an earlier enrolment keeps stays with that enrolment
    update public.session_bookings set enrolment_id = v_e.id where id = v_b.id and not public.session_course_keeps_invoice(v_b.id);
  end loop;
  perform set_config('deskilo.session_course_enrolling', '', true);
  return v_e;
end;
$function$;
revoke execute on function public.session_course_enrol_core(uuid, uuid, uuid, bigint) from public, anon, authenticated;

-- A person books a course whole, or somebody who may book for them does. [p_agreed_minor] is the price they saw. The amount
-- stays open until the desk settles it. The same request answers the same enrolment.
create function public.session_course_book_v1(p_workspace_id uuid, p_request_id uuid, p_course_series_id uuid, p_member_id uuid,
  p_agreed_minor bigint default null)
returns jsonb language plpgsql security definer set search_path = public as $function$
declare
  v_done jsonb;
  v_e public.session_enrolments;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  if p_request_id is null or p_course_series_id is null or p_member_id is null
     or not public.session_may_act_for(p_workspace_id, p_member_id) then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to book for this person');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'book',
    md5(concat_ws('|', auth.uid(), 'course_book', p_course_series_id, p_member_id, coalesce(p_agreed_minor::text, 'any'))));
  if v_done is not null then
    return v_done;
  end if;
  v_e := public.session_course_enrol_core(p_workspace_id, p_course_series_id, p_member_id, p_agreed_minor);
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('enrolment_id', v_e.id,
    'sessions', (select count(*) from public.session_bookings b where b.enrolment_id = v_e.id),
    'price_minor', v_e.price_minor, 'currency', v_e.currency, 'open_minor', public.session_enrolment_open_minor(v_e.id),
    'first_starts_at', v_e.first_starts_at, 'cancel_deadline', v_e.cancel_deadline, 'replayed', false));
end;
$function$;
revoke execute on function public.session_course_book_v1(uuid, uuid, uuid, uuid, bigint) from public, anon;
grant execute on function public.session_course_book_v1(uuid, uuid, uuid, uuid, bigint) to authenticated;

-- Books a course whole without asking which price was seen.
-- restates 1078
CREATE OR REPLACE FUNCTION public.book_course_once(p_workspace_id uuid, p_request_id uuid, p_series_id uuid, p_member_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_enrolment uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  if p_request_id is null or p_series_id is null or p_member_id is null
     or not public.session_may_act_for(p_workspace_id, p_member_id) then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to book for this person');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'book',
    md5(concat_ws('|', auth.uid(), 'course', p_series_id, p_member_id)));
  if v_done is not null then
    return v_done;
  end if;
  v_enrolment := (public.session_course_enrol_core(p_workspace_id, p_series_id, p_member_id, null)).id;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('enrolment_id', v_enrolment,
    'sessions', (select count(*) from public.session_bookings b
                  where b.workspace_id = p_workspace_id and b.enrolment_id = v_enrolment), 'replayed', false));
end;
$function$;
revoke execute on function public.book_course_once(uuid, uuid, uuid, uuid) from public, anon;
grant execute on function public.book_course_once(uuid, uuid, uuid, uuid) to authenticated;

-- Accepts or declines a request to join. Accepting a course takes the step a direct booking takes.
-- restates 1257: 5 of 96 lines change
CREATE OR REPLACE FUNCTION public.session_join_request_decide_v1(p_workspace_id uuid, p_request_id uuid, p_join_request_id uuid, p_accept boolean, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_me public.members;
  v_r public.session_join_requests;
  v_reason text := nullif(btrim(p_reason), '');
  v_b public.session_bookings;
  v_first public.session_bookings;
  v_enrolment uuid;
  v_detail text;
  v_event uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessions')
     or not public.feature_effective(p_workspace_id, 'sessionRequests') then
    perform public.refuse('DKN01', null, 'the class requests are off');
  end if;
  select * into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  select * into v_r from public.session_join_requests r where r.workspace_id = p_workspace_id and r.id = p_join_request_id;
  if p_request_id is null or p_accept is null or v_r.id is null or v_me.id is null
     or not public.session_join_decider(v_r) then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to decide this request');
  end if;
  -- nobody approves their own request: neither the person it is for nor who sent it
  if v_me.id = v_r.member_id or v_me.id is not distinct from v_r.requested_by then
    perform public.refuse('DKO08', '{"reason": "own_request"}'::jsonb, 'nobody decides their own request');
  end if;
  if char_length(v_reason) > 500 then
    perform public.refuse('DKO08', '{"reason": "reason_too_long", "max": 500}'::jsonb, 'the reason is too long');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'join_decide',
    md5(concat_ws('|', auth.uid(), p_join_request_id, p_accept, v_reason)));
  if v_done is not null then
    return v_done;
  end if;
  v_r := public.session_join_request_lock(v_r);
  -- accepted, declined, withdrawn or lapsed meanwhile: one outcome, the first
  if v_r.state <> 'requested' then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'request_decided', 'state', v_r.state),
      'this request was already answered or withdrawn');
  end if;
  if p_accept then
    if exists (select 1 from public.session_bookings b
                where b.workspace_id = p_workspace_id and b.member_id = v_r.member_id and b.state <> 'cancelled'
                  and b.session_id in (select x.id from public.session_join_request_sessions(v_r) x)) then
      perform public.refuse('DKO08', '{"reason": "already_booked"}'::jsonb, 'this person already has a place in this class');
    end if;
    -- the acceptance is the one way in: the booking core lets it through for this transaction only
    perform set_config('deskilo.session_join_accepting', 'on', true);
    begin
      if v_r.session_id is not null then
        v_b := public.session_book_core(p_workspace_id, v_r.session_id, v_r.member_id,
          (public.setting_value(p_workspace_id, 'sessions.request_when_full') #>> '{}') = 'waiting');
        v_first := v_b;
      else
        -- the step a direct booking of the course takes, at the price the course has now
        v_enrolment := (public.session_course_enrol_core(p_workspace_id, v_r.course_series_id, v_r.member_id, null)).id;
        select b.* into v_first from public.session_bookings b
          join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
         where b.workspace_id = p_workspace_id and b.enrolment_id = v_enrolment order by s.starts_at, s.id limit 1;
      end if;
    exception when sqlstate 'DKO08' then
      get stacked diagnostics v_detail = pg_exception_detail;
      -- a full class (one full occurrence of a course) is the request's own refusal; any other is the booking's
      if v_detail is not null and v_detail like '{%' and (v_detail::jsonb ->> 'reason') = 'full' then
        perform public.refuse('DKO08', '{"reason": "request_full"}'::jsonb,
          'The class is full — your request was not accepted');
      end if;
      raise;
    end;
    perform set_config('deskilo.session_join_accepting', 'off', true);
    update public.session_join_requests
       set state = 'accepted', decided_at = now(), decided_by = v_me.id, booking_id = v_first.id,
           enrolment_id = v_enrolment, outcome = case when v_first.state = 'waiting' then 'waiting' else 'booked' end
     where id = v_r.id
    returning * into v_r;
  else
    update public.session_join_requests
       set state = 'declined', decided_at = now(), decided_by = v_me.id, decline_reason = v_reason
     where id = v_r.id
    returning * into v_r;
  end if;
  v_event := public.session_join_audit(v_r, v_me.id);
  update public.session_join_requests set event_id = v_event where id = v_r.id returning * into v_r;
  perform public.session_join_notice(v_r);
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_strip_nulls(jsonb_build_object(
    'join_request_id', v_r.id, 'state', v_r.state, 'outcome', v_r.outcome, 'booking_id', v_r.booking_id,
    'enrolment_id', v_r.enrolment_id, 'waiting_position', v_first.waiting_position, 'event_id', v_event))
    || '{"replayed": false}'::jsonb);
end;
$function$;
revoke execute on function public.session_join_request_decide_v1(uuid, uuid, uuid, boolean, text) from public, anon;
grant execute on function public.session_join_request_decide_v1(uuid, uuid, uuid, boolean, text) to authenticated;

-- ── cancelling ──────────────────────────────────────────────────────────────────────────────────────────────────────

-- The invoices an enrolment with an amount was paid by that still charge something: its own, and those of single sessions
-- deducted from the amount. A place given up earlier still names its enrolment, so its invoice is found too.
create function public.session_enrolment_charged(p_enrolment_id uuid)
returns setof uuid language sql stable security definer set search_path = public as $function$
  select i.id
    from public.session_enrolments e
    join public.invoices i on i.workspace_id = e.workspace_id and i.voided_at is null
     and (e.paid_kind = 'invoice' and i.id = e.paid_ref
          or i.id in (select b.paid_ref from public.session_bookings b where b.enrolment_id = e.id and b.paid_kind = 'invoice'))
   where e.id = p_enrolment_id and e.price_minor is not null
     and i.total_cents + coalesce((select sum(c.total_cents) from public.invoices c
           where c.workspace_id = i.workspace_id and c.credit_of_invoice_id = i.id and c.voided_at is null), 0) > 0
   order by i.id;
$function$;
revoke execute on function public.session_enrolment_charged(uuid) from public, anon, authenticated;

-- Ends an active enrolment. By the business nothing is owed. By the person nothing is owed before the deadline; after it the
-- late rule the course was booked under decides about the whole amount; once the first session has begun the amount stays.
-- When nothing is owed, its own invoice and every invoice deducted from its amount are credited whole.
create function public.session_enrolment_end(p_enrolment_id uuid, p_side text)
returns void language plpgsql security definer set search_path = public as $function$
declare
  v_e public.session_enrolments;
  v_late_cost text;
  v_late boolean;
begin
  select * into v_e from public.session_enrolments e where e.id = p_enrolment_id and e.state = 'active' for update;
  if v_e.id is null then
    return;
  end if;
  select r.rules ->> 'late_cost' into v_late_cost from public.session_course_series c
    join public.session_rule_versions r on r.workspace_id = c.workspace_id and r.service_id = c.service_id
   where c.id = v_e.course_series_id and r.version = v_e.rule_version;
  v_late := p_side = 'person' and coalesce(now() > v_e.cancel_deadline, false);
  update public.session_enrolments
     set state = 'cancelled', cancelled_at = now(), cancelled_side = p_side, cancelled_late = v_late,
         cancelled_by = (select m.id from public.members m where m.workspace_id = v_e.workspace_id and m.user_id = auth.uid()),
         price_kept = p_side = 'person' and v_e.price_minor is not null
           and (now() >= v_e.first_starts_at or (v_late and coalesce(v_late_cost, 'credit') <> 'nothing'))
   where id = v_e.id
  returning * into v_e;
  if not v_e.price_kept then
    perform public.session_invoice_credit(v_e.workspace_id, i.id) from public.session_enrolment_charged(v_e.id) as i(id);
  end if;
end;
$function$;
revoke execute on function public.session_enrolment_end(uuid, text) from public, anon, authenticated;

-- After one place of a course is gone: with no place left in it, the enrolment ends by the same rule. A session attended or
-- missed is still a place, so a course that took place stays owed.
create function public.session_enrolment_follow(p_enrolment_id uuid, p_side text)
returns void language plpgsql security definer set search_path = public as $function$
begin
  if p_enrolment_id is null then
    return;
  end if;
  -- locked before the places are counted: of two cancellations of the last two places, the second finds none left
  perform 1 from public.session_enrolments e where e.id = p_enrolment_id for update;
  if not exists (select 1 from public.session_bookings b where b.enrolment_id = p_enrolment_id and b.state <> 'cancelled') then
    perform public.session_enrolment_end(p_enrolment_id, p_side);
  end if;
end;
$function$;
revoke execute on function public.session_enrolment_follow(uuid, text) from public, anon, authenticated;

-- Giving up one session of a course frees its place and changes no amount; the last one ends the enrolment.
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_cancel_core(uuid, uuid, uuid)'::regprocedure);
  v_old text := $o$    v_promoted := public.session_promote_first(p_workspace_id, v_s.id);
  end if;$o$;
begin
  if (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old) <> 1 then
    raise exception 'session_cancel_core anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute replace(v_def, v_old, $n$    v_promoted := public.session_promote_first(p_workspace_id, v_s.id);
  end if;
  perform public.session_enrolment_follow(v_b.enrolment_id, v_side);$n$);
end
$patch$;

-- A session called off by the business does the same, on the business's side: with the timetable, and for too few people. The
-- notice says that what paid for the place comes back only when it does: not while the course keeps its invoice.
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_booked_call_off(sessions)'::regprocedure);
  v_old text := $o$    perform public.session_entitlement_give_back(p_s.workspace_id, v_b.id);$o$;
begin
  if (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old) <> 1 then
    raise exception 'session_booked_call_off anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute replace(v_def, v_old, $n$    perform public.session_entitlement_give_back(p_s.workspace_id, v_b.id);
    perform public.session_enrolment_follow(v_b.enrolment_id, 'business');
    if public.session_course_keeps_invoice(v_b.id) then
      v_b.paid_kind := null;
    end if;$n$);
end
$patch$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.session_offers_tick()'::regprocedure);
  v_old text := $o$      perform public.session_entitlement_give_back(v_s.workspace_id, v_b.id);$o$;
begin
  if (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old) <> 1 then
    raise exception 'session_offers_tick anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute replace(v_def, v_old, $n$      perform public.session_entitlement_give_back(v_s.workspace_id, v_b.id);
      perform public.session_enrolment_follow(v_b.enrolment_id, 'business');
      if public.session_course_keeps_invoice(v_b.id) then
        v_b.paid_kind := null;
      end if;$n$);
end
$patch$;

-- The person gives up their course, or the business does it for them: every place still to come is free, a waiting list moves
-- up, and the enrolment ends. A session attended stays as it was. Answers what stays owed, and whether a credit note is
-- still to be made.
create function public.session_course_cancel_v1(p_workspace_id uuid, p_request_id uuid, p_enrolment_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $function$
declare
  v_done jsonb;
  v_e public.session_enrolments;
  v_ids uuid[];
  v_id uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  -- who does not belong to the business is told so; a member is told the same of a wrong enrolment and of somebody else's
  if public.session_caller_member(p_workspace_id) is null then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to cancel in this business');
  end if;
  select * into v_e from public.session_enrolments e where e.workspace_id = p_workspace_id and e.id = p_enrolment_id;
  if p_request_id is null or v_e.id is null or not public.session_may_act_for(p_workspace_id, v_e.member_id) then
    perform public.refuse('DKO09', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'cancel',
                                         md5(concat_ws('|', auth.uid(), 'course_cancel', p_enrolment_id)));
  if v_done is not null then
    return v_done;
  end if;
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || v_e.member_id::text, 0));
  perform 1 from public.sessions s
   where s.workspace_id = p_workspace_id and s.state = 'scheduled' and s.starts_at > now()
     and s.id in (select b.session_id from public.session_bookings b where b.enrolment_id = v_e.id and b.state <> 'cancelled')
   order by s.starts_at, s.id for update;
  select array_agg(l.id) into v_ids
    from (select b.id from public.session_bookings b
            join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
           where b.enrolment_id = v_e.id and b.state in ('booked', 'waiting', 'offered', 'held') and s.starts_at > now()
           order by s.starts_at, b.id for update of b) l;
  -- ended first: the places given up below find it so, and none of them ends it by itself
  perform public.session_enrolment_end(v_e.id, public.session_cancel_side(p_workspace_id, v_e.member_id));
  foreach v_id in array coalesce(v_ids, '{}') loop
    perform public.session_cancel_core(p_workspace_id, md5('session_course_cancel:' || v_id::text)::uuid, v_id);
  end loop;
  select * into v_e from public.session_enrolments e where e.id = p_enrolment_id;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('enrolment_id', v_e.id, 'state', v_e.state,
    'late', coalesce(v_e.cancelled_late, false), 'side', v_e.cancelled_side, 'sessions', coalesce(cardinality(v_ids), 0),
    'open_minor', public.session_enrolment_open_minor(v_e.id), 'currency', v_e.currency,
    'credit_open', not coalesce(v_e.price_kept, false)
      and exists (select 1 from public.session_enrolment_charged(v_e.id)),
    'replayed', false));
end;
$function$;
revoke execute on function public.session_course_cancel_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.session_course_cancel_v1(uuid, uuid, uuid) to authenticated;

-- ── the courses a person reads ──────────────────────────────────────────────────────────────────────────────────────

-- The courses with a session to come, or that the person holds or still owes, as the person calling reads them, or as
-- whoever may act for [p_member_id] reads them: price, VAT, dates with the places left, the first full date, what single
-- sessions already invoiced take off, and the person's enrolment. Nothing about anybody else.
create function public.session_courses_v1(p_workspace_id uuid, p_member_id uuid default null)
returns jsonb language plpgsql stable security definer set search_path = public as $function$
declare
  v_caller uuid := public.session_caller_member(p_workspace_id);
  v_member uuid := coalesce(p_member_id, v_caller);
  v_vat boolean := public.workspace_charges_vat(p_workspace_id);
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated() or v_member is null then
    return '[]'::jsonb;
  end if;
  if v_member is distinct from v_caller and not public.session_may_act_for(p_workspace_id, v_member) then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to read the courses of this person');
  end if;
  return (
    select coalesce(jsonb_agg(jsonb_build_object(
             'course_series_id', c.id, 'title', c.title, 'service_id', c.service_id, 'occurrences', c.occurrences,
             'price_minor', coalesce(c.price_minor, sv.price_cents, 0), 'currency', w.currency_code,
             'vat_percent', case when v_vat then public.vat_rate_percent_at(
               coalesce(sv.vat_rate_id, public.workspace_default_vat_rate_id(p_workspace_id)),
               (coalesce(n.first_at, now()) at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date) end,
             'join_mode', case when n.on_request then 'request' else 'direct' end,
             'first_full_at', n.first_full_at,
             -- once enrolled, the amount agreed has it taken off already
             'deduct_minor', case when h.enrolment ->> 'state' = 'active' then 0
               else public.session_course_deduct_minor(p_workspace_id, c.id, v_member, w.currency_code) end,
             'sessions', coalesce(n.sessions, '[]'::jsonb), 'enrolment', h.enrolment)
             order by coalesce(n.first_at, now()), c.title, c.id), '[]'::jsonb)
      from public.session_course_series c
      join public.workspaces w on w.id = c.workspace_id
      join public.services sv on sv.workspace_id = c.workspace_id and sv.id = c.service_id
      cross join lateral (
        select min(s.starts_at) as first_at, bool_or(public.session_join_mode(s) = 'request') as on_request,
               -- a place the person has already is not in the way of the course
               min(s.starts_at) filter (where p.free = 0 and not exists (
                 select 1 from public.session_bookings b where b.session_id = s.id and b.member_id = v_member
                                                           and b.state not in ('cancelled', 'waiting'))) as first_full_at,
               jsonb_agg(jsonb_build_object('session_id', s.id, 'starts_at', s.starts_at, 'ends_at', s.ends_at, 'places_left', p.free)
                         order by s.starts_at, s.id) as sessions
          from public.sessions s, lateral (select greatest(s.capacity - public.session_places_taken(s.id), 0) as free) p
         where s.workspace_id = p_workspace_id and s.course_series_id = c.id and s.state = 'scheduled' and s.starts_at > now()) n
      left join lateral (
        select jsonb_build_object('id', e.id, 'state', e.state, 'price_minor', e.price_minor, 'currency', e.currency,
                                  'open_minor', public.session_enrolment_open_minor(e.id),
                                  'paid_by', public.session_enrolment_paid_by(e.id), 'cancel_deadline', e.cancel_deadline) as enrolment
          from public.session_enrolments e
         where e.workspace_id = p_workspace_id and e.course_series_id = c.id and e.member_id = v_member
           and (public.session_enrolment_holds(e) or public.session_enrolment_open_minor(e.id) is not null)
         order by e.state, e.cancelled_at desc limit 1) h on true
     where c.workspace_id = p_workspace_id and (n.first_at is not null or h.enrolment is not null));
end;
$function$;
revoke execute on function public.session_courses_v1(uuid, uuid) from public, anon;
grant execute on function public.session_courses_v1(uuid, uuid) to authenticated;

select public.set_deskilo_schema_version(1323);
