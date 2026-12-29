-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The people of a business that moved confirm who they are. One database plays both servers: "Go shop" leaves it and makes the codes,
-- "New shop" with its live room "New live" came from another one and takes them. What two calls at once do, and the whole
-- way over two servers, is in scripts/business_move_switch_check.sh. Rolled back.
begin;
select no_plan();

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8509-%s', lpad(n::text, 12, '0'))::uuid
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
create or replace function pg_temp.shop(p_name text) returns uuid language sql stable as $f$
  select id from public.workspaces where name = p_name
$f$;
-- a step of the tool: what it answers under p_key, or the reason of its refusal
create or replace function pg_temp.said(p jsonb, p_key text) returns text language sql immutable as $f$
  select coalesce('no: ' || (p ->> 'reason'), p ->> p_key)
$f$;
create temp table keep (name text primary key, v text);
create or replace function pg_temp.kept(p_name text) returns text language sql stable as $f$ select v from pg_temp.keep where name = p_name $f$;


-- a row of p_table, whatever its rules want filled besides p_given
create or replace function pg_temp.made(p_table text, p_given jsonb) returns void language plpgsql as $f$
declare v jsonb;
begin
  select jsonb_object_agg(a.attname, case when t.typname = 'uuid' then to_jsonb(gen_random_uuid()) when t.typname in ('int2', 'int4', 'int8', 'numeric') then '1'
           when t.typname = 'jsonb' then '{}' when t.typname = 'bool' then 'false' when t.typname in ('timestamptz', 'date') then to_jsonb(now())
           when t.typcategory = 'A' then '[]' else to_jsonb('word'::text) end) into v
    from pg_attribute a join pg_type t on t.oid = a.atttypid
   where a.attrelid = format('public.%I', p_table)::regclass and a.attnum > 0 and not a.attisdropped and a.attnotnull and not a.atthasdef and a.attidentity = '';
  select coalesce(v, '{}') || coalesce(jsonb_object_agg(g.key, g.value), '{}') into v
    from jsonb_each(p_given || jsonb_build_object('company_id', coalesce(p_given -> 'workspace_id', p_given -> 'space_id'))) g
    join pg_attribute a on a.attrelid = format('public.%I', p_table)::regclass and a.attname = g.key;
  execute format('insert into public.%1$I (%2$s) select %2$s from jsonb_populate_record(null::public.%1$I, $1)', p_table,
                 (select string_agg(quote_ident(k), ', ') from jsonb_object_keys(v) k)) using v;
exception when others then raise exception 'made %: % %', p_table, sqlstate, sqlerrm;
end $f$;
-- what person n is told for a code: yes, or the refusal with its reason and its day
create or replace function pg_temp.conf(n int, p_code text) returns text language sql as $f$
  select coalesce(r ->> 'refused' || ' ' || (r ->> 'reason') || coalesce(' ' || (r ->> 'day'), ''), 'yes ' || (r ->> 'name'))
    from (select pg_temp.as_user(n, format('select public.business_move_confirm_v1(%L)::text', p_code))::jsonb as r) x
$f$;

