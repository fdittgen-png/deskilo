-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (a list of the kinds of rooms, kept by the server; one new command; one notice kind and its event type; an app of the
--  last release still writes a kind as text, which joins the list, and reads the new event type as an unknown entry)
--
-- The kinds of rooms of a business are a list, and a teacher is linked to a person's account.
--   * session_room_kinds: one row per kind, letter case and blanks at the ends aside. session_rooms.kind and
--     services.room_kind stay text: whatever is written there finds its kind in the list, or adds it, and the row takes the
--     list's own spelling. A kind nobody uses any more stays in the list.
--   * session_practitioner_account_v1: links a teacher to an active member of the business, or takes the link back.
--     Whoever does it manages the services and the members; never an assistant. The person is told.
-- Refusals of the command: DKN01 (a right is missing, an assistant, the sessions are off); DKO01 practitioner_unknown,
-- account_unknown (not an active member of this business), account_taken (another teacher's); DKO05 practitioner_changed.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- ── 1. the kinds of rooms ───────────────────────────────────────────────────────────────────────────────────────────
-- audience: the members of the business, as its rooms; written by the rule below and by nobody directly
create table public.session_room_kinds (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  name text not null check (name = btrim(name) and char_length(name) between 1 and 40),
  unique (workspace_id, id)
);
comment on table public.session_room_kinds is
  'The kinds of rooms of a business. A room and a service name one by its spelling here; the trigger on both keeps the list.';
select public.ensure_system_columns('session_room_kinds');
create unique index session_room_kinds_name on public.session_room_kinds (workspace_id, lower(name));
select public.ensure_table_guards('public.session_room_kinds', null, null);

-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('session_room_kinds', null);
-- END EXPORT TABLE ROWS

-- The kind of room a room or a service is written with, in the list's own spelling; a kind the list lacks joins it. What is
-- no kind (blank, or too long) is left to the check of its column.
create function public.session_room_kind_listed()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_asked text := btrim(case when tg_table_name = 'services' then to_jsonb(new) ->> 'room_kind' else to_jsonb(new) ->> 'kind' end);
  v_name text;
begin
  if v_asked is null or char_length(v_asked) not between 1 and 40 then return new; end if;
  select k.name into v_name from public.session_room_kinds k
   where k.workspace_id = new.workspace_id and lower(k.name) = lower(v_asked);
  if v_name is null then
    -- two saves at once ask for the same new kind: the second waits here and reads the first one's spelling
    insert into public.session_room_kinds (workspace_id, name) values (new.workspace_id, v_asked) on conflict do nothing;
    select k.name into v_name from public.session_room_kinds k
     where k.workspace_id = new.workspace_id and lower(k.name) = lower(v_asked);
  end if;
  if tg_table_name = 'services' then new.room_kind := v_name; else new.kind := v_name; end if;
  return new;
end;
$fn$;
revoke execute on function public.session_room_kind_listed() from public, anon, authenticated;
create trigger session_rooms_kind before insert or update of kind on public.session_rooms
  for each row execute function public.session_room_kind_listed();
create trigger services_room_kind before insert or update of room_kind on public.services
  for each row execute function public.session_room_kind_listed();

-- one kind of each spelling in use, letter case and blanks at the ends aside: the spelling most rooms and services have, then
-- the oldest. The rows take the list's spelling; nobody changed them, so their stamps and revisions stay
alter table public.session_rooms disable trigger user;
alter table public.services disable trigger user;
insert into public.session_room_kinds (workspace_id, name)
select distinct on (g.workspace_id, lower(g.name)) g.workspace_id, g.name
  from (select u.workspace_id, btrim(u.name) as name, count(*) as uses, min(u.since) as since
          from (select r.workspace_id, r.kind as name, r.created_datetime as since from public.session_rooms r where r.kind is not null
                union all
                select s.workspace_id, s.room_kind, s.created_datetime from public.services s where s.room_kind is not null) u
         group by u.workspace_id, btrim(u.name)) g
 order by g.workspace_id, lower(g.name), g.uses desc, g.since, g.name
on conflict do nothing;
update public.session_rooms r set kind = k.name
  from public.session_room_kinds k
 where k.workspace_id = r.workspace_id and lower(k.name) = lower(btrim(r.kind)) and r.kind <> k.name;
update public.services s set room_kind = k.name
  from public.session_room_kinds k
 where k.workspace_id = s.workspace_id and lower(k.name) = lower(btrim(s.room_kind)) and s.room_kind <> k.name;
alter table public.session_rooms enable trigger user;
alter table public.services enable trigger user;

-- ── 2. since when a teacher has their account ───────────────────────────────────────────────────────────────────────
-- One row for each teacher with an account: whose it is, who linked it (null: nobody is known to have) and since when. A link
-- taken back loses its row, so a link made again is a new one.
-- audience: nobody reads it but the access rule of the client records
create table public.session_practitioner_accounts (
  practitioner_id uuid primary key,
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  member_id uuid not null,
  linked_by uuid,
  linked_at timestamptz not null default now(),
  foreign key (workspace_id, practitioner_id) references public.session_practitioners (workspace_id, id) on delete cascade,
  foreign key (workspace_id, member_id) references public.members (workspace_id, id) on delete cascade
);
comment on table public.session_practitioner_accounts is
  'Who linked a teacher to an account, and when. Written by the trigger on session_practitioners, read by client_record_access.';
select public.ensure_system_columns('session_practitioner_accounts');
create index session_practitioner_accounts_member on public.session_practitioner_accounts (workspace_id, member_id);
select public.ensure_table_guards('public.session_practitioner_accounts', null, null);
drop policy if exists session_practitioner_accounts_select on public.session_practitioner_accounts;
revoke all on table public.session_practitioner_accounts from public, anon, authenticated;

-- Keeps session_practitioner_accounts in step with the account of a teacher, whoever writes it.
create function public.session_practitioner_linked()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if tg_op = 'UPDATE' and new.member_id is not distinct from old.member_id then return null; end if;
  delete from public.session_practitioner_accounts a where a.practitioner_id = new.id;
  if new.member_id is not null then
    insert into public.session_practitioner_accounts (practitioner_id, workspace_id, member_id, linked_by, linked_at)
    values (new.id, new.workspace_id, new.member_id, auth.uid(), now());
  end if;
  return null;
end;
$fn$;
revoke execute on function public.session_practitioner_linked() from public, anon, authenticated;
create trigger session_practitioner_linked after insert or update of member_id on public.session_practitioners
  for each row execute function public.session_practitioner_linked();

-- the links there are: as old as their teacher, made by whoever wrote the teacher down
insert into public.session_practitioner_accounts (practitioner_id, workspace_id, member_id, linked_by, linked_at)
select p.id, p.workspace_id, p.member_id, p.created_by_user, p.created_datetime
  from public.session_practitioners p where p.member_id is not null;

-- Whether the account of a teacher counts for something made at [p_at]: it was linked by then, or somebody else than the person
-- themself linked it. Null, nobody known, is not somebody else. Every rule that opens something by a teacher's account asks here.
create function public.session_practitioner_account_counts(p_practitioner_id uuid, p_at timestamptz)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.session_practitioner_accounts a
                   join public.members m on m.workspace_id = a.workspace_id and m.id = a.member_id
                  where a.practitioner_id = p_practitioner_id
                    and (a.linked_at <= p_at or (a.linked_by is not null and a.linked_by is distinct from m.user_id)));
