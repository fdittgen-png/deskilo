-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (three new tables, columns the app never reads and new functions; an app of the last release sees the list of 1510 with more in it)
--
-- The owner's own way after a move. Whoever cannot reach the old server any more gets a code from the owner, for one member record and
-- seven days. It gives the record and not what is personal: that waits for the code of the old server, which stays good for exactly this
-- record. And when a wrong person came, the owner ends that membership within thirty days: the record is free again, with the values
-- from before, and every code of it opens nothing any more.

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


-- ── 1. what is kept ─────────────────────────────────────────────────────────────────────────────────────────────────
create table public.business_move_owner_codes (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  member_id uuid not null,
  code_print text not null unique check (code_print ~ '^[0-9a-f]{64}$'),
  good_until timestamptz not null,
  used_at timestamptz, used_by uuid references auth.users(id) on delete set null,
  ended_at timestamptz, ended_how text check (ended_how in ('replaced', 'taken', 'undone')),
  constraint business_move_owner_codes_member_same_workspace foreign key (workspace_id, member_id) references public.members(workspace_id, id) on delete cascade,
  constraint business_move_owner_codes_ended check ((ended_at is null) = (ended_how is null))
);
create index business_move_owner_codes_workspace on public.business_move_owner_codes (workspace_id);
create index business_move_owner_codes_member on public.business_move_owner_codes (member_id);
create index business_move_owner_codes_user on public.business_move_owner_codes (used_by);
comment on table public.business_move_owner_codes is 'New server: the codes an owner gave to let somebody in without the code of the old server. Only the SHA-256 is kept, and what became of each.';
select public.ensure_system_columns('business_move_owner_codes');

create table public.business_move_before (
  member_id uuid primary key,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  came_at timestamptz not null default now(),
  member jsonb not null, identity jsonb, profile jsonb not null default '{}',
  constraint business_move_before_member_same_workspace foreign key (workspace_id, member_id) references public.members(workspace_id, id) on delete cascade
);
create index business_move_before_workspace on public.business_move_before (workspace_id);
create index business_move_before_user on public.business_move_before (user_id);
comment on table public.business_move_before is 'New server: what a member record held before somebody came for it with a code of a move, for thirty days, so that the owner can undo it.';
comment on column public.business_move_before.profile is 'The fields the coming filled in the profile of the person: for each the value before and the one filled in.';
select public.ensure_system_columns('business_move_before');

create table public.business_move_undone (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  member_id uuid not null,
  user_id uuid references auth.users(id) on delete set null,
  ended_by uuid references auth.users(id) on delete set null,
  ended_at timestamptz not null default now(),
  reason text not null check (char_length(reason) <= 500),
  constraint business_move_undone_member_same_workspace foreign key (workspace_id, member_id) references public.members(workspace_id, id) on delete cascade
);
create index business_move_undone_workspace on public.business_move_undone (workspace_id);
create index business_move_undone_member on public.business_move_undone (member_id);
create index business_move_undone_user on public.business_move_undone (user_id);
create index business_move_undone_by on public.business_move_undone (ended_by);
comment on table public.business_move_undone is 'New server: the memberships an owner ended because a wrong person had come, with the reason in words. The owner reads it, and the person that it happened.';
select public.ensure_system_columns('business_move_undone');

insert into public.member_column_decisions (table_name, column_name, decision, new_row_when, reason) values
('business_move_owner_codes', 'member_id', 'stays', null, 'says for which record the owner made the code; who takes it up follows a joining from there'),
('business_move_before', 'member_id', 'stays', null, 'says how this one record was before somebody came for it, so that the undo gives it back to the same record'),
('business_move_undone', 'member_id', 'stays', null, 'the history of what the owner ended, with the record it was ended for');

-- audience: no signed-in person
select public.ensure_table_guards('public.business_move_owner_codes', array['workspaceSettings']);
revoke all on public.business_move_owner_codes from public, anon, authenticated, service_role;
-- audience: no signed-in person
select public.ensure_table_guards('public.business_move_before', array['workspaceSettings']);
revoke all on public.business_move_before from public, anon, authenticated, service_role;
-- audience: no signed-in person
select public.ensure_table_guards('public.business_move_undone', array['workspaceSettings']);
revoke all on public.business_move_undone from public, anon, authenticated, service_role;

alter table public.moved_people add column other_at timestamptz, add column undone_at timestamptz;
revoke select (other_at, undone_at) on public.moved_people from public, anon, authenticated, service_role;
comment on column public.moved_people.other_at is 'When somebody else gave the code of this person while an account the owner had let in held the record: a sign that a wrong person came.';
comment on column public.moved_people.undone_at is 'When the owner ended the membership that somebody took: from then on the code opens nothing.';

