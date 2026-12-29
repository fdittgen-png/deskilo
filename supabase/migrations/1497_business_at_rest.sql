-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (an app of the last release reads as before; what it wants to write at rest is refused with a code, as any other refusal)
--
-- The operator of a server puts one business to rest, always with its test room. From then on nobody writes anything about it
-- and nothing is sent in its name: no person, no job, no assistant, no server function, no other server. All of it can be read.
-- Only the operator wakes it. The time between the last copy of a moving business and the switch needs it, and so does the new copy.
--
-- How a write is stopped. Each table of a business has a guard of its own for insert, update, delete and truncate, made by
-- ensure_system_columns, so a new table has it by itself. The guard looks into businesses_at_rest, a small table that is
-- normally empty, and remembers the answer until the end of the transaction in the setting deskilo.at_rest: '-' when no
-- business rests, else the id of the business it last found free. The condition of the trigger compares with it, so the
-- further rows of the same business call nothing.
--
-- What the condition costs, 100,000 rows of a bare table with no other trigger than the stamp, median of ten paired rounds
-- on the local database (PGlite):       nothing at rest    another business at rest
--   insert                                   +1.4 %             +4.0 %
--   update                                   +0.8 %             +3.1 %
--   delete (0.3 µs a row before)             +0.4 µs            +0.5 µs a row
--   insert into ledger_entries, eight other triggers   +0.8 %   +0.6 %
-- A look into the table for each row cost 24 to 35 %, and with a business at rest nearly double.
--
-- The lock. The look takes the ordinary lock of a reader on businesses_at_rest and holds it until the transaction ends. Putting
-- to rest and waking take the exclusive lock, so they wait for every transaction that has written anything, and whoever writes
-- afterwards sees the change. After the answer "at rest" no older write can land. They wait two seconds at most, then say that
-- the server is busy; other writers wait no longer than that either. A savepoint that is rolled back gives back the lock and
-- forgets the answer, both together.
-- A transaction with an older view of the data (repeatable read, serializable) would not see the new row. Putting to rest and
-- waking therefore also write the row of the business itself, and such a transaction asks for a share of that row before each
-- business it writes: Postgres refuses it when the row changed after the view was taken. A counter of its own would not do:
-- one raised by a call that was undone afterwards would refuse such transactions until the next change.
--
-- The remembered answer opens nothing: it is forgotten with the transaction, and no function a person can call sets a setting whose
-- name comes from the caller.
--
-- The migration makes four triggers on each of 416 tables (half a second on the local database). Each takes a lock that lets
-- readers through and stops writers of that table until the migration is through, so it waits at most ten seconds for a table and
-- then stops as a whole, to be run again at a quieter time.

-- ── 1. the row that says it ─────────────────────────────────────────────────────────────────────────────────────────
create table public.businesses_at_rest (
  workspace_id uuid primary key references public.workspaces(id) on delete cascade,
  rested_at timestamptz not null default now(),
  rested_by uuid,
  reason text not null check (reason in ('moving_away', 'arrived', 'other')),
  note text not null default '' check (char_length(note) <= 500),
  rights_used integer not null default 0 check (rights_used >= 0),
  right_last_at timestamptz
);
comment on table public.businesses_at_rest is
  'The businesses nobody writes to, one row each, normally none. It belongs to the server: members read since when and why through business_rest_v1.';
comment on column public.businesses_at_rest.reason is
  'moving_away: it is on its way to another server. arrived: a copy from another server that has not started. other: the note says it.';
comment on column public.businesses_at_rest.rights_used is
  'How often a person left or was erased meanwhile: a comparison of two copies names the number and the time, never a person.';
-- audience: no signed-in person
select public.ensure_system_columns('businesses_at_rest');
select public.ensure_table_guards('public.businesses_at_rest', array['workspaceSettings']);
revoke all on public.businesses_at_rest from public, anon, authenticated;

-- Whether the business [p_workspace_id] is at rest. Every job asks it before it takes a record of a business.
create function public.business_at_rest(p_workspace_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.businesses_at_rest r where r.workspace_id = p_workspace_id)
$fn$;
revoke execute on function public.business_at_rest(uuid) from public, anon, authenticated;
grant execute on function public.business_at_rest(uuid) to service_role;
comment on function public.business_at_rest(uuid) is
  'Whether nobody writes to this business just now. Each job that goes through businesses asks it and passes such a business by.';

-- What a member reads about the rest of the own business: whether, since when and why; never by whom, and never the note.
create function public.business_rest_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v public.businesses_at_rest;
begin
  if not coalesce(public.is_member_of(p_workspace_id), false) then
    perform public.refuse('DKN01', null, 'not a member of this workspace');
  end if;
  select * into v from public.businesses_at_rest r where r.workspace_id = p_workspace_id;
  return jsonb_build_object('at_rest', v.workspace_id is not null, 'since', v.rested_at, 'reason', v.reason);
end
$fn$;
revoke execute on function public.business_rest_v1(uuid) from public, anon;
grant execute on function public.business_rest_v1(uuid) to authenticated;
comment on function public.business_rest_v1(uuid) is
  'For members: whether their business is at rest, since when and why (moving_away, arrived, other).';