$fn$;
revoke execute on function public.session_practitioner_account_counts(uuid, timestamptz) from public, anon, authenticated;

-- After a teacher got their first account: the statements confirmed before it are theirs to read, when somebody else linked it.
-- restates 1333
create or replace function public.session_practitioners_first_account()
returns trigger language plpgsql security definer set search_path = public as $function$
begin
  -- the link is made just now, so for what stands already it counts only when somebody else made it
  if not public.session_practitioner_account_counts(new.id, '-infinity') then return null; end if;
  update public.session_fee_lines l set member_id = new.member_id, owner_known = true
    from public.session_fee_statements t
   where l.workspace_id = new.workspace_id and l.practitioner_id = new.id and not l.owner_known
     and t.id = l.statement_id and t.state = 'confirmed';
  return null;
end;
$function$;
revoke execute on function public.session_practitioners_first_account() from public, anon, authenticated;

-- The account of a teacher counts for an appointment booked since it was linked, for one somebody else gave them since, or when
-- somebody else linked it.
-- restates 1197
CREATE OR REPLACE FUNCTION public.client_record_access(p_workspace_id uuid, p_member_id uuid, p_category text DEFAULT 'operational'::text, p_author_member_id uuid DEFAULT NULL::uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $fn$
declare
  v_me uuid;
  v_months integer;
begin
  if public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'clientRecords') then
    return null;
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null
     or not exists (select 1 from public.client_record_customer(p_workspace_id, p_member_id)) then
    return null;
  end if;
  if public.has_permission(p_workspace_id, 'administerClientRecords') then
    return 'administrator';
  end if;
  if not public.has_permission(p_workspace_id, 'readClientRecords') then
    return null;
  end if;
  if p_author_member_id = v_me then
    return 'author';
  end if;
  if exists (select 1 from public.client_record_assignments a
              where a.workspace_id = p_workspace_id and a.member_id = p_member_id and a.assignee_member_id = v_me
                and a.ended_at is null) then
    return 'assignment';
  end if;
  if p_category is distinct from 'operational' then
    return null;
  end if;
  v_months := (public.setting_value(p_workspace_id, 'client_records.access_window_months') #>> '{}')::integer;
  -- the reader's own appointments with the customer, as a linked practitioner: kept, neither cancelled nor expired, and
  -- booked by someone other than the reader (the customer, a scheduler), or attended with a check-in the reader did not
  -- make. A booking the reader made themself, and nothing more, opens nothing.
  return (select case when max(s.ends_at) >= now() then 'appointment_upcoming'
                      when max(s.starts_at) >= now() - make_interval(months => v_months) then 'appointment_window' end
            from public.sessions s
            join public.session_bookings b on b.workspace_id = s.workspace_id and b.session_id = s.id
            join public.session_leaders l on l.session_id = s.id and l.role = 'teacher'
            join public.session_practitioners p on p.workspace_id = s.workspace_id and p.id = l.practitioner_id
            -- led when it was booked, or put there by somebody else; null, nobody known, is not somebody else
            join public.session_teacher_placements t on t.session_id = s.id and t.practitioner_id = p.id
                 and ((not t.taken_over and t.placed_at <= b.created_datetime) or t.placed_by <> auth.uid())
           where s.workspace_id = p_workspace_id and s.origin = 'appointment'
             and s.state not in ('draft', 'cancelled', 'expired')
             and b.member_id = p_member_id and b.state in ('booked', 'held', 'attended', 'no_show')
             and p.member_id = v_me
             -- the account counts since the booking, or since somebody else put the teacher there
             and (public.session_practitioner_account_counts(p.id, b.created_datetime)
                  or (t.placed_by <> auth.uid() and public.session_practitioner_account_counts(p.id, t.placed_at)))
             and (b.created_by_user is distinct from auth.uid()
                  or (b.state = 'attended' and b.checked_in_by is distinct from v_me)));
end;
$fn$;
revoke execute on function public.client_record_access(uuid, uuid, text, uuid) from public, anon, authenticated;

-- After a move: the teacher of the new session is the one the moved booking was made with, or was put there before by somebody
-- else than the one who moves it, or has taken it over. A move books anew, so the new booking's own time says nothing of that,
-- nor of an account its owner linked after the moved booking was made, unless somebody else gave them the
-- appointment since. The mark is read by the next move, which hands it on.
-- restates 1364
create or replace function public.session_teacher_moved(p_from_booking_id uuid, p_to_session_id uuid)
returns void language sql volatile security definer set search_path = public as $fn$
  update public.session_teacher_placements t set taken_over = true
    from public.session_bookings b
   where b.id = p_from_booking_id and t.session_id = p_to_session_id
     and not exists (select 1 from public.session_teacher_placements o
                      where o.session_id = b.session_id and o.practitioner_id = t.practitioner_id
                        and (not o.taken_over and o.placed_at <= b.created_datetime or o.placed_by <> t.placed_by)
                        and (not exists (select 1 from public.session_practitioner_accounts a
                                           join public.members m on m.workspace_id = a.workspace_id and m.id = a.member_id
                                          where a.practitioner_id = o.practitioner_id and m.user_id = t.placed_by)
                             or public.session_practitioner_account_counts(o.practitioner_id, b.created_datetime)
                             or (o.placed_by <> t.placed_by
                                 and public.session_practitioner_account_counts(o.practitioner_id, o.placed_at))));
$fn$;
revoke execute on function public.session_teacher_moved(uuid, uuid) from public, anon, authenticated;

-- A teacher reads what a room costs them: of a reservation made at [p_at] by the same rule.
create function public.session_room_hire_reads(p_workspace_id uuid, p_practitioner_id uuid, p_at timestamptz default '-infinity')
returns boolean language sql stable security definer set search_path = public as $fn$
  select not public.mcp_is_delegated()
     and (public.has_permission(p_workspace_id, 'viewFinances')
          or exists (select 1 from public.session_practitioners p
                      where p.workspace_id = p_workspace_id and p.id = p_practitioner_id
                        and p.member_id = public.session_caller_member(p_workspace_id)
                        and public.session_practitioner_account_counts(p.id, p_at)));
$fn$;
revoke execute on function public.session_room_hire_reads(uuid, uuid, timestamptz) from public, anon, authenticated;

do $do$
declare v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.session_room_hire_v1(uuid, uuid)'::regprocedure),
    'public.session_room_hire_reads(p_workspace_id, v_r.practitioner_id)',
    'public.session_room_hire_reads(p_workspace_id, v_r.practitioner_id, v_r.created_datetime)');
  if v_def is null then raise exception 'session_room_hire_v1 is not where it was' using errcode = 'DKG07'; end if;
  execute v_def;
  -- the price of a reservation there is, or of one that would be made now
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.session_room_hire_quote_v1(uuid, uuid, timestamptz, timestamptz, uuid, uuid)'::regprocedure),
    'public.session_room_hire_reads(p_workspace_id, v_who.id)',
    'public.session_room_hire_reads(p_workspace_id, v_who.id, coalesce(v_moved.created_datetime, now()))');
  if v_def is null then raise exception 'session_room_hire_quote_v1 is not where it was' using errcode = 'DKG07'; end if;
  execute v_def;