-- person 1 runs the server, 2 owns Go shop with 4 (active), 5 (paused) and 6 (waits for admission); 7 is nobody there; 3 owns New shop.
-- 14, 15, 16 and 17 are accounts on the new server
do $$
declare r text; p text[];
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'confirm-' || n || '@test.example', '', now(), now(), now()
    from generate_series(1, 19) n;
  insert into public.platform_admins (user_id) values (pg_temp.u(1));
  foreach p slice 1 in array array[['2', 'Go shop', '31'], ['3', 'New shop', '32'], ['3', 'New live', '33'], ['7', 'Other shop', '34']] loop
    r := pg_temp.as_user(p[1]::int, format('select public.create_workspace_once(%L, %L, ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', false, ''{}'')::text', pg_temp.u(p[3]::int), p[2]));
    if r like 'ERR%' then raise exception 'fixture: %', r; end if;
  end loop;
  insert into public.members (workspace_id, user_id, status) values (pg_temp.shop('Go shop'), pg_temp.u(4), 'active'), (pg_temp.shop('Go shop'), pg_temp.u(5), 'paused'),
    (pg_temp.shop('Go shop'), pg_temp.u(6), 'pending');
end $$;

-- ── the old server ──────────────────────────────────────────────────────────────────────────────────────────────────
insert into keep values ('pass', pg_temp.as_user(1, 'select public.operator_move_pass_v1() ->> ''pass'''));
insert into keep values ('agreed', pg_temp.as_user(2, format('select public.business_move_agree_v1(%L, %L) ->> ''address''', pg_temp.shop('Go shop'),
  jsonb_build_object('format', 1, 'place', pg_temp.u(70), 'business', pg_temp.shop('Go shop'), 'server', pg_temp.u(80), 'address', 'https://new.example',
                     'key', 'publishable', 'name', 'New house', 'country', 'DE', 'hand_back', public.business_move_print('the way back')))));
insert into keep values ('rests', pg_temp.as_user(1, format('select public.operator_rest_business_v1(%L, ''moving_away'') ->> ''reason''', pg_temp.shop('Go shop'))));
update public.businesses_at_rest set rested_at = now() - interval '121 minutes';
create or replace function pg_temp.last_copy() returns jsonb language sql as $f$
  select public.business_move_last_copy(pg_temp.kept('pass'), pg_temp.shop('Go shop'), pg_temp.u(70))
$f$;
create or replace function pg_temp.code_of(n int) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.business_move_code_v1(%L) ->> ''code''', pg_temp.shop('Go shop')))
$f$;
insert into keep values ('first', pg_temp.last_copy()::text);
create temp table first_codes as select user_id, code from public.business_move_codes;
grant select on first_codes to public;
select is((select count(*)::int from first_codes where code ~ '^[0-9a-f]{32}$'), 4, 'the last copy makes a code of 128 bits for each member with a sign-in');
select is((select count(distinct code)::int from first_codes), 4, 'each one another');
insert into keep values ('second', pg_temp.last_copy()::text);
select is((select count(*)::int from first_codes f join public.business_move_codes c using (code)), 0, 'a second last copy makes new ones, the older are gone');
select is((pg_temp.kept('second')::jsonb) -> 'people', (select jsonb_object_agg(m.id, encode(sha256(convert_to(c.code, 'UTF8')), 'hex'))
  from public.members m join public.business_move_codes c using (user_id) where m.workspace_id = pg_temp.shop('Go shop')), 'the copy gets the SHA-256 of each, by the member');
select is((select count(*)::int from public.business_move_codes c where pg_temp.kept('second') like '%' || c.code || '%'), 0, 'and no code');
select is((select count(*)::int from unnest(array['anon', 'authenticated', 'service_role']) r, unnest(array['business_move_codes', 'business_move_tries']) t
            where has_table_privilege(r, 'public.' || t, 'select')), 0, 'no role of the app reads the codes or the tries');
select is(pg_temp.code_of(4), 'ERR DKR33 no_code', 'nobody reads a code before the server let the business go');
insert into keep values ('copied', public.business_move_copied(pg_temp.shop('Go shop'), pg_temp.u(70), pg_temp.kept('second')::jsonb ->> 'release', repeat('a', 64), 12, 3)::text);
savepoint before_waking;
select is(pg_temp.as_user(1, format('select public.operator_wake_business_v1(%L) ->> ''at_rest''', pg_temp.shop('Go shop'))), 'false', 'waking the business');
select is((select count(*)::int from public.business_move_codes), 0, 'takes its codes away');
rollback to savepoint before_waking;
insert into keep values ('gone', public.business_move_let_go(pg_temp.kept('pass'), jsonb_build_object('format', 1, 'business', pg_temp.shop('Go shop'), 'place', pg_temp.u(70),
  'server', pg_temp.u(80), 'copy', repeat('a', 64), 'release', pg_temp.kept('second')::jsonb ->> 'release', 'rows', 12, 'files', 3))::text);
select is((pg_temp.kept('gone')::jsonb) ->> 'again', 'false', 'the server lets go');
select is(pg_temp.code_of(4), (select code from public.business_move_codes where user_id = pg_temp.u(4)), 'a member reads the own code');
select is(pg_temp.code_of(6), (select code from public.business_move_codes where user_id = pg_temp.u(6)), 'and so does who waits for admission');
select is(pg_temp.code_of(5), 'ERR DKR34 paused', 'a paused member gets none');
select is(pg_temp.code_of(7), 'ERR DKN01', 'nor does a stranger');
select is(pg_temp.as_user(7, format('select public.business_move_code_v1(%L)::text', pg_temp.u(99))), 'ERR DKN01', 'in the same words as for a number nobody has');
select is(pg_temp.as_user(4, 'select code from public.business_move_codes limit 1') like 'ERR 42501%', true, 'the table itself is closed');
savepoint before_the_way_back;
select is(public.business_move_wake(pg_temp.kept('pass'), pg_temp.shop('Go shop'), pg_temp.u(70), 'the way back') ->> 'again', 'false', 'after a hand-back');
select is(pg_temp.code_of(4), 'ERR DKR33 no_code', 'nobody reads a code');
select is((select count(*)::int from public.business_move_codes), 0, 'and there is none');
rollback to savepoint before_the_way_back;

-- ── the new server ──────────────────────────────────────────────────────────────────────────────────────────────────
-- u(41) is the move; u(54), u(55), u(56), u(57), u(58) are sign-ins of the old server, their codes are code4 to code8. 4 is in both rooms.
set local session_replication_role = replica;
update public.workspaces set environment = 'prod', pair_id = pg_temp.u(50) where id = pg_temp.shop('New live');
update public.workspaces set pair_id = pg_temp.u(50) where id = pg_temp.shop('New shop');
insert into public.members (id, workspace_id, company_id, status, is_admin, managed_name, person_id)
select pg_temp.u(m.id), pg_temp.shop(m.shop), pg_temp.shop(m.shop), m.status, m.is_admin, m.name, gen_random_uuid()
  from (values (104, 'New live', 'active', true, 'Anna Old'), (114, 'New shop', 'active', true, 'Anna Old'), (105, 'New shop', 'paused', false, 'Ben Old'),
               (106, 'New shop', 'pending', false, 'Cleo Old'), (107, 'New shop', 'active', false, 'Dan Old'), (108, 'New shop', 'exited', false, 'Eva Old')) m(id, shop, status, is_admin, name);