-- ── 2. the guard ────────────────────────────────────────────────────────────────────────────────────────────────────
-- The tables that name a business and are written at rest all the same, each with its reason. They get no guard.
create function public.tables_open_at_rest()
returns table (table_name text, reason text) language sql immutable set search_path = public as $fn$
  values ('businesses_at_rest', 'says who is at rest'),
         ('badge_auth_attempts', 'a limit of this server against guessing'),
         ('public_availability_reads', 'a limit of this server for a public page'),
         ('realtime_deletions', 'a short-lived mark for open apps'),
         ('trace_timings', 'a measurement of this server'),
         ('push_endpoints', 'the address of a person''s phone, renewed when the app starts'),
         ('mcp_usage', 'the count and the limits of the assistants on this server'),
         ('mcp_idempotency', 'keeps a repeated call of an assistant from acting twice'),
         ('mcp_action_confirmations', 'short-lived questions of an assistant to its person'),
         ('mcp_connection_scopes', 'what a person allows an assistant, and takes back'),
         ('profiles', 'belongs to a person'),
         ('workspace_creation_requests', 'belongs to the server'),
         ('workspace_template_audiences', 'belongs to the business that made the template')
$fn$;
revoke execute on function public.tables_open_at_rest() from public, anon, authenticated;
comment on function public.tables_open_at_rest() is
  'The tables that name a business and are written while it rests, each with its reason. A table of a business that is not here has the guard.';

-- The records of who read or took data. They are evidence, so a read at rest writes them as always: a new row comes in, none is
-- changed or taken away. Besides a person's right this is the only thing that comes in at rest; what is written here after the last
-- copy of a business that moves stays on the old server, and whoever compares two copies reads this list.
create function public.records_of_access_at_rest()
returns text[] language sql immutable set search_path = public as $fn$
  select array['bi_export_evidence', 'book_exports', 'client_record_exports', 'client_record_reads', 'data_access_log',
               'platform_access_log', 'workspace_recovery_evidence']
$fn$;
revoke execute on function public.records_of_access_at_rest() from public, anon, authenticated;
comment on function public.records_of_access_at_rest() is
  'The records of who read or took data: they are only added to, and they are added to at rest too.';

-- What a read writes beside it and what is no evidence. At rest it is left out without an error, so opening and reading work:
-- '{*}' for a table whose new rows are only a measurement, else the columns that say when somebody last looked.
create function public.read_marks_at_rest(p_table text)
returns text[] language sql immutable set search_path = public as $fn$
  select case p_table
    when 'setup_step_timings' then '{*}'
    when 'space_inquiry_messages' then '{read_by_requester_at,read_by_hosts_at}'
    when 'member_notes' then '{read_at}'
    when 'conversation_participants' then '{last_read_at}'
    when 'remote_orders' then '{seen_at,seen_by}'
    when 'kiosk_devices' then '{last_used_at}'
    when 'till_terminals' then '{last_seen_at}'
    when 'till_terminal_leases' then '{last_used_at}'
    else '{}' end::text[]
$fn$;
revoke execute on function public.read_marks_at_rest(text) from public, anon, authenticated;
comment on function public.read_marks_at_rest(text) is
  'Which writes of a table only say when somebody last looked, and are no evidence: at rest they are left out quietly.';

-- The tables whose business stands in another column, behind a parent, or that name two businesses.
create function public.tables_with_business_elsewhere()
returns text[] language sql immutable set search_path = public as $fn$
  select array['workspaces', 'privacy_notices', 'workspace_templates', 'organisations', 'organisation_houses', 'deployments',
               'billing_party_links', 'party_links', 'invoice_link_deliveries',
               'interworkspace_orders', 'interworkspace_changes', 'interworkspace_deliveries',
               'conversation_participants', 'member_employment', 'member_public_contact', 'member_preference_overrides',
               'space_inquiry_messages', 'guest_participation_audit', 'message_events', 'message_reactions', 'message_stars']
$fn$;
revoke execute on function public.tables_with_business_elsewhere() from public, anon, authenticated;
comment on function public.tables_with_business_elsewhere() is
  'The tables whose business businesses_of_row finds by more than the column workspace_id.';

-- The businesses the row [p_row] of the table [p_table] belongs to: none, one or two.
create function public.businesses_of_row(p_table text, p_row jsonb)
returns uuid[] language plpgsql stable security definer set search_path = public as $fn$
declare
  v uuid[] := array[(p_row ->> 'workspace_id')::uuid];
begin
  case p_table
    when 'workspaces' then v := v || (p_row ->> 'id')::uuid;
    when 'privacy_notices' then v := v || (p_row ->> 'space_id')::uuid;
    when 'workspace_templates' then v := v || (p_row ->> 'owner_workspace_id')::uuid;
    when 'organisations', 'organisation_houses' then v := v || (p_row ->> 'head_workspace_id')::uuid;
    when 'deployments' then v := v || (p_row ->> 'from_workspace_id')::uuid || (p_row ->> 'to_workspace_id')::uuid;
    when 'billing_party_links', 'party_links', 'invoice_link_deliveries' then
      v := v || (p_row ->> 'target_workspace_id')::uuid;
    when 'interworkspace_orders' then v := v || (p_row ->> 'buyer_workspace_id')::uuid;
    when 'interworkspace_changes', 'interworkspace_deliveries' then
      v := v || (select o.buyer_workspace_id from public.interworkspace_orders o where o.id = (p_row ->> 'order_id')::uuid);
    when 'conversation_participants' then
      v := v || (select c.workspace_id from public.conversations c where c.id = (p_row ->> 'conversation_id')::uuid);
    when 'member_employment', 'member_public_contact', 'member_preference_overrides' then
      v := v || (select m.workspace_id from public.members m where m.id = (p_row ->> 'member_id')::uuid);
    when 'space_inquiry_messages' then
      v := v || (select i.workspace_id from public.space_inquiries i where i.id = (p_row ->> 'inquiry_id')::uuid);
    when 'guest_participation_audit' then
      v := v || (select g.workspace_id from public.guest_participations g where g.id = (p_row ->> 'participation_id')::uuid);
    when 'message_events', 'message_reactions', 'message_stars' then
      -- the other two kinds of message are between persons
      v := v || case p_row ->> 'message_kind'
        when 'member_note' then
          (select n.workspace_id from public.member_notes n where n.id = (p_row ->> 'message_id')::uuid)
        when 'inquiry_message' then
          (select i.workspace_id from public.space_inquiry_messages s join public.space_inquiries i on i.id = s.inquiry_id
            where s.id = (p_row ->> 'message_id')::uuid) end;
    else null;
  end case;
  return (select coalesce(array_agg(distinct x), '{}') from unnest(v) x where x is not null);
