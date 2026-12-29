-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (new tables and two new functions; nothing an app of the last release reads or calls is different)
--
-- What a server keeps of a business that came from another one: the move, where each record came from, who the people were, and
-- the rows that wait for their person. The operator's tool (scripts/business_move.py in) writes all of it in the transaction that
-- brings the business; no function of the app writes here. All of it belongs to the business and goes along when it moves again:
-- the next move adds its own lines and changes none, so a record of the first server is still found on the third.
--
-- Who reads what. business_moves: the members, without the fingerprint and the counts. record_origins: whoever may read the record
-- a line names, by the rules of the table it lies in. moved_people, moved_people_places and moved_rows_waiting name persons:
-- nobody in the app reads them. The step in which a person confirms the own sign-in on this server will read them, for that person
-- alone, and the operator's tool reads them.

-- ── 1. the move ─────────────────────────────────────────────────────────────────────────────────────────────────────
-- One row for each room, the live one and the test one, with the same id: every line of a room stays within its room.
create table public.business_moves (
  id uuid not null,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  from_server uuid not null,
  from_network_id text not null default '',
  moved_at timestamptz not null default now(),
  copy_fingerprint text not null check (copy_fingerprint ~ '^[0-9a-f]{64}$'),
  row_counts jsonb not null default '{}'::jsonb check (jsonb_typeof(row_counts) = 'object'),
  primary key (id, workspace_id)
);
create index business_moves_workspace on public.business_moves (workspace_id);
comment on table public.business_moves is
  'The moves that brought a business here, the oldest first: from which server, when, and the fingerprint of the copy. One row a room.';
comment on column public.business_moves.from_server is 'The installation id of the server the business came from.';
comment on column public.business_moves.row_counts is 'How many rows of each table the move brought.';
select public.ensure_system_columns('business_moves');

-- ── 2. where each record came from ──────────────────────────────────────────────────────────────────────────────────
create table public.record_origins (
  move_id uuid not null,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  table_name text not null,
  record_id uuid not null,
  old_number bigint,
  primary key (move_id, workspace_id, table_name, record_id),
  foreign key (move_id, workspace_id) references public.business_moves(id, workspace_id) on delete cascade
);
create index record_origins_workspace on public.record_origins (workspace_id);
comment on table public.record_origins is
  'Which records a move brought: a reference made on the old server finds its record here for good. Rows without an id of their own have no line.';
comment on column public.record_origins.old_number is 'The number of the row on the old server, once rows have numbers.';
select public.ensure_system_columns('record_origins');

-- ── 3. the people ───────────────────────────────────────────────────────────────────────────────────────────────────
create table public.moved_people (
  move_id uuid not null,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  old_user_id uuid not null,
  member_id uuid,
  new_user_id uuid,
  confirmed_at timestamptz,
  primary key (move_id, workspace_id, old_user_id),
  foreign key (move_id, workspace_id) references public.business_moves(id, workspace_id) on delete cascade,
  check ((new_user_id is null) = (confirmed_at is null))
);
create index moved_people_workspace on public.moved_people (workspace_id);
comment on table public.moved_people is
  'The sign-ins of the old server that the records of a business name, and who each is here once the person has confirmed it. No signed-in person reads it.';
comment on column public.moved_people.new_user_id is
  'The sign-in on this server; no key, because it stays as it is when the business moves on to the next server.';
select public.ensure_system_columns('moved_people');

create table public.moved_people_places (
  move_id uuid not null,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  table_name text not null,
  record jsonb not null,
  column_name text not null,
  old_user_id uuid not null,
  primary key (move_id, workspace_id, table_name, column_name, record),
  foreign key (move_id, workspace_id) references public.business_moves(id, workspace_id) on delete cascade
);
create index moved_people_places_workspace on public.moved_people_places (workspace_id);
comment on table public.moved_people_places is
  'Where a record named a sign-in of the old server: the column is empty here until the person confirms. No signed-in person reads it.';
comment on column public.moved_people_places.record is 'The columns that name the row, with their values.';
select public.ensure_system_columns('moved_people_places');

