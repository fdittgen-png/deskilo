-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A business at rest: nobody writes to it and everybody reads it. Every table of a business has the guard, only the operator puts
-- to rest and wakes, a person who leaves or is erased does not wait, and the marks of a reader are left out without an error.
-- Two transactions at once are tested in scripts/business_rest_race.sh. Rolled back.
begin;
select plan(98);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8502-%s', lpad(n::text, 12, '0'))::uuid
$f$;
-- a statement as person n, with the second factor unless p_aal says otherwise: its answer, or ERR, the code and the reason
create or replace function pg_temp.as_user(n int, p_sql text, p_aal text default 'aal2') returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', p_aal)::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || case when d like '{%' then d::jsonb ->> 'reason' end, '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
-- a statement of the server itself, as in a transaction of its own: the rows it wrote, or the code of its refusal
create or replace function pg_temp.writes(p_sql text) returns text language plpgsql as $f$
declare n bigint;
begin
  perform set_config('deskilo.at_rest', '', true), set_config('deskilo.rest_lets', '', true);
  execute p_sql;
  get diagnostics n = row_count;
  return n::text;
exception when others then return sqlstate;
end $f$;
create or replace function pg_temp.shop(p_name text) returns uuid language sql stable as $f$
  select id from public.workspaces where name = p_name and environment = 'dev'
$f$;
create or replace function pg_temp.person(p_name text, n int) returns uuid language sql stable as $f$
  select id from public.members where workspace_id = pg_temp.shop(p_name) and user_id = pg_temp.u(n)
$f$;
-- person 1 runs the server, 2 owns the business that rests, 3 the one that works on, 4 and 5 are members of the first
do $$
declare r text;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'rest-' || n || '@test.example', '', now(), now(), now()
    from generate_series(1, 6) n;
  insert into public.platform_admins (user_id) values (pg_temp.u(1));
  r := pg_temp.as_user(2, format('select public.create_workspace_once(%L, ''Rest shop'', ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', true, ''{"environmentPairs": true}'')::text', pg_temp.u(11)));
  if r like 'ERR%' then raise exception 'fixture: %', r; end if;
  r := pg_temp.as_user(3, format('select public.create_workspace_once(%L, ''Open shop'', ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', false, ''{}'')::text', pg_temp.u(12)));
  if r like 'ERR%' then raise exception 'fixture: %', r; end if;
  insert into public.members (workspace_id, user_id, status) values (pg_temp.shop('Rest shop'), pg_temp.u(4), 'active'), (pg_temp.shop('Rest shop'), pg_temp.u(5), 'active');
  update public.workspaces set feature_flags = feature_flags || '{"billingCustomers": true, "invoicing": true, "moneyTab": true, "salesOrders": true, "standaloneInvoicing": true}'
   where id = pg_temp.shop('Rest shop');
  insert into public.customer_contacts (id, workspace_id, member_id, name) values (pg_temp.u(22), pg_temp.shop('Rest shop'), pg_temp.person('Rest shop', 2), 'Con Tact');
  insert into public.payment_intents (id, workspace_id, member_id, provider, order_id, period, amount_cents, currency)
  values (pg_temp.u(24), pg_temp.shop('Rest shop'), pg_temp.person('Rest shop', 2), 'mollie', 'tr_rest', '2026-12', 1000, 'EUR');
end $$;

-- ── every table has it ──────────────────────────────────────────────────────────────────────────────────────────────
-- the tables of a business: with its column, a key to it or to such a table, or on the list of those that name it another way
create or replace function pg_temp.without_guard() returns text language sql stable as $f$
  with named as (
    select c.oid, c.relname::text as name from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r'
       and exists (select 1 from pg_attribute a where a.attrelid = c.oid and a.attname = 'workspace_id' and not a.attisdropped)),
  belongs as (
    select name from named
    union select k.conrelid::regclass::text from pg_constraint k join pg_class c on c.oid = k.conrelid and c.relnamespace = 'public'::regnamespace
           where k.contype = 'f' and k.confrelid = 'public.workspaces'::regclass
    union select k.conrelid::regclass::text from pg_constraint k join pg_class c on c.oid = k.conrelid and c.relnamespace = 'public'::regnamespace
           where k.contype = 'f' and k.confrelid in (select oid from named)
    union select unnest(public.tables_with_business_elsewhere()))
  select string_agg(b.name, ', ' order by b.name collate "C") from belongs b
   where b.name not in (select table_name from public.tables_open_at_rest())
     and (select count(*) from pg_trigger t where t.tgrelid = ('public.' || b.name)::regclass and t.tgenabled = 'O'
             and t.tgname in ('zy_rest_insert', 'zy_rest_update', 'zy_rest_delete', 'zy_rest_truncate')) <> 4
$f$;
select is(pg_temp.without_guard(), null,
  'every table of a business has the four guards: call ensure_system_columns, or name it in tables_with_business_elsewhere or tables_open_at_rest');
create table public.rest_probe (id uuid primary key default gen_random_uuid(), workspace_id uuid not null references public.workspaces(id) on delete cascade, note text);
select is(pg_temp.without_guard(), 'rest_probe', 'a new table without it is named');
do $$ begin perform public.ensure_system_columns('rest_probe'); end $$;
select is(pg_temp.without_guard(), null, 'the system columns bring the guard along');
select is((select string_agg(x, ', ') from (select table_name as x from public.tables_open_at_rest() union all select unnest(public.tables_with_business_elsewhere())) t
            where to_regclass('public.' || x) is null), null, 'the two lists name only tables that are there');
select is((select string_agg(t.proname, ', ' order by t.proname collate "C") from pg_proc t
            where t.pronamespace = 'public'::regnamespace and t.prosrc ~ 'deskilo\.(at_rest|rest_lets)' and t.prosrc ~* 'set_config'),
  'business_back_rest, business_card_follows_the_move, business_move_start, business_move_wake, business_moved_keys_go, business_moved_lets, business_moved_settled, business_moved_tell, business_old_records_begin, business_outbox_take, business_records_piece, business_rest_guard, customer_contact_erase_v1, erase_my_membership, leave_workspace, operator_rest_business_v1, operator_show_business_v1, operator_wake_business_v1, rest_lets_migration, rest_lets_nobody, rest_lets_person, shown_business_ends',
  'only these functions set what the guard remembers');
select is((select string_agg(p.oid::regprocedure::text, ', ') from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname in ('public', 'graphql_public') and (p.proname = 'set_config'
              or exists (select 1 from regexp_matches(p.prosrc, '(?:set_config\s*\(\s*)([^\s])', 'gi') m where m[1] <> ''''))),
  null, 'no function sets a setting whose name comes from its caller, so nobody signed in reaches the remembered answer');
select is((select string_agg(r || ' ' || p, ', ') from unnest(array['anon', 'authenticated']) r, unnest(array['select', 'insert', 'update', 'delete']) p
            where has_table_privilege(r, 'public.businesses_at_rest', p)), null, 'nobody signed in reads or writes the table itself');

-- ── who may, and what is refused ────────────────────────────────────────────────────────────────────────────────────
create or replace function pg_temp.rest(n int, p_shop text default 'Rest shop', p_reason text default 'moving_away', p_aal text default 'aal2') returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.operator_rest_business_v1(%L, %L, ''to the new house'') ->> ''at_rest''', pg_temp.shop(p_shop), p_reason), p_aal)
$f$;
create or replace function pg_temp.wake(n int, p_aal text default 'aal2') returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.operator_wake_business_v1(%L) ->> ''at_rest''', pg_temp.shop('Rest shop')), p_aal)
$f$;
select is(pg_temp.rest(2), 'ERR P0001', 'the owner of the business does not put it to rest');
select is(pg_temp.rest(1, 'Rest shop', 'moving_away', 'aal1'), 'ERR P0001', 'nor the operator without the second factor');
select is(pg_temp.rest(1, 'Rest shop', 'holiday'), 'ERR DKR26 reason_missing', 'the reason is one of two');
select is(pg_temp.rest(1, 'Rest shop', 'arrived'), 'ERR DKR26 reason_missing', 'and nobody says that a business arrived: the load of a copy writes that');
-- what the operator reads: all that rests, and one business before it is put to rest
create or replace function pg_temp.list(n int default 1, p_aal text default 'aal2') returns text language sql as $f$
  select pg_temp.as_user(n, 'select public.operator_businesses_at_rest_v1()::text', p_aal)
$f$;
create or replace function pg_temp.look(p_id text, n int default 1, p_aal text default 'aal2') returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.operator_business_look_v1(%L)::text', p_id), p_aal)
$f$;
-- the live room of a shop, by which the operator's list names it
create or replace function pg_temp.live(p_name text) returns uuid language sql stable as $f$
  select w.id from public.workspaces w, public.workspaces d
   where d.id = pg_temp.shop(p_name) and (w.id = d.id or w.pair_id = d.pair_id) order by (w.environment = 'prod') desc limit 1
$f$;
select is(pg_temp.list(2), 'ERR P0001', 'the owner of a business does not read what rests');
select is(pg_temp.list(1, 'aal1'), 'ERR P0001', 'nor the operator without the second factor');
select is(pg_temp.list(), '[]', 'nothing rests');
select is(pg_temp.look(pg_temp.shop('Rest shop')::text, 2), 'ERR P0001', 'the owner of a business does not look');
select is(pg_temp.look(pg_temp.shop('Rest shop')::text, 1, 'aal1'), 'ERR P0001', 'nor the operator without the second factor');
select is(pg_temp.look(pg_temp.u(99)::text), 'ERR DKR26 unknown_business', 'a number nobody has');
select is(pg_temp.look('Rest shop'), 'ERR DKR26 unknown_business', 'what is no number at all gets the same answer');
select is(pg_temp.look(null), 'ERR DKR26 unknown_business', 'and so does nothing');
select is(pg_temp.look(' ' || pg_temp.shop('Rest shop') || ' ')::jsonb,
  jsonb_build_object('business_id', pg_temp.live('Rest shop'), 'name', (select name from public.workspaces where id = pg_temp.live('Rest shop')), 'has_test_room', true, 'left', '[]'::jsonb),
  'the look names the business, says that it has a test room, and nothing else');
select is(pg_temp.look(pg_temp.live('Rest shop')::text), pg_temp.look(pg_temp.shop('Rest shop')::text), 'either room is the same business');
select is(pg_temp.look(pg_temp.shop('Open shop')::text)::jsonb ->> 'has_test_room', 'false', 'a business of one room has no test room');
select is(pg_temp.rest(1, 'No such shop'), 'ERR DKR26 unknown_business', 'an id nobody has');
select is(pg_temp.wake(1), 'ERR DKR26 not_at_rest', 'nothing to wake');
insert into public.take_on_batches (workspace_id, kind, file_name, sha256, state) values (pg_temp.shop('Rest shop'), 'items', 'a.csv', repeat('a', 64), 'applying');
select is(pg_temp.rest(1), 'ERR DKR26 half_done', 'an import under way is waited for');
select is(public.business_rest_obstacles(array[pg_temp.shop('Rest shop')]), '[{"kind": "import", "count": 1}]', 'and it is named with its number');
select is(pg_temp.look(pg_temp.live('Rest shop')::text)::jsonb -> 'left', '[{"kind": "import", "count": 1}]', 'the look names it before anybody asks for the rest');
update public.take_on_batches set state = 'applied' where workspace_id = pg_temp.shop('Rest shop');

insert into public.member_notes (id, workspace_id, from_member_id, to_member_id, body)
values (pg_temp.u(21), pg_temp.shop('Rest shop'), pg_temp.person('Rest shop', 2), pg_temp.person('Rest shop', 4), 'Hello');
insert into public.rest_probe (workspace_id, note) values (pg_temp.shop('Rest shop'), 'here'), (pg_temp.shop('Open shop'), 'there');
select is(pg_temp.rest(1), 'true', 'the operator puts it to rest');
select is(pg_temp.rest(1), 'true', 'asked again it answers the same');
select is((select count(*)::int from public.businesses_at_rest), 2, 'the live room and the test room rest');
select is((select string_agg((e - 'since')::text || ' ' || (e ->> 'since' is not null), '; ') from jsonb_array_elements(pg_temp.list()::jsonb) e),
  (jsonb_build_object('business_id', pg_temp.live('Rest shop'), 'name', (select name from public.workspaces where id = pg_temp.live('Rest shop')), 'reason', 'moving_away',
     'note', 'to the new house', 'rights_used', 0, 'right_last_at', null))::text || ' true', 'the list has one entry for both rooms, with the note');
select is((select count(*)::int || ' ' || min(payload ->> 'reason') || ' ' || bool_or(payload::text ~ 'new house') from public.events where type = 'business_rest' and payload ->> 'change' = 'rested'),
  '2 moving_away false', 'the activity log of both rooms says it once, without the note');
select is((select count(*)::int || ' ' || min(detail ->> 'note') from public.database_authority_audit where action = 'business_rested'),
  '1 to the new house', 'the audit of the server has who and the note, once');
select is(pg_temp.as_user(4, format('select (public.business_rest_v1(%L) - ''since'')::text', pg_temp.shop('Rest shop'))),
  '{"reason": "moving_away", "at_rest": true}', 'a member reads whether and why, not by whom and no note');
select is(pg_temp.as_user(3, format('select public.business_rest_v1(%L)::text', pg_temp.shop('Rest shop'))), 'ERR DKN01', 'a stranger reads nothing of it');

-- ── writing ─────────────────────────────────────────────────────────────────────────────────────────────────────────
create or replace function pg_temp.on(p_shop text, p_sql text) returns text language sql as $f$ select pg_temp.writes(format(p_sql, pg_temp.shop(p_shop))) $f$;
select is(pg_temp.on('Rest shop', 'insert into public.rest_probe (workspace_id) values (%L)'), 'DKR24', 'no new row');
select is(pg_temp.on('Rest shop', 'update public.rest_probe set note = ''x'' where workspace_id = %L'), 'DKR24', 'no change');
select is(pg_temp.on('Rest shop', 'delete from public.rest_probe where workspace_id = %L'), 'DKR24', 'nothing taken away');
select is(pg_temp.writes('truncate public.rest_probe'), 'DKR24', 'no table of a business is emptied');
select is(pg_temp.on('Rest shop', 'update public.workspaces set name = ''Other'' where id = %L'), 'DKR24', 'not the business itself');
select is(pg_temp.on('Rest shop', 'update public.workspaces set name = ''Other'' where environment <> ''dev'' and pair_id = (select pair_id from public.workspaces where id = %L)'), 'DKR24', 'nor its test room');
select is(pg_temp.on('Rest shop', 'delete from public.workspaces where id = %L'), 'DKR24', 'it is not deleted');
select is(pg_temp.on('Open shop', 'insert into public.rest_probe (workspace_id) values (%L)'), '1', 'the other business works on');
select is(pg_temp.on('Open shop', 'update public.rest_probe set note = ''x'' where workspace_id = %L'), '2', 'with every row');
select is(pg_temp.writes(format('with a as (insert into public.rest_probe (workspace_id) values (%L), (%L)) select 1', pg_temp.shop('Open shop'), pg_temp.shop('Rest shop'))),
  'DKR24', 'a row of the other business before it opens nothing');
select is(pg_temp.writes(format('update public.rest_probe set workspace_id = %L where workspace_id = %L', pg_temp.shop('Rest shop'), pg_temp.shop('Open shop'))), 'DKR24', 'no row moves into it');
select is(pg_temp.writes(format('update public.rest_probe set workspace_id = %L where workspace_id = %L', pg_temp.shop('Open shop'), pg_temp.shop('Rest shop'))), 'DKR24', 'nor out of it');
-- the business stands behind a parent
select is(pg_temp.writes(format('insert into public.member_employment (member_id, employed) values (%L, true)', pg_temp.person('Rest shop', 4))), 'DKR24', 'behind a member');
select is(pg_temp.writes(format('insert into public.message_stars (message_kind, message_id, user_id) values (''member_note'', %L, %L)', pg_temp.u(21), pg_temp.u(4))), 'DKR24', 'behind a message');
select is(public.businesses_of_row('interworkspace_orders', jsonb_build_object('workspace_id', pg_temp.u(31), 'buyer_workspace_id', pg_temp.u(32))),
  array[pg_temp.u(31), pg_temp.u(32)], 'what stands between two businesses belongs to both');
select is(pg_temp.as_user(2, format('update public.workspaces set name = ''Other'' where id = %L returning name', pg_temp.shop('Rest shop'))), 'ERR DKR24 at_rest', 'a person signed in is told so');

-- ── from outside ────────────────────────────────────────────────────────────────────────────────────────────────────
-- the provider is not told that all is well, so it says the same again
create or replace function pg_temp.paid() returns text language sql as $f$
  select pg_temp.writes('select public.settle_online_payment(''mollie'', ''tr_rest'', ''tr_rest'', 1000)') $f$;
select is(pg_temp.paid(), 'DKR24', 'a payment that comes in at rest is not taken');
select is(pg_temp.writes('select public.mark_payment_failed(''mollie'', ''tr_rest'')'), 'DKR24', 'nor one that failed');
select is((select status from public.payment_intents where order_id = 'tr_rest'), 'created', 'it stays open, so the reconciliation asks for it as well');

-- ── reading ─────────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.on('Rest shop', 'insert into public.data_access_log (workspace_id, actor_member_id, subject_member_id, category) select workspace_id, id, id, ''profile'' from public.members where workspace_id = %L limit 1'),
  '1', 'the record of who read is written');
select is(pg_temp.on('Rest shop', 'update public.data_access_log set category = ''other'' where workspace_id = %L'), 'DKR24', 'and nobody changes it');
select is(pg_temp.on('Rest shop', 'delete from public.data_access_log where workspace_id = %L'), 'DKR24', 'nor takes it away');
select is(pg_temp.as_user(2, format('select (public.record_workspace_export(%L, repeat(''a'', 64), 3)).row_count::text', pg_temp.shop('Rest shop'))), '3', 'who takes a copy gets it');
select is((select count(*)::int from public.workspace_recovery_evidence where workspace_id = pg_temp.shop('Rest shop')), 1, 'and it is on record');
-- what may come in like this is only added to, by the server alone, and writes nothing else
select is((select string_agg(t || ' ' || what, ', ' order by t, what) from unnest(public.records_of_access_at_rest()) t, lateral (
    select 'is not there' as what where to_regclass('public.' || t) is null
    union all select 'is written by ' || r from unnest(array['anon', 'authenticated']) r, unnest(array['insert', 'update', 'delete', 'truncate']) x
               where has_table_privilege(r, 'public.' || t, x)
    union all select 'is changed by ' || p.proname from pg_proc p where p.pronamespace = 'public'::regnamespace
               and p.prosrc ~* ('(update|delete from|truncate)\s+(only\s+)?(public\.)?' || t || '\M')
    union all select 'has a trigger that writes: ' || g.tgname from pg_trigger g join pg_proc p on p.oid = g.tgfoid
               where g.tgrelid = ('public.' || t)::regclass and not g.tgisinternal
                 and p.prosrc ~* '(insert into|update public|delete from|http_post|pg_notify|perform public\.(?!refuse))') w), null,
  'the records of access are only added to and touch nothing else');
select is((select string_agg(t, ', ') from unnest(public.records_of_access_at_rest()) t where cardinality(public.read_marks_at_rest(t)) > 0), null,
  'none of them is left out quietly');
select is(pg_temp.writes(format('update public.member_notes set read_at = now() where id = %L', pg_temp.u(21))), '0', 'and so is the mark that a message was read');
select is(pg_temp.writes(format('update public.member_notes set read_at = now(), body = ''Other'' where id = %L', pg_temp.u(21))), 'DKR24', 'but not a changed text beside the mark');
select is(pg_temp.as_user(4, format('select body from public.member_notes where id = %L', pg_temp.u(21))), 'Hello', 'a member reads');

select is((select string_agg(t || '.' || m, ', ') from (select c.relname::text as t, unnest(public.read_marks_at_rest(c.relname::text)) as m from pg_class c
             where c.relnamespace = 'public'::regnamespace and c.relkind = 'r') x
            where m <> '*' and not exists (select 1 from information_schema.columns i where i.table_schema = 'public' and i.table_name = x.t and i.column_name = x.m)),
  null, 'the marks name only columns that are there');
-- ── the right of a person ───────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.as_user(3, format('select public.leave_workspace(%L)::text', pg_temp.shop('Rest shop'))), '', 'a stranger who leaves gets the answer a stranger always gets');
select is((select max(rights_used) || ' ' || (max(right_last_at) is not null) from public.businesses_at_rest), '0 false', 'and counts for nothing');
select is(pg_temp.as_user(3, format('select public.erase_my_membership(%L)::text', pg_temp.shop('Rest shop'))), 'ERR DKK28', 'a stranger erases nothing');
select is(pg_temp.as_user(2, format('select public.customer_contact_erase_v1(%L, %L, %L)::text', pg_temp.shop('Rest shop'), gen_random_uuid(), gen_random_uuid())), 'ERR DKQ06', 'a contact that is not there is unknown, as ever');
select is((select max(rights_used) from public.businesses_at_rest), 0, 'neither is counted');
-- a sign-in deleted in the dashboard of the database takes the rows of that person along
select is(pg_temp.writes(format('delete from auth.users where id = %L', pg_temp.u(4))), 'DKR24', 'the sign-in of a member is not deleted while the business rests');
select is(pg_temp.as_user(4, format('select public.leave_workspace(%L)::text', pg_temp.shop('Rest shop'))), '', 'a person leaves');
select throws_ok(format('insert into public.rest_probe (workspace_id) values (%L)', pg_temp.shop('Rest shop')), 'DKR24', null, 'the next write of the same transaction is refused');
select is(pg_temp.as_user(4, format('select public.leave_workspace(%L)::text', pg_temp.shop('Rest shop'))), '', 'leaving twice is no error');
do $$ begin perform set_config('deskilo.at_rest', '', true), set_config('deskilo.rest_lets', '', true); end $$;
select is(pg_temp.as_user(5, format('select public.erase_my_membership(%L)::text', pg_temp.shop('Rest shop'))), '', 'a person is erased');
select throws_ok(format('insert into public.rest_probe (workspace_id) values (%L)', pg_temp.shop('Rest shop')), 'DKR24', null, 'and that opens nothing for later either');
do $$ begin perform set_config('deskilo.at_rest', '', true), set_config('deskilo.rest_lets', '', true); end $$;
select is((select string_agg(pg_temp.as_user(2, format('select public.customer_contact_erase_v1(%L, %L, %L) ->> ''erased''', pg_temp.shop('Rest shop'), pg_temp.u(23), pg_temp.u(22))), ' ') from generate_series(1, 2)),
  'true true', 'a contact is erased, and the same call sent again gets the same answer');