insert into public.directory_people (id) select person_id from public.members where id = any (array(select pg_temp.u(n) from generate_series(104, 114) n));
insert into public.managed_identities (member_id, workspace_id, company_id, identity) values
  (pg_temp.u(104), pg_temp.shop('New live'), pg_temp.shop('New live'), '{"first_name": "Anna", "last_name": "Old", "street": "Old street 1", "postal_code": "75001", "city": "Paris", "country_code": "FR"}'),
  (pg_temp.u(114), pg_temp.shop('New shop'), pg_temp.shop('New shop'), '{"first_name": "Anna", "last_name": "Old"}'),
  (pg_temp.u(106), pg_temp.shop('New shop'), pg_temp.shop('New shop'), '{"first_name": "Cleo", "last_name": "Old", "street": "Old street 3", "postal_code": "75003", "city": "Paris", "country_code": "FR"}');
set local session_replication_role = origin;
insert into public.business_moves (id, workspace_id, from_server, copy_fingerprint)
select pg_temp.u(41), pg_temp.shop(s), pg_temp.u(80), repeat('a', 64) from unnest(array['New shop', 'New live']) s;
insert into public.moved_people (move_id, workspace_id, old_user_id, member_id, code_print, new_user_id, confirmed_at)
select pg_temp.u(41), pg_temp.shop(p.shop), pg_temp.u(p.old), pg_temp.u(p.member), public.business_move_print('code' || (p.old - 50)), p.here, p.at
  from (values ('New live', 54, 104, null::uuid, null::timestamptz), ('New shop', 54, 114, null, null), ('New shop', 55, 105, null, null), ('New shop', 56, 106, null, null),
               ('New shop', 57, 107, null, null), ('New shop', 58, 108, null, null)) p(shop, old, member, here, at);
insert into public.moved_people (move_id, workspace_id, old_user_id, member_id, code_print, new_user_id, confirmed_at)
select pg_temp.u(41), m.workspace_id, pg_temp.u(53), m.id, public.business_move_print('code3'), pg_temp.u(3), now() from public.members m where m.user_id = pg_temp.u(3) and m.is_owner;

set local session_replication_role = replica;
-- a record for each column that is filled, in the business and in another one, and the line that says who stood there
create temp table filled as
select l.table_name, l.column_name, coalesce(l.key_name, 'id') as key_name, s.shop, gen_random_uuid() as id
  from public.business_move_people_columns() l cross join (values ('New shop'), ('Other shop')) s(shop) where l.how = 'fills';
insert into public.member_notes (id, workspace_id, company_id, from_member_id, to_member_id, body)
select pg_temp.u(200 + s.n), pg_temp.shop(s.shop), pg_temp.shop(s.shop), m.id, m.id, 'note' from (values (1, 'New shop'), (2, 'Other shop')) s(n, shop)
  join public.members m on m.workspace_id = pg_temp.shop(s.shop) and m.is_owner;
do $$
declare f record;
begin
  perform pg_temp.made('space_inquiries', jsonb_build_object('id', pg_temp.u(210 + n), 'workspace_id', pg_temp.shop(s))) from (values (1, 'New shop'), (2, 'Other shop')) x(n, s);
  -- what these records hang on: a key is asked again when its row is changed in the transaction that made it
  perform pg_temp.made('invoices', jsonb_build_object('id', f0.id, 'number', f0.id, 'workspace_id', pg_temp.shop(f0.shop), 'member_id', (select m.id from public.members m where m.workspace_id = pg_temp.shop(f0.shop) and m.is_owner)))
     from filled f0 where f0.table_name = 'invoice_dunning_holds';
  perform pg_temp.made('events', jsonb_build_object('type', 'expense', 'action', 'created', 'status', 'pending', 'id', f0.id, 'workspace_id', pg_temp.shop(f0.shop))) from filled f0 where f0.table_name like 'workspace_application%';
  insert into public.directory_people (id) select f0.id from filled f0 where f0.table_name = 'members';
  for f in select * from filled loop
    perform pg_temp.made(f.table_name, jsonb_strip_nulls(jsonb_build_object(f.key_name, f.id, 'invoice_id', f.id, 'event_id', f.id, 'person_id', f.id, 'workspace_id', pg_temp.shop(f.shop), 'company_id', pg_temp.shop(f.shop),
        'space_id', pg_temp.shop(f.shop), 'inquiry_id', pg_temp.u(case f.shop when 'New shop' then 211 else 212 end), 'message_id', pg_temp.u(case f.shop when 'New shop' then 201 else 202 end)))
      || case f.table_name
           when 'invoice_dunning_holds' then '{"reason": "other"}'
           when 'national_channel_authorisations' then jsonb_build_object('country_code', 'IT', 'channel', 'it_sdi', 'connection', repeat('a', 64))
           when 'provider_settlement_reviews' then '{"provider": "stripe", "reason": "costs_changed"}'
           when 'workspace_recovery_evidence' then jsonb_build_object('sha256', repeat('a', 64))
           when 'members' then '{"status": "active", "managed_name": "Child"}'
           when 'guest_participations' then jsonb_build_object('guest_user_id', pg_temp.u(3), 'status', 'confirmed', 'ends_at', now() + interval '1 hour')
           when 'message_events' then '{"message_kind": "member_note", "event": "forwarded"}'
           when 'retention_holds' then case f.column_name when 'released_by' then '{"released_at": "2026-01-01", "release_reason": "over"}' else '{}' end::jsonb
           when 'rights_requests' then '{"kind": "access", "status": "received", "identity_check": "authenticated_session"}'
           else '{}' end::jsonb);
  end loop;
