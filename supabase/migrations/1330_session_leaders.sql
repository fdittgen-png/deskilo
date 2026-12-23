-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two new tables, two columns and one kind of a dated exception, one setting; a command without leaders acts as before, and
-- session_engagement_set_v1 without a practitioner still acts on the lead, so an app of the last release works on)
--
-- A class can be led by several people, teachers and organisers.
--
--   * session_leaders and session_entry_leaders: one row per person who leads a session or a timetable entry, the lead
--     included. The lead is the teacher at position 0 and always is the row's practitioner_id; the triggers of this file are
--     the one place that keeps them equal, so a command that writes practitioner_id alone knows nothing of leaders.
--   * The timetable's commands take leaders; one date may have its own leaders and its own places.
--   * A teacher holds the engagement they give the session under; an organiser has none and earns nothing.
--   * Nobody is taken twice at one time, organisers included.
--
-- Locks are taken in one order everywhere: the request or the draft, the timetable of the business, the entry, the service,
-- the practitioners by their id, the sessions, the rooms. A command that makes many sessions takes every practitioner it may
-- place before the first of them, because each session it makes takes a room, and a room comes last.

-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('sessions.max_leaders', 'int', '6'::jsonb, 1, 50, '', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'class leaders', 'How many people may lead one class at most, teachers and organisers together; 1 = the teacher alone.')
on conflict (key) do nothing;
-- END GENERATED SEED

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- ── the tables ──────────────────────────────────────────────────────────────────────────────────────────────────────

create table public.session_leaders (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  session_id uuid not null,
  practitioner_id uuid not null,
  role text not null check (role in ('teacher', 'organiser')),
  position int not null check (position between 0 and 99),
  -- what a teacher gives the session under; null while two are in force and nobody chose
  engagement_id uuid,
  check (position > 0 or role = 'teacher'),
  check (role = 'teacher' or engagement_id is null),
  unique (workspace_id, id),
  unique (session_id, practitioner_id),
  -- asked when a statement ends: one statement may move several people
  constraint session_leaders_order unique (session_id, position) deferrable initially immediate,
  foreign key (workspace_id, session_id) references public.sessions (workspace_id, id) on delete cascade,
  foreign key (workspace_id, practitioner_id) references public.session_practitioners (workspace_id, id),
  foreign key (workspace_id, engagement_id) references public.session_practitioner_engagements (workspace_id, id)
);
select public.ensure_system_columns('session_leaders');
create index session_leaders_practitioner on public.session_leaders (practitioner_id, session_id);
create index session_leaders_engagement on public.session_leaders (engagement_id) where engagement_id is not null;

create table public.session_entry_leaders (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  entry_id uuid not null,
  practitioner_id uuid not null,
  role text not null check (role in ('teacher', 'organiser')),
  position int not null check (position between 0 and 99),
  check (position > 0 or role = 'teacher'),
  unique (workspace_id, id),
  unique (entry_id, practitioner_id),
  constraint session_entry_leaders_order unique (entry_id, position) deferrable initially immediate,
  foreign key (workspace_id, entry_id) references public.session_timetable_entries (workspace_id, id) on delete cascade,
  foreign key (workspace_id, practitioner_id) references public.session_practitioners (workspace_id, id)
);
select public.ensure_system_columns('session_entry_leaders');
create index session_entry_leaders_practitioner on public.session_entry_leaders (practitioner_id);

-- read as the sessions and the timetable are, by the members of the business; written by the commands alone
select public.ensure_table_guards('public.session_leaders', null, null);
select public.ensure_table_guards('public.session_entry_leaders', null, null);
revoke insert, update, delete, truncate on public.session_leaders, public.session_entry_leaders from anon, authenticated;

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('session_leaders', null),
('session_entry_leaders', null);
-- END EXPORT TABLE ROWS

-- everybody who gives a session or an entry today is its lead
insert into public.session_leaders (workspace_id, session_id, practitioner_id, role, position, engagement_id)
select s.workspace_id, s.id, s.practitioner_id, 'teacher', 0, s.engagement_id from public.sessions s;
insert into public.session_entry_leaders (workspace_id, entry_id, practitioner_id, role, position)
select e.workspace_id, e.id, e.practitioner_id, 'teacher', 0 from public.session_timetable_entries e;

-- What one date has of its own: its leaders, in the order given, and its places. The kind places changes nothing else of the
-- date; a date moved or given by someone else may have both as well. Read as the date's practitioner is.
-- audience: all row readers
alter table public.session_timetable_exceptions
  add column leaders jsonb,
  add column capacity int check (capacity between 1 and 1000);
alter table public.session_timetable_exceptions
  drop constraint session_timetable_exceptions_kind_check,
  add constraint session_timetable_exceptions_kind_check check (kind in ('cancelled', 'moved', 'restaffed', 'places')),
  add constraint session_timetable_exceptions_leaders check (jsonb_typeof(leaders) = 'array' and leaders <> '[]'::jsonb
    and leaders -> 0 ->> 'practitioner_id' = practitioner_id::text),
  add constraint session_timetable_exceptions_places check (kind <> 'places' or capacity is not null),
  add constraint session_timetable_exceptions_called_off check (kind <> 'cancelled' or (leaders is null and capacity is null));
-- the stamp trigger rebuilds a row from its compiled form; recompile it now that the exceptions have new columns
alter function public.system_columns_stamp() cost 100;

-- ── the locks ───────────────────────────────────────────────────────────────────────────────────────────────────────

-- One change of a business's timetable at a time: a draft published changes many entries, and two of them would wait for
-- each other's.
create function public.session_timetable_lock(p_workspace_id uuid)
returns void language sql volatile security definer set search_path = public as $function$
  select pg_advisory_xact_lock(hashtextextended('session_timetable:' || p_workspace_id::text, 0));
$function$;
revoke execute on function public.session_timetable_lock(uuid) from public, anon, authenticated;

-- Whoever places a person waits for the one placing them elsewhere, and then sees it. By the id: two commands with the same
-- people take them in the same order.
create function public.session_leaders_lock(p_practitioners uuid[])
returns void language plpgsql volatile security definer set search_path = public as $function$
declare
  v_id uuid;
begin
  for v_id in select distinct x from unnest(p_practitioners) x where x is not null order by x loop
    perform pg_advisory_xact_lock(hashtextextended('session_practitioner:' || v_id::text, 0));
  end loop;
end;
$function$;
revoke execute on function public.session_leaders_lock(uuid[]) from public, anon, authenticated;