select throws_ok(format('insert into public.rest_probe (workspace_id) values (%L)', pg_temp.shop('Rest shop')), 'DKR24', null, 'and opens nothing for later');
select is((select string_agg(status, ' ') from public.members where id in (pg_temp.person('Rest shop', 4), pg_temp.person('Rest shop', 5))), 'exited exited', 'both are gone');
select is((select max(rights_used) || ' ' || (max(right_last_at) is not null) from public.businesses_at_rest), '3 true', 'each counted once with the time, without a name');
select is((select string_agg((e ->> 'rights_used') || ' ' || (e ->> 'right_last_at' is not null), '; ') from jsonb_array_elements(pg_temp.list()::jsonb) e), '3 true', 'and the operator reads how often and when last');
select is(pg_temp.writes(format('delete from auth.users where id = %L', pg_temp.u(5))), 'DKR24', 'nor that of a person who was erased there: their row is still with the business');
select is((select count(*)::int from auth.users where id in (pg_temp.u(4), pg_temp.u(5))), 2, 'both sign-ins are there as before');
select is(pg_temp.writes(format('delete from auth.users where id = %L', pg_temp.u(6))), '1', 'the sign-in of a person who has nothing to do with it goes');
select is(pg_temp.on('Rest shop', 'insert into public.rest_probe (workspace_id) values (%L)'), 'DKR24', 'and the business still rests');