end $$;
set local session_replication_role = origin;
insert into public.moved_people_places (move_id, workspace_id, table_name, record, column_name, old_user_id)
select pg_temp.u(41), pg_temp.shop('New shop'), f.table_name, jsonb_build_object(f.key_name, f.id), f.column_name, pg_temp.u(54) from filled f;
-- a list no person is filled in: a line of a copy that names another table
insert into public.moved_people_places (move_id, workspace_id, table_name, record, column_name, old_user_id)
select pg_temp.u(41), pg_temp.shop('New shop'), 'members', jsonb_build_object('id', pg_temp.u(107)), 'user_id', pg_temp.u(54);


set local session_replication_role = replica;
-- the rows that wait for 4, as the copy wrote them: every value a text
do $$
begin
  perform pg_temp.made('take_on_batches', jsonb_build_object('kind', 'items', 'sha256', repeat('a', 64), 'id', pg_temp.u(220 + n), 'workspace_id', pg_temp.shop(s))),
          pg_temp.made('take_on_rows', jsonb_build_object('id', pg_temp.u(223 + n), 'batch_id', pg_temp.u(220 + n), 'workspace_id', pg_temp.shop(s)))
     from (values (1, 'New shop'), (2, 'Other shop')) x(n, s);
  perform pg_temp.made('session_practitioners', jsonb_build_object('id', pg_temp.u(230), 'workspace_id', pg_temp.shop('New shop'), 'member_id', pg_temp.u(114)));
end $$;
create temp table waits (n int, table_name text, how text, record jsonb);
insert into waits values
  (1, 'workspace_ratings', 'placed', '{"stars": "4", "workspace_id": "x", "created_datetime": "2020-01-01 00:00:00+00"}'),
  (2, 'account_field_audience_spaces', 'placed', '{"field": "about"}'),
  (3, 'bi_views', 'placed', jsonb_build_object('id', pg_temp.u(303), 'scope', 'private', 'name', 'Mine', 'definition', '{"v": 1, "cards": ["capacity.seat_utilisation"]}', 'is_default', 'f', 'revision', '2')),
  (4, 'class_guest_keys', 'placed', jsonb_build_object('member_id', pg_temp.u(114))),
  (5, 'class_teacher_opt_ins', 'placed', jsonb_build_object('member_id', pg_temp.u(114), 'practitioner_id', pg_temp.u(230))),
  (6, 'guest_participations', 'placed', jsonb_build_object('id', pg_temp.u(306), 'client_request_id', pg_temp.u(316), 'status', 'confirmed', 'starts_at', '2026-01-01 08:00:00+00',
     'ends_at', '2026-01-01 09:00:00+00', 'message', '', 'host_note', '', 'requested_at', '2026-01-01 07:00:00+00', 'decided_by', pg_temp.u(56), 'revision', '1')),
  (7, 'guest_participation_audit', 'placed', jsonb_build_object('id', '9', 'participation_id', pg_temp.u(306), 'action', 'requested', 'actor_user_id', pg_temp.u(54), 'detail', '{}', 'at', '2026-01-01 07:00:00+00')),
  (8, 'message_reactions', 'placed', jsonb_build_object('id', pg_temp.u(308), 'message_kind', 'member_note', 'message_id', pg_temp.u(201), 'emoji', '+')),
  (9, 'message_stars', 'placed', jsonb_build_object('id', pg_temp.u(309), 'message_kind', 'member_note', 'message_id', pg_temp.u(201))),
  (10, 'take_on_row_remarks', 'placed', jsonb_build_object('row_id', pg_temp.u(224), 'remarks', '["look"]')),
  (11, 'workspace_favorites', 'theirs', '{"workspace_network_id": "old"}'),
  -- what no copy of this tool writes
  (20, 'platform_admins', 'refused', '{}'),
  (21, 'members', 'refused', jsonb_build_object('id', pg_temp.u(399), 'status', 'active', 'is_owner', 't')),
  (22, 'message_stars', 'refused', jsonb_build_object('id', pg_temp.u(322), 'message_kind', 'member_note', 'message_id', pg_temp.u(202))),
  (23, 'take_on_row_remarks', 'refused', jsonb_build_object('row_id', pg_temp.u(225), 'remarks', '[]')),
  (24, 'workspace_ratings; drop table public.members', 'refused', '{}'),
  (25, 'bi_views', 'refused', jsonb_build_object('id', 'no id', 'name', 'x'));