end;
$do$;
drop function public.session_room_hire_reads(uuid, uuid);

-- ── 3. the notice ───────────────────────────────────────────────────────────────────────────────────────────────────
-- `session_teacher_account`: the person is told that they were linked to a teacher, or no longer are. It goes the way of the
-- session notices, and names no session, booking, pass or room.
-- audience: the person told, and whoever manages the services (the outbox's own readers)
alter table public.session_notices drop constraint if exists session_notices_kind_check;
alter table public.session_notices add constraint session_notices_kind_check
    check (kind in ('session_place_offered', 'session_called_off', 'session_booked', 'session_reminder', 'session_moved',
                    'session_booked_late', 'session_cancelled_late', 'session_below_minimum', 'session_pass_ending',
                    'session_request_accepted', 'session_request_declined', 'session_room_reserved', 'session_room_moved',
                    'session_teacher_account')),
  -- a notice about a teacher's account names no session, as one about a pass or a room
  drop constraint if exists session_notices_session_named;
alter table public.session_notices add constraint session_notices_session_named
  check ((kind in ('session_pass_ending', 'session_room_reserved', 'session_room_moved', 'session_teacher_account')) = (session_id is null)
         and (kind = 'session_pass_ending') = (entitlement_id is not null)
         and (kind in ('session_room_reserved', 'session_room_moved')) = (room_reservation_id is not null));
alter table public.session_notices drop constraint if exists session_notices_booking_named;
alter table public.session_notices add constraint session_notices_booking_named
  check (booking_id is not null
         or kind in ('session_below_minimum', 'session_pass_ending', 'session_request_declined', 'session_room_reserved',
                     'session_room_moved', 'session_teacher_account'));
alter table public.session_notice_deliveries drop constraint if exists session_notice_deliveries_kind_check;
alter table public.session_notice_deliveries add constraint session_notice_deliveries_kind_check
    check (kind in ('session_place_offered', 'session_called_off', 'session_booked', 'session_reminder', 'session_moved',
                    'session_booked_late', 'session_cancelled_late', 'session_below_minimum', 'session_pass_ending',
                    'session_request_accepted', 'session_request_declined', 'session_room_reserved', 'session_room_moved',
                    'session_teacher_account'));

do $types$
declare
  r record;
  v_def text;
  v_type constant text := 'session_teacher_account';
begin
  for r in select * from (values
    ('events', 'events_type_check', 'type'),
    ('validation_policies', 'validation_policies_event_type_check', 'event_type')
  ) as c(table_name, constraint_name, column_name) loop
    select pg_get_constraintdef(oid) into v_def from pg_constraint
     where conrelid = ('public.' || r.table_name)::regclass and conname = r.constraint_name;
    if v_def is null or position('CHECK (' in v_def) <> 1 then
      raise exception 'the event type constraint % is not there', r.constraint_name using errcode = 'P0001';
    end if;
    if position(quote_literal(v_type) in v_def) = 0 then
      execute format('alter table public.%I drop constraint %I', r.table_name, r.constraint_name);
      execute format('alter table public.%I add constraint %I ', r.table_name, r.constraint_name)
        || replace(v_def, 'CHECK (', format('CHECK (%I = %L OR ', r.column_name, v_type));
    end if;
  end loop;
end
$types$;

-- told, never decided; nobody reads it but the person told
-- BEGIN EVENT TYPE ROWS (one row per event type; a new type is one more row)
insert into public.event_type_entries (event_type, waits_for_decision, view_permissions) values
('session_teacher_account', false, '{}')
on conflict (event_type) do update
  set waits_for_decision = excluded.waits_for_decision, view_permissions = excluded.view_permissions;
-- END EVENT TYPE ROWS

-- one account entry per notice, whatever its kind
drop index if exists public.events_session_notice_once;
create unique index events_session_notice_once on public.events ((payload ->> 'notice_id'))
  where type in ('session_place_offered', 'session_called_off', 'session_booked', 'session_reminder', 'session_moved',
                    'session_booked_late', 'session_cancelled_late', 'session_below_minimum', 'session_pass_ending',
                    'session_request_accepted', 'session_request_declined', 'session_room_reserved', 'session_room_moved',
                    'session_teacher_account');

-- Tells the member [p_member_id] that the teacher [p_practitioner_id] is theirs from now on, or no longer; never the one who
-- did it, and only while the notices are on. The command holds the teacher, so the notices are numbered one after the other.
create function public.session_practitioner_account_notice(p_workspace_id uuid, p_practitioner_id uuid, p_member_id uuid, p_linked boolean)
returns void language sql volatile security definer set search_path = public as $fn$
  insert into public.session_notices (workspace_id, kind, member_id, occasion, revision, due_at, facts)
  select p.workspace_id, 'session_teacher_account', m.id, k.number::text, k.number, now(),
         jsonb_build_object('practitioner_id', p.id, 'practitioner', p.display_name, 'linked', p_linked)
    from public.session_practitioners p
    join public.members m on m.workspace_id = p.workspace_id and m.id = p_member_id
   cross join lateral (select count(*)::int + 1 as number from public.session_notices n
                        where n.workspace_id = p.workspace_id and n.kind = 'session_teacher_account'
                          and n.member_id = m.id and n.facts ->> 'practitioner_id' = p.id::text) k
   where p.workspace_id = p_workspace_id and p.id = p_practitioner_id
     and m.status = 'active' and m.user_id is not null and m.user_id is distinct from auth.uid()
     and public.feature_effective(p.workspace_id, 'sessionNotices')
$fn$;
revoke execute on function public.session_practitioner_account_notice(uuid, uuid, uuid, boolean) from public, anon, authenticated;

do $do$
declare v_def text;
begin
  -- said once more just before it goes: a link changed since, or told again by a later notice, is superseded
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.session_notice_drop_reason(public.session_notices)'::regprocedure),
    $o$  if p_n.room_reservation_id is not null then$o$,
    $n$  if p_n.kind = 'session_teacher_account' then
    return case when exists (select 1 from public.session_practitioners p
                              where p.workspace_id = p_n.workspace_id and p.id = (p_n.facts ->> 'practitioner_id')::uuid
                                and p.member_id = p_n.member_id) is distinct from (p_n.facts ->> 'linked')::boolean
                  or exists (select 1 from public.session_notices n
                              where n.workspace_id = p_n.workspace_id and n.kind = p_n.kind and n.member_id = p_n.member_id
                                and n.facts ->> 'practitioner_id' = p_n.facts ->> 'practitioner_id' and n.revision > p_n.revision)
                then 'superseded' end;
  end if;
  if p_n.room_reservation_id is not null then$n$);
  if v_def is null then raise exception 'session_notice_drop_reason is not where it was' using errcode = 'DKG07'; end if;
  execute v_def;

  v_def := pg_get_functiondef('public.session_notices_dispatch(int)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $o$              || public.session_room_notice_entry(v_n)),$o$,
    $n$              || public.session_room_notice_entry(v_n)
              || case when v_n.kind = 'session_teacher_account' then v_n.facts else '{}'::jsonb end),$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$                     'session_room_moved')$o$,
    $n$                     'session_room_moved', 'session_teacher_account')$n$);
  if v_def is null then raise exception 'session_notices_dispatch is not where it was' using errcode = 'DKG07'; end if;
  execute v_def;
