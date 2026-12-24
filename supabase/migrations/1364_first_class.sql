-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two new functions; a class or a course on site may stand without a room)
--
-- A class put on the timetable in one write: the service, who gives it and its weekly entries, or nothing of them.
--
--   * p_class.service: `{"id"}` of a service that exists, or the fields of a new one (name, price_cents, vat_rate_id,
--     supply_class, duration_minutes: what create_service_v1 takes) with `usual_capacity`. A new one is offered as a class
--     given on site.
--   * p_class.entry: what session_entry_save takes for a new entry, without the service and the weekday. Its
--     `practitioner_id`, and that of each of its `leaders`, is a practitioner or `"me"`, the caller.
--   * p_class.weekdays: the days of the week, each once. Every day becomes an entry of its own.
-- The caller becomes a practitioner under the name of their account when they are none yet. They are found by the member a
-- practitioner is linked to, or as the practitioner they wrote down under their own name before. The practitioner made here is linked
-- to the caller's own active member, read from the session and never from the call: whoever gives the class is its teacher with
-- their own account. One who is there already keeps the link they have or have not; nobody else's link and no consent is written
-- (session_practitioners_consent_rule).
-- A teacher who does not give the service yet gives it from now on; their hours, engagements and other services stay.
-- Refusals: DKN01 (no right, an assistant, the sessions are off); DKO01 class_malformed, weekdays_malformed,
-- practitioner_unknown, practitioner_name_missing; DKG07 (the request id was used for something else); and those of
-- create_service_v1, session_practitioner_save_v1 and session_entry_save as they are.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- ── a class may stand without a room ──
-- A studio sets its hours before it lists its rooms: the page says of such a class that it has none. An appointment keeps
-- its room, because its free times are found by it.
do $do$
declare v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.sessions_rules()'::regprocedure),
    $o$  if new.room_id is null and coalesce(v_service.delivery, 'on_site') <> 'online' then
    raise exception 'a session on site has its room'$o$,
    $n$  if new.room_id is null and v_service.offered_as = 'appointment' and coalesce(v_service.delivery, 'on_site') <> 'online' then
    raise exception 'an appointment on site has its room'$n$);
  if v_def is null then raise exception 'sessions_rules: the rule of the room is not where it was' using errcode = 'DKG07'; end if;
  execute v_def;
end;
$do$;

-- ── one write ──
-- The practitioner the caller is in this business: the one linked to their membership, else the one they wrote
-- down themselves under the name of their own account; null when they are none.
create function public.session_practitioner_of_caller(p_workspace_id uuid)
returns uuid language sql stable security definer set search_path = public as $fn$
  select coalesce(
    (select p.id from public.session_practitioners p
       join public.members m on m.workspace_id = p.workspace_id and m.id = p.member_id and m.status = 'active'
      where p.workspace_id = p_workspace_id and m.user_id = auth.uid() and p.retired_at is null),
    (select p.id from public.session_practitioners p
      where p.workspace_id = p_workspace_id and p.created_by_user = auth.uid() and p.member_id is null and p.retired_at is null
        and p.display_name = btrim(left(public.account_display_name(auth.uid()), 80))
      order by p.created_datetime limit 1));
$fn$;
revoke execute on function public.session_practitioner_of_caller(uuid) from public, anon, authenticated;