-- ── awake ───────────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.wake(2), 'ERR P0001', 'the owner does not wake it');
select is(pg_temp.wake(1, 'aal1'), 'ERR P0001', 'nor the operator without the second factor');
update public.businesses_at_rest set reason = 'arrived';
select is(pg_temp.list()::jsonb #>> '{0,reason}', 'arrived', 'the list says that a copy arrived');
select is(pg_temp.wake(1), 'ERR DKR26 arrived', 'a copy that has not started is not started this way');
update public.businesses_at_rest set reason = 'moving_away';
select is(pg_temp.wake(1), 'false', 'the operator wakes it');
select is((select count(*)::int from public.businesses_at_rest), 0, 'both rooms');
select is(pg_temp.list(), '[]', 'and the list is empty again');
select is(pg_temp.writes(format('delete from auth.users where id = %L', pg_temp.u(5))), '1', 'the sign-in is deleted now');
select is(pg_temp.on('Rest shop', 'update public.rest_probe set note = ''again'' where workspace_id = %L'), '1', 'it is written again');
select is(pg_temp.paid() || ' ' || pg_temp.paid(), '1 1', 'the payment comes again, and once more');
select is((select count(*) || ' ' || sum(l.amount_cents) from public.ledger_entries l where l.workspace_id = pg_temp.shop('Rest shop')), '1 1000', 'and is booked once');
select is((select count(*)::int from public.events where type = 'business_rest' and payload ->> 'change' = 'woken'), 2, 'the activity log says it went on');
select is((select count(*)::int from public.database_authority_audit where action = 'business_woken'), 1, 'and so does the audit of the server');
select * from finish();
rollback;
