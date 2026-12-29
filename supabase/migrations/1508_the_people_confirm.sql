-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two new tables, columns the app never reads and new functions; an app of the last release does not ask for a code and sees its members as before)
--
-- The people of a business that moved confirm who they are on the new server. The old server makes one code for each person, 128 random
-- bits, and shows it to that person alone, once it has let the business go. The last copy brings the SHA-256 of each code to the new
-- server. Whoever gives the code there takes the member record it was made for, with the rows that waited for them.
--
-- Nobody passes a code on: whoever reads it has signed in as that person on the old server. The code is long, so its SHA-256 says
-- nothing about it; it goes along when the business moves on, and stays good for whoever has not come yet.
--
-- The refusals of the confirmation are answers and no errors. An error takes back what the call wrote, and with it the count of the
-- wrong tries.

create or replace function pg_temp.patch(p_function text, p_pairs text[]) returns void language plpgsql as $fn$
declare
  v text := pg_get_functiondef(p_function::regprocedure);
begin
  for i in 1 .. array_length(p_pairs, 1) loop
    if (length(v) - length(replace(v, p_pairs[i][1], ''))) <> length(p_pairs[i][1]) then
      raise exception '%: anchor % is not there exactly once', p_function, i using errcode = 'DK409';
    end if;
    v := replace(v, p_pairs[i][1], p_pairs[i][2]);
  end loop;
  execute v;
end
$fn$;

-- ── 1. the old server: the codes ────────────────────────────────────────────────────────────────────────────────────
create table public.business_move_codes (
  departure_id uuid not null references public.business_departures(id) on delete cascade, user_id uuid not null references auth.users(id) on delete cascade,
  code text not null check (code ~ '^[0-9a-f]{32}$'),
  primary key (departure_id, user_id)
);
create index business_move_codes_user on public.business_move_codes (user_id);
comment on table public.business_move_codes is 'Old server: the code with which each person of a business that leaves confirms on the new server. One for a person, whatever rooms they are in. It belongs to the server and is never copied.';
select public.ensure_system_columns('business_move_codes');

create table public.business_move_tries (
  user_id uuid primary key references auth.users(id) on delete cascade, tries integer not null, since timestamptz not null
);
comment on table public.business_move_tries is 'New server: how many wrong codes an account gave, and since when that hour runs. A good code does not clear it. It belongs to the server.';
select public.ensure_system_columns('business_move_tries');

-- audience: no signed-in person
select public.ensure_table_guards('public.business_move_codes', array['workspaceSettings']);
revoke all on public.business_move_codes from public, anon, authenticated, service_role;
-- audience: no signed-in person
select public.ensure_table_guards('public.business_move_tries', array['workspaceSettings']);
revoke all on public.business_move_tries from public, anon, authenticated, service_role;

-- New codes for everybody with a sign-in in [p_rooms]; those of an older last copy are gone. The answer is the SHA-256 for each member.
create function public.business_move_codes_make(p_departure uuid, p_rooms uuid[])
returns jsonb language plpgsql security definer set search_path = public as $fn$
begin
  -- whoever has a sign-in here goes on with a new code: no unused one of an earlier server travels for their record
  perform public.business_move_codes_void(array(select m.id from public.members m where m.workspace_id = any (p_rooms) and m.user_id is not null));
  delete from public.business_move_codes where departure_id = p_departure;
  insert into public.business_move_codes (departure_id, user_id, code)
  select p_departure, u.user_id, encode(extensions.gen_random_bytes(16), 'hex')
    from (select distinct m.user_id from public.members m where m.workspace_id = any (p_rooms) and m.user_id is not null) u;
  return (select coalesce(jsonb_object_agg(m.id, public.business_move_print(c.code)), '{}')
            from public.members m join public.business_move_codes c on c.user_id = m.user_id and c.departure_id = p_departure
           where m.workspace_id = any (p_rooms));
end
$fn$;
select pg_temp.patch('public.business_move_last_copy(text, uuid, uuid)', array[
  [$a$'release', public.business_move_print(v_release));$a$,
  $a$'release', public.business_move_print(v_release),
                            'people', public.business_move_codes_make(v.id, v_rooms));$a$]]);