end;
$do$;

-- ── 4. the command ──────────────────────────────────────────────────────────────────────────────────────────────────
-- Links the teacher [p_practitioner_id] to the member [p_member_id], or takes the link back (null). Consent to the public page
-- starts off (session_practitioners_consent_rule) and a confirmed statement stays whose it is (session_practitioners_first_account).
-- Answers the member and the revision the teacher has now; the link there already answers so too and changes nothing.
create function public.session_practitioner_account_v1(p_workspace_id uuid, p_practitioner_id uuid, p_member_id uuid,
                                                       p_expected_revision integer)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_p public.session_practitioners;
  v_open text := coalesce(current_setting('deskilo.role_link', true), '');
  v_before uuid;
begin
  perform public.command_actor(p_workspace_id, 'manageServices', 'sessions',
    p_refusal => 'a teacher is linked to an account by whoever manages the services and the members, never by an assistant',
    p_off_refusal => 'the sessions are off', p_off_code => 'DKN01');
  if not public.has_permission(p_workspace_id, 'manageMembers') then
    raise exception 'a teacher is linked to an account by whoever manages the services and the members' using errcode = 'DKN01';
  end if;
  select * into v_p from public.session_practitioners p
   where p.workspace_id = p_workspace_id and p.id = p_practitioner_id for update;
  -- a retired teacher gets no account; the one they have can be taken back
  if v_p.id is null or (v_p.retired_at is not null and p_member_id is not null) then
    raise exception 'not a practitioner of this business' using errcode = 'DKO01', detail = 'practitioner_unknown';
  end if;
  if p_expected_revision is distinct from v_p.revision then
    raise exception 'the practitioner changed since it was read' using errcode = 'DKO05', detail = 'practitioner_changed';
  end if;
  if p_member_id is not distinct from v_p.member_id then
    return jsonb_build_object('member_id', v_p.member_id, 'revision', v_p.revision);
  end if;
  if p_member_id is not null and not exists (
      select 1 from public.members m where m.workspace_id = p_workspace_id and m.id = p_member_id and m.status = 'active') then
    raise exception 'not an active member of this business' using errcode = 'DKO01', detail = 'account_unknown';
  end if;
  v_before := v_p.member_id;
  begin
    -- the rule on links is opened for this one row and closed again
    perform set_config('deskilo.role_link', 'on', true);
    -- the consent to the public page was the person's of the link before: it ends with that link, also when nobody follows
    update public.session_practitioners set member_id = p_member_id, public_consent = false where id = v_p.id returning * into v_p;
    perform set_config('deskilo.role_link', v_open, true);
  exception when unique_violation then
    -- session_practitioners_one_member: one member is one teacher
    raise exception 'the member is another practitioner already' using errcode = 'DKO01', detail = 'account_taken';
  end;
  if v_before is not null then
    perform public.session_practitioner_account_notice(p_workspace_id, v_p.id, v_before, false);
  end if;
  if p_member_id is not null then
    perform public.session_practitioner_account_notice(p_workspace_id, v_p.id, p_member_id, true);
  end if;
  return jsonb_build_object('member_id', v_p.member_id, 'revision', v_p.revision);
end;
$fn$;
revoke execute on function public.session_practitioner_account_v1(uuid, uuid, uuid, integer) from public, anon;
grant execute on function public.session_practitioner_account_v1(uuid, uuid, uuid, integer) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1366);