end
$fn$;
revoke execute on function public.businesses_of_row(text, jsonb) from public, anon, authenticated;
comment on function public.businesses_of_row(text, jsonb) is
  'The businesses a row belongs to, read from its own columns or from its parent; two for what stands between two businesses.';

-- Refuses a write to a business at rest. Runs last of the checks before a row is written, once for each business of a transaction.
create function public.business_rest_guard()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_new jsonb := case when tg_op <> 'DELETE' then to_jsonb(new) end;
  v_old jsonb := case when tg_op <> 'INSERT' then to_jsonb(old) end;
  v_older_view boolean := current_setting('transaction_isolation') not in ('read committed', 'read uncommitted');
  v_any boolean := exists (select 1 from public.businesses_at_rest);
  v_businesses uuid[];
  v_marks text[];
begin
  if not v_any and not v_older_view then
    perform set_config('deskilo.at_rest', '-', true);
    if tg_op = 'DELETE' then return old; end if;
    return new;
  end if;
  v_businesses := array(select distinct x from unnest(public.businesses_of_row(tg_table_name, v_new)
                                                      || public.businesses_of_row(tg_table_name, v_old)) x);
  if v_older_view then
    begin
      perform 1 from public.workspaces w where w.id = any (v_businesses) order by w.id for share;
    exception when serialization_failure then
      perform public.refuse('DKR25', jsonb_build_object('reason', 'older_view'),
                            'this business was put to rest or woken meanwhile: try again');
    end;
  end if;
  if not exists (select 1 from public.businesses_at_rest r where r.workspace_id = any (v_businesses)) then
    if cardinality(v_businesses) = 1 then perform set_config('deskilo.at_rest', v_businesses[1]::text, true); end if;
    if tg_op = 'DELETE' then return old; end if;
    return new;
  end if;
  -- a person who leaves or is erased does not wait: rest_lets_person names the two rooms of the business
  if not exists (select 1 from public.businesses_at_rest r
                  where r.workspace_id = any (v_businesses)
                    and r.workspace_id::text <> all (string_to_array(coalesce(current_setting('deskilo.rest_lets', true), ''), ','))) then
    if tg_op = 'DELETE' then return old; end if;
    return new;
  end if;
  if tg_op = 'INSERT' and tg_table_name = any (public.records_of_access_at_rest()) then return new; end if;
  v_marks := public.read_marks_at_rest(tg_table_name);
  if (tg_op = 'INSERT' and v_marks = '{*}')
     or (tg_op = 'UPDATE' and cardinality(v_marks) > 0
         and v_new - v_marks - public.system_column_names() = v_old - v_marks - public.system_column_names()) then
    return null;
  end if;
  perform public.refuse('DKR24', jsonb_build_object('reason', 'at_rest'),
                        'this business is at rest: nothing is lost, and nothing can be changed until it goes on. Ask the operator of the server');
  return null;
end
$fn$;
revoke execute on function public.business_rest_guard() from public, anon, authenticated;
comment on function public.business_rest_guard() is
  'Refuses a write to a business at rest with DKR24, writes the records of access, leaves the marks of a reader out quietly, and remembers a free business for the transaction.';

-- Emptying a whole table would empty it for every business, so it waits until none rests.
create function public.business_rest_guard_truncate()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if exists (select 1 from public.businesses_at_rest) then
    perform public.refuse('DKR24', jsonb_build_object('reason', 'at_rest'), 'a business is at rest: no table of a business is emptied');
  end if;
  return null;
end
$fn$;
revoke execute on function public.business_rest_guard_truncate() from public, anon, authenticated;
comment on function public.business_rest_guard_truncate() is 'Refuses to empty a table of businesses while one is at rest.';

-- Gives the table [p_table] its four guards, or none when it belongs to no business. zy_: after the other checks, before the stamp.
create function public.ensure_rest_guards(p_table text)
returns void language plpgsql set search_path = public as $fn$
declare
  -- one comparison answers for all businesses and for the business met last
  c_asked constant text := $c$current_setting('deskilo.at_rest', true) is distinct from '-'$c$;
  c_same constant text := $c$ and current_setting('deskilo.at_rest', true) is distinct from %s.workspace_id::text$c$;
  c_moved constant text := $c$ and (current_setting('deskilo.at_rest', true) is distinct from new.workspace_id::text or old.workspace_id is distinct from new.workspace_id)$c$;
  v_elsewhere boolean := p_table = any (public.tables_with_business_elsewhere());
  v_plain boolean := exists (select 1 from information_schema.columns c
                              where c.table_schema = 'public' and c.table_name = p_table and c.column_name = 'workspace_id');
  v_op text;