set local session_replication_role = origin;
insert into public.moved_rows_waiting (id, move_id, workspace_id, table_name, old_user_id, record)
select pg_temp.u(400 + n), pg_temp.u(41), pg_temp.shop('New shop'), table_name, case when table_name <> 'guest_participation_audit' then pg_temp.u(54) end, record from waits;
insert into public.workspace_favorites (user_id, workspace_id, company_id, workspace_network_id) select pg_temp.u(14), w.id, w.id, w.network_id from public.workspaces w where w.id = pg_temp.shop('New shop');
insert into public.businesses_at_rest (workspace_id, reason) select pg_temp.shop(s), 'arrived' from unnest(array['New shop', 'New live']) s;
set local session_replication_role = origin;

-- what the copy may bring
select is(public.business_move_codes_problem(array[pg_temp.shop('New shop'), pg_temp.shop('New live')]), null, 'the codes of a copy, one for the two rooms of a person');
savepoint before_a_foreign_code;
insert into public.business_moves (id, workspace_id, from_server, copy_fingerprint) values (pg_temp.u(42), pg_temp.shop('Other shop'), pg_temp.u(81), repeat('b', 64));
insert into public.moved_people (move_id, workspace_id, old_user_id, code_print) values (pg_temp.u(42), pg_temp.shop('Other shop'), pg_temp.u(59), public.business_move_print('code4'));
select isnt(public.business_move_codes_problem(array[pg_temp.shop('Other shop')]), null, 'a copy with the code of somebody else on this server does not come in');
rollback to savepoint before_a_foreign_code;

-- before the start
create or replace function pg_temp.unwritten() returns text language sql as $f$
  select concat_ws(' ', (select count(*) from public.members where user_id = pg_temp.u(14)), (select count(*) from public.moved_people where used_code is not null),
                   (select count(*) from public.moved_rows_waiting where done_at is not null))
$f$;
select is(pg_temp.conf(14, 'code4'), 'DKR31 arrived', 'nobody confirms before the start');
select is(pg_temp.unwritten(), '0 0 0', 'and nothing is written');
delete from public.businesses_at_rest where workspace_id in (pg_temp.shop('New shop'), pg_temp.shop('New live'));
select set_config('deskilo.at_rest', '', true);

-- wrong codes
savepoint before_tries;
select is(pg_temp.conf(14, 'code99'), 'DKR28 unknown', 'a code nobody has');
select is(pg_temp.conf(14, null), 'DKR28 unknown', 'none at all is one');
select is((select tries from public.business_move_tries where user_id = pg_temp.u(14)), 2, 'both stay counted although they are refused');
select is(array(select pg_temp.conf(14, 'wrong ' || n) from generate_series(3, 11) n), array_fill('DKR28 unknown'::text, array[8]) || 'DKR32 tries'::text, 'ten in an hour, then no more');
select is(pg_temp.conf(14, 'code4'), 'DKR32 tries', 'and the right one waits too');
select is(pg_temp.unwritten(), '0 0 0', 'nothing is written');
select is(pg_temp.conf(15, 'code5'), 'yes New shop', 'the tries of one account do not stop another');
update public.business_move_tries set since = now() - interval '61 minutes';
select is(pg_temp.conf(14, 'wrong again'), 'DKR28 unknown', 'after an hour the count begins anew');
select is((select tries from public.business_move_tries where user_id = pg_temp.u(14)), 1, 'with one');
rollback to savepoint before_tries;
select is(pg_temp.as_user(14, 'select public.business_move_confirm(''code4'')::text') like 'ERR 42501%', true, 'the way past the count is closed');
select is(has_function_privilege('anon', 'public.business_move_confirm_v1(text)', 'execute') or has_function_privilege('anon', 'public.business_move_code_v1(uuid)', 'execute'), false, 'and only a signed-in person confirms');