-- Everybody the entries [p_entries] may place, and [p_more]: their leaders, those of single dates, and those of the sessions
-- they already made.
create function public.session_entries_lock(p_entries uuid[], p_more uuid[] default '{}')
returns void language plpgsql volatile security definer set search_path = public as $function$
begin
  perform public.session_leaders_lock(p_more || array(
    select l.practitioner_id from public.session_entry_leaders l where l.entry_id = any (p_entries)
    union
    select x.practitioner_id from public.session_timetable_exceptions x where x.entry_id = any (p_entries)
    union
    select (y ->> 'practitioner_id')::uuid from public.session_timetable_exceptions x
      cross join lateral jsonb_array_elements(x.leaders) y where x.entry_id = any (p_entries)
    union
    select l.practitioner_id from public.sessions s join public.session_leaders l on l.session_id = s.id
     where s.entry_id = any (p_entries) and s.ends_at > now()));
end;
$function$;
revoke execute on function public.session_entries_lock(uuid[], uuid[]) from public, anon, authenticated;

-- ── the lead is kept, and the rules ─────────────────────────────────────────────────────────────────────────────────

-- Before a leader's row is written: what a teacher beside the lead gives the session under, as sessions_engagement decides it
-- for the lead. One in force is taken, two or more leave it open, nothing is guessed. A session completed or called off keeps
-- who led it; an engagement that was not stated yet may still be given.
create function public.session_leaders_rules()
returns trigger language plpgsql security definer set search_path = public as $function$
declare
  v_s public.sessions;
  v_held uuid;
  v_in_force uuid[];
begin
  select * into v_s from public.sessions s where s.id = case when tg_op = 'DELETE' then old.session_id else new.session_id end;
  if v_s.id is null then
    -- the session goes and takes its leaders with it; a row of no session is refused by its key
    return case when tg_op = 'DELETE' then old else new end;
  end if;
  -- depth 1 is a write of these rows themselves; what follows a write of the session is allowed, or the two would disagree
  if v_s.state in ('completed', 'cancelled') and pg_trigger_depth() = 1
     and (tg_op <> 'UPDATE' or (new.session_id, new.practitioner_id, new.role, new.position)
                               is distinct from (old.session_id, old.practitioner_id, old.role, old.position)) then
    perform public.refuse('DKO01', '{"reason": "leaders_frozen"}'::jsonb, 'a session that is over keeps who led it');
  end if;
  if tg_op = 'DELETE' then
    return old;
  end if;
  if new.position = 0 then
    -- the lead's engagement is the session's; a row that says another is refused when the statement ends
    if new.practitioner_id = v_s.practitioner_id and (tg_op = 'INSERT' or old.position <> 0) then
      new.engagement_id := v_s.engagement_id;
    end if;
    return new;
  end if;
  if new.role = 'organiser' then
    new.engagement_id := null;
    return new;
  end if;
  if tg_op = 'UPDATE' then
    v_held := old.engagement_id;
    if v_s.state in ('completed', 'cancelled')
       and exists (select 1 from public.session_practitioner_engagements e where e.id = v_held and e.kind <> 'unstated') then
      if new.engagement_id is distinct from v_held then
        raise exception 'a completed session keeps the engagement it was given under'
          using errcode = 'DKO01', detail = 'engagement_frozen';
      end if;
      return new;
    end if;
  end if;
  v_in_force := public.session_engagements_in_force(new.workspace_id, new.practitioner_id, v_s.service_id,
    (select (v_s.starts_at at time zone w.timezone)::date from public.workspaces w where w.id = new.workspace_id));
  if new.engagement_id is not null and new.engagement_id is distinct from v_held then
    if not new.engagement_id = any (v_in_force) then
      raise exception 'This engagement has ended or is not this practitioner''s'
        using errcode = 'DKO01', detail = 'engagement_not_in_force';
    end if;
    return new;
  end if;
  if new.engagement_id is null or not new.engagement_id = any (v_in_force) then
    new.engagement_id := case when cardinality(v_in_force) = 1 then v_in_force[1] end;
  end if;
  return new;
end;
$function$;
revoke execute on function public.session_leaders_rules() from public, anon, authenticated;
create trigger session_leaders_rules before insert or update or delete on public.session_leaders
  for each row execute function public.session_leaders_rules();

-- After a session is written: its lead follows. A substitute who already leads the session beside someone keeps one row, moved
-- to the head, and those behind close up. One statement each time, so the rows agree whenever a statement ends.
create function public.session_lead_kept()
returns trigger language plpgsql security definer set search_path = public as $function$
declare
  v_from int;
begin
  if tg_op = 'INSERT' then
    insert into public.session_leaders (workspace_id, session_id, practitioner_id, role, position, engagement_id)
    values (new.workspace_id, new.id, new.practitioner_id, 'teacher', 0, new.engagement_id);
    return null;
  end if;
  if (new.practitioner_id, new.engagement_id) is distinct from (old.practitioner_id, old.engagement_id) then
    select l.position into v_from from public.session_leaders l
     where l.session_id = new.id and l.practitioner_id = new.practitioner_id and l.position > 0;
    if v_from is null then
      update public.session_leaders l set practitioner_id = new.practitioner_id, engagement_id = new.engagement_id
       where l.session_id = new.id and l.position = 0;
    else
      with gone as (delete from public.session_leaders l where l.session_id = new.id and l.position = 0)
      update public.session_leaders l
         set position = case when l.position = v_from then 0 else l.position - 1 end,
             role = case when l.position = v_from then 'teacher' else l.role end
       where l.session_id = new.id and l.position >= v_from;
    end if;
  end if;
  -- another day or another service may be another engagement; a session completed takes the one in force where none is stated
  if (new.service_id, new.starts_at) is distinct from (old.service_id, old.starts_at)
     or (new.state = 'completed' and old.state <> 'completed') then
    update public.session_leaders l set engagement_id = l.engagement_id
     where l.session_id = new.id and l.position > 0 and l.role = 'teacher'
       and (l.engagement_id is null or (new.service_id, new.starts_at) is distinct from (old.service_id, old.starts_at));
  end if;
  return null;
end;
$function$;
revoke execute on function public.session_lead_kept() from public, anon, authenticated;
create trigger session_lead_kept after insert on public.sessions
  for each row execute function public.session_lead_kept();
create trigger session_lead_kept_on_update after update on public.sessions
  for each row when ((old.practitioner_id, old.engagement_id, old.service_id, old.starts_at, old.state)
                     is distinct from (new.practitioner_id, new.engagement_id, new.service_id, new.starts_at, new.state))
  execute function public.session_lead_kept();

-- What must hold when a statement ends: the lead is the session's practitioner under the session's engagement, the order has
-- no hole, an appointment has exactly one, a teacher gives the service, and nobody who leads is taken elsewhere. The lead's
-- own service and time are asked by sessions_rules. The timetable puts it off while it moves a session and its leaders.
create function public.session_leaders_stand()
returns trigger language plpgsql security definer set search_path = public as $function$
declare
  v_id uuid;
  v_s public.sessions;
  v_lead public.session_leaders;
  v_count int;
  v_last int;
  v_who uuid;
