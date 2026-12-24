-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a part of "Who sees me" more, off for everybody; a practitioner's minutes, 0 for everybody; an earlier app keeps both as they are)
--
-- "My busy times". A person who works for two businesses of this installation may let one of them know when they are taken at the
-- other: a start and an end, and nothing else. The account is the link; an account that did not open the part is not read.
--
--   * The part "busy_times" stands beside the parts of the profile in "account_field_audience", for nobody or for chosen spaces.
--     It is no part of the profile: visible_account and preview_my_account do not name it.
--   * session_practitioner_opened_by says whose times a business may read, session_practitioner_elsewhere reads them for a span,
--     practitioner_busy_times answers them for a day. Nothing is stored: a part switched off is empty at the next question.
--   * session_practitioner_away answers them beside the absences, so the times offered and the refusal of a date follow.
--     session_practitioner_absent is the part about absences alone.
--   * "travel_minutes" of a practitioner: a shorter way to a time taken elsewhere is said to the planner (DKO02, travel_short),
--     who may send the change again with "travel_reason". No customer is refused for it and no time is hidden.

-- ── the part of "Who sees me" ─────────────────────────────────────────────────────────────────────────
alter table public.account_field_audience drop constraint account_field_audience_field_check;
alter table public.account_field_audience add constraint account_field_audience_field_check
  check (field in ('identity', 'about', 'contact_channels', 'presence', 'reachability', 'busy_times'));
alter table public.account_field_audience add constraint account_field_audience_busy_times
  check (field <> 'busy_times' or audience in ('nobody', 'chosen_spaces'));
alter table public.account_field_audience_spaces drop constraint account_field_audience_spaces_field_check;
alter table public.account_field_audience_spaces add constraint account_field_audience_spaces_field_check
  check (field in ('identity', 'about', 'contact_channels', 'presence', 'reachability', 'busy_times'));