-- Waking makes the last copy worthless, and the codes in it.
select pg_temp.patch('public.operator_wake_business_v1(uuid)', array[
  [$a$  update public.business_departures set release = null,$a$,
  $a$  delete from public.business_move_codes c using public.business_departures d
   where d.id = c.departure_id and d.business_id = any (v_rooms) and d.ended_at is null and d.released_at is null;
  update public.business_departures set release = null,$a$]]);
select pg_temp.patch('public.business_move_wake(text, uuid, uuid, text)', array[
  [$a$  update public.business_departures set ended_at = now(),$a$,
  $a$  delete from public.business_move_codes where departure_id = v.id;
  update public.business_departures set ended_at = now(),$a$]]);

-- The caller's own code. A stranger, someone who has left and an assistant get one answer, whether or not the business moved.
create function public.business_move_code_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_rooms uuid[] := array(select w.id from public.workspaces w
                           where w.id = p_workspace_id or w.pair_id = (select x.pair_id from public.workspaces x where x.id = p_workspace_id));
  v_code text;
begin
  if public.mcp_is_delegated()
     or not exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status <> 'exited') then
    perform public.refuse('DKN01', null, 'not a member of this workspace');
  end if;
  -- in one of the two rooms is enough: the live one pauses whoever may only use the test room
  if not exists (select 1 from public.members m where m.workspace_id = any (v_rooms) and m.user_id = auth.uid() and m.status in ('active', 'pending')) then
    perform public.refuse('DKR34', jsonb_build_object('reason', 'paused'), 'a paused member gets no code: the owner of the business helps');
  end if;
  select c.code into v_code
    from public.business_departures d join public.business_move_codes c on c.departure_id = d.id and c.user_id = auth.uid()
   where d.business_id = any (v_rooms) and d.released_at is not null and d.ended_at is null and public.business_moved_away(p_workspace_id);
  if v_code is null then
    perform public.refuse('DKR33', jsonb_build_object('reason', 'no_code'), 'there is no code: the business has not moved, or it moved without one for you');
  end if;
  return jsonb_build_object('code', v_code);
end
$fn$;
comment on function public.business_move_code_v1(uuid) is 'For members of a business this server has let go: the own code with which they confirm on the new server.';

-- ── 2. the new server: what it keeps ────────────────────────────────────────────────────────────────────────────────
alter table public.moved_people
  add column code_print text check (code_print ~ '^[0-9a-f]{64}$'),
  add column used_code text, add column void_print text, add column voided_at timestamptz,
  add constraint moved_people_used check (used_code is null or confirmed_at is not null),
  add constraint moved_people_void check ((void_print is null) = (voided_at is null) and (void_print is null or code_print is null and confirmed_at is null));
-- the two rooms of a person have the same one
create unique index moved_people_code on public.moved_people (code_print, workspace_id) where code_print is not null;
create index moved_people_void_print on public.moved_people (void_print) where void_print is not null;
create index moved_people_member on public.moved_people (member_id);
comment on column public.moved_people.code_print is 'The SHA-256 of the code the old server made for this person; empty when the copy brought none.';
comment on column public.moved_people.void_print is 'What code_print was, once somebody took the member record without this code: it opens nothing any more, on no later server either, and whoever shows the code is told.';
comment on column public.moved_people.used_code is 'The code itself, once used: whoever has the copy can check it. Confirmed without it means admitted without this proof.';
alter table public.moved_rows_waiting
  add column done_at timestamptz, add column done_how text check (done_how in ('placed', 'theirs', 'refused')),
  add constraint moved_rows_waiting_done check ((done_at is null) = (done_how is null));
comment on column public.moved_rows_waiting.done_how is 'placed: it lies in its table, and record keeps only its key. theirs: the person had such a row here, which stays. refused: a rule or a list does not take it. Empty: it still waits.';