begin
  if tg_table_name = 'sessions' then
    v_id := new.id;
  elsif tg_op = 'DELETE' then
    v_id := old.session_id;
  else
    v_id := new.session_id;
  end if;
  select * into v_s from public.sessions s where s.id = v_id;
  if v_s.id is null then
    return null;
  end if;
  select count(*), max(l.position) into v_count, v_last from public.session_leaders l where l.session_id = v_id;
  select * into v_lead from public.session_leaders l where l.session_id = v_id and l.position = 0;
  if v_lead.id is null or v_count <> v_last + 1 then
    perform public.refuse('DKO01', '{"reason": "leaders_order"}'::jsonb, 'a class has a lead, and its leaders follow without a hole');
  end if;
  if v_lead.practitioner_id <> v_s.practitioner_id or v_lead.engagement_id is distinct from v_s.engagement_id then
    perform public.refuse('DKO01', '{"reason": "lead_differs"}'::jsonb, 'the lead is the practitioner the session names');
  end if;
  if v_count = 1 or v_s.state in ('completed', 'cancelled', 'expired') then
    return null;
  end if;
  if exists (select 1 from public.services v where v.workspace_id = v_s.workspace_id and v.id = v_s.service_id
                                               and v.offered_as = 'appointment') then
    perform public.refuse('DKO01', '{"reason": "appointment_one_leader"}'::jsonb, 'an appointment is given by one person');
  end if;
  select l.practitioner_id into v_who from public.session_leaders l
   where l.session_id = v_id and l.position > 0 and l.role = 'teacher'
     and not exists (select 1 from public.session_practitioner_services ps
                      where ps.practitioner_id = l.practitioner_id and ps.service_id = v_s.service_id)
   order by l.position limit 1;
  if v_who is not null then
    perform public.refuse('DKO01', jsonb_build_object('reason', 'leader_service', 'practitioner_id', v_who),
      'a teacher gives the service');
  end if;
  if public.session_state_occupies(v_s.state) then
    perform public.session_leaders_lock(array(select l.practitioner_id from public.session_leaders l where l.session_id = v_id));
    -- a statement of its own after the lock: it sees what the one waited for left
    select l.practitioner_id into v_who from public.session_leaders l
     where l.session_id = v_id and l.position > 0
       and public.session_practitioner_taken(v_s.workspace_id, l.practitioner_id, v_s.occupied, v_id)
     order by l.position limit 1;
    if v_who is not null then
      perform public.refuse('DKO02', jsonb_build_object('reason', 'leader_taken', 'practitioner_id', v_who),
        'someone who leads the class is already taken then');
    end if;
  end if;
  return null;
end;
$function$;
revoke execute on function public.session_leaders_stand() from public, anon, authenticated;
create constraint trigger session_leaders_stand after insert or update or delete on public.session_leaders
  deferrable initially immediate for each row execute function public.session_leaders_stand();
-- named to come after session_lead_kept_on_update: triggers of one event run by their name
create constraint trigger session_leaders_stand_on_session after update on public.sessions
  deferrable initially immediate for each row
  when ((old.practitioner_id, old.engagement_id, old.service_id, old.occupied) is distinct from
        (new.practitioner_id, new.engagement_id, new.service_id, new.occupied)
        or (public.session_state_occupies(new.state) and not public.session_state_occupies(old.state)))
  execute function public.session_leaders_stand();

-- The same for an entry of the timetable, which has no engagement and takes nobody's time: its sessions do.
create function public.session_entry_lead_kept()
returns trigger language plpgsql security definer set search_path = public as $function$
declare
  v_from int;
begin
  if tg_op = 'INSERT' then
    insert into public.session_entry_leaders (workspace_id, entry_id, practitioner_id, role, position)
    values (new.workspace_id, new.id, new.practitioner_id, 'teacher', 0);
    return null;
  end if;
  select l.position into v_from from public.session_entry_leaders l
   where l.entry_id = new.id and l.practitioner_id = new.practitioner_id and l.position > 0;
  if v_from is null then
    update public.session_entry_leaders l set practitioner_id = new.practitioner_id where l.entry_id = new.id and l.position = 0;
  else
    with gone as (delete from public.session_entry_leaders l where l.entry_id = new.id and l.position = 0)
    update public.session_entry_leaders l
       set position = case when l.position = v_from then 0 else l.position - 1 end,
           role = case when l.position = v_from then 'teacher' else l.role end
     where l.entry_id = new.id and l.position >= v_from;
  end if;
  return null;
end;
$function$;
revoke execute on function public.session_entry_lead_kept() from public, anon, authenticated;
create trigger session_entry_lead_kept after insert on public.session_timetable_entries
  for each row execute function public.session_entry_lead_kept();
create trigger session_entry_lead_kept_on_update after update on public.session_timetable_entries
  for each row when (old.practitioner_id is distinct from new.practitioner_id) execute function public.session_entry_lead_kept();

create function public.session_entry_leaders_stand()
returns trigger language plpgsql security definer set search_path = public as $function$
declare
  v_entry uuid := case when tg_op = 'DELETE' then old.entry_id else new.entry_id end;
  v_practitioner uuid;
  v_lead uuid;
begin
  select e.practitioner_id into v_practitioner from public.session_timetable_entries e where e.id = v_entry;
  if v_practitioner is null then
    return null;
  end if;
  select l.practitioner_id into v_lead from public.session_entry_leaders l where l.entry_id = v_entry and l.position = 0;
  if v_lead is null or (select count(*) <> max(l.position) + 1 from public.session_entry_leaders l where l.entry_id = v_entry) then
    perform public.refuse('DKO01', '{"reason": "leaders_order"}'::jsonb, 'a class has a lead, and its leaders follow without a hole');
  end if;
  if v_lead <> v_practitioner then
    perform public.refuse('DKO01', '{"reason": "lead_differs"}'::jsonb, 'the lead is the practitioner the entry names');
  end if;
  return null;
end;
$function$;
revoke execute on function public.session_entry_leaders_stand() from public, anon, authenticated;
create constraint trigger session_entry_leaders_stand after insert or update or delete on public.session_entry_leaders
  deferrable initially immediate for each row execute function public.session_entry_leaders_stand();


-- ── what the commands read and write ────────────────────────────────────────────────────────────────────────────────

-- who leads a session or an entry, in their order, as the commands compare and write them
create function public.session_leaders_list(p_session_id uuid)
returns jsonb language sql stable security definer set search_path = public as $function$
  select jsonb_agg(jsonb_build_object('practitioner_id', l.practitioner_id, 'role', l.role) order by l.position)
    from public.session_leaders l where l.session_id = p_session_id