begin
  foreach v_op in array array['insert', 'update', 'delete', 'truncate'] loop
    execute format('drop trigger if exists %I on public.%I', 'zy_rest_' || v_op, p_table);
  end loop;
  if not (v_elsewhere or v_plain) or exists (select 1 from public.tables_open_at_rest() o where o.table_name = p_table) then
    return;
  end if;
  execute format('create trigger zy_rest_insert before insert on public.%I for each row when (%s) execute function public.business_rest_guard()',
                 p_table, c_asked || case when v_elsewhere then '' else format(c_same, 'new') end);
  execute format('create trigger zy_rest_update before update on public.%I for each row when (%s) execute function public.business_rest_guard()',
                 p_table, c_asked || case when v_elsewhere then '' else c_moved end);
  execute format('create trigger zy_rest_delete before delete on public.%I for each row when (%s) execute function public.business_rest_guard()',
                 p_table, c_asked || case when v_elsewhere then '' else format(c_same, 'old') end);
  execute format('create trigger zy_rest_truncate before truncate on public.%I for each statement execute function public.business_rest_guard_truncate()',
                 p_table);
end
$fn$;
revoke execute on function public.ensure_rest_guards(text) from public, anon, authenticated;
comment on function public.ensure_rest_guards(text) is
  'Gives a table of a business the guards that refuse a write at rest. ensure_system_columns calls it for every new table.';

-- Puts pieces into a function as it stands: [p_pairs] is a list of anchor and new text; an anchor that is not there exactly once stops the file.
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
create or replace function pg_temp.patch(p_function text, p_pairs text[]) returns void language plpgsql as $fn$
declare
  v text := pg_get_functiondef(p_function::regprocedure);
begin
  for i in 1 .. array_length(p_pairs, 1) loop
    v := pg_temp.anchor_replace(v, p_pairs[i][1], p_pairs[i][2]);
    if v is null then raise exception '%: anchor % is not there exactly once', p_function, i using errcode = 'DK409'; end if;
  end loop;
  execute v;
end
$fn$;

-- The guards come with the system columns, so a new table cannot be without them.
select pg_temp.patch('public.ensure_system_columns(text)', array[
  [$a$for each row execute function public.system_columns_stamp()', p_table);$a$,
  $a$for each row execute function public.system_columns_stamp()', p_table);
  perform public.ensure_rest_guards(p_table);$a$]]);

-- Every table that stands today. The wait for one busy table ends after ten seconds, and the migration with it.
do $all$
declare
  v_table text;
begin
  perform set_config('lock_timeout', '10s', true);
  for v_table in select c.relname from pg_class c
                  where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' order by c.relname loop
    perform public.ensure_rest_guards(v_table);
  end loop;
  perform set_config('lock_timeout', '0', true);
end
$all$;

-- ── 3. what still goes through ──────────────────────────────────────────────────────────────────────────────────────
-- Lets the function that calls it write to [p_workspace_id] although it rests, because a person leaves or is erased: that right does
-- not wait. The caller asks for it only once the person's own right is certain, and sets deskilo.rest_lets back to empty at its end.
-- It is noted as a number and a time, so a later comparison of two copies can name it without naming anybody.
create function public.rest_lets_person(p_workspace_id uuid)
returns void language plpgsql security definer set search_path = public as $fn$
begin
  update public.businesses_at_rest set rights_used = rights_used + 1, right_last_at = now() where workspace_id = p_workspace_id;
  -- both rooms: a member of the live room stands in the test room too
  if found then
    perform set_config('deskilo.rest_lets', array_to_string(public.business_rest_rooms(p_workspace_id), ','), true);
  end if;
end
$fn$;
revoke execute on function public.rest_lets_person(uuid) from public, anon, authenticated;
comment on function public.rest_lets_person(uuid) is
  'Called by the functions with which a person leaves a business or is erased: they work at rest too, and the row at rest counts them.';

select pg_temp.patch('public.leave_workspace(uuid)', array[
  [$a$  update public.members set status = 'exited'
  where workspace_id = p_workspace_id and user_id = auth.uid();$a$,
  $a$  -- a stranger, or who left before, changes nothing here and is told nothing
  if not exists (select 1 from public.members m
                  where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status <> 'exited') then
    return;
  end if;
  perform public.rest_lets_person(p_workspace_id);
  update public.members set status = 'exited'
  where workspace_id = p_workspace_id and user_id = auth.uid();
  perform set_config('deskilo.rest_lets', '', true);$a$]]);
select pg_temp.patch('public.erase_my_membership(uuid)', array[
  [$a$  update public.reservations set status = 'cancelled'$a$,
  $a$  perform public.rest_lets_person(p_workspace_id);
  update public.reservations set status = 'cancelled'$a$],
  [$a$    delete from public.profile_birthdays where user_id = v_me.user_id;
  end if;$a$,
  $a$    delete from public.profile_birthdays where user_id = v_me.user_id;
  end if;
  perform set_config('deskilo.rest_lets', '', true);$a$]]);