-- The member records that are one person of the business with p_member, in the live room and the test room: they hang together by the
-- sign-ins of the old server, and a record that was joined with another is that other one. Nothing for who did not come with a move.
create function public.business_move_records(p_member uuid)
returns uuid[] language sql stable security definer set search_path = public as $fn$
  with recursive rooms as (
    select w.id from public.members m join public.workspaces x on x.id = m.workspace_id
      join public.workspaces w on w.id = x.id or w.pair_id = x.pair_id where m.id = p_member),
  led(move_id, old_user_id, id, joined_into, step) as (
    select p.move_id, p.old_user_id, m.id, m.joined_into, 0
      from public.moved_people p join public.members m on m.id = p.member_id and m.workspace_id = p.workspace_id where p.workspace_id in (select id from rooms)
    union all
    select l.move_id, l.old_user_id, m.id, m.joined_into, l.step + 1
      from led l join public.members m on m.id = l.joined_into and m.workspace_id in (select id from rooms) where l.step < 20),
  ids as (select distinct l.move_id, l.old_user_id, l.id from led l where l.joined_into is null),
  together(id) as (
    select i.id from ids i where i.id = p_member
    union
    select b.id from together t join ids a on a.id = t.id join ids b on b.move_id = a.move_id and b.old_user_id = a.old_user_id)
  select coalesce(array_agg(t.id order by t.id), '{}') from together t
$fn$;

-- Whether p_who holds these records because the owner let them in, with no code of the old server given yet.
create function public.business_move_let_in(p_members uuid[], p_who uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.business_move_owner_codes c where c.member_id = any (p_members) and c.used_by = p_who and c.used_at is not null and c.ended_at is null)
     and not exists (select 1 from public.members m where m.id = any (p_members) and m.user_id is distinct from p_who)
$fn$;

-- The lines of the old sign-ins that lead to these records.
create function public.business_move_lines(p_members uuid[])
returns setof public.moved_people language sql stable security definer set search_path = public as $fn$
  with recursive led(id) as (
    select unnest(p_members)
    union
    select m.id from public.members m join led on m.joined_into = led.id)
  select p.* from public.moved_people p join led on led.id = p.member_id
$fn$;

-- ── 2. a new code from the owner ────────────────────────────────────────────────────────────────────────────────────
-- What an owner's step asks first: the live room, and that the business does not rest.
create function public.business_move_owner_step(p_workspace_id uuid)
returns uuid[] language plpgsql stable security definer set search_path = public as $fn$
declare
  v_main uuid; v_rooms uuid[]; v_reason text;
begin
  if auth.uid() is null then perform public.refuse('DKN01', null, 'sign in first'); end if;
  -- an assistant acts for the owner and is not the owner
  if public.mcp_is_delegated() then
    perform public.refuse('DKR27', jsonb_build_object('reason', 'not_owner'), 'only the owner lets people in and ends a membership');
  end if;
  v_main := public.business_move_owner_require(p_workspace_id);
  v_rooms := array(select w.id from public.workspaces w where w.id = v_main or w.pair_id = (select x.pair_id from public.workspaces x where x.id = v_main));
  select r.reason into v_reason from public.businesses_at_rest r where r.workspace_id = any (v_rooms) limit 1;
  if v_reason is not null then
    perform public.refuse('DKR31', jsonb_build_object('reason', v_reason), 'the business rests');
  end if;
  return v_rooms;
end
$fn$;