$function$;
revoke execute on function public.session_leaders_list(uuid) from public, anon, authenticated;

create function public.session_entry_leaders_list(p_entry_id uuid)
returns jsonb language sql stable security definer set search_path = public as $function$
  select jsonb_agg(jsonb_build_object('practitioner_id', l.practitioner_id, 'role', l.role) order by l.position)
    from public.session_entry_leaders l where l.entry_id = p_entry_id
$function$;
revoke execute on function public.session_entry_leaders_list(uuid) from public, anon, authenticated;

-- the list with [p_lead] at its head in the place of the one who was: what a command that names the practitioner alone means
create function public.session_leaders_led_by(p_leaders jsonb, p_lead uuid)
returns jsonb language sql immutable set search_path = public as $function$
  select case when p_leaders -> 0 ->> 'practitioner_id' = p_lead::text then p_leaders
              else jsonb_build_array(jsonb_build_object('practitioner_id', p_lead, 'role', 'teacher'))
                   || coalesce((select jsonb_agg(x order by o) from jsonb_array_elements(p_leaders) with ordinality y(x, o)
                                 where o > 1 and x ->> 'practitioner_id' <> p_lead::text), '[]'::jsonb) end
$function$;
revoke execute on function public.session_leaders_led_by(jsonb, uuid) from public, anon, authenticated;