-- The three writers of a choice: the part is known, and its two wider audiences are refused.
-- restates 0315
CREATE OR REPLACE FUNCTION public.set_visibility(p_field text, p_audience text, p_workspaces uuid[] DEFAULT NULL::uuid[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if p_field is null or p_field not in
     ('identity', 'about', 'contact_channels', 'presence', 'reachability', 'busy_times') then
    raise exception 'unknown field';
  end if;
  if p_audience is null or p_audience not in
     ('nobody', 'my_spaces', 'chosen_spaces', 'signed_in') then
    raise exception 'unknown audience';
  end if;
  if p_audience = 'chosen_spaces' then
    if coalesce(cardinality(p_workspaces), 0) = 0 then
      raise exception 'choose at least one space';
    end if;
    if cardinality(p_workspaces) > 200 or exists (
         select 1 from unnest(p_workspaces) w
          where w is null or not exists (
            select 1 from public.members m
             where m.workspace_id = w and m.user_id = auth.uid()
               and m.status in ('active', 'paused'))) then
      raise exception 'choose spaces you belong to';
    end if;
  end if;
  perform public.write_account_audience(auth.uid(), p_field, p_audience, p_workspaces);
end;
$function$;

-- restates 0571: 4 of 92 lines change
CREATE OR REPLACE FUNCTION public.set_visibility_if_unchanged_network_v1(p_field text, p_audience text, p_workspace_refs text[], p_expected jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_audiences constant text[] := array['nobody', 'my_spaces', 'chosen_spaces', 'signed_in'];
  v_expected_refs text[];
  v_expected jsonb;
  v_current jsonb;
  v_refs text[];
begin
  perform public.mcp_require_native();
  v_me := auth.uid();
  if p_field is null or p_field not in
     ('identity', 'about', 'contact_channels', 'presence', 'reachability', 'busy_times') then
    raise exception 'unknown field' using errcode = '22023';
  end if;
  if p_audience is null or not (p_audience = any (v_audiences)) then
    raise exception 'unknown audience' using errcode = '22023';
  end if;
  if p_field in ('contact_channels', 'presence') and p_audience = 'signed_in' then
    raise exception 'this field never goes beyond your spaces' using errcode = '22023';
  end if;
  if p_field = 'busy_times' and p_audience in ('my_spaces', 'signed_in') then
    raise exception 'this part opens to chosen spaces only' using errcode = '22023';
  end if;

  -- The expected field: exactly {audience, workspace_refs}, well formed.
  if jsonb_typeof(p_expected) is distinct from 'object' then
    raise exception 'malformed expected visibility' using errcode = '22023';
  end if;
  if (select count(*) from jsonb_object_keys(p_expected)) <> 2
     or not (p_expected ? 'audience') or not (p_expected ? 'workspace_refs') then
    raise exception 'malformed expected visibility' using errcode = '22023';
  end if;
  if jsonb_typeof(p_expected->'audience') is distinct from 'string'
     or jsonb_typeof(p_expected->'workspace_refs') is distinct from 'array' then
    raise exception 'malformed expected visibility' using errcode = '22023';
  end if;
  if not ((p_expected->>'audience') = any (v_audiences))
     or jsonb_array_length(p_expected->'workspace_refs') > 200
     or exists (select 1 from jsonb_array_elements(p_expected->'workspace_refs') e
                 where jsonb_typeof(e) <> 'string') then
    raise exception 'malformed expected visibility' using errcode = '22023';
  end if;
  v_expected_refs := array(select distinct r collate "C"
                             from jsonb_array_elements_text(p_expected->'workspace_refs') r
                            order by 1);
  if exists (select 1 from unnest(v_expected_refs) r
              where not coalesce(public.workspace_network_ref_valid(r), false))
     or ((p_expected->>'audience') <> 'chosen_spaces' and cardinality(v_expected_refs) > 0) then
    raise exception 'malformed expected visibility' using errcode = '22023';
  end if;
  v_expected := jsonb_build_object('audience', p_expected->>'audience',
                                   'workspace_refs', to_jsonb(v_expected_refs));

  -- The intended chosen spaces: qualified references only, at least one.
  if p_audience = 'chosen_spaces' then
    if exists (select 1 from unnest(p_workspace_refs) r
                where r is null or not coalesce(public.workspace_network_ref_valid(r), false)) then
      raise exception 'malformed workspace reference' using errcode = '22023';
    end if;
    v_refs := array(select distinct r collate "C" from unnest(p_workspace_refs) r order by 1);
    if coalesce(cardinality(v_refs), 0) = 0 then
      raise exception 'choose at least one space' using errcode = '22023';
    end if;
    if cardinality(v_refs) > 200 then
      raise exception 'choose at most 200 spaces' using errcode = '22023';
    end if;
  elsif coalesce(cardinality(p_workspace_refs), 0) > 0 then
    raise exception 'spaces are chosen only with chosen spaces' using errcode = '22023';
  end if;

  perform public.account_visibility_lock(v_me);
  v_current := public.account_visibility_saved_field(v_me, p_field);
  if v_current is distinct from v_expected then
    raise exception 'visibility_conflict' using errcode = 'PT409', detail = v_current::text;
  end if;
  if p_audience = 'chosen_spaces' and exists (
       select 1 from unnest(v_refs) r
        where not ((v_current->>'audience') = 'chosen_spaces' and (v_current->'workspace_refs') ? r)
          and not public.account_space_eligible(v_me, r)) then
    raise exception 'choose spaces you belong to';
  end if;
  perform public.write_account_audience_refs(v_me, p_field, p_audience, v_refs);
  return jsonb_build_object('schema_version', 1,
                            'visibility', public.my_visibility_network_v1());
end;
$function$;

-- restates 0571
CREATE OR REPLACE FUNCTION public.write_account_audience_refs(p_user uuid, p_field text, p_audience text, p_refs text[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if p_user is null or p_user is distinct from auth.uid() then
    raise exception 'not authenticated';
  end if;
  perform public.account_visibility_lock(p_user);
  if p_field in ('contact_channels', 'presence') and p_audience = 'signed_in' then
    raise exception 'this field never goes beyond your spaces';
  end if;
  if p_field = 'busy_times' and p_audience in ('my_spaces', 'signed_in') then
    raise exception 'this part opens to chosen spaces only' using errcode = '22023';
  end if;
  insert into public.account_field_audience (user_id, field, audience)
  values (p_user, p_field, p_audience)
  on conflict (user_id, field) do update set audience = excluded.audience;
  delete from public.account_field_audience_spaces
   where user_id = p_user and field = p_field;
  if p_audience = 'chosen_spaces' then
    -- The stamp trigger (0566) maps a reference of this installation to its
    -- local id and refuses an unknown one; another installation's keeps none.
    insert into public.account_field_audience_spaces (user_id, field, workspace_network_id)
    select distinct p_user, p_field, r from unnest(p_refs) r where r is not null;
  end if;
  if p_field = 'reachability' then
    insert into public.account_contact_settings (user_id, available)
    values (p_user, p_audience = 'signed_in')
    on conflict (user_id) do update set available = excluded.available
     where public.account_contact_settings.available is distinct from excluded.available;
  end if;
end;
$function$;

-- The two reads of the page name the part beside the others.
-- restates 0566
CREATE OR REPLACE FUNCTION public.my_visibility()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_me uuid := auth.uid();
begin
  perform public.mcp_require_native();
  return jsonb_build_object(
    'fields', (select jsonb_object_agg(f, jsonb_build_object(
                 'audience', public.account_audience_of(v_me, f),
                 'workspaces', coalesce((select jsonb_agg(s.workspace_id order by s.workspace_id)
                                           from public.account_field_audience_spaces s
                                          where s.user_id = v_me and s.field = f
                                            and s.workspace_id is not null), '[]'::jsonb)))
                 from unnest(array['identity', 'about', 'contact_channels', 'presence', 'busy_times']) f),
    'reachability', jsonb_build_object(
                 'audience', public.account_audience_of(v_me, 'reachability'),
                 'workspaces', coalesce((select jsonb_agg(s.workspace_id order by s.workspace_id)
                                           from public.account_field_audience_spaces s
                                          where s.user_id = v_me and s.field = 'reachability'
                                            and s.workspace_id is not null), '[]'::jsonb)),
    'about', coalesce((select jsonb_build_object('profession', a.profession, 'bio', a.bio)
                         from public.account_about a where a.user_id = v_me),
                      jsonb_build_object('profession', '', 'bio', '')));
end;
$function$;

-- restates 0566
CREATE OR REPLACE FUNCTION public.my_visibility_network_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_me uuid := auth.uid();
begin
  perform public.mcp_require_native();
  return jsonb_build_object(
    'home', public.personal_home_descriptor(),
    'fields', (select jsonb_object_agg(f, jsonb_build_object(
                 'audience', public.account_audience_of(v_me, f),
                 'workspace_refs', coalesce((select jsonb_agg(s.workspace_network_id order by s.workspace_network_id)
                                               from public.account_field_audience_spaces s
                                              where s.user_id = v_me and s.field = f), '[]'::jsonb)))
                 from unnest(array['identity', 'about', 'contact_channels', 'presence', 'busy_times']) f),
    'reachability', jsonb_build_object(
                 'audience', public.account_audience_of(v_me, 'reachability'),
                 'workspace_refs', coalesce((select jsonb_agg(s.workspace_network_id order by s.workspace_network_id)
                                               from public.account_field_audience_spaces s
                                              where s.user_id = v_me and s.field = 'reachability'), '[]'::jsonb)),
    'about', coalesce((select jsonb_build_object('profession', a.profession, 'bio', a.bio)
                         from public.account_about a where a.user_id = v_me),
                      jsonb_build_object('profession', '', 'bio', '')));
end;
$function$;

-- ── whose times, and which ────────────────────────────────────────────────────────────────────────────
-- The account whose times elsewhere a business may read for one of its practitioners: linked to a practitioner who is not
-- retired, still of the business, and with the part open to exactly this business. Null otherwise.
create function public.session_practitioner_opened_by(p_workspace_id uuid, p_practitioner_id uuid)
returns uuid language sql stable security definer set search_path = public as $fn$
  select m.user_id
    from public.session_practitioners p
    join public.members m on m.workspace_id = p.workspace_id and m.id = p.member_id and m.status in ('active', 'paused')
    join public.account_field_audience a on a.user_id = m.user_id and a.field = 'busy_times' and a.audience = 'chosen_spaces'
    join public.account_field_audience_spaces c on c.user_id = m.user_id and c.field = 'busy_times' and c.workspace_id = p.workspace_id
   where p.workspace_id = p_workspace_id and p.id = p_practitioner_id and p.retired_at is null
$fn$;
revoke execute on function public.session_practitioner_opened_by(uuid, uuid) from public, anon, authenticated;

-- What that person leads at the other businesses within a span, merged. A business of the test side and a real one never fill
-- each other's time. The lead is found by the index that keeps a practitioner from two sessions at once ("occupied" holds the
-- session and its buffers), a further leader by the index of who leads what.
create function public.session_practitioner_elsewhere(p_workspace_id uuid, p_practitioner_id uuid, p_span tstzrange)
returns tstzmultirange language sql stable security definer set search_path = public as $fn$
  with there as materialized (
    select q.id, q.workspace_id
      from (select public.session_practitioner_opened_by(p_workspace_id, p_practitioner_id) as account) o
      join public.members n on n.user_id = o.account and n.workspace_id <> p_workspace_id
      join public.session_practitioners q on q.workspace_id = n.workspace_id and q.member_id = n.id
     where public.is_test_side(n.workspace_id) = public.is_test_side(p_workspace_id)
       and public.feature_effective(n.workspace_id, 'sessions')
  ),
  taken as (
    select tstzrange(s.starts_at, s.ends_at, '[)') as span
      from there t join public.sessions s on s.workspace_id = t.workspace_id and s.practitioner_id = t.id
     where public.session_state_occupies(s.state) and s.occupied && p_span
    union all
    select tstzrange(s.starts_at, s.ends_at, '[)')
      from there t join public.session_leaders l on l.practitioner_id = t.id and l.position > 0
                   join public.sessions s on s.id = l.session_id
     where public.session_state_occupies(s.state) and s.occupied && p_span
  )
  select coalesce(range_agg(k.span * p_span), '{}'::tstzmultirange) from taken k where k.span && p_span
$fn$;
revoke execute on function public.session_practitioner_elsewhere(uuid, uuid, tstzrange) from public, anon, authenticated;

-- The times taken elsewhere on a day by the clock of the business that asks, cut at its two midnights. For the server's own use.
create function public.practitioner_busy_times(p_workspace_id uuid, p_practitioner_id uuid, p_day date)
returns table (starts_at timestamptz, ends_at timestamptz) language sql stable security definer set search_path = public as $fn$
  select lower(b), upper(b)
    from (select coalesce(nullif(w.timezone, ''), 'UTC') as tz from public.workspaces w where w.id = p_workspace_id) z
    cross join lateral unnest(public.session_practitioner_elsewhere(p_workspace_id, p_practitioner_id,
      tstzrange(p_day::timestamp at time zone z.tz, (p_day + 1)::timestamp at time zone z.tz, '[)'))) b
   order by 1
$fn$;
revoke execute on function public.practitioner_busy_times(uuid, uuid, date) from public, anon, authenticated;
comment on function public.practitioner_busy_times(uuid, uuid, date) is
  'When a practitioner is taken at the other businesses of this installation on a day, start and end only, if their account opened "busy_times" to the business that asks';

-- ── time away ─────────────────────────────────────────────────────────────────────────────────────────
-- The part of the time away that is an absence of this business: what session_practitioner_away answered until now.
create function public.session_practitioner_absent(p_workspace_id uuid, p_practitioner_id uuid, p_span tstzrange)
returns tstzmultirange language sql stable security definer set search_path = public as $fn$
  select coalesce(range_agg(tstzrange(a.starts_at, a.ends_at, '[)') * p_span), '{}'::tstzmultirange)
    from public.session_practitioners p
    join public.member_absences a on a.workspace_id = p.workspace_id and a.member_id = p.member_id
   where p.workspace_id = p_workspace_id and p.id = p_practitioner_id
     and a.state in ('approved', 'in_force', 'ended') and tstzrange(a.starts_at, a.ends_at, '[)') && p_span
     and public.feature_effective(p_workspace_id, 'memberAbsences')
$fn$;
revoke execute on function public.session_practitioner_absent(uuid, uuid, tstzrange) from public, anon, authenticated;

-- Time away is one answer: an absence and a time taken elsewhere cannot be told apart in it.
-- restates 1342
create or replace function public.session_practitioner_away(p_workspace_id uuid, p_practitioner_id uuid, p_span tstzrange)
returns tstzmultirange language sql stable security definer set search_path = public as $fn$
  select public.session_practitioner_absent(p_workspace_id, p_practitioner_id, p_span)
       + public.session_practitioner_elsewhere(p_workspace_id, p_practitioner_id, p_span)
$fn$;
revoke execute on function public.session_practitioner_away(uuid, uuid, tstzrange) from public, anon, authenticated;

-- What follows from an absence asks about absences alone.
-- restates 1342
CREATE OR REPLACE FUNCTION public.absence_sessions_v1(p_workspace_id uuid, p_absence_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.absence_caller(p_workspace_id);
  v_people boolean := public.has_permission(p_workspace_id, 'viewRoster') or public.has_permission(p_workspace_id, 'manageServices');
  v_ends timestamptz;
  v_reader text;
  a public.member_absences;
begin
  select * into a from public.member_absences x where x.workspace_id = p_workspace_id and x.id = p_absence_id;
  v_reader := public.absence_reader(a, v_me);
  if a.id is null or v_reader is null then
    perform public.refuse('DKO19', '{"reason": "unknown"}'::jsonb, 'no such absence');
  end if;
  -- more days that are only asked for belong to the whole absence; the interval is the approved one
  v_ends := coalesce(case when v_reader = 'whole' then
                       (select (e.payload ->> 'ends_at')::timestamptz from public.events e
                         where e.id = a.event_id and e.status = 'pending') end, a.ends_at);
  return jsonb_build_object('absence_id', a.id, 'starts_at', a.starts_at, 'ends_at', v_ends, 'sessions', (
    select coalesce(jsonb_agg(jsonb_build_object('session_id', s.id,
             'what', case when s.origin = 'appointment' then 'appointment' when s.course_series_id is not null then 'course' else 'class' end,
             'service', v.name, 'starts_at', s.starts_at, 'ends_at', s.ends_at, 'practitioner_id', l.practitioner_id,
             'role', l.role, 'lead', l.position = 0,
             'other_teacher', exists (select 1 from public.session_leaders o
                                       where o.session_id = s.id and o.practitioner_id <> l.practitioner_id and o.role = 'teacher'
                                         and isempty(public.session_practitioner_absent(s.workspace_id, o.practitioner_id,
                                                                                      tstzrange(s.starts_at, s.ends_at, '[)')))),
             'booked', b.count, 'people', case when v_people then b.people end) order by s.starts_at, s.id), '[]'::jsonb)
      from public.absence_leads(p_workspace_id, a.member_id, tstzrange(a.starts_at, v_ends, '[)')) l
      join public.sessions s on s.id = l.session_id
      join public.services v on v.id = s.service_id
      cross join lateral (
        select count(*) as count, coalesce(jsonb_agg(jsonb_build_object('booking_id', k.id, 'member_id', k.member_id, 'person',
                 coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, '')) order by k.id), '[]'::jsonb) as people
          from public.session_bookings k join public.members m on m.id = k.member_id
         where k.session_id = s.id and k.state in ('booked', 'held')) b
     where a.state in ('requested', 'approved', 'in_force')));
end;
$function$;

-- ── the way between two places ────────────────────────────────────────────────────────────────────────
alter table public.session_practitioners add column travel_minutes integer not null default 0
  constraint session_practitioners_travel_minutes check (travel_minutes between 0 and 240);

-- Whether somebody a change put onto a date has less than their minutes to a time taken elsewhere, before it or after it.
create function public.session_date_travel_short(e public.session_timetable_entries, p_before public.session_timetable_exceptions, p_day date)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (
    select 1
      from (select * from public.session_date_placed(e, (select t from public.session_timetable_exceptions t
                                                          where t.entry_id = e.id and t.recurrence_date = p_day), p_day)
            except select * from public.session_date_placed(e, p_before, p_day)) n
      join public.session_practitioners p on p.id = n.practitioner_id and p.travel_minutes > 0
     where not isempty(public.session_practitioner_elsewhere(e.workspace_id, p.id,
             tstzrange(lower(n.span) - make_interval(mins => p.travel_minutes), upper(n.span) + make_interval(mins => p.travel_minutes), '[)'))))
$fn$;
revoke execute on function public.session_date_travel_short(public.session_timetable_entries, public.session_timetable_exceptions, date)
  from public, anon, authenticated;

-- A change that leaves too short a way is refused until it carries a reason; the other lines are as they were.
-- restates 1342: 7 of 103 lines change
CREATE OR REPLACE FUNCTION public.session_exception_save(p_workspace_id uuid, p_entry_id uuid, p_expected_revision integer, p_recurrence_date date, p_change jsonb, p_booked text DEFAULT 'keep'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  e public.session_timetable_entries;
  v_kind text := p_change ->> 'kind';
  v_result jsonb;
  x public.session_timetable_exceptions;
  s public.sessions;
  v_lead uuid := (p_change ->> 'practitioner_id')::uuid;
  v_leaders jsonb;
  v_capacity int;
  v_booked int;
begin
  perform public.session_timetable_guard(p_workspace_id);
  perform public.session_timetable_lock(p_workspace_id);
  -- #3636 what becomes of the booked sessions the change touches: keep, move with it, or cancel (the people booked
  -- are told while the session notices are on)
  if coalesce(p_booked, 'keep') not in ('keep', 'move', 'cancel') then
    raise exception 'a booked session is kept, moved or cancelled' using errcode = 'DKO01', detail = 'booked_unknown';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('session_entry:' || p_entry_id::text, 0));
  select * into e from public.session_timetable_entries t where t.id = p_entry_id and t.workspace_id = p_workspace_id;
  if e.id is null then
    raise exception 'no such timetable entry' using errcode = 'DKO01', detail = 'entry_unknown';
  end if;
  if e.revision is distinct from p_expected_revision then
    raise exception 'the entry changed since it was read' using errcode = 'DKO05', detail = e.revision::text;
  end if;
  if extract(isodow from p_recurrence_date)::int <> e.weekday or p_recurrence_date < e.valid_from
     or (e.valid_until is not null and p_recurrence_date > e.valid_until) then
    raise exception 'the entry has no session that day' using errcode = 'DKO01', detail = 'not_a_recurrence';
  end if;
  if v_kind = 'moved' and exists (select 1 from public.closure_days c
                                   where c.workspace_id = p_workspace_id and c.day = (p_change ->> 'moved_to_date')::date) then
    raise exception 'the business is closed that day' using errcode = 'DKO01', detail = 'closed_day';
  end if;

  select * into x from public.session_timetable_exceptions t where t.entry_id = e.id and t.recurrence_date = p_recurrence_date;
  if p_change is not null and v_kind is distinct from 'cancelled' then
    v_capacity := case when p_change ? 'capacity' then (p_change ->> 'capacity')::int else x.capacity end;
    if p_change ? 'leaders' then
      v_leaders := nullif(p_change -> 'leaders', 'null'::jsonb);
      if v_leaders is not null then
        v_leaders := public.session_leaders_given(p_workspace_id, e.service_id, v_leaders, p_change ->> 'practitioner_id');
      end if;
    elsif x.leaders is not null then
      v_leaders := public.session_leaders_led_by(x.leaders, coalesce(v_lead, x.practitioner_id));
    end if;
    v_lead := coalesce((v_leaders -> 0 ->> 'practitioner_id')::uuid, v_lead);
  end if;

  if p_change is null then
    delete from public.session_timetable_exceptions t where t.entry_id = e.id and t.recurrence_date = p_recurrence_date;
  else
    insert into public.session_timetable_exceptions (workspace_id, entry_id, recurrence_date, kind, moved_to_date,
                                                     moved_to_time, practitioner_id, room_id, leaders, capacity)
    values (p_workspace_id, e.id, p_recurrence_date, v_kind, (p_change ->> 'moved_to_date')::date,
            (p_change ->> 'moved_to_time')::time, v_lead, (p_change ->> 'room_id')::uuid,
            v_leaders, v_capacity)
    on conflict (workspace_id, entry_id, recurrence_date) do update
      set kind = excluded.kind, moved_to_date = excluded.moved_to_date, moved_to_time = excluded.moved_to_time,
          practitioner_id = excluded.practitioner_id, room_id = excluded.room_id,
          leaders = excluded.leaders, capacity = excluded.capacity;
  end if;
  -- nobody is put onto a time they are away; calling the date off is always possible
  if v_kind is distinct from 'cancelled' then
    perform public.session_date_present(e, x, p_recurrence_date);
    -- The way from or to a place elsewhere may be too short: the planner decides, and says why. The reason stays in the change
    -- as it was laid down. A date that goes back to its weekly place is asked nothing.
    if p_change is not null and coalesce(btrim(p_change ->> 'travel_reason'), '') = ''
       and public.session_date_travel_short(e, x, p_recurrence_date) then
      raise exception 'the time to get there is short' using errcode = 'DKO02', detail = 'travel_short',
            hint = coalesce((p_change ->> 'moved_to_date')::date, p_recurrence_date)::text;
    end if;
  end if;
  -- The places of the date, never fewer than are taken. They change on a booked date too: everybody booked keeps their
  -- place, so there is nothing to keep, move or call off.
  if v_capacity is distinct from x.capacity and v_kind is distinct from 'cancelled' then
    perform public.session_entries_lock(array[e.id]);
    select * into s from public.sessions t
     where t.entry_id = e.id and t.recurrence_date = p_recurrence_date and t.occurrence_index = 0 and t.state = 'scheduled' for update;
    v_booked := public.session_places_taken(s.id);
    if coalesce(v_capacity, e.capacity) < v_booked then
      perform public.refuse('DKO01', jsonb_build_object('reason', 'places_booked', 'booked', v_booked), 'more places are booked that day');
    end if;
    update public.sessions set capacity = coalesce(v_capacity, e.capacity), revision = revision + 1
     where id = s.id and capacity <> coalesce(v_capacity, e.capacity);
  end if;
  update public.session_timetable_entries set revision = revision + 1 where id = e.id returning * into e;

  v_result := public.session_generate(e.id, public.session_horizon(p_workspace_id), coalesce(p_booked, 'keep'));
  -- more places than before go to the people waiting first
  if coalesce(v_capacity, e.capacity) > s.capacity then
    while public.session_promote_first(p_workspace_id, s.id) is not null loop
    end loop;
  end if;
  return jsonb_build_object('entry_id', e.id, 'revision', e.revision, 'sessions', v_result);
end;
$function$;

-- The practitioner is saved with the minutes; the other lines are as they were.
drop function if exists public.session_practitioner_save_v1(uuid, uuid, text, text, uuid[], jsonb, int, jsonb);
-- restates 1260: 5 of 94 lines change
CREATE OR REPLACE FUNCTION public.session_practitioner_save_v1(p_workspace_id uuid, p_id uuid, p_display_name text, p_public_lines text, p_service_ids uuid[], p_hours jsonb, p_expected_revision integer DEFAULT NULL::integer, p_engagements jsonb DEFAULT NULL::jsonb, p_travel_minutes integer DEFAULT NULL::integer)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
  v_item jsonb;
  v_engagement uuid;
begin
  if public.mcp_is_delegated() then
    raise exception 'an assistant does not save a practitioner' using errcode = 'DKN01';
  end if;
  if not public.has_permission(p_workspace_id, 'manageServices') then
    raise exception 'only whoever manages the services saves a practitioner' using errcode = 'DKN01';
  end if;
  if p_hours is not null and jsonb_typeof(p_hours) <> 'array' then
    raise exception 'the hours are a list' using errcode = 'DKO01', detail = 'hours_shape';
  end if;
  if p_engagements is not null and jsonb_typeof(p_engagements) <> 'array' then
    raise exception 'the engagements are a list' using errcode = 'DKO01', detail = 'engagements_shape';
  end if;
  if p_id is null then
    insert into public.session_practitioners (workspace_id, display_name, public_lines, travel_minutes)
    values (p_workspace_id, btrim(p_display_name), btrim(coalesce(p_public_lines, '')), coalesce(p_travel_minutes, 0))
    returning id into v_id;
  else
    update public.session_practitioners
       set display_name = btrim(p_display_name), public_lines = btrim(coalesce(p_public_lines, '')),
           -- an app that does not know the minutes sends none and leaves them
           travel_minutes = coalesce(p_travel_minutes, travel_minutes)
     where id = p_id and workspace_id = p_workspace_id
       and (p_expected_revision is null or revision = p_expected_revision)
    returning id into v_id;
    -- #4801: written over the revision read only; another manager's change since is never overwritten
    if v_id is null and p_expected_revision is not null
       and exists (select 1 from public.session_practitioners where id = p_id and workspace_id = p_workspace_id) then
      raise exception 'the practitioner changed since it was read' using errcode = 'DKO05', detail = 'practitioner_changed';
    end if;
    if v_id is null then
      raise exception 'not a practitioner of this business' using errcode = 'DKO01', detail = 'practitioner_unknown';
    end if;
  end if;
  -- the services and the week are written whole: what the sheet holds is what the practitioner keeps
  delete from public.session_practitioner_services where workspace_id = p_workspace_id and practitioner_id = v_id;
  insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
  select p_workspace_id, v_id, s from unnest(coalesce(p_service_ids, '{}'::uuid[])) as s;
  delete from public.session_practitioner_hours where workspace_id = p_workspace_id and practitioner_id = v_id;
  insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, on_date, starts, ends, available)
  select p_workspace_id, v_id, (h ->> 'weekday')::int, (h ->> 'on_date')::date, (h ->> 'starts')::time,
         (h ->> 'ends')::time, coalesce((h ->> 'available')::boolean, true)
    from jsonb_array_elements(coalesce(p_hours, '[]'::jsonb)) as h;
  -- #4352: the engagements are not written whole: those named by id are ended (first, so one ended on a day and the next
  -- begun that day never meet), the others are added, and an engagement the list does not name is kept as it is
  for v_item in select e from jsonb_array_elements(coalesce(p_engagements, '[]'::jsonb)) as e where e ? 'id' loop
    update public.session_practitioner_engagements
       set valid_until = (v_item ->> 'valid_until')::date
     where id = (v_item ->> 'id')::uuid and practitioner_id = v_id and workspace_id = p_workspace_id;
    if not found then
      raise exception 'not an engagement of this practitioner' using errcode = 'DKO01', detail = 'engagement_unknown';
    end if;
  end loop;
  for v_item in select e from jsonb_array_elements(coalesce(p_engagements, '[]'::jsonb)) as e where not e ? 'id' loop
    insert into public.session_practitioner_engagements (workspace_id, practitioner_id, kind, valid_from, valid_until)
    values (p_workspace_id, v_id, v_item ->> 'kind', (v_item ->> 'valid_from')::date, (v_item ->> 'valid_until')::date)
    returning id into v_engagement;
    if v_item ->> 'member_id' is not null then
      insert into public.session_practitioner_engagement_members (engagement_id, workspace_id, member_id)
      values (v_engagement, p_workspace_id, (v_item ->> 'member_id')::uuid);
    end if;
    if v_item ->> 'supplier_id' is not null then
      insert into public.session_practitioner_engagement_suppliers (engagement_id, workspace_id, supplier_id)
      values (v_engagement, p_workspace_id, (v_item ->> 'supplier_id')::uuid);
    end if;
    -- said now, not when the transaction ends: an employee names a member, a contractor or a supplied practitioner a supplier
    if (v_item ->> 'kind' = 'employee' and v_item ->> 'member_id' is null)
       or (v_item ->> 'kind' in ('contractor', 'supplied') and v_item ->> 'supplier_id' is null) then
      raise exception 'an employee is linked to a member, a contractor or a supplied practitioner to a supplier'
        using errcode = 'DKO01', detail = 'engagement_link';
    end if;
    -- the services it covers, among those the practitioner gives (written above); none named covers them all
    if jsonb_typeof(v_item -> 'service_ids') = 'array' then
      if exists (select 1 from jsonb_array_elements_text(v_item -> 'service_ids') as s
                  where not exists (select 1 from public.session_practitioner_services ps
                                     where ps.practitioner_id = v_id and ps.service_id = s::uuid)) then
        raise exception 'the practitioner gives this service' using errcode = 'DKO01', detail = 'practitioner_service';
      end if;
      insert into public.session_practitioner_engagement_services (engagement_id, workspace_id, service_id)
      select distinct v_engagement, p_workspace_id, s::uuid from jsonb_array_elements_text(v_item -> 'service_ids') as s;
    end if;
  end loop;
  return v_id;
end;
$function$;
revoke execute on function public.session_practitioner_save_v1(uuid, uuid, text, text, uuid[], jsonb, int, jsonb, int) from public, anon;
grant execute on function public.session_practitioner_save_v1(uuid, uuid, text, text, uuid[], jsonb, int, jsonb, int) to authenticated;

-- ── the person's own list ─────────────────────────────────────────────────────────────────────────────
-- What a business learns names the part where the business is one that may read it.
-- restates 1346: 7 of 96 lines change
CREATE OR REPLACE FUNCTION public.my_business_capacities_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := auth.uid();
begin
  -- the account itself, in the app: the guard of every personal read
  perform public.mcp_require_native();
  return jsonb_build_object('businesses', coalesce((
    with mine as (
      select m.id, m.workspace_id, m.status, m.joined_at, gone.applied_on as gone_on,
             -- a request that was refused never was a membership
             m.status = 'pending' or (m.status = 'exited' and coalesce(gone.from_status, '') = 'pending') as asked
        from public.members m
        left join lateral (select c.applied_on, c.from_status from public.member_term_changes c
                            where c.member_id = m.id and c.kind = 'status' and c.to_status = 'exited' and c.state = 'applied'
                            order by c.applied_on desc, c.created_datetime desc limit 1) gone on m.status = 'exited'
       where m.user_id = v_me and not m.is_kiosk
    ),
    held as (
      select n.workspace_id, 1 as rank, case when n.asked then 'request' else 'member' end as kind,
             (n.joined_at at time zone z.tz)::date as since, n.gone_on as until, n.status = 'exited' as ended
        from mine n join public.workspaces w on w.id = n.workspace_id
             cross join lateral (select coalesce(nullif(w.timezone, ''), 'UTC') as tz) z
      union all
      -- a practitioner without a written engagement is still one, with no day; parted, every engagement ends that day at
      -- the latest, and one that had not begun by then never began
      select p.workspace_id, 2, 'practitioner', e.valid_from, least(e.valid_until, z.parted), false
        from mine n join public.session_practitioners p on p.workspace_id = n.workspace_id and p.member_id = n.id
             join public.workspaces w on w.id = p.workspace_id
             cross join lateral (select (p.retired_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date as parted) z
             left join public.session_practitioner_engagements e on e.practitioner_id = p.id and e.workspace_id = p.workspace_id
       where z.parted is null or e.valid_from is null or e.valid_from < z.parted
      union all
      select g.workspace_id, 3, 'billing', (g.accepted_at at time zone z.tz)::date, (g.revoked_at at time zone z.tz)::date,
             g.revoked_at is not null
        from public.billing_access_grants g join public.workspaces w on w.id = g.workspace_id
             cross join lateral (select coalesce(nullif(w.timezone, ''), 'UTC') as tz) z
       where g.principal_user_id = v_me and g.accepted_at is not null
      union all
      select k.workspace_id, 4, 'guest', (k.created_datetime at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date, null, false
        from public.class_guest_keys k join public.workspaces w on w.id = k.workspace_id
       where k.account_id = v_me and k.member_id = public.class_guest_of(k.workspace_id, v_me)
    ),
    capacities as (
      select h.workspace_id,
             jsonb_agg(jsonb_build_object('kind', h.kind, 'since', h.since, 'until', h.until,
                         'state', case when h.ended or h.until <= t.today then 'ended'
                                       when h.since > t.today then 'ahead'
                                       else 'holds' end)
                       order by h.rank, h.since nulls first, h.until nulls last) as list
        from held h cross join lateral (select public.workspace_today(h.workspace_id) as today) t
       group by h.workspace_id
    ),
    -- the parts the account shows to anybody of a space at all: the others need no look at who is there
    shown as materialized (
      select f.part, f.rank from unnest(array['about', 'contact_channels', 'presence', 'reachability']) with ordinality f(part, rank)
       where public.community_field_shown(v_me, f.part, null)
    ),
    -- Who of a business is answered about the account, as member_profile_purposes has it: everybody there once it is a
    -- member, whoever decides the requests while it asks. Without a membership the business reads no profile.
    readers as (
      select n.workspace_id, n.status, r.user_id
        from mine n join public.members r on r.workspace_id = n.workspace_id and r.user_id <> v_me and r.status in ('active', 'paused')
       where n.status in ('active', 'paused')
          or (n.status = 'pending' and public.member_has_permission(r.id, 'manageMembers'))
    )
    select jsonb_agg(jsonb_build_object(
             'workspace_id', w.id,
             'name', nullif(btrim(w.name), ''),
             'test_side', w.environment = 'dev',
             'capacities', c.list,
             -- name and photo come with every answer of the members' list; the other parts as community_field_shown says
             -- for one of the readers. A request shows neither the profession nor who may write.
             'parts', (select coalesce(jsonb_agg(x.part order by x.rank), '[]'::jsonb)
                         from (select 'identity' as part, 0::bigint as rank
                                where exists (select 1 from readers r where r.workspace_id = w.id)
                               union all
                               select s.part, s.rank from shown s
                                where exists (select 1 from readers r
                                               where r.workspace_id = w.id
                                                 and (r.status <> 'pending' or s.part in ('contact_channels', 'presence'))
                                                 and public.community_field_shown(v_me, s.part, r.user_id))
                               union all
                               -- not a part of the profile: the planner is told when the person is taken elsewhere
                               select 'busy_times', 9
                                where exists (select 1 from public.session_practitioners p
                                               where p.workspace_id = w.id
                                                 and public.session_practitioner_opened_by(p.workspace_id, p.id) = v_me)) x))
             order by nullif(btrim(w.name), '') is null, lower(btrim(w.name)), w.id)
      from capacities c join public.workspaces w on w.id = c.workspace_id), '[]'::jsonb));
end
$function$;

select public.set_deskilo_schema_version(1348);