create table public.moved_rows_waiting (
  id uuid primary key default gen_random_uuid(),
  move_id uuid not null,
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  table_name text not null,
  old_user_id uuid,
  record jsonb not null check (jsonb_typeof(record) = 'object'),
  foreign key (move_id, workspace_id) references public.business_moves(id, workspace_id) on delete cascade
);
create index moved_rows_waiting_move on public.moved_rows_waiting (move_id, workspace_id);
create index moved_rows_waiting_workspace on public.moved_rows_waiting (workspace_id);
comment on table public.moved_rows_waiting is
  'Rows that cannot be without their person, as they were on the old server: they go to their table when the person confirms. No signed-in person reads it.';
select public.ensure_system_columns('moved_rows_waiting');

-- ── 4. who reads ────────────────────────────────────────────────────────────────────────────────────────────────────
-- Whether the caller may read the record [p_id] of [p_table], by the rules of that table. It runs with the caller's rights, so a
-- table that is not there, a record that is not there and one the caller may not read are the same.
create function public.record_readable(p_table text, p_id uuid)
returns boolean language plpgsql stable security invoker set search_path = public as $fn$
declare
  v boolean;
begin
  execute format('select exists (select 1 from public.%I t where t.id = $1)', p_table) into v using p_id;
  return v;
exception when insufficient_privilege or undefined_table or undefined_column or wrong_object_type then
  return false;
end
$fn$;
revoke execute on function public.record_readable(text, uuid) from public, anon;
grant execute on function public.record_readable(text, uuid) to authenticated;
comment on function public.record_readable(text, uuid) is
  'Whether the caller may read this record, by the rules of its own table. Not there and not for the caller are one answer.';

-- audience: the members of the business
select public.ensure_table_guards('public.business_moves', array[]::text[]);
revoke all on public.business_moves from public, anon, authenticated;
grant select (id, workspace_id, from_server, moved_at) on public.business_moves to authenticated;
-- audience: whoever may read the record the line names
select public.ensure_table_guards('public.record_origins', array[]::text[]);
revoke all on public.record_origins from public, anon, authenticated;
grant select on public.record_origins to authenticated;
-- a member alone is not enough: the line would say that a record exists which the member may not read
drop policy record_origins_select on public.record_origins;
create policy record_origins_select on public.record_origins for select to authenticated
  using (public.is_member_of(workspace_id) and public.record_readable(table_name, record_id));

-- audience: no signed-in person
select public.ensure_table_guards('public.moved_people', array['workspaceSettings']);
revoke all on public.moved_people from public, anon, authenticated;
-- audience: no signed-in person
select public.ensure_table_guards('public.moved_people_places', array['workspaceSettings']);
revoke all on public.moved_people_places from public, anon, authenticated;
-- audience: no signed-in person
select public.ensure_table_guards('public.moved_rows_waiting', array['workspaceSettings']);
revoke all on public.moved_rows_waiting from public, anon, authenticated;

-- What joining two records of a member does with these lines: nothing. A move writes them for a joined record as for any other.
insert into public.member_column_decisions (table_name, column_name, decision, new_row_when, reason) values
('moved_people', 'member_id', 'stays', null, 'says which record the old sign-in had when the business came; who takes it up follows a joining from there'),
('record_origins', 'record_id', 'stays', null, 'says under which id the record came, and the record that was joined keeps its own');

-- Finds the record that had the id [p_id] in [p_table] on the server [p_server], however many moves ago.
create function public.record_by_origin(p_server uuid, p_table text, p_id uuid)
returns jsonb language sql stable security invoker set search_path = public as $fn$
  select coalesce(
    (select jsonb_build_object('found', true, 'business_id', o.workspace_id, 'table', o.table_name, 'id', o.record_id)
       from public.business_moves m
       join public.record_origins o on o.move_id = m.id and o.workspace_id = m.workspace_id
      where m.from_server = p_server and o.table_name = p_table and o.record_id = p_id
      limit 1),
    '{"found": false}'::jsonb)
$fn$;
revoke execute on function public.record_by_origin(uuid, text, uuid) from public, anon;
grant execute on function public.record_by_origin(uuid, text, uuid) to authenticated;
comment on function public.record_by_origin(uuid, text, uuid) is
  'The record a reference of another server means, with the caller''s rights: not there and not for the caller get the same answer.';

select public.set_deskilo_schema_version(1499);