-- the person comes
update public.profiles set city = '', street = '', postal_code = '', country_code = '', first_name = 'Annie', last_name = '' where id = pg_temp.u(14);
create temp table before_it as select id, status, is_admin, is_owner, co_owner, plan_id, subscription_pct from public.members where id in (pg_temp.u(104), pg_temp.u(114));
-- the place of a person in one of the two rooms is given away: their one code opens neither
savepoint before_one_room;
insert into keep values ('invited to one', pg_temp.as_user(3, format('select public.create_invitation(%L, false, '''', '''', %L)', pg_temp.shop('New shop'), pg_temp.u(114))));
select is(pg_temp.as_user(18, format('select public.join_workspace(%L)::text', pg_temp.kept('invited to one'))) like 'ERR%', false, 'one of two rooms is given away');
select is((select count(*)::int from public.moved_people where old_user_id = pg_temp.u(54) and code_print is not null), 0, 'the code is void in both');
rollback to savepoint before_one_room;
insert into keep values ('answer', pg_temp.as_user(14, 'select public.business_move_confirm_v1(''Code 4'')::text'));
select is((pg_temp.kept('answer')::jsonb) - 'confirmed_at', jsonb_build_object('confirmed', true, 'workspace_id', pg_temp.shop('New live'), 'name', 'New live', 'status', 'active'), 'the member confirms with the own code');
select is((select count(*)::int from public.members where user_id = pg_temp.u(14) and claimed_at = now() and managed_name = '' and id in (pg_temp.u(104), pg_temp.u(114))), 2, 'and has the member record of both rooms');
select is((select count(*)::int from public.members where user_id = pg_temp.u(14)), 2, 'and no other');
select results_eq($$select id, status, is_admin, is_owner, co_owner, plan_id, subscription_pct from public.members where id in (pg_temp.u(104), pg_temp.u(114)) order by id$$,
  $$select * from before_it order by id$$, 'with the role, the state and the rights it had');
select is((select concat_ws('|', first_name, last_name, street, postal_code, city, country_code) from public.profiles where id = pg_temp.u(14)), 'Annie|Old|Old street 1|75001|Paris|FR', 'only empty fields of the profile are filled');
select is((select count(*)::int from public.moved_people where old_user_id = pg_temp.u(54) and new_user_id = pg_temp.u(14) and confirmed_at = now()
             and public.business_move_print(used_code) = code_print), 2, 'the move says who came and when, and the code beside it fits its SHA-256');

-- the rows that waited
select results_eq($$select w.n, r.done_how from public.moved_rows_waiting r join waits w on r.id = pg_temp.u(400 + w.n) order by 1$$, $$select n, how from waits order by 1$$, 'what became of each row that waited');
select is((select stars::int from public.workspace_ratings where user_id = pg_temp.u(14) and workspace_id = pg_temp.shop('New shop')), 4, 'the rating is in its table');
select is((select jsonb_typeof(definition) || revision from public.bi_views where id = pg_temp.u(303) and user_id = pg_temp.u(14)), 'object2', 'a value has the type of its column');
select is((select count(*)::int from public.account_field_audience_spaces a join public.workspaces w on w.network_id = a.workspace_network_id where a.user_id = pg_temp.u(14) and w.id = pg_temp.shop('New shop')), 1, 'what names the server names this one');
select is((select count(*)::int from public.class_guest_keys where account_id = pg_temp.u(14)) + (select count(*)::int from public.class_teacher_opt_ins where account_id = pg_temp.u(14))
        + (select count(*)::int from public.message_reactions where user_id = pg_temp.u(14)) + (select count(*)::int from public.message_stars where user_id = pg_temp.u(14))
        + (select count(*)::int from public.take_on_row_remarks where reader_id = pg_temp.u(14) and remarks = '["look"]'), 5, 'and so are the others');
select is((select count(*)::int from public.guest_participation_audit where participation_id = pg_temp.u(306)), 1, 'the history of a visit came with the visit');
select is((select decided_by from public.guest_participations where id = pg_temp.u(306)), null, 'who decided it has not come yet');
select is((select old_user_id from public.moved_people_places where table_name = 'guest_participations' and record ->> 'id' = pg_temp.u(306)::text), pg_temp.u(56), 'and is noted');
select is((select record from public.moved_rows_waiting where id = pg_temp.u(403)), jsonb_build_object('id', pg_temp.u(303)), 'of a row that is in its table only the key stays behind');
select is((select record from public.moved_rows_waiting where id = pg_temp.u(411)), '{"workspace_network_id": "old"}', 'where the person had such a row, both stay as they are');
select is((select count(*)::int from public.platform_admins where user_id = pg_temp.u(14)) + (select count(*)::int from public.members where id = pg_temp.u(399))
        + (select count(*)::int from public.message_stars where id = pg_temp.u(322)) + (select count(*)::int from public.take_on_row_remarks where row_id = pg_temp.u(225)), 0,
  'a row that names another table, or a record of another business, is written nowhere');

-- the columns that named the person
create or replace function pg_temp.column_of(p_table text, p_column text, p_key text, p_id uuid) returns uuid language plpgsql as $f$
declare v uuid;
begin
  execute format('select %I from public.%I where %I = $1', p_column, p_table, p_key) into v using p_id;
  return v;
end $f$;
select is((select count(*)::int from filled where shop = 'New shop'), 20, 'every column of the list is tried');
select is_empty($$select table_name || '.' || column_name from filled where shop = 'New shop' and pg_temp.column_of(table_name, column_name, key_name, id) is distinct from pg_temp.u(14)$$, 'each names the person again');
select is_empty($$select table_name || '.' || column_name from filled where shop = 'Other shop' and pg_temp.column_of(table_name, column_name, key_name, id) is not null$$, 'and none of another business does, whatever the copy says');
select is((select user_id from public.members where id = pg_temp.u(107)), null, 'a column outside the list is not written');