select pg_temp.patch('public.customer_contact_erase_v1(uuid, uuid, uuid)', array[
  [$a$  delete from public.customer_contacts where$a$,
  $a$  if exists (select 1 from public.customer_contacts c where c.id = p_id and c.workspace_id = p_workspace_id) then
    perform public.rest_lets_person(p_workspace_id);
  end if;
  delete from public.customer_contacts where$a$],
  [$a$  return public.request_finish(p_workspace_id, p_request_id, 'customer_contact_erase', v_digest,
                               jsonb_build_object('id', v_id, 'erased', true));$a$,
  $a$  v_done := public.request_finish(p_workspace_id, p_request_id, 'customer_contact_erase', v_digest,
                                  jsonb_build_object('id', v_id, 'erased', true));
  perform set_config('deskilo.rest_lets', '', true);
  return v_done;$a$]]);

-- ── 4. the jobs pass it by ──────────────────────────────────────────────────────────────────────────────────────────
-- A job that takes each record in a savepoint of its own (1493) meets the guard there: the record is undone whole, and this
-- function, which all of them ask what to note, notes nothing. Those jobs stand as they are.
select pg_temp.patch('public.maintenance_failure(text, text, text)', array[
  [$a$  raise log 'a job could not do$a$,
  $a$  -- the business is at rest: the record waits, and that is no failure
  if p_sqlstate = 'DKR24' then return '[]'::jsonb; end if;
  raise log 'a job could not do$a$]]);

-- The other jobs, and what the server functions fetch for them, leave out the records of a business at rest.
-- After waking, once each: an invoice run and an expense schedule go on from the last date they did, each date they still owe
-- gets its one entry with its own day; a reminder says only the step that is due today; a bill for a room, a change of terms, the
-- appointments ahead, a message to another server and the questions to a provider are done with the next run; a reminder of an
-- appointment that is over is dropped; what was to be cleared is cleared.
select pg_temp.patch('public.sweep_billing_invoices(uuid)', array[
  [$a$where p_workspace_id is null or w.id = p_workspace_id$a$,
  $a$where (p_workspace_id is null and not public.business_at_rest(w.id)) or w.id = p_workspace_id$a$]]);
select pg_temp.patch('public.sweep_expense_schedules(uuid)', array[
  [$a$where (p_workspace_id is null or w.id = p_workspace_id)$a$,
  $a$where ((p_workspace_id is null and not public.business_at_rest(w.id)) or w.id = p_workspace_id)$a$]]);
select pg_temp.patch('public.session_room_hire_bill_tick()', array[
  [$a$where exists (select 1 from public.session_room_hires h where h.workspace_id = w.id)$a$,
  $a$where exists (select 1 from public.session_room_hires h where h.workspace_id = w.id) and not public.business_at_rest(w.id)$a$]]);
select pg_temp.patch('public.apply_due_member_term_changes(uuid)', array[
  [$a$and (p_workspace_id is null or c.workspace_id = p_workspace_id)$a$,
  $a$and ((p_workspace_id is null and not public.business_at_rest(c.workspace_id)) or c.workspace_id = p_workspace_id)$a$]]);
select pg_temp.patch('public.session_generate_ahead()', array[
  [$a$where t.retired_at is null and public.feature_effective(t.workspace_id, 'sessions')$a$,
  $a$where t.retired_at is null and public.feature_effective(t.workspace_id, 'sessions') and not public.business_at_rest(t.workspace_id)$a$]]);
select pg_temp.patch('public.business_outbox_tick()', array[
  [$a$where o.next_attempt_at <= now()$a$,
  $a$where o.next_attempt_at <= now() and not public.business_at_rest(o.workspace_id)$a$]]);
select pg_temp.patch('public.business_outbox_take(integer, uuid)', array[
  [$a$<> all (public.instance_linked_servers()) and b.next_attempt_at <= now()$a$,
  $a$<> all (public.instance_linked_servers()) and b.next_attempt_at <= now() and not public.business_at_rest(b.workspace_id)$a$],
  [$a$and (p_event_id is null or b.event_id = p_event_id)$a$,
  $a$and (p_event_id is null or b.event_id = p_event_id) and not public.business_at_rest(b.workspace_id)$a$]]);
select pg_temp.patch('public.counter_journal_sign_tick()', array[
  [$a$where e.signature = ''$a$,
  $a$where e.signature = '' and not public.business_at_rest(e.workspace_id)$a$]]);
select pg_temp.patch('public.counter_journal_unsigned_v1(integer, uuid[])', array[
  [$a$where e.signature = ''$a$,
  $a$where e.signature = '' and not public.business_at_rest(e.workspace_id)$a$]]);
select pg_temp.patch('public.einvoice_receive_tick()', array[
  [$a$where s.receiving$a$,
  $a$where s.receiving and not public.business_at_rest(s.workspace_id)$a$]]);
select pg_temp.patch('public.einvoice_receive_claim_v1(uuid, integer)', array[
  [$a$and s.last_run is distinct from p_run$a$,
  $a$and s.last_run is distinct from p_run and not public.business_at_rest(s.workspace_id)$a$]]);
select pg_temp.patch('public.invoice_originals_sweep_claim_v1(integer)', array[
  [$a$and o.created_at < now() - public.invoice_original_orphan_age()$a$,
  $a$and o.created_at < now() - public.invoice_original_orphan_age()
               and not public.business_at_rest(split_part(o.name, '/', 1)::uuid)$a$]]);
select pg_temp.patch('public.payment_reconciliation_claim_v1(integer, timestamp with time zone, integer)', array[
  [$a$where i.status = 'created'$a$,
  $a$where i.status = 'created' and not public.business_at_rest(i.workspace_id)$a$],
  [$a$and (s.last_attempt_at is null or s.last_attempt_at < p_run_started)$a$,
  $a$and (s.last_attempt_at is null or s.last_attempt_at < p_run_started) and not public.business_at_rest(s.workspace_id)$a$]]);
select pg_temp.patch('public.settlement_poll_claim_v1(text, integer, timestamp with time zone)', array[
  [$a$where c.provider = p_provider and coalesce($a$,
  $a$where c.provider = p_provider and not public.business_at_rest(c.workspace_id) and coalesce($a$],
  [$a$and public.feature_effective(p.workspace_id, 'onlinePayments')$a$,
  $a$and public.feature_effective(p.workspace_id, 'onlinePayments') and not public.business_at_rest(p.workspace_id)$a$]]);
select pg_temp.patch('public.purge_expired_field_answer_holds()', array[
  [$a$where held_until is not null and held_until <= now()$a$,
  $a$where held_until is not null and held_until <= now() and not public.business_at_rest(workspace_id)$a$]]);
select pg_temp.patch('public.take_on_values_purge()', array[
  [$a$where b.emptied_at is null$a$,
  $a$where b.emptied_at is null and not public.business_at_rest(b.workspace_id)$a$]]);
select pg_temp.patch('public.whatsapp_group_marks_purge()', array[
  [$a$where k.left_at <= now()$a$,
  $a$where not public.business_at_rest(k.workspace_id) and k.left_at <= now()$a$]]);
select pg_temp.patch('public.remote_link_secrets_purge()', array[
  [$a$where ticket_secret_id is not null$a$,
  $a$where not public.business_at_rest(workspace_id) and ticket_secret_id is not null$a$],
  [$a$where l.link_id = h.link_id$a$,
  $a$where not public.business_at_rest(h.workspace_id) and l.link_id = h.link_id$a$],
  [$a$   where ended_at < now()$a$,
  $a$   where not public.business_at_rest(workspace_id) and ended_at < now()$a$]]);

-- A message of another server is looked at only when its business does not rest. Without this the draft of an order would meet the
-- guard inside a savepoint that turns every refusal of a rule into the word "order_refused", which ends the order for good.
select pg_temp.patch('public.business_inbox_accept(text, text, jsonb, text)', array[
  [$a$  v_link := (v ->> 'link_id')::uuid;$a$,
  $a$  v_link := (v ->> 'link_id')::uuid;
  -- nothing is kept and nothing is refused: the other server sends the same message again until this business goes on
  if public.business_at_rest((select l.workspace_id from public.remote_business_links l where l.link_id = v_link)) then
    return '{"outcome": "at_rest"}';
  end if;$a$]]);

-- ── 5. the entry in the activity log ────────────────────────────────────────────────────────────────────────────────
do $types$
declare
  r record;
  v_def text;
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
    if position(quote_literal('business_rest') in v_def) = 0 then
      execute format('alter table public.%I drop constraint %I', r.table_name, r.constraint_name);
      execute format('alter table public.%I add constraint %I ', r.table_name, r.constraint_name)
        || replace(v_def, 'CHECK (', format('CHECK (%I = %L OR ', r.column_name, 'business_rest'));
    end if;
  end loop;
end
$types$;
-- BEGIN EVENT TYPE ROWS (one row per event type; a new type is one more row)
insert into public.event_type_entries (event_type, waits_for_decision, view_permissions) values
('business_rest', false, '{workspaceSettings}')
on conflict (event_type) do update
  set waits_for_decision = excluded.waits_for_decision, view_permissions = excluded.view_permissions;
-- END EVENT TYPE ROWS

-- ── 6. to rest and awake ────────────────────────────────────────────────────────────────────────────────────────────
-- What of the businesses [p_businesses] is half done: money or a document handed over whose answer is open, an import under way,
-- an open till, a server function at work. One entry a kind, with the number.
create function public.business_rest_obstacles(p_businesses uuid[])
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce(jsonb_agg(jsonb_build_object('kind', x.kind, 'count', x.n) order by x.kind collate "C"), '[]'::jsonb)
    from (select 'message_to_other_server' as kind, count(*) as n from public.business_outbox o
           where o.workspace_id = any (p_businesses) and o.state = 'sending' and o.lease_until > now()
          union all
          select 'einvoice_handed_over', count(*) from public.invoice_transmissions t
           where t.workspace_id = any (p_businesses) and t.phase in ('prepared', 'sent')
          union all
          select 'purchase_order_on_its_way', count(*) from public.purchase_order_sends s
           where s.workspace_id = any (p_businesses) and s.state = 'pending'
          union all
          select 'invoice_on_its_way', count(*) from public.invoice_email_sends e
           where e.workspace_id = any (p_businesses) and e.state = 'pending'
          union all
          select 'reminder_on_its_way', count(*) from public.reminder_intents i
           where i.workspace_id = any (p_businesses) and i.status = 'queued'
          union all
          select 'import', count(*) from public.take_on_batches b
           where b.workspace_id = any (p_businesses) and b.state in ('applying', 'undoing')
          union all
          select 'card_payment_at_the_till', count(*) from public.counter_tenders t
           where t.workspace_id = any (p_businesses) and t.state in ('requested', 'unknown')
          union all
          select 'open_till', count(*) from public.counter_till_sessions s
           where s.workspace_id = any (p_businesses) and s.state = 'open'
          union all
          select 'einvoices_being_fetched', count(*) from public.einvoice_receive_states s
           where s.workspace_id = any (p_businesses) and s.lease_until > now()
          union all
          select 'payments_being_compared', count(*) from public.payment_reconciliation_state s
           where s.workspace_id = any (p_businesses) and s.lease_until > now()
          union all
          select 'payouts_being_fetched', count(*) from public.provider_settlement_polls s
           where s.workspace_id = any (p_businesses) and s.lease_until > now()) x
   where x.n > 0
$fn$;
revoke execute on function public.business_rest_obstacles(uuid[]) from public, anon, authenticated;
comment on function public.business_rest_obstacles(uuid[]) is
  'What of these businesses is half done and has to end before they go to rest, one entry a kind with its number.';

-- The business [p_workspace_id] and its test room, which rest and wake together; refuses an id nobody has.
create function public.business_rest_rooms(p_workspace_id uuid)
returns uuid[] language plpgsql stable security definer set search_path = public as $fn$
declare
  v uuid[];
begin
  select array_agg(w.id order by w.id) into v from public.workspaces w
   where w.id = p_workspace_id or w.pair_id = (select x.pair_id from public.workspaces x where x.id = p_workspace_id);
  if not coalesce(p_workspace_id = any (v), false) then
    perform public.refuse('DKR26', jsonb_build_object('reason', 'unknown_business'), 'there is no business with this id on this server');
  end if;
  return v;
end
$fn$;
revoke execute on function public.business_rest_rooms(uuid) from public, anon, authenticated;
comment on function public.business_rest_rooms(uuid) is 'The two rooms of a business, the live one and the test one, or one when it has no other.';

-- Waits for every transaction that has written, two seconds at most, and keeps others from starting to write until the caller is
-- through. It then writes the row of each business: a transaction with an older view of the data is refused by that.
create function public.business_rest_lock(p_businesses uuid[])
returns void language plpgsql security definer set search_path = public as $fn$
begin
  perform set_config('lock_timeout', '2s', true);
  lock table public.businesses_at_rest in access exclusive mode;
  perform 1 from public.workspaces w where w.id = any (p_businesses) order by w.id for no key update;
exception when lock_not_available or deadlock_detected then
  perform public.refuse('DKR25', jsonb_build_object('reason', 'busy'), 'the server is busy just now: nothing was changed, try again in a moment');
end
$fn$;
revoke execute on function public.business_rest_lock(uuid[]) from public, anon, authenticated;
comment on function public.business_rest_lock(uuid[]) is
  'Takes the lock under which a business goes to rest or wakes, or answers DKR25 (try again) after two seconds.';

-- Writes the change into the activity log of each business and into the audit of the server.
create function public.business_rest_note(p_businesses uuid[], p_action text, p_detail jsonb)
returns void language plpgsql security definer set search_path = public as $fn$
begin
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  select m.workspace_id, 'business_rest', 'modified', m.id, m.id,
         jsonb_build_object('change', p_action, 'reason', p_detail ->> 'reason', 'since', p_detail ->> 'since'), 'applied'
    from (select distinct on (x.workspace_id) x.workspace_id, x.id from public.members x
           where x.workspace_id = any (p_businesses) and x.is_owner
           order by x.workspace_id, x.created_datetime, x.id) m;
  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'business_' || p_action, 'instance_operator:' || auth.uid(),
          p_detail || jsonb_build_object('businesses', to_jsonb(p_businesses)));
end
$fn$;
revoke execute on function public.business_rest_note(uuid[], text, jsonb) from public, anon, authenticated;
comment on function public.business_rest_note(uuid[], text, jsonb) is
  'Notes that a business went to rest or woke, in its activity log (without who and note) and in the audit of the server.';

-- Puts a business and its test room to rest. Asked again it answers the same and changes nothing.
create function public.operator_rest_business_v1(p_workspace_id uuid, p_reason text, p_note text default '')
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_rooms uuid[];
  v_left jsonb;
  v public.businesses_at_rest;
begin
  perform public.instance_operator_require(true);
  -- 'arrived' is written by the load of a copy alone: chosen here it would leave a business that nobody can wake
  if p_reason is null or p_reason not in ('moving_away', 'other') then
    perform public.refuse('DKR26', jsonb_build_object('reason', 'reason_missing'), 'say why: moving_away or other');
  end if;
  if char_length(coalesce(p_note, '')) > 500 then
    perform public.refuse('DKR26', jsonb_build_object('reason', 'note_too_long'), 'the note has at most 500 characters');
  end if;
  v_rooms := public.business_rest_rooms(p_workspace_id);
  -- looked at before the lock, so that nobody waits for the search, and once more under it, when nothing can begin any more
  v_left := public.business_rest_obstacles(v_rooms);
  if v_left = '[]'::jsonb then
    perform public.business_rest_lock(v_rooms);
    v_left := public.business_rest_obstacles(v_rooms);
  end if;
  if v_left <> '[]'::jsonb then
    perform public.refuse('DKR26', jsonb_build_object('reason', 'half_done', 'left', v_left),
                          'something of this business is half done and has to end first: '
                          || (select string_agg((e ->> 'kind') || ' (' || (e ->> 'count') || ')', ', ') from jsonb_array_elements(v_left) e));
  end if;
  select * into v from public.businesses_at_rest r where r.workspace_id = p_workspace_id;
  if v.workspace_id is null then
    perform public.business_rest_note(v_rooms, 'rested', jsonb_build_object('reason', p_reason, 'note', coalesce(p_note, ''), 'since', now()));
    update public.workspaces set name = name where id = any (v_rooms);
    insert into public.businesses_at_rest (workspace_id, rested_by, reason, note)
    select x, auth.uid(), p_reason, coalesce(p_note, '') from unnest(v_rooms) x;
    -- this transaction asks again as well
    perform set_config('deskilo.at_rest', '', true);
    select * into v from public.businesses_at_rest r where r.workspace_id = p_workspace_id;
  end if;
  return jsonb_build_object('at_rest', true, 'since', v.rested_at, 'reason', v.reason, 'businesses', to_jsonb(v_rooms));
end
$fn$;
revoke execute on function public.operator_rest_business_v1(uuid, text, text) from public, anon;
grant execute on function public.operator_rest_business_v1(uuid, text, text) to authenticated;
comment on function public.operator_rest_business_v1(uuid, text, text) is
  'For the operator of the server, with the second factor: nobody writes to this business and its test room until the operator wakes it.';

-- Wakes a business and its test room. A copy that arrived from another server starts only with the switch of its move.
create function public.operator_wake_business_v1(p_workspace_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_rooms uuid[];
  v public.businesses_at_rest;
begin
  perform public.instance_operator_require(true);
  v_rooms := public.business_rest_rooms(p_workspace_id);
  perform public.business_rest_lock(v_rooms);
  select * into v from public.businesses_at_rest r where r.workspace_id = p_workspace_id;
  if v.workspace_id is null then
    perform public.refuse('DKR26', jsonb_build_object('reason', 'not_at_rest'), 'this business is not at rest');
  end if;
  if v.reason = 'arrived' then
    perform public.refuse('DKR26', jsonb_build_object('reason', 'arrived'),
                          'this copy came from another server and has not started: it starts with the switch of its move, never by waking it');
  end if;
  delete from public.businesses_at_rest where workspace_id = any (v_rooms);
  perform set_config('deskilo.at_rest', '', true);
  update public.workspaces set name = name where id = any (v_rooms);
  perform public.business_rest_note(v_rooms, 'woken', jsonb_build_object('reason', v.reason, 'since', v.rested_at, 'rights_used', v.rights_used));
  return jsonb_build_object('at_rest', false, 'since', null, 'reason', null, 'businesses', to_jsonb(v_rooms));
end
$fn$;
revoke execute on function public.operator_wake_business_v1(uuid) from public, anon;
grant execute on function public.operator_wake_business_v1(uuid) to authenticated;
comment on function public.operator_wake_business_v1(uuid) is
  'For the operator of the server, with the second factor: the business and its test room go on. Refused for a copy that has not started.';

-- ── 7. what the operator reads ──────────────────────────────────────────────────────────────────────────────────────
-- The live room of the rooms [p_rooms], or the only one: by it the operator's page names a business.
create function public.business_rest_main_room(p_rooms uuid[])
returns uuid language sql stable security definer set search_path = public as $fn$
  select w.id from public.workspaces w where w.id = any (p_rooms) order by (w.environment = 'prod') desc, w.id limit 1
$fn$;
revoke execute on function public.business_rest_main_room(uuid[]) from public, anon, authenticated;
comment on function public.business_rest_main_room(uuid[]) is 'The live room of a business, or its only one: the operator''s page names the business by it.';

-- What is at rest on this server, the oldest first. A business and its test room are one entry; what was used in either is added up.
create function public.operator_businesses_at_rest_v1()
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  perform public.instance_operator_require(true);
  return (select coalesce(jsonb_agg(jsonb_build_object('business_id', x.main, 'name', w.name, 'since', x.since, 'reason', x.reason, 'note', x.note,
                                                       'rights_used', x.used, 'right_last_at', x.last_at) order by x.since, w.name, x.main), '[]'::jsonb)
            from (select y.main, min(y.rested_at) as since, min(y.reason) as reason, min(y.note) as note,
                         sum(y.rights_used) as used, max(y.right_last_at) as last_at
                    from (select r.*, public.business_rest_main_room(public.business_rest_rooms(r.workspace_id)) as main
                            from public.businesses_at_rest r) y
                   group by y.main) x
            join public.workspaces w on w.id = x.main);
end
$fn$;
revoke execute on function public.operator_businesses_at_rest_v1() from public, anon;
grant execute on function public.operator_businesses_at_rest_v1() to authenticated;
comment on function public.operator_businesses_at_rest_v1() is
  'For the operator of the server, with the second factor: the businesses at rest with name, since when, why, the note and how many rights were used.';

-- One business before it is put to rest, found by the number a person pasted. A number nobody has and a text that is no number
-- get the same answer.
create function public.operator_business_look_v1(p_business text)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_typed text := lower(btrim(coalesce(p_business, '')));
  v_rooms uuid[];
  v_main uuid;
begin
  perform public.instance_operator_require(true);
  if v_typed !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' then
    perform public.refuse('DKR26', jsonb_build_object('reason', 'unknown_business'), 'there is no business with this id on this server');
  end if;
  v_rooms := public.business_rest_rooms(v_typed::uuid);
  v_main := public.business_rest_main_room(v_rooms);
  return jsonb_build_object('business_id', v_main, 'name', (select w.name from public.workspaces w where w.id = v_main),
                            'has_test_room', cardinality(v_rooms) > 1, 'left', public.business_rest_obstacles(v_rooms));
end
$fn$;
revoke execute on function public.operator_business_look_v1(text) from public, anon;
grant execute on function public.operator_business_look_v1(text) to authenticated;
comment on function public.operator_business_look_v1(text) is
  'For the operator of the server, with the second factor: the name of one business, whether it has a test room and what of it is half done.';

select public.set_deskilo_schema_version(1497);