-- The leaders a command was given, read and judged: {practitioner_id, role} each, in the order of the list; the first is the
-- lead. [p_lead] is the practitioner named beside them, if one is. What is refused names its reason.
create function public.session_leaders_given(p_workspace_id uuid, p_service_id uuid, p_leaders jsonb, p_lead text default null)
returns jsonb language plpgsql stable security definer set search_path = public as $function$
declare
  v_max int := (public.setting_value(p_workspace_id, 'sessions.max_leaders') #>> '{}')::int;
  v_leaders jsonb;
  v_who text;
begin
  if jsonb_typeof(p_leaders) is distinct from 'array'
     or exists (select 1 from jsonb_array_elements(p_leaders) x
                 where jsonb_typeof(x) <> 'object' or coalesce(x ->> 'role', '') not in ('teacher', 'organiser')
                    or coalesce(x ->> 'practitioner_id', '') !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$') then
    perform public.refuse('DKO01', '{"reason": "leaders_malformed"}'::jsonb, 'a leader is a practitioner and what they do');
  end if;
  select jsonb_agg(jsonb_build_object('practitioner_id', (x ->> 'practitioner_id')::uuid, 'role', x ->> 'role') order by o)
    into v_leaders from jsonb_array_elements(p_leaders) with ordinality y(x, o);
  if v_leaders -> 0 ->> 'role' is distinct from 'teacher' then
    perform public.refuse('DKO01', '{"reason": "lead_not_teacher"}'::jsonb, 'the first of the leaders is a teacher');
  end if;
  if p_lead is not null and v_leaders -> 0 ->> 'practitioner_id' <> lower(p_lead) then
    perform public.refuse('DKO01', '{"reason": "lead_differs"}'::jsonb, 'the lead is the practitioner named');
  end if;
  select x ->> 'practitioner_id' into v_who from jsonb_array_elements(v_leaders) x group by 1 having count(*) > 1 limit 1;
  if v_who is not null then
    perform public.refuse('DKO01', jsonb_build_object('reason', 'leader_twice', 'practitioner_id', v_who), 'nobody leads a class twice');
  end if;
  if jsonb_array_length(v_leaders) > v_max then
    perform public.refuse('DKO01', jsonb_build_object('reason', 'too_many_leaders', 'max', v_max), 'fewer people lead a class here');
  end if;
  select x ->> 'practitioner_id' into v_who from jsonb_array_elements(v_leaders) with ordinality y(x, o)
   where not exists (select 1 from public.session_practitioners p where p.workspace_id = p_workspace_id
                        and p.id = (x ->> 'practitioner_id')::uuid and p.retired_at is null)
   order by o limit 1;
  if v_who is not null then
    perform public.refuse('DKO01', jsonb_build_object('reason', 'leader_not_active', 'practitioner_id', v_who),
      'a leader is a practitioner of this business');
  end if;
  select x ->> 'practitioner_id' into v_who from jsonb_array_elements(v_leaders) with ordinality y(x, o)
   where x ->> 'role' = 'teacher'
     and not exists (select 1 from public.session_practitioner_services ps
                      where ps.practitioner_id = (x ->> 'practitioner_id')::uuid and ps.service_id = p_service_id)
   order by o limit 1;
  if v_who is not null then
    perform public.refuse('DKO01', jsonb_build_object('reason', 'leader_service', 'practitioner_id', v_who),
      'a teacher gives the service');
  end if;
  return v_leaders;
end;
$function$;
revoke execute on function public.session_leaders_given(uuid, uuid, jsonb, text) from public, anon, authenticated;

-- One session is led by the people of the list, in its order. One statement, so whoever stays is never missing in between.
create function public.session_leaders_write(p_session_id uuid, p_leaders jsonb)
returns void language sql volatile security definer set search_path = public as $function$
  with asked as (
    select (x ->> 'practitioner_id')::uuid as practitioner_id, x ->> 'role' as role, (o - 1)::int as position
      from jsonb_array_elements(p_leaders) with ordinality y(x, o)
  ), gone as (
    delete from public.session_leaders l
     where l.session_id = p_session_id and not exists (select 1 from asked a where a.practitioner_id = l.practitioner_id)
  ), kept as (
    update public.session_leaders l set role = a.role, position = a.position from asked a
     where l.session_id = p_session_id and l.practitioner_id = a.practitioner_id
       and (l.role, l.position) is distinct from (a.role, a.position)
  )
  insert into public.session_leaders (workspace_id, session_id, practitioner_id, role, position)
  select s.workspace_id, s.id, a.practitioner_id, a.role, a.position
    from asked a join public.sessions s on s.id = p_session_id
   where not exists (select 1 from public.session_leaders l where l.session_id = s.id and l.practitioner_id = a.practitioner_id)
$function$;
revoke execute on function public.session_leaders_write(uuid, jsonb) from public, anon, authenticated;

create function public.session_entry_leaders_write(p_entry_id uuid, p_leaders jsonb)
returns void language sql volatile security definer set search_path = public as $function$
  with asked as (
    select (x ->> 'practitioner_id')::uuid as practitioner_id, x ->> 'role' as role, (o - 1)::int as position
      from jsonb_array_elements(p_leaders) with ordinality y(x, o)
  ), gone as (
    delete from public.session_entry_leaders l
     where l.entry_id = p_entry_id and not exists (select 1 from asked a where a.practitioner_id = l.practitioner_id)
  ), kept as (
    update public.session_entry_leaders l set role = a.role, position = a.position from asked a
     where l.entry_id = p_entry_id and l.practitioner_id = a.practitioner_id
       and (l.role, l.position) is distinct from (a.role, a.position)
  )
  insert into public.session_entry_leaders (workspace_id, entry_id, practitioner_id, role, position)
  select e.workspace_id, e.id, a.practitioner_id, a.role, a.position
    from asked a join public.session_timetable_entries e on e.id = p_entry_id
   where not exists (select 1 from public.session_entry_leaders l where l.entry_id = e.id and l.practitioner_id = a.practitioner_id)
$function$;
revoke execute on function public.session_entry_leaders_write(uuid, jsonb) from public, anon, authenticated;

-- Whether member [p_member_id] leads the session, as teacher or organiser, or as a teacher when only teachers count.
create function public.session_leads(p_session_id uuid, p_member_id uuid, p_teachers_only boolean default false)
returns boolean language sql stable security definer set search_path = public as $function$
  select exists (select 1 from public.session_leaders l join public.session_practitioners p on p.id = l.practitioner_id
                  where l.session_id = p_session_id and p.member_id = p_member_id
                    and (l.role = 'teacher' or not p_teachers_only))
$function$;
revoke execute on function public.session_leads(uuid, uuid, boolean) from public, anon, authenticated;

-- The leaders of a session as a page names them; in public only those who agreed to be named.
create function public.session_leaders_json(p_session_id uuid, p_public boolean default false)
returns jsonb language sql stable security definer set search_path = public as $function$
  select coalesce(jsonb_agg(jsonb_build_object('practitioner_id', p.id, 'name', p.display_name, 'role', l.role) order by l.position),
                  '[]'::jsonb)
    from public.session_leaders l join public.session_practitioners p on p.id = l.practitioner_id
   where l.session_id = p_session_id and (not p_public or p.public_consent)
$function$;
revoke execute on function public.session_leaders_json(uuid, boolean) from public, anon, authenticated;

-- ── who is taken, and who gives ─────────────────────────────────────────────────────────────────────────────────────

-- A person is in one place only, whatever they do there. The session's own practitioner is asked as well: within one
-- statement the sessions written before this one have no leaders' rows yet.
-- restates 1263
create or replace function public.session_practitioner_taken(p_workspace_id uuid, p_practitioner_id uuid, p_span tstzrange,
  p_except uuid default null)
returns boolean language plpgsql stable security definer set search_path = public as $function$
begin
  return exists (select 1 from public.sessions o
                  where o.workspace_id = p_workspace_id and o.practitioner_id = p_practitioner_id
                    and o.id is distinct from p_except
                    and public.session_state_occupies(o.state) and o.occupied && p_span)
      or exists (select 1 from public.session_leaders l join public.sessions o on o.id = l.session_id
                  where o.workspace_id = p_workspace_id and l.practitioner_id = p_practitioner_id and l.position > 0
                    and o.id is distinct from p_except
                    and public.session_state_occupies(o.state) and o.occupied && p_span);
end;
$function$;
revoke execute on function public.session_practitioner_taken(uuid, uuid, tstzrange, uuid) from public, anon;

-- every teacher with the engagement they give the session under; an organiser gives nothing
-- restates 1263
create or replace function public.session_given_by(p_session_id uuid)
returns table (practitioner_id uuid, engagement_id uuid, role text, "position" int)
language sql stable security definer set search_path = public as $function$
  select l.practitioner_id, l.engagement_id, l.role, l.position
    from public.session_leaders l
   where l.session_id = p_session_id and l.role = 'teacher'
   order by l.position
$function$;
revoke execute on function public.session_given_by(uuid) from public, anon;


-- A session that takes somebody's time waits for whoever places one of its leaders elsewhere, before it asks.
do $patch$
declare
  v_def text := pg_get_functiondef('public.sessions_rules()'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$  if public.session_state_occupies(new.state) then
$o$, $n$  if public.session_state_occupies(new.state) then
    v_placed := tg_op = 'INSERT';
    if not v_placed then
      v_placed := (new.practitioner_id, new.occupied) is distinct from (old.practitioner_id, old.occupied)
                  or not public.session_state_occupies(old.state);
    end if;
    if v_placed then
      perform public.session_leaders_lock(array(select l.practitioner_id from public.session_leaders l where l.session_id = new.id)
                                          || new.practitioner_id);
    end if;
$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  v_service public.services;
begin$o$, $n$  v_service public.services;
  v_placed boolean;
begin$n$);
  if v_def is null then
    raise exception 'an anchor of sessions_rules is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- A teacher of the session who becomes its lead keeps the engagement chosen for them.
do $patch$
declare
  v_def text := pg_get_functiondef('public.sessions_engagement()'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$new.engagement_id := case when cardinality(v_in_force) = 1 then v_in_force[1] end;$o$, $n$new.engagement_id := case when cardinality(v_in_force) = 1 then v_in_force[1]
      else (select l.engagement_id from public.session_leaders l
             where l.session_id = new.id and l.practitioner_id = new.practitioner_id and l.engagement_id = any (v_in_force)) end;$n$);
  if v_def is null then
    raise exception 'an anchor of sessions_engagement is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;


-- ── the timetable's commands ───────────────────────────────────────────────────────────────────────────────────────


-- The dates of an entry are led by its leaders, or by those the date has of its own, with the places of the date. A leader
-- beside the lead changes on a booked date as well: it touches nobody's booking, and nobody is told.
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_generate(uuid, date, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$  v_skipped jsonb := '[]'::jsonb;
begin
$o$, $n$  v_skipped jsonb := '[]'::jsonb;
  v_entry_leaders jsonb;
  v_leaders jsonb;
  v_capacity int;
begin
  perform public.session_timetable_lock((select t.workspace_id from public.session_timetable_entries t where t.id = p_entry_id));
$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$and v.id = e.service_id for share;
$o$, $n$and v.id = e.service_id for share;
  -- everybody it may place, before the first session takes a room
  perform public.session_entries_lock(array[e.id]);
  v_entry_leaders := public.session_entry_leaders_list(e.id);
$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$          v_practitioner := coalesce(x.practitioner_id, e.practitioner_id);
$o$, $n$          v_practitioner := coalesce(x.practitioner_id, e.practitioner_id);
          v_leaders := public.session_leaders_led_by(coalesce(x.leaders, v_entry_leaders), v_practitioner);
          v_capacity := coalesce(x.capacity, e.capacity);
$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$tstzrange(w.instant, w.instant, '[)'), e.capacity,$o$, $n$tstzrange(w.instant, w.instant, '[)'), v_capacity,$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$where entry_id is not null do nothing;
$o$, $n$where entry_id is not null do nothing
              returning * into s;
              if s.id is not null and jsonb_array_length(v_leaders) > 1 then
                perform public.session_leaders_write(s.id, v_leaders);
              end if;
$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$s.capacity is distinct from e.capacity$o$, $n$s.capacity is distinct from v_capacity$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$                  update public.sessions
                     set service_id = e.service_id$o$, $n$                  -- the session and its leaders move together: who leads it is judged when both are written
                  set constraints public.session_leaders_stand, public.session_leaders_stand_on_session deferred;
                  update public.sessions
                     set service_id = e.service_id$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$                         capacity = e.capacity,$o$, $n$                         capacity = v_capacity,$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$                  returning * into s;
                  -- #3636$o$, $n$                  returning * into s;
                  perform public.session_leaders_write(s.id, v_leaders);
                  set constraints public.session_leaders_stand, public.session_leaders_stand_on_session immediate;
                  -- #3636$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$                  v_changed := v_changed + 1;
                end if;
$o$, $n$                  v_changed := v_changed + 1;
                end if;
              elsif public.session_leaders_list(s.id) is distinct from v_leaders then
                perform public.session_leaders_write(s.id, v_leaders);
                update public.sessions set revision = revision + 1, entry_revision = e.revision where id = s.id;
                v_changed := v_changed + 1;
$n$);
  if v_def is null then
    raise exception 'an anchor of session_generate is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- An entry takes its leaders. Without them it names its practitioner alone, who becomes the lead; the others stay.
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_entry_save(uuid, uuid, integer, jsonb, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$  v_course jsonb := nullif(p_entry -> 'course', 'null'::jsonb);
begin
  perform public.session_timetable_guard(p_workspace_id);
$o$, $n$  v_course jsonb := nullif(p_entry -> 'course', 'null'::jsonb);
  v_leaders jsonb := nullif(p_entry -> 'leaders', 'null'::jsonb);
  v_lead uuid;
begin
  perform public.session_timetable_guard(p_workspace_id);
  perform public.session_timetable_lock(p_workspace_id);
$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  -- the title, the number of sessions and the price sent$o$, $n$  if v_leaders is not null then
    v_leaders := public.session_leaders_given(p_workspace_id, v_service.id, v_leaders, p_entry ->> 'practitioner_id');
  end if;
  v_lead := coalesce(v_leaders -> 0 ->> 'practitioner_id', p_entry ->> 'practitioner_id')::uuid;
  -- the title, the number of sessions and the price sent$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$v_service.id, (p_entry ->> 'practitioner_id')::uuid, (p_entry$o$, $n$v_service.id, v_lead, (p_entry$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$practitioner_id = (p_entry ->> 'practitioner_id')::uuid,$o$, $n$practitioner_id = v_lead,$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  v_result := public.session_generate($o$, $n$  if v_leaders is not null then
    perform public.session_entry_leaders_write(e.id, v_leaders);
  end if;
  v_result := public.session_generate($n$);
  if v_def is null then
    raise exception 'an anchor of session_entry_save is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- One date takes its own leaders and its own places. A change that names neither keeps what the date has of them.
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_exception_save(uuid, uuid, integer, date, jsonb, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$  v_result jsonb;
begin
  perform public.session_timetable_guard(p_workspace_id);
$o$, $n$  v_result jsonb;
  x public.session_timetable_exceptions;
  s public.sessions;
  v_lead uuid := (p_change ->> 'practitioner_id')::uuid;
  v_leaders jsonb;
  v_capacity int;
  v_booked int;
begin
  perform public.session_timetable_guard(p_workspace_id);
  perform public.session_timetable_lock(p_workspace_id);
$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  if p_change is null then
    delete$o$, $n$  select * into x from public.session_timetable_exceptions t where t.entry_id = e.id and t.recurrence_date = p_recurrence_date;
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
    delete$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$practitioner_id, room_id)
    values$o$, $n$practitioner_id, room_id, leaders, capacity)
    values$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$(p_change ->> 'practitioner_id')::uuid, (p_change ->> 'room_id')::uuid)$o$, $n$v_lead, (p_change ->> 'room_id')::uuid,
            v_leaders, v_capacity)$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$          practitioner_id = excluded.practitioner_id, room_id = excluded.room_id;
  end if;
$o$, $n$          practitioner_id = excluded.practitioner_id, room_id = excluded.room_id,
          leaders = excluded.leaders, capacity = excluded.capacity;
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
$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$coalesce(p_booked, 'keep'));
$o$, $n$coalesce(p_booked, 'keep'));
  -- more places than before go to the people waiting first
  if coalesce(v_capacity, e.capacity) > s.capacity then
    while public.session_promote_first(p_workspace_id, s.id) is not null loop
    end loop;
  end if;
$n$);
  if v_def is null then
    raise exception 'an anchor of session_exception_save is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- A draft holds the leaders of its changes as a list; who they are is judged when it is published.
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_change_item_check(jsonb, integer)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$     or coalesce(p_item ->> 'booked', 'keep')$o$, $n$     or coalesce(jsonb_typeof(p_item -> 'entry' -> 'leaders'), 'null') not in ('array', 'null')
     or coalesce(jsonb_typeof(p_item -> 'change' -> 'leaders'), 'null') not in ('array', 'null')
     or coalesce(p_item ->> 'booked', 'keep')$n$);
  if v_def is null then
    raise exception 'an anchor of session_change_item_check is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- A draft takes everybody its changes may place before the first of them, or two commands would wait for each other.
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_change_set_publish(uuid, uuid, integer, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$    raise exception 'the draft changed since it was read' using errcode = 'DKO05', detail = s.revision::text;
  end if;
$o$, $n$    raise exception 'the draft changed since it was read' using errcode = 'DKO05', detail = s.revision::text;
  end if;
  perform public.session_timetable_lock(p_workspace_id);
  perform public.session_entries_lock(
    array(select (i ->> 'entry_id')::uuid from jsonb_array_elements(s.items) i where i ->> 'entry_id' ~* '^[0-9a-f-]{36}$'),
    array(select z.id::uuid
            from jsonb_array_elements(s.items) i
            cross join lateral (values (i -> 'entry'), (i -> 'change')) c(change)
            cross join lateral (
              select c.change ->> 'practitioner_id' as id
              union all
              select y ->> 'practitioner_id'
                from jsonb_array_elements(case when jsonb_typeof(c.change -> 'leaders') = 'array' then c.change -> 'leaders' else '[]' end) y) z
           where z.id ~* '^[0-9a-f-]{36}$'));
$n$);
  if v_def is null then
    raise exception 'an anchor of session_change_set_publish is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- The nightly run takes everybody of a business before the first of its entries.
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_generate_ahead()'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$  v_detail text;
begin$o$, $n$  v_detail text;
  v_workspace uuid;