-- once more, and somebody else
create or replace function pg_temp.all_of_it() returns text language sql as $f$
  select md5(concat((select string_agg(m::text, ',' order by m.id) from public.members m where m.workspace_id in (pg_temp.shop('New shop'), pg_temp.shop('New live'))),
                    (select string_agg(p::text, ',' order by p.old_user_id, p.workspace_id) from public.moved_people p), (select string_agg(r::text, ',' order by r.id) from public.moved_rows_waiting r)))
$f$;
insert into keep values ('state', pg_temp.all_of_it());
select is(pg_temp.as_user(14, 'select public.business_move_confirm_v1(''code4'')::text'), pg_temp.kept('answer'), 'the same person with the same code gets the same answer');
select is(pg_temp.conf(15, 'code4'), 'DKR29 used ' || to_char(now() at time zone 'Europe/Paris', 'YYYY-MM-DD'), 'somebody else is told that it was used, and on which day');
select is(pg_temp.conf(14, 'code5'), 'DKR30 member_already', 'and one account takes one member of a business');
select is(pg_temp.conf(3, 'code5'), 'DKR30 member_already', 'the owner takes no place of a member either');
select is(pg_temp.conf(14, 'code8'), 'DKR35 gone', 'a membership the business has ended is not taken up');
select is(pg_temp.all_of_it(), pg_temp.kept('state'), 'none of these wrote anything');

-- the other states
select is(pg_temp.as_user(16, 'select public.business_move_confirm_v1(''code6'') ->> ''status'''), 'pending', 'who waited for admission still waits');
select is((select decided_by from public.guest_participations where id = pg_temp.u(306)), pg_temp.u(16), 'and a visit they decided names them');
savepoint before_an_own_address;
update public.profiles set street = 'New street 9', city = '', postal_code = '', first_name = '', last_name = '' where id = pg_temp.u(17);
select is(pg_temp.conf(17, 'code7'), 'yes New shop', 'a person with an address of their own');
select is((select concat_ws('|', street, postal_code, city) from public.profiles where id = pg_temp.u(17)), 'New street 9||', 'keeps it, and gets no half of the old one');
rollback to savepoint before_an_own_address;
select is(pg_temp.conf(3, 'code3'), 'yes New live', 'the owner, who came with the business, gives the own code later');
select is((select array_agg(used_code) from public.moved_people where old_user_id = pg_temp.u(53)), array['code3', 'code3'], 'and it becomes the proof');

-- the place was given away here meanwhile, or the record was joined
savepoint before_an_invitation;
insert into keep values ('invited', pg_temp.as_user(3, format('select public.create_invitation(%L, false, '''', '''', %L)', pg_temp.shop('New shop'), pg_temp.u(107))));
select is(pg_temp.as_user(18, format('select public.join_workspace(%L)::text', pg_temp.kept('invited'))) like 'ERR%', false, 'an invitation of the owner gives the place to somebody');
select is((select user_id from public.members where id = pg_temp.u(107)), pg_temp.u(18), 'who has it now');
select is(pg_temp.conf(17, 'code7'), 'DKR29 taken ' || to_char(now() at time zone 'Europe/Paris', 'YYYY-MM-DD'), 'the person with the code is told that it was taken, and when');
select is(pg_temp.conf(18, 'code7'), 'DKR30 member_already', 'and whoever has it is told that they are a member');
select is((select count(*)::int from public.moved_people where code_print = public.business_move_print('code7')), 0, 'the code went with the place');
-- the business moves on: the record is empty again on the third server, and only the code of the second one leads to it
set local session_replication_role = replica;
update public.members set user_id = null, claimed_at = null where user_id = pg_temp.u(18);
set local session_replication_role = origin;
insert into public.business_moves (id, workspace_id, from_server, copy_fingerprint) values (pg_temp.u(43), pg_temp.shop('New shop'), pg_temp.u(82), repeat('c', 64));
insert into public.moved_people (move_id, workspace_id, old_user_id, member_id, code_print) values (pg_temp.u(43), pg_temp.shop('New shop'), pg_temp.u(92), pg_temp.u(107), public.business_move_print('code7again'));
insert into keep values ('emptied', pg_temp.all_of_it());
select is(pg_temp.conf(17, 'code7'), 'DKR29 taken ' || to_char(now() at time zone 'Europe/Paris', 'YYYY-MM-DD'), 'on the third server the code of the first one is still refused');
select is(pg_temp.all_of_it(), pg_temp.kept('emptied'), 'and writes nothing');
select is(pg_temp.conf(18, 'code7again'), 'yes New shop', 'the code of the second one works');
rollback to savepoint before_an_invitation;
savepoint before_a_last_copy;
-- a place that was given away past every trigger: the next last copy finds it
set local session_replication_role = replica;
update public.members set user_id = pg_temp.u(18), claimed_at = now() where id = pg_temp.u(107);
set local session_replication_role = origin;
select is((select public.business_move_codes_make(d.id, array[pg_temp.shop('New shop')]) ? pg_temp.u(107)::text from public.business_departures d limit 1), true, 'who has a sign-in here gets a new code');
select is((select array_agg(old_user_id order by old_user_id) from public.moved_people where workspace_id = pg_temp.shop('New shop') and code_print is not null and confirmed_at is null and member_id in (pg_temp.u(105), pg_temp.u(107))),
          array[pg_temp.u(55)], 'and no unused code of an earlier server goes along for them; who has not come keeps theirs');