-- Which columns of a person the confirmation writes, and nothing else ever: what a copy says about tables is not trusted. pgTAP 899
-- compares this with its lists. "waits": the row lies in moved_rows_waiting and goes to its table, with these columns. "fills": the
-- column was emptied on the way and gets the person back. [belongs] asks of the row t whether it is one of the business $1.
create function public.business_move_people_columns()
returns table (table_name text, column_name text, how text, key_name text, columns text[], behind text, behind_column text, belongs text)
language sql immutable set search_path = public as $fn$
  with asks(message, inquiry) as (values (
    $q$case t.message_kind when 'member_note' then exists (select 1 from public.member_notes n where n.id = t.message_id and n.workspace_id = $1)
       when 'inquiry_message' then exists (select 1 from public.space_inquiry_messages m join public.space_inquiries i on i.id = m.inquiry_id
                                            where m.id = t.message_id and i.workspace_id = $1) else false end$q$,
    $q$exists (select 1 from public.space_inquiries i where i.id = t.inquiry_id and i.workspace_id = $1)$q$))
  select w.t, w.c, 'waits', null::text, w.cols, w.behind, w.behind_column, coalesce(w.belongs, 't.workspace_id = $1')
    from asks, lateral (values
      ('account_field_audience_spaces', 'user_id', array['user_id', 'field', 'workspace_id'], null, null, null),
      ('bi_views', 'user_id', array['id', 'workspace_id', 'user_id', 'scope', 'name', 'definition', 'is_default', 'revision', 'last_request_id', 'last_request_digest'], null, null, null),
      ('class_guest_keys', 'account_id', array['workspace_id', 'account_id', 'member_id'], null, null,
       't.workspace_id = $1 and exists (select 1 from public.members m where m.id = t.member_id and m.workspace_id = $1)'),
      ('class_teacher_opt_ins', 'account_id', array['workspace_id', 'practitioner_id', 'member_id', 'account_id'], null, null,
       't.workspace_id = $1 and exists (select 1 from public.members m where m.id = t.member_id and m.workspace_id = $1)
        and exists (select 1 from public.session_practitioners s where s.id = t.practitioner_id and s.workspace_id = $1)'),
      ('guest_participations', 'guest_user_id', array['id', 'workspace_id', 'guest_user_id', 'client_request_id', 'status', 'starts_at', 'ends_at', 'message',
       'host_note', 'requested_at', 'decided_at', 'decided_by', 'cancelled_at', 'revision'], null, null, null),
      ('guest_participation_audit', null, array['participation_id', 'action', 'actor_user_id', 'detail', 'at'], 'guest_participations', 'participation_id',
       'exists (select 1 from public.guest_participations g where g.id = t.participation_id and g.workspace_id = $1)'),
      ('message_reactions', 'user_id', array['id', 'message_kind', 'message_id', 'user_id', 'emoji', 'created_at'], null, null, message),
      ('message_stars', 'user_id', array['id', 'message_kind', 'message_id', 'user_id', 'created_at'], null, null, message),
      ('take_on_row_remarks', 'reader_id', array['row_id', 'workspace_id', 'reader_id', 'remarks'], null, null,
       't.workspace_id = $1 and exists (select 1 from public.take_on_rows r where r.id = t.row_id and r.workspace_id = $1)'),
      ('workspace_favorites', 'user_id', array['user_id', 'workspace_id'], null, null, null),
      ('workspace_ratings', 'user_id', array['user_id', 'workspace_id', 'stars'], null, null, null)
    ) w(t, c, cols, behind, behind_column, belongs)
  union all
  select f.t, f.c, 'fills', coalesce(f.key_name, 'id'), null, null, null, coalesce(f.belongs, 't.workspace_id = $1')
    from asks, lateral (values
      ('guest_participations', 'decided_by', null, null), ('invoice_dunning_holds', 'placed_by', null, null),
      ('invoice_dunning_holds', 'released_by', null, null), ('members', 'managed_by', null, null),
      ('message_events', 'actor_user_id', null, message),
      ('national_channel_authorisations', 'recorded_by', null, null),
      ('privacy_notices', 'published_by', null, 't.space_id = $1'),
      ('provider_settlement_reviews', 'handled_by', null, null), ('retention_holds', 'placed_by', null, null),
      ('retention_holds', 'released_by', null, null),
      -- a closed request takes no change
      ('rights_requests', 'requester_user_id', null, $q$t.workspace_id = $1 and t.status not in ('completed', 'refused')$q$),
      ('sample_data_batches', 'created_by', null, null), ('setup_step_drafts', 'updated_by', null, null),
      ('space_inquiries', 'requester_user_id', null, null),
      ('space_inquiry_messages', 'author_user_id', null, inquiry),
      ('workspace_application_messages', 'author_user_id', null, null),
      ('workspace_applications', 'applicant_user_id', 'event_id', null),
      ('workspace_recovery_evidence', 'recorded_by', null, null), ('workspace_setup_journeys', 'updated_by', null, null),
      ('workspace_template_applications', 'applied_by', null, null)
    ) f(t, c, key_name, belongs)
$fn$;

-- Whether the codes of these rooms may come in: each names one person of one business. Asked in the transaction that writes the copy.
create function public.business_move_codes_problem(p_rooms uuid[])
returns text language sql stable security definer set search_path = public as $fn$
  select 'the copy brings a code that is already that of somebody else'
   where exists (select 1 from public.moved_people a join public.moved_people b on b.code_print = a.code_print
                  where a.workspace_id = any (p_rooms)
                    and (b.workspace_id <> all (p_rooms) or (b.move_id, b.old_user_id) <> (a.move_id, a.old_user_id)))
$fn$;

-- Ends every unused code that leads to these members, for good. The codes of a record that was joined with one of them lead there too,
-- and the one code of a person ends in both rooms.
create function public.business_move_codes_void(p_members uuid[])
returns void language sql security definer set search_path = public as $fn$
  with recursive led(id) as (
    select unnest(p_members)
    union
    select m.id from public.members m join led on m.joined_into = led.id)
  update public.moved_people p set void_print = p.code_print, voided_at = now(), code_print = null
   where p.confirmed_at is null and p.code_print in (select q.code_print from public.moved_people q join led on led.id = q.member_id where q.confirmed_at is null)
$fn$;

-- The one place every way to a member record passes: an invitation, a joining, the owner, any later one. Only the confirmation with the
-- own code has marked its lines before, so that they stay.
create function public.business_move_member_taken()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if new.user_id is not null or exists (select 1 from public.members m where m.id = new.joined_into and m.user_id is not null) then
    perform public.business_move_codes_void(array[new.id]);
  end if;
  return null;
end
$fn$;
create trigger business_move_member_taken after update on public.members
  for each row when (old.user_id is distinct from new.user_id or old.joined_into is distinct from new.joined_into)
  execute function public.business_move_member_taken();

-- ── 3. the new server: a person confirms ────────────────────────────────────────────────────────────────────────────
-- Who the sign-in [p_old] of an earlier server is here, over every move since. Without an account here: the last line known of them.
create function public.business_move_person(p_rooms uuid[], p_old uuid, out account uuid, out last_move uuid, out last_old uuid)
language plpgsql stable security definer set search_path = public as $fn$
declare
  v public.moved_people;
begin
  last_old := p_old;
  -- as many steps as there are moves, at most: a line that leads back to itself ends there
  for i in 1 .. (select count(distinct m.id) from public.business_moves m where m.workspace_id = any (p_rooms)) loop
    select p.* into v from public.moved_people p
     where p.workspace_id = any (p_rooms) and p.old_user_id = last_old order by p.confirmed_at nulls last, p.move_id limit 1;
    exit when v.move_id is null;
    last_move := v.move_id;
    exit when v.new_user_id is null;
    if exists (select 1 from auth.users u where u.id = v.new_user_id) then
      account := v.new_user_id;
      return;
    end if;
    last_old := v.new_user_id;
  end loop;
end
$fn$;

-- Puts one row that waited into its table, for [p_who], and says what became of it. What the table refuses is undone and noted.
create function public.business_move_row_place(p_row public.moved_rows_waiting, p_who uuid)
returns text language plpgsql security definer set search_path = public as $fn$
declare
  v_list record;
  v_record jsonb := p_row.record;
  v_other record; v_person record; v_names text; v_values text; v_key text; v_placed jsonb;
  v_good boolean;
  v_how text := 'refused';
  v_child public.moved_rows_waiting;
begin
  select * into v_list from public.business_move_people_columns() l where l.table_name = p_row.table_name and l.how = 'waits';
  if found then
    if 'workspace_id' = any (v_list.columns) then v_record := v_record || jsonb_build_object('workspace_id', p_row.workspace_id); end if;
    if v_list.column_name is not null then v_record := v_record || jsonb_build_object(v_list.column_name, p_who); end if;
    -- another person of the old server in the same row: the account here, or empty and noted like any other place
    for v_other in select l.column_name from public.business_move_people_columns() l
                    where l.table_name = p_row.table_name and l.how = 'fills' and v_record ->> l.column_name is not null loop
      select * into v_person from public.business_move_person(array[p_row.workspace_id], (v_record ->> v_other.column_name)::uuid);
      if v_person.account is null and v_person.last_move is not null then
        insert into public.moved_people_places (move_id, workspace_id, table_name, record, column_name, old_user_id)
        values (v_person.last_move, p_row.workspace_id, p_row.table_name, jsonb_build_object('id', v_record -> 'id'), v_other.column_name, v_person.last_old)
        on conflict do nothing;
      end if;
      v_record := v_record || jsonb_build_object(v_other.column_name, v_person.account);
    end loop;
    -- the values lie as the copy wrote them, as text, and each becomes the type of its column
    select string_agg(format('%I', a.attname), ', ' order by a.attnum),
           string_agg(format('($1 ->> %L)::%s', a.attname, format_type(a.atttypid, a.atttypmod)), ', ' order by a.attnum) into v_names, v_values
      from pg_catalog.pg_attribute a
     where a.attrelid = format('public.%I', p_row.table_name)::regclass and a.attnum > 0 and not a.attisdropped
       and a.attname = any (v_list.columns) and v_record ? a.attname::text;
    select string_agg(format('%L, t.%I', a.attname, a.attname), ', ') into v_key
      from pg_catalog.pg_index i join pg_catalog.pg_attribute a on a.attrelid = i.indrelid and a.attnum = any (i.indkey)
     where i.indrelid = format('public.%I', p_row.table_name)::regclass and i.indisprimary;
    begin
      execute format('insert into public.%I as t (%s) select %s on conflict do nothing returning jsonb_build_object(%s), (%s)',
                     p_row.table_name, v_names, v_values, v_key, replace(v_list.belongs, '$1', '$2'))
        into v_placed, v_good using v_record, p_row.workspace_id;
      if v_placed is null then
        v_how := 'theirs';
      elsif v_good then
        v_how := 'placed';
      else
        v_placed := null;
        perform public.refuse('DKR35', jsonb_build_object('reason', 'foreign'), 'the row names a record of another business');
      end if;
    exception when sqlstate '22000' or sqlstate '23000' or sqlstate 'P0000' or sqlstate 'DK000' then
      -- what the row itself is refused for, each a whole class: its values, its keys, a rule of the table. Anything else ends the call.
    end;
  end if;
  update public.moved_rows_waiting set done_at = now(), done_how = v_how, record = coalesce(v_placed, record) where id = p_row.id;
  -- the rows behind this one come with it, in their order, or stay as they are
  if v_how = 'placed' then
    for v_child in select c.* from public.moved_rows_waiting c join public.business_move_people_columns() l on l.table_name = c.table_name and l.how = 'waits'
                    where c.move_id = p_row.move_id and c.workspace_id = p_row.workspace_id and c.done_at is null and l.behind = p_row.table_name
                      and c.record ->> l.behind_column = v_placed ->> 'id'
                    order by length(c.record ->> 'id'), c.record ->> 'id' loop
      perform public.business_move_row_place(v_child, p_who);
    end loop;
  end if;
  return v_how;
end
$fn$;

-- Gives [p_who] back the empty columns that named the old sign-in. What somebody filled meanwhile, and what a rule refuses, stays.
create function public.business_move_places_fill(p_move uuid, p_old uuid, p_who uuid)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v record; v_one record; v_sql text;
begin
  for v in select l.table_name, l.column_name, l.key_name, l.belongs, x.workspace_id
             from public.business_move_people_columns() l
             join (select distinct p.workspace_id, p.table_name, p.column_name from public.moved_people_places p
                    where p.move_id = p_move and p.old_user_id = p_old) x on x.table_name = l.table_name and x.column_name = l.column_name
            where l.how = 'fills' order by 1, 2, 5 loop
    v_sql := format('update public.%1$I t set %2$I = $2 where t.%2$I is null and (%3$s) and t.%4$I::text = any ($3)',
                    v.table_name, v.column_name, v.belongs, v.key_name);
    begin
      execute v_sql using v.workspace_id, p_who, array(select p.record ->> v.key_name from public.moved_people_places p
        where p.move_id = p_move and p.workspace_id = v.workspace_id and p.old_user_id = p_old and p.table_name = v.table_name and p.column_name = v.column_name);
    exception when sqlstate '22000' or sqlstate '23000' or sqlstate 'P0000' or sqlstate 'DK000' then
      -- one row was refused and took the others along: each by itself
      for v_one in select p.record ->> v.key_name as id from public.moved_people_places p
                    where p.move_id = p_move and p.workspace_id = v.workspace_id and p.old_user_id = p_old
                      and p.table_name = v.table_name and p.column_name = v.column_name loop
        begin
          execute v_sql using v.workspace_id, p_who, array[v_one.id];
        exception when sqlstate '22000' or sqlstate '23000' or sqlstate 'P0000' or sqlstate 'DK000' then
        end;
      end loop;
    end;
  end loop;
end
$fn$;

-- Fills what is empty in the caller's profile from what the business knew of these members. An address goes in as a whole, into an
-- empty one: half of an old address in a new one would be neither.
create function public.business_move_profile_fill(p_who uuid, p_members uuid[])
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v jsonb; v_name text; v_country text;
begin
  select coalesce(mi.identity, '{}'), m.managed_name into v, v_name
    from public.members m join public.workspaces w on w.id = m.workspace_id left join public.managed_identities mi on mi.member_id = m.id
   where m.id = any (p_members) and m.user_id is null
   order by (mi.member_id is not null) desc, (w.environment = 'prod') desc, m.id limit 1;
  if not found then return; end if;
  v_country := upper(btrim(coalesce(v ->> 'country_code', '')));
  if not public.country_known(v_country, 'postal') then v_country := ''; end if;
  update public.profiles p set
    display_name = coalesce(nullif(p.display_name, ''), v_name, ''), courtesy = coalesce(nullif(p.courtesy, ''), v ->> 'courtesy', p.courtesy),
    first_name   = coalesce(nullif(p.first_name, ''), v ->> 'first_name', ''), last_name = coalesce(nullif(p.last_name, ''), v ->> 'last_name', ''),
    company      = coalesce(nullif(p.company, ''), v ->> 'company', '')
   where p.id = p_who;
  update public.profiles p set
    street = coalesce(v ->> 'street', ''), postal_code = coalesce(v ->> 'postal_code', ''), city = coalesce(v ->> 'city', ''),
    country_code = coalesce(nullif(p.country_code, ''), v_country), subdivision = coalesce(nullif(p.subdivision, ''), public.subdivision_code(v ->> 'subdivision'))
   where p.id = p_who and concat(p.street, p.postal_code, p.city, p.address) = '' and coalesce(p.country_code, '') in ('', v_country);
end
$fn$;

-- What the person is told who is confirmed: the same each time.
create function public.business_move_confirmed(p_print text)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object('confirmed', true, 'workspace_id', w.id, 'name', w.name, 'confirmed_at', p.confirmed_at,
                            'status', (select m.status from public.members m where m.workspace_id = w.id and m.user_id = p.new_user_id))
    from public.moved_people p join public.workspaces w on w.id = p.workspace_id
   where p.code_print = p_print order by (w.environment = 'prod') desc, w.id limit 1
$fn$;

-- The confirmation itself, for the signed-in person. Each refusal is raised, so that nothing of it stays.
create function public.business_move_confirm(p_code text)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_who uuid := auth.uid();
  v_code text := lower(regexp_replace(coalesce(p_code, ''), '[\s-]', '', 'g'));
  v_print text := public.business_move_print(v_code);
  v_line public.moved_people; v_rooms uuid[]; v_members uuid[]; v_here boolean; v_reason text;
  v_taken timestamptz; v_row public.moved_rows_waiting;
  -- the day as the business writes it
  c_day constant text := 'YYYY-MM-DD';
  v_zone text;
begin
  -- held until the end: of two who give the same code at once, the second one reads here what the first one did. The members come first,
  -- as for whoever takes the record another way and ends the code behind it.
  perform 1 from public.members m where m.id in (select p.member_id from public.moved_people p where p.code_print = v_print) order by m.id for update;
  perform 1 from public.moved_people p where p.code_print = v_print order by p.workspace_id for update;
  select p.* into v_line from public.moved_people p where p.code_print = v_print or p.void_print = v_print order by p.void_print nulls last, p.workspace_id limit 1;
  if v_line.move_id is null then
    perform public.refuse('DKR28', jsonb_build_object('reason', 'unknown'), 'nobody waits here with this code');
  end if;
  v_rooms := array(select w.id from public.workspaces w
                    where w.id = v_line.workspace_id or w.pair_id = (select x.pair_id from public.workspaces x where x.id = v_line.workspace_id));
  select r.reason into v_reason from public.businesses_at_rest r where r.workspace_id = any (v_rooms) limit 1;
  if v_reason is not null then
    perform public.refuse('DKR31', jsonb_build_object('reason', v_reason), 'the business rests here: it has not started yet, or it moves on');
  end if;
  select w.timezone into v_zone from public.workspaces w where w.id = v_line.workspace_id;
  v_here := exists (select 1 from public.members m where m.workspace_id = any (v_rooms) and m.user_id = v_who);
  if v_line.void_print is not null then
    if v_here then perform public.refuse('DKR30', jsonb_build_object('reason', 'member_already'), 'this account is a member of the business already'); end if;
    perform public.refuse('DKR29', jsonb_build_object('reason', 'taken', 'day', to_char(v_line.voided_at at time zone v_zone, c_day)), 'somebody took this place already');
  end if;
  if v_line.confirmed_at is not null then
    if v_line.new_user_id = v_who then
      -- the owner came with the business, without a code: theirs is the proof now
      update public.moved_people set used_code = v_code where code_print = v_print and used_code is null;
      return public.business_move_confirmed(v_print);
    end if;
    perform public.refuse('DKR29', jsonb_build_object('reason', 'used', 'day', to_char(v_line.confirmed_at at time zone v_zone, c_day)), 'this code was used already');
  end if;

  -- the member records of this person; one that was joined with another since is that other one
  with recursive found(id, joined_into, step) as (
    select m.id, m.joined_into, 0 from public.moved_people p join public.members m on m.id = p.member_id and m.workspace_id = p.workspace_id where p.code_print = v_print
    union all
    select m.id, m.joined_into, f.step + 1 from found f join public.members m on m.id = f.joined_into and m.workspace_id = any (v_rooms) where f.step < 20)
  select array_agg(distinct f.id) into v_members from found f where f.joined_into is null;
  perform 1 from public.members m where m.id = any (v_members) order by m.id for update;
  if not exists (select 1 from public.members m where m.id = any (v_members) and m.status <> 'exited') then
    perform public.refuse('DKR35', jsonb_build_object('reason', 'gone'), 'the business ended this membership meanwhile');
  end if;
  select coalesce(m.claimed_at, m.modified_datetime) into v_taken from public.members m
   where m.id = any (v_members) and m.user_id is not null and m.user_id <> v_who order by 1 limit 1;
  if found then
    perform public.refuse('DKR29', jsonb_build_object('reason', 'taken', 'day', to_char(v_taken at time zone v_zone, c_day)), 'somebody took this place already');
  end if;
  if v_here then perform public.refuse('DKR30', jsonb_build_object('reason', 'member_already'), 'this account is a member of the business already'); end if;

  perform public.business_move_profile_fill(v_who, v_members);
  delete from public.managed_identities where member_id = any (v_members);
  -- before the member record, which ends every code that is not marked as used
  update public.moved_people set new_user_id = v_who, confirmed_at = now(), used_code = v_code where code_print = v_print;
  begin
    -- both rooms in one statement: after the first alone, the rule of the pair would make a second member in the other room
    update public.members set user_id = v_who, claimed_at = now(), managed_identity = '{}', managed_name = '', managed_access = '{}'
     where id = any (v_members) and user_id is null;
  exception when sqlstate '22000' or sqlstate '23000' or sqlstate 'P0000' or sqlstate 'DK000' then
    perform public.refuse('DKR35', jsonb_build_object('reason', 'rules', 'rule', sqlstate), 'a rule of the business does not let this member in: ' || sqlerrm);
  end;
  for v_row in select w.* from public.moved_rows_waiting w
                where w.move_id = v_line.move_id and w.old_user_id = v_line.old_user_id and w.done_at is null order by w.id loop
    perform public.business_move_row_place(v_row, v_who);
  end loop;
  perform public.business_move_places_fill(v_line.move_id, v_line.old_user_id, v_who);
  return public.business_move_confirmed(v_print);
end
$fn$;

-- The signed-in person says with their code who they were on the old server. A refusal is an answer: refused, reason, said, and the day.
create function public.business_move_confirm_v1(p_code text)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_who uuid := auth.uid();
  v_tries integer; v_state text; v_said text; v_detail text;
begin
  -- nobody is a member here yet, so command_actor has nobody to look up
  if v_who is null or public.mcp_is_delegated() then perform public.refuse('DKN01', null, 'sign in first'); end if;
  -- one call of an account at a time, or many at once would be counted as one
  perform pg_advisory_xact_lock(hashtextextended('business_move_tries:' || v_who, 0));
  begin
    select t.tries into v_tries from public.business_move_tries t where t.user_id = v_who and t.since > now() - make_interval(hours => 1);
    if v_tries >= 10 then
      perform public.refuse('DKR32', jsonb_build_object('reason', 'tries'), 'too many wrong codes: wait an hour');
    end if;
    return public.business_move_confirm(p_code);
  exception when sqlstate 'DKR28' or sqlstate 'DKR29' or sqlstate 'DKR30' or sqlstate 'DKR31' or sqlstate 'DKR32' or sqlstate 'DKR35' then
    get stacked diagnostics v_state = returned_sqlstate, v_said = message_text, v_detail = pg_exception_detail;
  end;
  if v_state = 'DKR28' then
    insert into public.business_move_tries as t (user_id, tries, since) values (v_who, 1, now())
    on conflict (user_id) do update set tries = case when t.since > now() - make_interval(hours => 1) then t.tries + 1 else 1 end,
                                        since = case when t.since > now() - make_interval(hours => 1) then t.since else now() end;
  end if;
  return v_detail::jsonb || jsonb_build_object('refused', v_state, 'said', v_said);
end
$fn$;
comment on function public.business_move_confirm_v1(text) is 'For whoever was a member on the old server: takes the own member record here, with the code of the old server. A refusal is an answer, not an error.';

-- ── 4. who may read and call ─────────────────────────────────────────────────────────────────────────────────────────────────
revoke select (code_print, used_code, void_print, voided_at) on public.moved_people from public, anon, authenticated, service_role;
revoke select (done_at, done_how) on public.moved_rows_waiting from public, anon, authenticated, service_role;
revoke execute on function public.business_move_codes_make(uuid, uuid[]) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_code_v1(uuid) from public, anon;
grant execute on function public.business_move_code_v1(uuid) to authenticated;
revoke execute on function public.business_move_people_columns() from public, anon, authenticated, service_role;
revoke execute on function public.business_move_codes_void(uuid[]) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_member_taken() from public, anon, authenticated, service_role;
revoke execute on function public.business_move_codes_problem(uuid[]) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_person(p_rooms uuid[], p_old uuid, out account uuid, out last_move uuid, out last_old uuid) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_row_place(public.moved_rows_waiting, uuid) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_places_fill(uuid, uuid, uuid) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_profile_fill(uuid, uuid[]) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_confirmed(text) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_confirm(text) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_confirm_v1(text) from public, anon;
grant execute on function public.business_move_confirm_v1(text) to authenticated;

select public.set_deskilo_schema_version(1508);