begin$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$    v_state := null;
$o$, $n$    v_state := null;
    if e.workspace_id is distinct from v_workspace then
      v_workspace := e.workspace_id;
      perform public.session_timetable_lock(v_workspace);
      perform public.session_entries_lock(array(select t.id from public.session_timetable_entries t
                                                 where t.workspace_id = v_workspace and t.retired_at is null));
    end if;
$n$);
  if v_def is null then
    raise exception 'an anchor of session_generate_ahead is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;


-- ── the engagement a teacher gives a session under ──────────────────────────────────────────────────────────────────


-- What is open is asked of every teacher of a session, one entry each.
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_engagement_open_v1(uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$             'practitioner_id', s.practitioner_id,$o$, $n$             'practitioner_id', l.practitioner_id,$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$'engagement_id', s.engagement_id,$o$, $n$'engagement_id', l.engagement_id,$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$      from public.sessions s
$o$, $n$      from public.sessions s
      join public.session_leaders l on l.session_id = s.id and l.role = 'teacher'
$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$p.id = s.practitioner_id
$o$, $n$p.id = l.practitioner_id
$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$session_engagements_in_force(s.workspace_id, s.practitioner_id,$o$, $n$session_engagements_in_force(s.workspace_id, l.practitioner_id,$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$held.id = s.engagement_id$o$, $n$held.id = l.engagement_id$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$st.practitioner_id = s.practitioner_id$o$, $n$st.practitioner_id = l.practitioner_id$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$((s.engagement_id is null and$o$, $n$((l.engagement_id is null and$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$(s.engagement_id is not null and not s.engagement_id = any$o$, $n$(l.engagement_id is not null and not l.engagement_id = any$n$);
  if v_def is null then
    raise exception 'an anchor of session_engagement_open_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- [p_practitioner_id] names the teacher the engagement is of; without it, it is the lead's, as an app of the last release
-- means it. The call keeps its shape for that app: the new parameter has a default.
drop function public.session_engagement_set_v1(uuid, uuid, uuid, integer);
-- restates 1260
create function public.session_engagement_set_v1(p_workspace_id uuid, p_session_id uuid, p_engagement_id uuid,
  p_expected_revision integer default null, p_practitioner_id uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $function$
declare
  v_s public.sessions;
begin
  perform public.command_actor(p_workspace_id, 'manageServices', 'sessions',
    'only whoever manages the services chooses a session''s engagement');
  if p_engagement_id is null then
    raise exception 'a session is given under an engagement' using errcode = 'DKO01', detail = 'engagement_not_in_force';
  end if;
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = p_session_id for update;
  if v_s.id is null then
    raise exception 'not a session of this business' using errcode = 'DKO01', detail = 'session_unknown';
  end if;
  if p_expected_revision is not null and v_s.revision <> p_expected_revision then
    raise exception 'the session changed since it was read' using errcode = 'DKO05', detail = 'session_changed';
  end if;
  if coalesce(p_practitioner_id, v_s.practitioner_id) = v_s.practitioner_id then
    update public.sessions set engagement_id = p_engagement_id, revision = revision + 1
     where id = v_s.id returning * into v_s;
  else
    update public.session_leaders set engagement_id = p_engagement_id
     where session_id = v_s.id and practitioner_id = p_practitioner_id and role = 'teacher';
    if not found then
      perform public.refuse('DKO01', '{"reason": "leader_unknown"}'::jsonb, 'this person does not teach this session');
    end if;
    update public.sessions set revision = revision + 1 where id = v_s.id returning * into v_s;
  end if;
  return jsonb_build_object('session_id', v_s.id, 'engagement_id', p_engagement_id, 'revision', v_s.revision,
                            'practitioner_id', coalesce(p_practitioner_id, v_s.practitioner_id));
end;
$function$;
revoke execute on function public.session_engagement_set_v1(uuid, uuid, uuid, integer, uuid) from public, anon;
grant execute on function public.session_engagement_set_v1(uuid, uuid, uuid, integer, uuid) to authenticated;

-- ── who reads what because they lead it ─────────────────────────────────────────────────────────────────────────────


-- One's own sessions are those one leads, as teacher or organiser. The practitioner stays the lead; the leaders stand beside.
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_my_day_core(uuid, timestamp with time zone, timestamp with time zone, boolean)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$'practitioner', p.display_name, 'room'$o$, $n$'practitioner', p.display_name, 'leaders', public.session_leaders_json(s.id), 'room'$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$or p.member_id = v_me)$o$, $n$or public.session_leads(s.id, v_me))$n$);
  if v_def is null then
    raise exception 'an anchor of session_my_day_core is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- The roster names everybody who leads the session.
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_roster_core(uuid, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$    'room', (select r.name$o$, $n$    'leaders', public.session_leaders_json(v_s.id),
    'room', (select r.name$n$);
  if v_def is null then
    raise exception 'an anchor of session_roster_core is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- The note of a session is read and written by its teachers; an organiser reads the roster only.
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_note_session(uuid, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$not exists (select 1 from public.session_practitioners p
                                where p.workspace_id = p_workspace_id and p.id = v_s.practitioner_id
                                  and p.member_id = public.session_caller_member(p_workspace_id)) then$o$, $n$not public.session_leads(v_s.id, public.session_caller_member(p_workspace_id), true) then$n$);
  if v_def is null then
    raise exception 'an anchor of session_note_session is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- One's own clients are those one teaches; organising a class makes nobody one's client.
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_client_is_mine(uuid, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$join public.session_practitioners p on p.id = s.practitioner_id$o$, $n$join public.session_leaders l on l.session_id = s.id and l.role = 'teacher'
                   join public.session_practitioners p on p.id = l.practitioner_id$n$);
  if v_def is null then
    raise exception 'an anchor of session_client_is_mine is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- The same clients, when somebody searches.
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_clients_core(uuid, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$join public.session_practitioners p on p.id = s.practitioner_id$o$, $n$join public.session_leaders l on l.session_id = s.id and l.role = 'teacher'
                      join public.session_practitioners p on p.id = l.practitioner_id$n$);
  if v_def is null then
    raise exception 'an anchor of session_clients_core is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- The same clients, on the list of customers.
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_desk_customers_v1(uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$join public.session_practitioners p on p.id = s.practitioner_id$o$, $n$join public.session_leaders l on l.session_id = s.id and l.role = 'teacher'
                                      join public.session_practitioners p on p.id = l.practitioner_id$n$);
  if v_def is null then
    raise exception 'an anchor of session_desk_customers_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- A protected record opens to a teacher of the appointment, never to an organiser.
do $patch$
declare
  v_def text := pg_get_functiondef('public.client_record_access(uuid, uuid, text, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$join public.session_practitioners p on p.workspace_id = s.workspace_id and p.id = s.practitioner_id$o$, $n$join public.session_leaders l on l.session_id = s.id and l.role = 'teacher'
            join public.session_practitioners p on p.workspace_id = s.workspace_id and p.id = l.practitioner_id$n$);
  if v_def is null then
    raise exception 'an anchor of client_record_access is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- Whoever leads a session may ask to be replaced in it: one open request for each of them, so the second who cannot come is
-- heard as well.
drop index public.events_session_substitute_pending;
create unique index events_session_substitute_pending on public.events ((payload ->> 'session_id'), subject_member_id)
  where type = 'session_substitute' and status = 'pending';
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_substitute_request_v1(uuid, uuid, uuid, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$on conflict ((payload ->> 'session_id')) where$o$, $n$on conflict ((payload ->> 'session_id'), subject_member_id) where$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$    join public.session_practitioners p on p.id = s.practitioner_id
$o$, $n$    join public.session_leaders l on l.session_id = s.id
    join public.session_practitioners p on p.id = l.practitioner_id
$n$);
  if v_def is null then
    raise exception 'an anchor of session_substitute_request_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- Who leaves the business is said with every class they still lead, not only those they are the lead of.
do $patch$
declare
  v_def text := pg_get_functiondef('public.member_roles_released()'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$from public.sessions s where s.practitioner_id = p.id
$o$, $n$from public.sessions s join public.session_leaders l on l.session_id = s.id where l.practitioner_id = p.id
$n$);
  if v_def is null then
    raise exception 'an anchor of member_roles_released is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- The hours a teacher shares with another business are those of every class they teach.
do $patch$
declare
  v_def text := pg_get_functiondef('public.party_link_hours_v1(uuid, uuid, date, date)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$and s.practitioner_id = l.practitioner_id
$o$, $n$and exists (select 1 from public.session_leaders t
                    where t.session_id = s.id and t.practitioner_id = l.practitioner_id and t.role = 'teacher')
$n$);
  if v_def is null then
    raise exception 'an anchor of party_link_hours_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- The directory names, beside the lead, the other leaders who agreed to be named; the business reads all of them.
do $patch$
declare
  v_def text := pg_get_functiondef('public.class_feed_v1(uuid, integer, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$'start',s.starts_at,$o$, $n$'leaders',public.session_leaders_json(s.id,p_workspace is null),
        'start',s.starts_at,$n$);
  if v_def is null then
    raise exception 'an anchor of class_feed_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- A notice for whoever leads the session is dropped once they no longer do.
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_notice_drop_reason(session_notices)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$                      where p.workspace_id = p_n.workspace_id and p.id = v_s.practitioner_id
$o$, $n$                      join public.session_leaders l on l.practitioner_id = p.id and l.session_id = v_s.id
                      where p.workspace_id = p_n.workspace_id
$n$);
  if v_def is null then
    raise exception 'an anchor of session_notice_drop_reason is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- What the lead is told of a session, everybody who leads it is told. A notice about one booking is kept once per occasion,
-- so the occasion of the others names them.
-- restates 1254
create or replace function public.session_practitioner_notice(p_s public.sessions, p_booking_id uuid, p_kind text, p_occasion text)
returns void language sql security definer set search_path = public as $function$
  insert into public.session_notices (workspace_id, kind, booking_id, session_id, member_id, occasion, revision, due_at)
  select p_s.workspace_id, p_kind, p_booking_id, p_s.id, p.member_id,
         case when l.position = 0 then p_occasion else p_occasion || ':' || p.member_id end, p_s.revision, now()
    from public.session_leaders l
    join public.session_practitioners p on p.id = l.practitioner_id
    join public.members m on m.workspace_id = p.workspace_id and m.id = p.member_id
   where l.session_id = p_s.id and p.retired_at is null
     and m.status = 'active' and m.user_id is distinct from auth.uid()
     and public.feature_effective(p_s.workspace_id, 'sessionNotices')
  on conflict do nothing
$function$;
revoke execute on function public.session_practitioner_notice(public.sessions, uuid, text, text) from public, anon, authenticated;

-- What the pages show and edit: the leaders of an entry, the most there may be, and with a date what that date has of its
-- own, its places and how many of them are booked. For whoever writes the timetable.
create function public.session_entry_leaders_v1(p_workspace_id uuid, p_entry_id uuid, p_recurrence_date date default null)
returns jsonb language plpgsql stable security definer set search_path = public as $function$
declare
  e public.session_timetable_entries;
  x public.session_timetable_exceptions;
  v_session uuid;
  v_named jsonb;
begin
  perform public.session_timetable_guard(p_workspace_id);
  select * into e from public.session_timetable_entries t where t.workspace_id = p_workspace_id and t.id = p_entry_id;
  if e.id is null then
    raise exception 'no such timetable entry' using errcode = 'DKO01', detail = 'entry_unknown';
  end if;
  select jsonb_agg(jsonb_build_object('practitioner_id', p.id, 'name', p.display_name, 'role', l.role) order by l.position)
    into v_named from public.session_entry_leaders l join public.session_practitioners p on p.id = l.practitioner_id
   where l.entry_id = e.id;
  if p_recurrence_date is not null then
    select * into x from public.session_timetable_exceptions t where t.entry_id = e.id and t.recurrence_date = p_recurrence_date;
    select s.id into v_session from public.sessions s
     where s.entry_id = e.id and s.recurrence_date = p_recurrence_date and s.occurrence_index = 0;
  end if;
  return jsonb_build_object('entry_id', e.id, 'revision', e.revision, 'capacity', e.capacity, 'leaders', v_named,
    'max_leaders', public.setting_value(p_workspace_id, 'sessions.max_leaders'),
    'date', case when p_recurrence_date is not null then jsonb_build_object(
      'recurrence_date', p_recurrence_date, 'kind', x.kind, 'session_id', v_session,
      -- who leads that date, and whether the date says so itself
      'leaders', (select jsonb_agg(jsonb_build_object('practitioner_id', p.id, 'name', p.display_name, 'role', y ->> 'role') order by o)
                    from jsonb_array_elements(public.session_leaders_led_by(
                           coalesce(x.leaders, public.session_entry_leaders_list(e.id)), coalesce(x.practitioner_id, e.practitioner_id)))
                         with ordinality z(y, o)
                    join public.session_practitioners p on p.id = (y ->> 'practitioner_id')::uuid),
      'own_leaders', x.leaders is not null or x.practitioner_id is not null,
      'capacity', coalesce(x.capacity, e.capacity), 'own_capacity', x.capacity is not null,
      'booked', public.session_places_taken(v_session)) end);
end;
$function$;
revoke execute on function public.session_entry_leaders_v1(uuid, uuid, date) from public, anon;
grant execute on function public.session_entry_leaders_v1(uuid, uuid, date) to authenticated;

select public.set_deskilo_schema_version(1330);