create function public.session_first_class_v1(p_workspace_id uuid, p_request_id uuid, p_class jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_digest text := md5(p_class::text);
  v_member uuid;
  v_done jsonb;
  v_given jsonb := p_class -> 'service';
  v_entry jsonb := p_class -> 'entry';
  v_days int[];
  v_service uuid;
  v_made uuid;
  v_me uuid;
  v_name text;
  v_teacher uuid;
  v_day int;
  v_saved jsonb;
  v_entries jsonb := '[]'::jsonb;
begin
  v_member := public.command_actor(p_workspace_id, 'manageServices', 'sessions',
    p_refusal => 'the timetable is written by whoever manages the services, never by an assistant',
    p_off_refusal => 'the sessions are off', p_off_code => 'DKN01');
  if coalesce(jsonb_typeof(v_given), '') <> 'object' or coalesce(jsonb_typeof(v_entry), '') <> 'object'
     or coalesce(jsonb_typeof(p_class -> 'weekdays'), '') <> 'array' then
    raise exception 'a first class names its request, its service, its entry and its weekdays' using errcode = 'DKO01', detail = 'class_malformed';
  end if;
  select array_agg(d::int order by d::int) into v_days from jsonb_array_elements_text(p_class -> 'weekdays') d;
  if v_days is null or not v_days <@ array[1, 2, 3, 4, 5, 6, 7]
     or cardinality(v_days) <> (select count(distinct d) from unnest(v_days) d) then
    raise exception 'the weekdays are days of the week, each once' using errcode = 'DKO01', detail = 'weekdays_malformed';
  end if;
  v_done := public.request_begin(p_workspace_id, p_request_id, 'first_class', v_digest);
  if v_done is not null then return v_done; end if;
  -- held from here on, so that two first classes sent at once do not make the caller a practitioner twice
  perform public.session_timetable_lock(p_workspace_id);

  if v_given ? 'id' then
    v_service := (v_given ->> 'id')::uuid;
  else
    -- a request keeps one answer under its id, so the service is created under an id made from this one
    v_service := (public.create_service_v1(p_workspace_id, md5(p_request_id::text || ':service')::uuid,
                                           v_given - 'usual_capacity') ->> 'id')::uuid;
    update public.services
       set offered_as = 'class', usual_capacity = (v_given ->> 'usual_capacity')::int, delivery = 'on_site'
     where id = v_service and workspace_id = p_workspace_id;
  end if;

  if v_entry ->> 'practitioner_id' = 'me' or jsonb_path_exists(v_entry, '$.leaders[*] ? (@.practitioner_id == "me")') then
    v_me := public.session_practitioner_of_caller(p_workspace_id);
    if v_me is null then
      v_name := btrim(left(public.account_display_name(auth.uid()), 80));
      if v_name = '' then
        raise exception 'the account has no name to give the class under' using errcode = 'DKO01', detail = 'practitioner_name_missing';
      end if;
      v_made := public.session_practitioner_save_v1(p_workspace_id, null, v_name, '', array[]::uuid[], '[]'::jsonb);
      v_me := v_made;
      -- the caller's own member and nobody else's: the rule on links is opened for this one row and closed again
      perform set_config('deskilo.role_link', 'on', true);
      update public.session_practitioners set member_id = v_member where id = v_made and workspace_id = p_workspace_id;
      perform set_config('deskilo.role_link', '', true);
    end if;
    if v_entry ->> 'practitioner_id' = 'me' then
      v_entry := v_entry || jsonb_build_object('practitioner_id', v_me);
    end if;
    if jsonb_typeof(v_entry -> 'leaders') = 'array' then
      v_entry := v_entry || jsonb_build_object('leaders', (
        select jsonb_agg(case when x ->> 'practitioner_id' = 'me' then x || jsonb_build_object('practitioner_id', v_me) else x end order by o)
          from jsonb_array_elements(v_entry -> 'leaders') with ordinality y(x, o)));
    end if;
  end if;

  -- a service that is not offered is left to session_entry_save, which says so
  if exists (select 1 from public.services s where s.id = v_service and s.workspace_id = p_workspace_id and s.offered_as is not null) then
    for v_teacher in
      select distinct t.id from (
        select (v_entry ->> 'practitioner_id')::uuid as id
        union all
        select (x ->> 'practitioner_id')::uuid
          from jsonb_array_elements(case when jsonb_typeof(v_entry -> 'leaders') = 'array' then v_entry -> 'leaders' else '[]'::jsonb end) x
         where x ->> 'role' = 'teacher') t
       where t.id is not null
         and not exists (select 1 from public.session_practitioner_services ps where ps.practitioner_id = t.id and ps.service_id = v_service)
    loop
      -- touched so that its revision moves on: a sheet of this practitioner read before would otherwise take the service away
      update public.session_practitioners set display_name = display_name where id = v_teacher and workspace_id = p_workspace_id;
      if not found then
        raise exception 'not a practitioner of this business' using errcode = 'DKO01', detail = 'practitioner_unknown';
      end if;
      insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
      values (p_workspace_id, v_teacher, v_service);
    end loop;
  end if;

  foreach v_day in array v_days loop
    v_saved := public.session_entry_save(p_workspace_id, null, null,
      v_entry || jsonb_build_object('service_id', v_service, 'weekday', v_day));
    v_entries := v_entries || jsonb_build_array(v_saved || jsonb_build_object('weekday', v_day));
  end loop;
  return public.request_finish(p_workspace_id, p_request_id, 'first_class', v_digest, jsonb_build_object(
    'service_id', v_service, 'service_made', not v_given ? 'id', 'practitioner_id', v_entry -> 'practitioner_id',
    'practitioner_made', v_made, 'entries', v_entries));
end;
$fn$;
revoke execute on function public.session_first_class_v1(uuid, uuid, jsonb) from public, anon;
grant execute on function public.session_first_class_v1(uuid, uuid, jsonb) to authenticated;

-- ── who put the teacher of an appointment there ──
-- One row for each teacher of an appointment: who put them there (null: nobody is known to have) and when. A teacher who leaves the
-- appointment loses their row, so coming back is a new placing; a row goes with its session. The leaders of a session are read
-- by every member of the business; this table by nobody but the server's own functions.
-- audience: nobody reads it but the access rule of the client records
create table public.session_teacher_placements (
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  session_id uuid not null,
  practitioner_id uuid not null,
  placed_by uuid,
  placed_at timestamptz not null default now(),
  -- the teacher came with a move: the appointment was booked with another one, or they had been placed on it after that
  taken_over boolean not null default false,
  primary key (session_id, practitioner_id),
  foreign key (workspace_id, session_id) references public.sessions (workspace_id, id) on delete cascade,
  foreign key (workspace_id, practitioner_id) references public.session_practitioners (workspace_id, id)
);
comment on table public.session_teacher_placements is
  'Who put the teacher of an appointment there, and when. Written by the trigger on session_leaders, read by client_record_access.';
select public.ensure_system_columns('session_teacher_placements');
create index session_teacher_placements_practitioner on public.session_teacher_placements (practitioner_id);
select public.ensure_table_guards('public.session_teacher_placements', null, null);
drop policy if exists session_teacher_placements_select on public.session_teacher_placements;
revoke all on table public.session_teacher_placements from public, anon, authenticated;

-- Keeps session_teacher_placements in step with the leaders of an appointment, whichever command writes them. A change of a
-- row's engagement or position alone is no placing.
create function public.session_teacher_placed()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if tg_op = 'UPDATE' and (new.session_id, new.practitioner_id, new.role) is not distinct from (old.session_id, old.practitioner_id, old.role) then
    return null;
  end if;
  if tg_op <> 'INSERT' then
    delete from public.session_teacher_placements t where t.session_id = old.session_id and t.practitioner_id = old.practitioner_id;
  end if;
  if tg_op <> 'DELETE' and new.role = 'teacher'
     and exists (select 1 from public.sessions s where s.id = new.session_id and s.origin = 'appointment') then
    -- now() is the time of the transaction, as in a booking's created_datetime: a booking and the teacher it is made with
    -- have the same one
    insert into public.session_teacher_placements (workspace_id, session_id, practitioner_id, placed_by, placed_at)
    values (new.workspace_id, new.session_id, new.practitioner_id, auth.uid(), now());
  end if;
  return null;
end;
$fn$;
revoke execute on function public.session_teacher_placed() from public, anon, authenticated;
create trigger session_teacher_placed after insert or update or delete on public.session_leaders
  for each row execute function public.session_teacher_placed();

-- After a move: the teacher of the new session is the one the moved booking was made with, or was put there before by somebody
-- else than the one who moves it, or has taken it over. A move books anew, so the new booking's own time says nothing of that.
create function public.session_teacher_moved(p_from_booking_id uuid, p_to_session_id uuid)
returns void language sql volatile security definer set search_path = public as $fn$
  update public.session_teacher_placements t set taken_over = true
    from public.session_bookings b
   where b.id = p_from_booking_id and t.session_id = p_to_session_id
     and not exists (select 1 from public.session_teacher_placements o
                      where o.session_id = b.session_id and o.practitioner_id = t.practitioner_id
                        and (not o.taken_over and o.placed_at <= b.created_datetime or o.placed_by <> t.placed_by));
$fn$;
revoke execute on function public.session_teacher_moved(uuid, uuid) from public, anon, authenticated;

do $do$
declare v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.reschedule_appointment_once(uuid, uuid, uuid, uuid, timestamptz)'::regprocedure),
    $o$  return public.session_request_end(p_workspace_id, p_request_id, jsonb_strip_nulls(jsonb_build_object($o$,
    $n$  perform public.session_teacher_moved(v_b.id, v_s.id);
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_strip_nulls(jsonb_build_object($n$);
  if v_def is null then raise exception 'reschedule_appointment_once: its answer is not where it was' using errcode = 'DKG07'; end if;
  execute v_def;
end;
$do$;

-- The appointments there are. Their requests are kept and say who named which teacher, and when; an appointment no request
-- gave another teacher has the one it was made with. Where the requests name another teacher than the one who stands there,
-- nobody is known to have put them there.
with named as (
  -- each request that named the teacher of an appointment: its booking or its move, then every reassignment
  select r.operation, (r.outcome ->> 'session_id')::uuid as session_id, (r.outcome ->> 'practitioner_id')::uuid as practitioner_id,
         r.created_by_user, r.created_datetime,
         lag(r.outcome ->> 'practitioner_id') over (partition by r.outcome ->> 'session_id' order by r.created_datetime) as before
    from public.session_requests r
   where r.operation in ('book', 'reassign') and r.outcome ? 'session_id' and r.outcome ? 'practitioner_id'
), placed as (
  -- a request that named the teacher who stood there already placed nobody
  select distinct on (n.session_id) n.* from named n
   where n.practitioner_id::text is distinct from n.before order by n.session_id, n.created_datetime desc
)
insert into public.session_teacher_placements (workspace_id, session_id, practitioner_id, placed_by, placed_at)
select l.workspace_id, l.session_id, l.practitioner_id,
       case when p.session_id is null then s.created_by_user
            when p.practitioner_id <> l.practitioner_id then null
            when p.operation = 'book' then s.created_by_user else p.created_by_user end,
       case when p.session_id is null then s.created_datetime
            when p.practitioner_id <> l.practitioner_id then l.modified_datetime
            when p.operation = 'book' then s.created_datetime else p.created_datetime end
  from public.session_leaders l
  join public.sessions s on s.id = l.session_id
  left join placed p on p.session_id = l.session_id
 where s.origin = 'appointment' and l.role = 'teacher';
do $do$
declare r record;
begin
  -- the moves in their order: what one says of a teacher is asked by the next
  for r in
    select (q.outcome ->> 'moved_from')::uuid as booking_id, s.id as session_id
      from public.session_requests q
      join public.sessions s on s.id = (q.outcome ->> 'session_id')::uuid and s.origin = 'appointment'
      join public.session_teacher_placements t on t.session_id = s.id and t.placed_at = s.created_datetime
     where q.operation = 'book' and q.outcome ? 'moved_from'
     order by q.created_datetime
  loop
    perform public.session_teacher_moved(r.booking_id, r.session_id);
  end loop;
end;
$do$;

-- A teacher reads the record of a customer they teach: they led the appointment when it was booked, or were put there by
-- somebody else. Who made or checked in the booking counts beside it, as before.
do $do$
declare v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.client_record_access(uuid, uuid, text, uuid)'::regprocedure),
    $o$            join public.session_practitioners p on p.workspace_id = s.workspace_id and p.id = l.practitioner_id$o$,
    $n$            join public.session_practitioners p on p.workspace_id = s.workspace_id and p.id = l.practitioner_id
            -- led when it was booked, or put there by somebody else; null, nobody known, is not somebody else
            join public.session_teacher_placements t on t.session_id = s.id and t.practitioner_id = p.id
                 and ((not t.taken_over and t.placed_at <= b.created_datetime) or t.placed_by <> auth.uid())$n$);
  if v_def is null then raise exception 'client_record_access: the teacher of the appointment is not where it was' using errcode = 'DKG07'; end if;
  execute v_def;
end;
$do$;

select public.set_deskilo_schema_version(1364);