create function public.business_move_owner_code_v1(p_workspace_id uuid, p_member_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_rooms uuid[] := public.business_move_owner_step(p_workspace_id);
  v_members uuid[];
  v_code text := encode(extensions.gen_random_bytes(16), 'hex');
  v_until timestamptz := now() + make_interval(days => 7);
  v_room uuid;
begin
  select m.workspace_id into v_room from public.members m where m.id = p_member_id and m.workspace_id = any (v_rooms);
  if found then v_members := public.business_move_records(p_member_id); end if;
  if coalesce(cardinality(v_members), 0) = 0 then
    perform public.refuse('DKR36', jsonb_build_object('reason', 'unknown'), 'this person did not come with the business');
  end if;
  perform 1 from public.members m where m.id = any (v_members) order by m.id for update;
  if exists (select 1 from public.members m where m.id = any (v_members) and m.user_id is not null) then
    perform public.refuse('DKR36', jsonb_build_object('reason', 'taken'), 'somebody holds this member record');
  end if;
  if not exists (select 1 from public.members m where m.id = any (v_members) and m.status <> 'exited') then
    perform public.refuse('DKR35', jsonb_build_object('reason', 'gone'), 'the business ended this membership meanwhile');
  end if;
  update public.business_move_owner_codes set ended_at = now(), ended_how = 'replaced' where member_id = any (v_members) and used_at is null and ended_at is null;
  insert into public.business_move_owner_codes (workspace_id, member_id, code_print, good_until) values (v_room, p_member_id, public.business_move_print(v_code), v_until);
  return jsonb_build_object('code', v_code, 'good_until', v_until);
end
$fn$;
comment on function public.business_move_owner_code_v1(uuid, uuid) is
  'For the owner on the new server, with the second factor: a code that lets somebody take this member record within seven days. Shown once; a newer one ends the older one.';

-- Keeps what these records hold now, fills the empty fields of the profile of p_who, and keeps which those were.
create function public.business_move_keep_before(p_who uuid, p_members uuid[])
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v_old jsonb := (select to_jsonb(p) from public.profiles p where p.id = p_who);
begin
  insert into public.business_move_before (member_id, workspace_id, user_id, member, identity)
  select m.id, m.workspace_id, p_who,
         jsonb_build_object('managed_identity', m.managed_identity, 'managed_name', m.managed_name, 'managed_access', m.managed_access, 'person_id', m.person_id), mi.identity
    from public.members m left join public.managed_identities mi on mi.member_id = m.id where m.id = any (p_members) and m.user_id is null
  on conflict (member_id) do update set user_id = excluded.user_id, came_at = now(), member = excluded.member, identity = excluded.identity, profile = '{}';
  perform public.business_move_profile_fill(p_who, p_members);
  -- in one line of the person, or the undo would find the fields twice
  update public.business_move_before b set profile = coalesce(
    (select jsonb_object_agg(f, jsonb_build_array(v_old -> f, to_jsonb(p) -> f))
       from public.profiles p, unnest(array['display_name', 'courtesy', 'first_name', 'last_name', 'company', 'street', 'postal_code', 'city', 'address', 'country_code', 'subdivision']) f
      where p.id = p_who and v_old -> f is distinct from to_jsonb(p) -> f), '{}')
   where b.user_id = p_who and b.member_id = (select min(m::text)::uuid from unnest(p_members) m) and b.came_at = now();
end
$fn$;

-- What somebody is told who came with the code of the owner: the same as with the own code.
create function public.business_move_came(p_members uuid[])
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object('confirmed', true, 'workspace_id', w.id, 'name', w.name, 'confirmed_at', m.claimed_at, 'status', m.status)
    from public.members m join public.workspaces w on w.id = m.workspace_id
   where m.id = any (p_members) order by (m.status <> 'exited') desc, (w.environment = 'prod') desc, w.id limit 1
$fn$;

-- The signed-in person comes with the code of the owner. Each refusal is raised, so that nothing of it stays.
create function public.business_move_confirm_let_in(p_print text)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_who uuid := auth.uid();
  v public.business_move_owner_codes; v_members uuid[]; v_rooms uuid[]; v_reason text; v_zone text;
  -- the day as the business writes it
  c_day constant text := 'YYYY-MM-DD';
begin
  select c.* into v from public.business_move_owner_codes c where c.code_print = p_print;
  v_members := public.business_move_records(v.member_id);
  -- the members first, as for whoever takes the record another way and ends the code behind it
  perform 1 from public.members m where m.id = any (v_members) order by m.id for update;
  select c.* into v from public.business_move_owner_codes c where c.code_print = p_print for update;
  select w.timezone into v_zone from public.workspaces w where w.id = v.workspace_id;
  v_rooms := array(select w.id from public.workspaces w where w.id = v.workspace_id or w.pair_id = (select x.pair_id from public.workspaces x where x.id = v.workspace_id));
  select r.reason into v_reason from public.businesses_at_rest r where r.workspace_id = any (v_rooms) limit 1;
  if v_reason is not null then
    perform public.refuse('DKR31', jsonb_build_object('reason', v_reason), 'the business rests here');
  end if;
  if v.ended_how = 'undone' then
    perform public.refuse('DKR35', jsonb_build_object('reason', 'ended'), 'the business ended this membership');
  elsif v.ended_how = 'replaced' then
    perform public.refuse('DKR36', jsonb_build_object('reason', 'replaced'), 'the owner made a newer code');
  elsif v.ended_how = 'taken' then
    perform public.refuse('DKR29', jsonb_build_object('reason', 'taken', 'day', to_char(v.ended_at at time zone v_zone, c_day)), 'somebody took this place already');
  elsif v.used_at is not null then
    if v.used_by = v_who and exists (select 1 from public.members m where m.id = any (v_members) and m.user_id = v_who) then return public.business_move_came(v_members); end if;
    perform public.refuse('DKR29', jsonb_build_object('reason', 'used', 'day', to_char(v.used_at at time zone v_zone, c_day)), 'this code was used already');
  elsif v.good_until <= now() then
    perform public.refuse('DKR36', jsonb_build_object('reason', 'expired', 'day', to_char(v.good_until at time zone v_zone, c_day)), 'this code was good for seven days');
  end if;
  if exists (select 1 from public.members m where m.workspace_id = any (v_rooms) and m.user_id = v_who) then
    perform public.refuse('DKR30', jsonb_build_object('reason', 'member_already'), 'this account is a member of the business already');
  end if;
  if not exists (select 1 from public.members m where m.id = any (v_members) and m.status <> 'exited') then
    perform public.refuse('DKR35', jsonb_build_object('reason', 'gone'), 'the business ended this membership meanwhile');
  end if;
  perform public.business_move_keep_before(v_who, v_members);
  delete from public.managed_identities where member_id = any (v_members);
  -- before the member record, which else ends the codes of the old server
  update public.business_move_owner_codes set used_at = now(), used_by = v_who where id = v.id;
  begin
    update public.members set user_id = v_who, claimed_at = now(), managed_identity = '{}', managed_name = '', managed_access = '{}'
     where id = any (v_members) and user_id is null;
  exception when sqlstate '22000' or sqlstate '23000' or sqlstate 'P0000' or sqlstate 'DK000' then
    perform public.refuse('DKR35', jsonb_build_object('reason', 'rules', 'rule', sqlstate), 'a rule of the business does not let this member in: ' || sqlerrm);
  end;
  return public.business_move_came(v_members);
end
$fn$;

-- Notes that somebody else has the code of a person whom the owner let in. Asked after a refusal, which itself leaves nothing.
create function public.business_move_note_other(p_code text)
returns void language sql security definer set search_path = public as $fn$
  update public.moved_people p set other_at = now()
   where p.code_print = public.business_move_print(lower(regexp_replace(coalesce(p_code, ''), '[\s-]', '', 'g'))) and p.confirmed_at is null
     and exists (select 1 from public.business_move_owner_codes c where c.member_id = any (public.business_move_records(p.member_id)) and c.used_at is not null and c.ended_at is null)
$fn$;

select pg_temp.patch('public.business_move_confirm(text)', array[
  [$a$  if v_line.move_id is null then
$a$, $a$  if v_line.move_id is null then
    if exists (select 1 from public.business_move_owner_codes c where c.code_print = v_print) then return public.business_move_confirm_let_in(v_print); end if;
$a$],
  [$a$    perform public.refuse('DKR29', jsonb_build_object('reason', 'taken', 'day', to_char(v_line.voided_at$a$,
   $a$    if v_line.undone_at is not null then perform public.refuse('DKR35', jsonb_build_object('reason', 'ended'), 'the business ended this membership'); end if;
    perform public.refuse('DKR29', jsonb_build_object('reason', 'taken', 'day', to_char(v_line.voided_at$a$],
  [$a$somebody took this place already');
  end if;
  if v_here then$a$, $a$somebody took this place already');
  end if;
  -- the owner let this account in before: now it brings the code of the old server, and with it what is personal
  if v_here and not public.business_move_let_in(v_members, v_who) then$a$],
  [$a$perform public.business_move_profile_fill(v_who, v_members);$a$, $a$perform public.business_move_keep_before(v_who, v_members);$a$]]);
select pg_temp.patch('public.business_move_confirm_v1(text)', array[
  [$a$ or sqlstate 'DKR35' then$a$, $a$ or sqlstate 'DKR35' or sqlstate 'DKR36' then$a$],
  [$a$  if v_state = 'DKR28' then$a$, $a$  if v_state = 'DKR29' then perform public.business_move_note_other(p_code); end if;
  if v_state = 'DKR28' then$a$]]);

create or replace function public.business_move_member_taken()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if new.user_id is not null or exists (select 1 from public.members m where m.id = new.joined_into and m.user_id is not null) then
    -- whom the owner let in may still bring the code of the old server; both rooms are written in one statement, and this runs after it
    if new.user_id is null or not public.business_move_let_in(array[new.id] || public.business_move_records(new.id), new.user_id) then
      perform public.business_move_codes_void(array[new.id]);
    end if;
  end if;
  if new.user_id is not null or new.joined_into is not null then
    update public.business_move_owner_codes set ended_at = now(), ended_how = 'taken'
     where member_id = any (array[new.id] || public.business_move_records(new.id)) and used_at is null and ended_at is null;
  end if;
  return null;
end
$fn$;

-- ── 3. the undo ─────────────────────────────────────────────────────────────────────────────────────────────────────
-- Takes what is personal back from p_who, so that it waits again: the rows of one old sign-in, and the columns that named it. A table
-- that keeps its history refuses it, and the row stays.
create function public.business_move_personal_back(p_move uuid, p_old uuid, p_who uuid)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v record; v_columns text; v_where text; v_record jsonb; v_other record;
begin
  -- the rows behind another one first
  for v in select w.id, w.workspace_id, w.table_name, w.record, w.done_how, l.column_name, l.columns
             from public.moved_rows_waiting w join public.business_move_people_columns() l on l.table_name = w.table_name and l.how = 'waits'
            where w.move_id = p_move and w.old_user_id = p_old and w.done_at is not null order by (l.behind is not null) desc, w.id loop
    v_record := null;
    if v.done_how = 'placed' then
      select string_agg(format('%L, t.%I::text', c, c), ', ') into v_columns from unnest(v.columns) c where c <> 'workspace_id' and c is distinct from v.column_name;
      select string_agg(format('t.%I::text = $1 ->> %L', k, k), ' and ') into v_where from jsonb_object_keys(v.record) k;
      begin
        execute format('delete from public.%I t where %s returning jsonb_build_object(%s)', v.table_name, v_where, coalesce(v_columns, '')) into v_record using v.record;
      exception when sqlstate '22000' or sqlstate '23000' or sqlstate 'P0000' or sqlstate 'DK000' then
        v_record := null;
      end;
      continue when v_record is null;
      -- whoever else it names goes back to the sign-in of the old server, as the copy wrote it
      for v_other in select l.column_name, p.old_user_id from public.business_move_people_columns() l join public.moved_people p
                         on p.move_id = p_move and p.workspace_id = v.workspace_id and p.new_user_id::text = v_record ->> l.column_name
                      where l.table_name = v.table_name and l.how = 'fills' loop
        v_record := v_record || jsonb_build_object(v_other.column_name, v_other.old_user_id);
      end loop;
    end if;
    update public.moved_rows_waiting set done_at = null, done_how = null, record = coalesce(v_record, record) where id = v.id;
  end loop;
  for v in select l.table_name, l.column_name, l.key_name, l.belongs, p.workspace_id, p.record ->> l.key_name as id
             from public.moved_people_places p join public.business_move_people_columns() l
               on l.table_name = p.table_name and l.column_name = p.column_name and l.how = 'fills'
            where p.move_id = p_move and p.old_user_id = p_old loop
    begin
      execute format('update public.%1$I t set %2$I = null where t.%2$I = $2 and (%3$s) and t.%4$I::text = $3', v.table_name, v.column_name, v.belongs, v.key_name)
        using v.workspace_id, p_who, v.id;
    exception when sqlstate '22000' or sqlstate '23000' or sqlstate 'P0000' or sqlstate 'DK000' then
      -- the table takes no change of this row: it keeps the name, as history does
    end;
  end loop;
end
$fn$;

-- Ends what somebody set up in the business, beside the membership: with it go their assistants (members_mcp_invalidate), what the app
-- reads for them, and the calendar address and widgets, which read by the membership. Each record has its line in business_move_before.
create function public.business_move_setup_end(p_rooms uuid[], p_members uuid[], p_who uuid)
returns void language plpgsql security definer set search_path = public as $fn$
begin
  delete from public.invitations where workspace_id = any (p_rooms) and created_by = p_who and redeemed_at is null;
  update public.remote_link_invitations set revoked_at = now(), ticket_secret_id = null
   where workspace_id = any (p_rooms) and created_by = p_who and used_at is null and revoked_at is null;
  update public.billing_access_grants set revoked_at = now(), revoked_by_user_id = auth.uid(), revoke_reason = 'the membership was ended'
   where workspace_id = any (p_rooms) and p_who in (inviter_user_id, principal_user_id) and revoked_at is null;
  delete from public.push_endpoints where member_id = any (p_members);
  -- Every badge of the record that is still good ends, whatever its kind and whenever it was made. Whoever held the record could read its
  -- badges, so none of them proves the right person any more; and the kiosk asks only whether the member is active. The owner makes new ones.
  update public.member_badges set revoked_at = now() where member_id = any (p_members) and revoked_at is null;
  update public.kiosk_devices set revoked_at = now() where enrolled_by = any (p_members) and revoked_at is null;
  update public.till_terminals set status = 'revoked', revoked_at = now() where approved_by = any (p_members) and status <> 'revoked';
  update public.till_terminal_leases set revoked_at = now(), revoked_reason = 'by_owner', token_ciphertext = null, token_nonce = null
   where workspace_id = any (p_rooms) and (user_id = p_who or member_id = any (p_members)) and revoked_at is null;
  update public.profiles set default_workspace_id = null where id = p_who and default_workspace_id = any (p_rooms);
end
$fn$;

-- The record is a person of its own again in the directory: as the one place that may say so, the undo gives back the number from before.
select pg_temp.patch('public.member_directory_person()', array[
  [$a$    if new.person_id is distinct from old.person_id then$a$,
   $a$    if new.person_id is distinct from old.person_id
       and not (old.user_id is not null and new.user_id is null
                and exists (select 1 from public.business_move_before b where b.member_id = new.id and b.user_id = old.user_id
                                                                         and b.member ->> 'person_id' = new.person_id::text)) then$a$]]);

create function public.business_move_undo_v1(p_workspace_id uuid, p_member_id uuid, p_reason text)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_rooms uuid[] := public.business_move_owner_step(p_workspace_id);
  v_reason text := btrim(coalesce(p_reason, ''));
  v_members uuid[] := '{}'; v_others uuid[]; v_all uuid[]; v_who uuid; v_came timestamptz; v_line record; v_kept jsonb;
begin
  if char_length(v_reason) not between 3 and 500 then
    perform public.refuse('DKR36', jsonb_build_object('reason', 'reason_missing'), 'say in a few words why this membership ends');
  end if;
  if exists (select 1 from public.members m where m.id = p_member_id and m.workspace_id = any (v_rooms)) then
    v_members := public.business_move_records(p_member_id);
  end if;
  -- the records of the person, and what else the account has in the two rooms
  perform 1 from public.members m
   where m.id = any (v_members) or m.workspace_id = any (v_rooms) and m.user_id in (select b.user_id from public.business_move_before b where b.member_id = any (v_members))
   order by m.id for update;
  if exists (select 1 from public.members m where m.id = any (v_members) and (m.user_id = auth.uid() or m.is_owner)) then
    perform public.refuse('DKR36', jsonb_build_object('reason', 'self'), 'the membership of an owner is not ended here');
  end if;
  select b.user_id, b.came_at into v_who, v_came
    from public.business_move_before b join public.members m on m.id = b.member_id and m.user_id = b.user_id where b.member_id = any (v_members) order by b.came_at desc limit 1;
  if v_who is null then
    perform public.refuse('DKR36', jsonb_build_object('reason', 'not_here'), 'nobody came for this record with a code in the last thirty days');
  end if;
  if v_came <= now() - make_interval(days => 30) then
    perform public.refuse('DKR36', jsonb_build_object('reason', 'too_late'), 'that is possible for thirty days');
  end if;
  -- What this coming brought besides: the rule of the pair (members_mirror_to_twin) writes a membership in the other room when a record
  -- in one room changes. It is told by its day, not by the account: one the account had before it came is not touched. Asked after the
  -- rows above are held, so that one written meanwhile is found.
  select coalesce(array_agg(x.id), '{}') into v_others
    from (select m.id from public.members m where m.workspace_id = any (v_rooms) and m.user_id = v_who and m.id <> all (v_members) and not m.is_owner
             and greatest(m.claimed_at, m.created_datetime) >= v_came order by m.id for update) x;
  v_all := v_members || v_others;
  -- they end the same way, each as a record of its own in the directory; nothing was known of them before
  with persons as (
    insert into public.directory_people (id) select gen_random_uuid() from unnest(v_others) returning id),
  numbered as (select p.id, row_number() over () as n from persons p)
  insert into public.business_move_before (member_id, workspace_id, user_id, came_at, member)
  select m.id, m.workspace_id, v_who, v_came, jsonb_build_object('managed_identity', '{}'::jsonb, 'managed_name', '', 'managed_access', '{}'::jsonb, 'person_id', n.id,
                                                                 'exits', m.created_datetime >= v_came)
    from unnest(v_others) with ordinality o(id, n) join numbered n on n.n = o.n join public.members m on m.id = o.id
  on conflict (member_id) do update set user_id = excluded.user_id, came_at = excluded.came_at, member = excluded.member, identity = null, profile = '{}';

  for v_line in select distinct l.move_id, l.old_user_id from public.business_move_lines(v_members) l where l.new_user_id = v_who loop
    perform public.business_move_personal_back(v_line.move_id, v_line.old_user_id, v_who);
  end loop;
  -- every code of the record ends for good: the codes of the old server, used or not, and those of the owner
  update public.moved_people p set void_print = coalesce(p.code_print, p.void_print), voided_at = case when coalesce(p.code_print, p.void_print) is not null then now() end,
                                   code_print = null, used_code = null, new_user_id = null, confirmed_at = null, undone_at = now()
    from public.business_move_lines(v_members) l
   where (p.move_id, p.workspace_id, p.old_user_id) = (l.move_id, l.workspace_id, l.old_user_id) and (l.new_user_id is null or l.new_user_id = v_who);
  update public.business_move_owner_codes set ended_at = now(), ended_how = 'undone' where member_id = any (v_members) and ended_at is null;

  -- of the profile only what still has the value that was filled in
  select jsonb_object_agg(f.key, f.value -> 0) into v_kept
    from public.business_move_before b join public.profiles p on p.id = b.user_id cross join lateral jsonb_each(b.profile) f
   where b.member_id = any (v_members) and b.user_id = v_who and to_jsonb(p) -> f.key = f.value -> 1;
  update public.profiles p set (display_name, courtesy, first_name, last_name, company, street, postal_code, city, address, country_code, subdivision) =
    (select r.display_name, r.courtesy, r.first_name, r.last_name, r.company, r.street, r.postal_code, r.city, r.address, r.country_code, r.subdivision
       from jsonb_populate_record(p, v_kept) r)
   where p.id = v_who and v_kept is not null;

  perform public.business_move_setup_end(v_rooms, v_all, v_who);
  insert into public.business_move_undone (workspace_id, member_id, user_id, ended_by, reason)
  select m.workspace_id, m.id, v_who, auth.uid(), v_reason from public.members m join public.workspaces w on w.id = m.workspace_id
   where m.id = any (v_members) and m.user_id = v_who order by (w.environment = 'prod') desc, m.id limit 1;
  update public.directory_people d set merged_into = null
    from public.business_move_before b join public.members m on m.id = b.member_id
   where b.member_id = any (v_members) and d.id::text = b.member ->> 'person_id' and d.merged_into = m.person_id;
  update public.members m set user_id = null, claimed_at = null, managed_identity = b.member -> 'managed_identity', managed_name = b.member ->> 'managed_name',
                              managed_access = b.member -> 'managed_access', person_id = (b.member ->> 'person_id')::uuid,
                              -- a membership that did not exist before ends; what was done with it stays
                              status = case when (b.member ->> 'exits')::boolean then 'exited' else m.status end
    from public.business_move_before b where b.member_id = m.id and m.id = any (v_all) and m.user_id = v_who;
  insert into public.managed_identities (member_id, workspace_id, company_id, identity)
  select b.member_id, b.workspace_id, b.workspace_id, b.identity from public.business_move_before b where b.member_id = any (v_members) and b.identity is not null
  on conflict (member_id) do nothing;
  delete from public.business_move_before where member_id = any (v_all);
  return jsonb_build_object('ended', true);
end
$fn$;
comment on function public.business_move_undo_v1(uuid, uuid, text) is
  'For the owner on the new server, with the second factor: ends the membership somebody took with a code in the last thirty days, with a reason. The record is free again as it was before.';

-- For the signed-in person: which businesses ended a membership that was taken with a code, in the last thirty days. No reason, and no
-- word about anybody else.
create function public.business_access_ended_v1()
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  -- without a sign-in there is nothing to find below; an assistant does not read it for the person
  if public.mcp_is_delegated() then perform public.refuse('DKN01', null, 'sign in first'); end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', u.id, 'name', w.name, 'ended_at', u.ended_at) order by u.ended_at desc), '[]')
            from public.business_move_undone u join public.workspaces w on w.id = u.workspace_id
           where u.user_id = auth.uid() and u.ended_at > now() - make_interval(days => 30)
             and not exists (select 1 from public.members m where m.workspace_id = u.workspace_id and m.user_id = auth.uid() and m.status <> 'exited'));
end
$fn$;
comment on function public.business_access_ended_v1() is 'For the signed-in person: the businesses that ended a membership of theirs after a move, for thirty days.';

-- ── 4. what the owner reads ─────────────────────────────────────────────────────────────────────────────────────────
-- What the list says of one person beside who came: until when a code of the owner waits and until when the coming can be undone, whether
-- somebody else has the code of the old server, and whether the record has administrative rights.
create function public.business_move_person_more(p_member uuid, p_how text)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object(
    'rights', exists (select 1 from public.members m where m.id = any (r.ids) and (m.is_admin or m.co_owner <> 'none')),
    'code_until', case when p_how = 'waiting' then (select max(c.good_until) from public.business_move_owner_codes c
                                                     where c.member_id = any (r.ids) and c.used_at is null and c.ended_at is null and c.good_until > now()) end,
    'other_at', case when p_how = 'without_code' then (select max(l.other_at) from public.business_move_lines(r.ids) l) end,
    'undo_until', (select max(b.came_at) + make_interval(days => 30) from public.business_move_before b join public.members m on m.id = b.member_id and m.user_id = b.user_id
                    where b.member_id = any (r.ids) and b.came_at > now() - make_interval(days => 30) and not m.is_owner and m.user_id <> auth.uid()))
    from (select public.business_move_records(p_member) as ids) r
$fn$;
-- The memberships that were ended, the last one first.
create function public.business_move_ended(p_rooms uuid[])
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce(jsonb_agg(jsonb_build_object('name', coalesce(public.account_display_name(u.user_id), ''), 'ended_at', u.ended_at, 'reason', u.reason) order by u.ended_at desc, u.id), '[]')
    from public.business_move_undone u where u.workspace_id = any (p_rooms)
$fn$;
select pg_temp.patch('public.business_move_people_v1(uuid)', array[
  [$a$coalesce(t.unproved_at, t.came_at) else t.came_at end)$a$, $a$coalesce(t.unproved_at, t.came_at) else t.came_at end) || public.business_move_person_more(t.id, t.how)$a$],
  [$a$jsonb_build_object('arrived', true, $a$, $a$jsonb_build_object('arrived', true, 'ended', public.business_move_ended(v_rooms), $a$]]);

-- ── 5. what goes ────────────────────────────────────────────────────────────────────────────────────────────────────
-- Deletes the values from before that are older than thirty days, and answers of how many records.
create function public.business_move_before_purge()
returns integer language plpgsql security definer set search_path = public as $fn$
declare
  v_gone integer;
begin
  delete from public.business_move_before where came_at <= now() - make_interval(days => 30) and not public.business_at_rest(workspace_id);
  get diagnostics v_gone = row_count;
  return v_gone;
end
$fn$;
select pg_temp.patch('public.scheduled_jobs()', array[
  [$a$    ('deskilo-take-on-values',$a$, $a$    ('deskilo-move-before', '35 4 * * *', $job$select public.business_move_before_purge()$job$, null, null, false),
    ('deskilo-take-on-values',$a$]]);
do $cron$
begin
  create extension if not exists pg_cron;
  perform cron.unschedule('deskilo-move-before') where exists (select 1 from cron.job where jobname = 'deskilo-move-before');
  perform cron.schedule('deskilo-move-before', '35 4 * * *', $job$select public.business_move_before_purge()$job$);
exception when others then
  raise notice 'pg_cron unavailable (%): an operator runs business_move_before_purge() once a day instead', sqlerrm;
end
$cron$;
-- with the member goes what stood there before, and the words of the owner about it
select pg_temp.patch('public.member_records_erase(uuid, uuid)', array[
  [$a$    delete from public.member_notes where from_member_id = v_id;$a$, $a$    delete from public.member_notes where from_member_id = v_id;
    delete from public.business_move_before where member_id = v_id;
    update public.business_move_undone set reason = '', user_id = null where member_id = v_id;$a$]]);

-- ── 6. who may call ─────────────────────────────────────────────────────────────────────────────────────────────────
revoke execute on function public.business_move_records(uuid) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_let_in(uuid[], uuid) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_lines(uuid[]) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_member_taken() from public, anon, authenticated, service_role;
revoke execute on function public.business_move_owner_step(uuid) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_keep_before(uuid, uuid[]) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_came(uuid[]) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_confirm_let_in(text) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_note_other(text) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_personal_back(uuid, uuid, uuid) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_setup_end(uuid[], uuid[], uuid) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_person_more(uuid, text) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_ended(uuid[]) from public, anon, authenticated, service_role;
revoke execute on function public.business_move_before_purge() from public, anon, authenticated;
grant execute on function public.business_move_before_purge() to service_role;
revoke execute on function public.business_move_owner_code_v1(uuid, uuid) from public, anon;
grant execute on function public.business_move_owner_code_v1(uuid, uuid) to authenticated;
revoke execute on function public.business_move_undo_v1(uuid, uuid, text) from public, anon;
grant execute on function public.business_move_undo_v1(uuid, uuid, text) to authenticated;
revoke execute on function public.business_access_ended_v1() from public, anon;
grant execute on function public.business_access_ended_v1() to authenticated;

select public.set_deskilo_schema_version(1511);