rollback to savepoint before_a_last_copy;
savepoint before_joining;
set local session_replication_role = replica;
update public.members set joined_into = pg_temp.u(105), status = 'exited' where id = pg_temp.u(107);
set local session_replication_role = origin;
select is(pg_temp.conf(17, 'code7'), 'yes New shop', 'a record that was joined with another');
select is((select user_id from public.members where id = pg_temp.u(105)), pg_temp.u(17), 'leads to that one');
rollback to savepoint before_joining;
set local session_replication_role = replica;
update public.members set joined_into = pg_temp.u(105), status = 'exited' where id = pg_temp.u(107);
set local session_replication_role = origin;
insert into keep values ('invited to both', pg_temp.as_user(3, format('select public.create_invitation(%L, false, '''', '''', %L)', pg_temp.shop('New shop'), pg_temp.u(105))));
select is(pg_temp.as_user(18, format('select public.join_workspace(%L)::text', pg_temp.kept('invited to both'))) like 'ERR%', false, 'the record two were joined to is given away');
select is(array[pg_temp.conf(15, 'code5'), pg_temp.conf(17, 'code7')], array_fill('DKR29 taken ' || to_char(now() at time zone 'Europe/Paris', 'YYYY-MM-DD'), array[2]), 'and neither of the two codes opens it');
select is((select count(*)::int from public.moved_people where member_id in (pg_temp.u(105), pg_temp.u(107)) and code_print is not null), 0, 'now or later');
rollback to savepoint before_joining;
select set_config('deskilo.records_joining', 'on', true);
update public.members set status = 'exited', joined_into = (select m.id from public.members m where m.workspace_id = pg_temp.shop('New shop') and m.user_id = pg_temp.u(14)) where id = pg_temp.u(107);
select is((select count(*)::int from public.moved_people where member_id = pg_temp.u(107) and code_print is not null), 0, 'a record joined with one that has its person loses its code too');
rollback to savepoint before_joining;

-- on to a third server: the account of the second one is none here, and who has not come still can
savepoint before_the_next_move;
insert into public.business_moves (id, workspace_id, from_server, copy_fingerprint) values (pg_temp.u(43), pg_temp.shop('New shop'), pg_temp.u(82), repeat('c', 64));
select is(pg_temp.conf(17, 'code7'), 'yes New shop', 'where nobody took the place on the second server, the code of the first one works on the third');
rollback to savepoint before_the_next_move;
insert into public.business_moves (id, workspace_id, from_server, copy_fingerprint) values (pg_temp.u(43), pg_temp.shop('New shop'), pg_temp.u(82), repeat('c', 64));
update public.moved_people set new_user_id = pg_temp.u(91), confirmed_at = now(), used_code = 'code7' where old_user_id = pg_temp.u(57);
insert into public.moved_people (move_id, workspace_id, old_user_id, member_id, code_print) values (pg_temp.u(43), pg_temp.shop('New shop'), pg_temp.u(91), pg_temp.u(107), public.business_move_print('code7again'));
set local session_replication_role = origin;
select is(pg_temp.conf(17, 'code7'), 'DKR29 used ' || to_char(now() at time zone 'Europe/Paris', 'YYYY-MM-DD'), 'a code used on the server between opens nothing here');
select is((select last_old from public.business_move_person(array[pg_temp.shop('New shop')], pg_temp.u(57))), pg_temp.u(91), 'a sign-in of the first server is followed over both moves');
select is(pg_temp.conf(17, 'code7again'), 'yes New shop', 'the code of the server between does');
select is((select account from public.business_move_person(array[pg_temp.shop('New shop')], pg_temp.u(57))), pg_temp.u(17), 'and leads to the account here');

-- what no confirmation fills: the rule of the record refuses it, so moved_people says who it was
set local session_replication_role = replica;
do $$
begin
  perform pg_temp.made('bi_export_evidence', jsonb_build_object('id', pg_temp.u(501), 'workspace_id', pg_temp.shop('New shop'), 'format', 'csv')),
          pg_temp.made('rights_requests', jsonb_build_object('id', pg_temp.u(502), 'workspace_id', pg_temp.shop('New shop'), 'kind', 'access', 'status', 'completed', 'identity_check', 'authenticated_session', 'completed_at', now(), 'outcome', '{}'));
end $$;
set local session_replication_role = origin;
select throws_ok(format('update public.bi_export_evidence set user_id = %L where id = %L', pg_temp.u(14), pg_temp.u(501)), 'the export evidence is append-only', 'the evidence of an export takes no change');
select throws_ok(format('update public.rights_requests set %I = %L where id = %L', c, pg_temp.u(14), pg_temp.u(502)), 'a closed rights request stays closed', 'nor does a closed request: ' || c)
  from unnest(array['decided_by', 'requester_user_id']) c;

select * from finish();
rollback;
