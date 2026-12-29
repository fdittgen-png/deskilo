-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The owner of a business that came lets somebody in with a new code, and ends a membership that a wrong person took. "New live" and its
-- test room "New shop" came; Anna (104 and 114) is in both, Ben is 105, Dan is 107. Rolled back.
begin;
select no_plan();

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8511-%s', lpad(n::text, 12, '0'))::uuid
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
    v := 'ERR ' || sqlstate || case when sqlstate = 'P0001' then sqlerrm else '' end || coalesce(' ' || case when d like '{%' then d::jsonb ->> 'reason' end, '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
create or replace function pg_temp.shop(p_name text) returns uuid language sql stable as $f$
  select id from public.workspaces where name = p_name
$f$;
-- what person n is told for a code: yes, or the refusal
create or replace function pg_temp.conf(n int, p_code text) returns text language sql as $f$
  select coalesce(r ->> 'refused' || ' ' || (r ->> 'reason') || coalesce(' ' || (r ->> 'day'), ''), 'yes ' || (r ->> 'name'))
    from (select pg_temp.as_user(n, format('select public.business_move_confirm_v1(%L)::text', p_code))::jsonb as r) x
$f$;
-- what person n reads about who has come
create or replace function pg_temp.list(n int, p_shop text default 'New live', p_aal text default 'aal2') returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.business_move_people_v1(%L)::text', pg_temp.shop(p_shop)), p_aal)
$f$;
-- the same, a word for each person: name, how, in which room, membership
create or replace function pg_temp.short(n int, p_shop text default 'New live') returns text language sql as $f$
  select string_agg(concat_ws('/', p ->> 'name', p ->> 'how', (select string_agg(r, '+') from jsonb_array_elements_text(case when jsonb_typeof(p -> 'rooms') = 'array' then p -> 'rooms' else '[]' end) r), p ->> 'status', case when p ->> 'came_at' is not null then 'day' end), ', ')
    from jsonb_array_elements(pg_temp.list(n, p_shop)::jsonb -> 'people') p
$f$;

-- 3 owns the business that came, 7 another one; 14 and 15 are accounts here, 16 becomes an administrator
do $$
declare r text; p text[];
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'own-' || n || '@test.example', '', now(), now(), now()
    from generate_series(1, 19) n;
  foreach p slice 1 in array array[['3', 'New shop', '32'], ['3', 'New live', '33'], ['7', 'Other shop', '34']] loop
    r := pg_temp.as_user(p[1]::int, format('select public.create_workspace_once(%L, %L, ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', false, ''{}'')::text', pg_temp.u(p[3]::int), p[2]));
    if r like 'ERR%' then raise exception 'fixture: %', r; end if;
  end loop;
  update public.profiles set display_name = case id when pg_temp.u(3) then 'Olga Owner' when pg_temp.u(14) then 'Anna New' when pg_temp.u(15) then 'Cleo New' when pg_temp.u(17) then 'Theo Taker' else 'Rita Right' end
   where id in (pg_temp.u(3), pg_temp.u(14), pg_temp.u(15), pg_temp.u(16), pg_temp.u(17));
end $$;
set local session_replication_role = replica;
update public.workspaces set environment = 'prod', pair_id = pg_temp.u(50) where id = pg_temp.shop('New live');
update public.workspaces set pair_id = pg_temp.u(50) where id = pg_temp.shop('New shop');
insert into public.members (id, workspace_id, company_id, status, managed_name, person_id)
select pg_temp.u(m.id), pg_temp.shop(m.shop), pg_temp.shop(m.shop), m.status, m.name, gen_random_uuid()
  from (values (104, 'New live', 'active', 'Anna Old'), (114, 'New shop', 'active', 'Anna Old'), (105, 'New live', 'active', 'Ben Old'),
               (106, 'New shop', 'pending', 'Cleo Old'), (107, 'New live', 'paused', ''), (108, 'New live', 'exited', 'Eva Old')) m(id, shop, status, name);
insert into public.members (id, workspace_id, company_id, user_id, status, is_admin, person_id)
values (pg_temp.u(116), pg_temp.shop('New live'), pg_temp.shop('New live'), pg_temp.u(16), 'active', true, gen_random_uuid());
insert into public.directory_people (id) select person_id from public.members where id = any (array(select pg_temp.u(n) from generate_series(104, 116) n));
insert into public.managed_identities (member_id, workspace_id, company_id, identity)
values (pg_temp.u(107), pg_temp.shop('New live'), pg_temp.shop('New live'), '{"first_name": "Dan", "last_name": "Old"}');
set local session_replication_role = origin;

insert into public.business_moves (id, workspace_id, from_server, copy_fingerprint)
select pg_temp.u(41), pg_temp.shop(s), pg_temp.u(80), repeat('a', 64) from unnest(array['New shop', 'New live']) s;
insert into public.moved_people (move_id, workspace_id, old_user_id, member_id, code_print)
select pg_temp.u(41), pg_temp.shop(p.shop), pg_temp.u(p.old), pg_temp.u(p.member), public.business_move_print('code' || (p.old - 50))
  from (values ('New live', 54, 104), ('New shop', 54, 114), ('New live', 55, 105), ('New shop', 56, 106), ('New live', 57, 107), ('New live', 58, 108)) p(shop, old, member);
insert into public.moved_people (move_id, workspace_id, old_user_id, member_id, code_print, new_user_id, confirmed_at)
select pg_temp.u(41), m.workspace_id, pg_temp.u(53), m.id, public.business_move_print('code3'), pg_temp.u(3), now() from public.members m where m.user_id = pg_temp.u(3) and m.is_owner
   and m.workspace_id in (pg_temp.shop('New shop'), pg_temp.shop('New live'));


create temp table keep (name text primary key, v text);
create or replace function pg_temp.kept(p_name text) returns text language sql stable as $f$ select v from pg_temp.keep where name = p_name $f$;
-- a new code of person n for the member record m
create or replace function pg_temp.new_code(n int, m int, p_aal text default 'aal2') returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.business_move_owner_code_v1(%L, %L) ->> ''code''', pg_temp.shop('New live'), pg_temp.u(m)), p_aal)
$f$;
-- person n ends the membership of the record m
create or replace function pg_temp.undo(n int, m int, p_reason text default 'It was somebody else', p_aal text default 'aal2') returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.business_move_undo_v1(%L, %L, %L) ->> ''ended''', pg_temp.shop('New live'), pg_temp.u(m), p_reason), p_aal)
$f$;
-- what the owner reads of the record m: how, a day of somebody else, a code that waits, an undo that is possible
create or replace function pg_temp.entry(m int) returns text language sql as $f$
  select concat_ws(' ', p ->> 'how', case when p ->> 'other_at' is not null then 'other' end, case when p ->> 'code_until' is not null then 'code_waits' end,
                   case when p ->> 'undo_until' is not null then 'undo' end)
    from jsonb_array_elements(pg_temp.list(3)::jsonb -> 'people') p where p ->> 'member_id' = pg_temp.u(m)::text
$f$;
-- who holds the records of Anna, live and test
create or replace function pg_temp.annas() returns text language sql as $f$
  select string_agg(coalesce(right(m.user_id::text, 2), '-'), ' ' order by m.id) from public.members m where m.id in (pg_temp.u(104), pg_temp.u(114))
$f$;
insert into public.moved_rows_waiting (move_id, workspace_id, table_name, old_user_id, record)
values (pg_temp.u(41), pg_temp.shop('New live'), 'workspace_favorites', pg_temp.u(54), '{}');
insert into public.moved_people_places (move_id, workspace_id, table_name, record, column_name, old_user_id)
values (pg_temp.u(41), pg_temp.shop('New live'), 'members', jsonb_build_object('id', pg_temp.u(105)), 'managed_by', pg_temp.u(54));
-- what of Anna's own waits, is hers here, and names her
create or replace function pg_temp.personal(n int) returns text language sql as $f$
  select format('%s waits, %s here, %s named', (select count(*) from public.moved_rows_waiting where done_at is null),
                (select count(*) from public.workspace_favorites where user_id = pg_temp.u(n)), (select count(*) from public.members where managed_by = pg_temp.u(n)))
$f$;

-- ── a new code from the owner ───────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.new_code(16, 104), 'ERR DKR27 not_owner', 'an administrator who does not own the business makes no code');
select is(pg_temp.new_code(3, 104, 'aal1'), 'ERR DKR27 second_factor', 'the owner needs the second factor');
savepoint an_assistant;
create or replace function public.mcp_is_delegated() returns boolean language sql stable as $f$ select true $f$;
select is(pg_temp.new_code(3, 104) || ' ' || pg_temp.undo(3, 104), 'ERR DKR27 not_owner ERR DKR27 not_owner', 'an assistant of the owner makes no code and ends nothing');
rollback to savepoint an_assistant;
select is(pg_temp.new_code(3, 116), 'ERR DKR36 unknown', 'there is none for somebody who did not come with the business');
insert into keep values ('old', pg_temp.new_code(3, 104));
insert into keep values ('new', pg_temp.new_code(3, 114));
insert into keep values ('ben', pg_temp.new_code(3, 105));
select matches(pg_temp.kept('new'), '^[0-9a-f]{32}$', 'the owner reads a code of 128 bits');
select is((select count(*)::int from public.business_move_owner_codes c join keep k on c::text like '%' || k.v || '%'), 0, 'and the server keeps only its print');
select is(pg_temp.entry(104), 'waiting code_waits', 'the list says that a code waits');
select is(pg_temp.list(3) like any (array['%' || pg_temp.kept('new') || '%', '%' || public.business_move_print(pg_temp.kept('new')) || '%']), false, 'and not which');
select is(pg_temp.conf(14, pg_temp.kept('old')), 'DKR36 replaced', 'the newer code ends the older one, also when it was made for the record of the other room');
savepoint seven_days;
update public.business_move_owner_codes set good_until = now() - interval '1 second';
select matches(pg_temp.conf(14, pg_temp.kept('new')), '^DKR36 expired \d{4}-\d\d-\d\d$', 'after seven days the code opens nothing');
rollback to savepoint seven_days;
select is((select max(good_until) from public.business_move_owner_codes), now() + interval '7 days', 'until then it is good');
savepoint tries;
select count(pg_temp.conf(15, 'wrong' || n)) from generate_series(1, 10) n;
select is(pg_temp.conf(15, pg_temp.kept('ben')), 'DKR32 tries', 'wrong tries count in the same ten');
rollback to savepoint tries;
savepoint rests;
insert into public.businesses_at_rest (workspace_id, reason) select pg_temp.shop(s), 'moving_away' from unnest(array['New live', 'New shop']) s;
select is(concat_ws(' ', pg_temp.conf(14, pg_temp.kept('new')), pg_temp.new_code(3, 104), pg_temp.undo(3, 104)), 'DKR31 moving_away ERR DKR31 moving_away ERR DKR31 moving_away',
  'while the business rests nobody comes, and the owner makes no code and ends nothing');
rollback to savepoint rests;
savepoint own_first;
select is(pg_temp.conf(17, 'code4'), 'yes New live', 'who comes with the own code');
select matches(pg_temp.conf(14, pg_temp.kept('new')), '^DKR29 taken ', 'ends the code of the owner');
select is(pg_temp.new_code(3, 104), 'ERR DKR36 taken', 'and there is no new one for a record somebody holds');
rollback to savepoint own_first;
select is(pg_temp.conf(14, pg_temp.kept('ben')) || ' ' || pg_temp.annas(), 'yes New live - -', 'the code for Ben opens the record of Ben and not that of Anna');
select is(pg_temp.conf(17, pg_temp.kept('new')), 'yes New live', 'the code for Anna lets somebody in');
select is(pg_temp.annas(), '17 17', 'into both rooms');
select is(pg_temp.conf(17, upper(pg_temp.kept('new'))), 'yes New live', 'given again it says the same');
select matches(pg_temp.conf(15, pg_temp.kept('new')), '^DKR29 used ', 'and nobody else gets in with it');
select is(pg_temp.personal(17), '1 waits, 0 here, 0 named', 'what is personal still waits');
select is(pg_temp.entry(104), 'without_code undo', 'the owner reads that no code of the old server was given');

-- ── the own code after it ───────────────────────────────────────────────────────────────────────────────────────────
select matches(pg_temp.conf(15, 'code4'), '^DKR29 taken \d{4}-\d\d-\d\d$', 'somebody else who has the own code reads that the place is taken, and since when');
select is(pg_temp.annas() || ', ' || pg_temp.personal(15), '17 17, 1 waits, 0 here, 0 named', 'and gets nothing');
select is(pg_temp.entry(104), 'without_code other undo', 'the owner reads that somebody else has the code of this person');
savepoint own_code;
select is(pg_temp.conf(17, 'code4'), 'yes New live', 'the account that holds the record gives the own code');
select is(pg_temp.personal(17), '0 waits, 1 here, 1 named', 'which brings what is personal');
select is(pg_temp.entry(104), 'code undo', 'and the entry reads: with their code');
select is(pg_temp.undo(3, 104), 'true', 'the owner ends this membership as well');
select is(pg_temp.personal(17), '1 waits, 0 here, 0 named', 'and what is personal waits again');
rollback to savepoint own_code;

-- ── the undo ────────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.undo(16, 104), 'ERR DKR27 not_owner', 'an administrator who does not own the business ends nothing');
select is(pg_temp.undo(3, 104, 'It was somebody else', 'aal1'), 'ERR DKR27 second_factor', 'the owner needs the second factor');
select is(pg_temp.undo(3, 104, '  '), 'ERR DKR36 reason_missing', 'and a reason in words');
select is(pg_temp.as_user(3, format('select public.business_move_undo_v1(%L, %L, ''My own'')::text', pg_temp.shop('New live'), (select id from public.members where user_id = pg_temp.u(3) and workspace_id = pg_temp.shop('New live')))),
  'ERR DKR36 self', 'owners do not end their own membership');
select is(pg_temp.undo(3, 107), 'ERR DKR36 not_here', 'nobody came for the record of Dan');
savepoint thirty_days;
update public.business_move_before set came_at = now() - interval '31 days';
select is(pg_temp.undo(3, 104), 'ERR DKR36 too_late', 'after thirty days it is too late');
select is(public.business_move_before_purge(), 3, 'and what stood there before is gone');
rollback to savepoint thirty_days;

-- what person 17 set up
update public.profiles set default_workspace_id = pg_temp.shop('New live') where id = pg_temp.u(17);
insert into public.invitations (workspace_id, company_id, created_by, invited_first_name) values (pg_temp.shop('New live'), pg_temp.shop('New live'), pg_temp.u(17), 'Friend');
insert into public.kiosk_devices (workspace_id, company_id, name, secret_hash, enrolled_by) values (pg_temp.shop('New live'), pg_temp.shop('New live'), 'Door', repeat('b', 64), pg_temp.u(104));
insert into public.push_endpoints (member_id, endpoint) values (pg_temp.u(104), 'fcm:phone');
-- a till board without the till and the code behind it
do $x$ declare c text; begin
  for c in select conname from pg_constraint where conrelid = 'public.till_terminals'::regclass and contype = 'f' and confrelid in ('public.counter_tills'::regclass, 'public.till_terminal_codes'::regclass) loop
    execute format('alter table public.till_terminals drop constraint %I', c);
  end loop;
end $x$;
set local session_replication_role = replica;
insert into public.till_terminals (id, workspace_id, company_id, till_id, device_id, board_profile, fingerprint, firmware, protocol, secret_hash, status, code_id, approved_by, approved_at)
values (pg_temp.u(60), pg_temp.shop('New live'), pg_temp.shop('New live'), pg_temp.u(61), pg_temp.u(64), 'lcdwiki_e32r40t_v1', 'ABCD-1234', '1', 'v1', repeat('d', 64), 'paired', pg_temp.u(62), pg_temp.u(104), now());
set local session_replication_role = origin;
-- an open invitation of a business on another server, an open code for a customer or supplier, one for a till board, and an accounting
-- service; beside each the same made by Ben, whom nobody ends. The supplier, the till and the site behind them are left out
do $x$ declare c record; begin
  for c in select conrelid::regclass as t, conname from pg_constraint where contype = 'f'
              and conrelid in ('public.remote_link_invitations'::regclass, 'public.till_terminal_codes'::regclass, 'public.accounting_connections'::regclass)
              and confrelid in ('public.suppliers'::regclass, 'public.counter_tills'::regclass, 'public.sites'::regclass) loop
    execute format('alter table %s drop constraint %I', c.t, c.conname);
  end loop;
end $x$;
set local session_replication_role = replica;
insert into public.remote_link_invitations (workspace_id, company_id, link_id, generation, side, supplier_id, request_id, created_by, expires_at)
select pg_temp.shop('New live'), pg_temp.shop('New live'), pg_temp.u(n + 600), 1, 'buyer', pg_temp.u(65), pg_temp.u(n + 600), pg_temp.u(n), now() + interval '1 day' from unnest(array[104, 105]) n;
insert into public.billing_party_link_codes (workspace_id, company_id, code_hash, request_id, created_by, expires_at)
select pg_temp.shop('New live'), pg_temp.shop('New live'), 'fixture-' || n, pg_temp.u(n + 600), pg_temp.u(n), now() + interval '1 day' from unnest(array[104, 105]) n;
insert into public.till_terminal_codes (workspace_id, company_id, till_id, code_hash, device_id, board_profile, secret_hash, fingerprint, created_by, expires_at, attempts_left)
select pg_temp.shop('New live'), pg_temp.shop('New live'), pg_temp.u(61), lpad(n::text, 64, '0'), pg_temp.u(64), 'lcdwiki_e32r40t_v1', repeat('d', 64), 'ABCD-1234', pg_temp.u(n), now() + interval '1 day', 5 from unnest(array[104, 105]) n;
insert into public.accounting_connections (workspace_id, company_id, issuer_site_id, target_id, auth_kind, status, connected_by_member_id, connected_at)
select pg_temp.shop('New live'), pg_temp.shop('New live'), pg_temp.u(n + 600), 'pennylane_api', 'token', 'connected', pg_temp.u(n), now() from unnest(array[104, 105]) n;
set local session_replication_role = origin;
create function pg_temp.set_up(n int) returns text language sql as $f$
  select concat_ws(' ', (select count(*) from public.remote_link_invitations where created_by = pg_temp.u(n) and revoked_at is null),
                        (select count(*) from public.billing_party_link_codes where created_by = pg_temp.u(n) and revoked_at is null),
                        (select count(*) from public.till_terminal_codes where created_by = pg_temp.u(n) and cancelled_at is null),
                        (select count(*) from public.accounting_connections where connected_by_member_id = pg_temp.u(n) and revoked_at is null))
$f$;
select is(pg_temp.set_up(104) || ', ' || pg_temp.set_up(105), '1 1 1 1, 1 1 1 1', 'both made codes that are open and connected a service');
-- badges of Anna's record: one of each kind from before the move and one person 17 made; and one of Ben, whom nobody ends
set local session_replication_role = replica;
insert into public.members (id, workspace_id, company_id, user_id, status, is_kiosk, person_id) values (pg_temp.u(119), pg_temp.shop('New live'), pg_temp.shop('New live'), pg_temp.u(19), 'active', true, gen_random_uuid());
set local session_replication_role = origin;
update public.workspaces set feature_flags = coalesce(feature_flags, '{}') || '{"kioskMode": true, "qrBadges": true}' where id = pg_temp.shop('New live');
insert into public.member_badges (workspace_id, company_id, member_id, token_hash, label, created_at, auth_enabled)
values (pg_temp.shop('New live'), pg_temp.shop('New live'), pg_temp.u(104), public.badge_token_hash('from before'), 'Old', now() - interval '1 year', true);
insert into public.member_badges (workspace_id, company_id, member_id, token_hash, label, kind, created_at)
values (pg_temp.shop('New live'), pg_temp.shop('New live'), pg_temp.u(104), public.badge_token_hash('04a1b2c3'), 'Old card', 'nfc', now() - interval '1 year'),
  (pg_temp.shop('New live'), pg_temp.shop('New live'), pg_temp.u(105), public.badge_token_hash('of ben'), 'Ben', 'qr', now() - interval '1 year');
insert into keep values ('own badge', pg_temp.as_user(17, format('select public.issue_my_badge(%L, ''Mine'') ->> ''token''', pg_temp.shop('New live'))));
-- whom the kiosk of the business sees for a badge
create or replace function pg_temp.kiosk(p_token text) returns text language sql as $f$
  select right(pg_temp.as_user(19, format('select public.kiosk_identify(%L, %L) ->> ''member_id''', pg_temp.shop('New live'), p_token)), 9)
$f$;
-- all four badges, as the kiosk answers for them
create or replace function pg_temp.badges() returns text language sql as $f$
  select concat_ws(' ', pg_temp.kiosk('from before'), pg_temp.kiosk('04a1b2c3'), pg_temp.kiosk(pg_temp.kept('own badge')), pg_temp.kiosk('of ben'))
$f$;
select is(pg_temp.badges(), '000000104 000000104 000000104 000000105', 'the kiosk knows the badges');
-- the assistant of person 17, connected as the app does it
insert into auth.identities (id, user_id, provider_id, identity_data, provider, created_at, updated_at)
select gen_random_uuid(), pg_temp.u(n), 'google-' || n, jsonb_build_object('sub', 'google-' || n), 'google', now(), now() from unnest(array[3, 17]) n;
delete from public.identity_authority;
insert into public.identity_authority (kind, issuer) values ('native', 'https://auth.deskilo.test/auth/v1');
insert into public.mcp_clients (client_id, name) values ('helper', 'Helper');
update public.mcp_runtime set enabled = true;
update public.workspaces set feature_flags = coalesce(feature_flags, '{}') || '{"mcpAccess": true}' where id = pg_temp.shop('New live');
create or replace function pg_temp.with_google(n int, p_client text, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_strip_nulls(jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2', 'client_id', p_client,
    'amr', jsonb_build_array(jsonb_build_object('method', 'oauth'))))::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || ' ' || sqlerrm;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
insert into keep select 'binding ' || n, pg_temp.with_google(n, null, 'select public.finalize_identity_binding()::text') from unnest(array[3, 17]) n;
select public.operator_grant_database_admin(pg_temp.u(3));
insert into keep values ('eligible', pg_temp.with_google(3, null, format('select public.decide_mcp_eligibility(%L, %L, true)::text', pg_temp.u(17), pg_temp.u(66))));
insert into keep values ('policy', pg_temp.with_google(3, null, format('select public.save_mcp_policy(%L, 0, %L, true, array[''list_my_reservations''], ''own'')::text', pg_temp.shop('New live'), pg_temp.u(67))));
insert into public.mcp_connections (id, installation_id, local_user_id, binding_id, client_id)
select pg_temp.u(63), public.installation_id(), local_user_id, id, 'helper' from public.identity_bindings where local_user_id = pg_temp.u(17) and status = 'active';
insert into public.mcp_connection_scopes (connection_id, workspace_id, operations) values (pg_temp.u(63), pg_temp.shop('New live'), array['list_my_reservations']);
-- what the assistant of person 17 is answered when it asks for the reservations
create or replace function pg_temp.assistant() returns text language sql as $f$
  select pg_temp.with_google(17, 'helper', format('select public.mcp_execute_v1(%L, %L, ''list_my_reservations'', %L, %L)::text', public.installation_id(), pg_temp.shop('New live'),
    jsonb_build_object('from', now(), 'to', now() + interval '2 days'), gen_random_uuid()))
$f$;
insert into keep values ('assistant', pg_temp.assistant());
select matches(pg_temp.kept('assistant'), '"status": "completed"', 'the assistant of the person reads the business');
-- in how many tables person n reads a row of the business
create or replace function pg_temp.reads(n int) returns text language plpgsql as $f$
declare t record; v text; v_all text[] := '{}';
begin
  for t in select c.relname from pg_class c join pg_attribute a on a.attrelid = c.oid and a.attname = 'workspace_id' and not a.attisdropped
            where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v') and has_column_privilege('authenticated', c.oid, a.attnum, 'select') order by 1 loop
    v := pg_temp.as_user(n, format('select count(*)::text from (select workspace_id from public.%I where workspace_id in (%L, %L)) x', t.relname, pg_temp.shop('New live'), pg_temp.shop('New shop')));
    if v ~ '^[1-9]' then v_all := v_all || t.relname::text; end if;
  end loop;
  return array_to_string(v_all, ' ');
end $f$;
select matches(pg_temp.reads(17), '\mmembers\M', 'the person reads the business');
insert into keep values ('strangers', pg_temp.reads(15));
select is(pg_temp.undo(3, 104), 'true', 'the owner ends the membership');
select is(pg_temp.reads(17), pg_temp.kept('strangers'), 'at once the app of this person reads no more of the business than that of a stranger');
select is((select count(*)::int from public.mcp_connection_scopes where connection_id = pg_temp.u(63) and revoked_at is null), 0, 'their assistant has no grant for it');
select matches(pg_temp.assistant(), '"status": "denied"', 'and is refused when it asks');
select is((select format('%s %s %s %s', (select count(*) from public.invitations where created_by = pg_temp.u(17)), (select count(*) from public.kiosk_devices where revoked_at is null),
             (select count(*) from public.push_endpoints where member_id = pg_temp.u(104)), (select status from public.till_terminals where id = pg_temp.u(60)))),
  '0 0 0 revoked', 'their invitation, the device and the till board they connected and the messages to their phone end');
select is(pg_temp.set_up(104) || ', ' || pg_temp.set_up(105), '0 0 0 0, 1 1 1 1', 'their open codes and the accounting service they connected end, those of somebody else stay');
select is((select default_workspace_id from public.profiles where id = pg_temp.u(17)), null, 'the app does not open this business for them');
select is(pg_temp.badges(), 'ERR DKK47 ERR DKK47 ERR DKK47 000000105', 'the kiosk refuses every badge of the record, old or new, of either kind, and still knows the one of somebody else');
select is(pg_temp.annas(), '- -', 'the place is free in both rooms');
select is((select string_agg(managed_name || ' ' || coalesce(claimed_at::text, 'never'), ', ') from public.members where id in (pg_temp.u(104), pg_temp.u(114))), 'Anna Old never, Anna Old never', 'with the name from before');
select is((select count(*)::int from public.members m join public.profiles p on p.person_id = m.person_id where m.id in (pg_temp.u(104), pg_temp.u(114)))
  + (select count(*)::int from public.directory_people d join public.profiles p on p.person_id = d.merged_into and p.id = pg_temp.u(17)), 0, 'and in the directory it is no longer this person');
select is(pg_temp.entry(104), 'waiting', 'the list says so');
select is(pg_temp.conf(17, 'code4') || ', ' || pg_temp.conf(15, 'code4'), 'DKR35 ended, DKR35 ended', 'the own code opens nothing any more, for nobody');
select is(pg_temp.conf(17, pg_temp.kept('new')), 'DKR35 ended', 'nor does the code of the owner');
select is((select string_agg(x ->> 'name', ', ') from jsonb_array_elements(pg_temp.as_user(17, 'select public.business_access_ended_v1()::text')::jsonb) x), 'New live', 'the person is told which business ended the membership');
select is(pg_temp.as_user(15, 'select public.business_access_ended_v1()::text'), '[]', 'and nobody else');
select is((select string_agg(concat_ws(': ', x ->> 'name', x ->> 'reason'), ', ') from jsonb_array_elements(pg_temp.list(3)::jsonb -> 'ended') x), 'Theo Taker: It was somebody else', 'the owner reads the history, with the reason');
insert into keep values ('again', pg_temp.new_code(3, 104));
select is(pg_temp.conf(15, pg_temp.kept('again')) || ', ' || pg_temp.annas(), 'yes New live, 15 15', 'a new code of the owner lets the right person in');
select is(pg_temp.personal(15), '1 waits, 0 here, 0 named', 'what is personal goes on waiting');
select is(pg_temp.conf(15, 'code4'), 'DKR30 member_already', 'and the own code does not bring it');

-- ── the other room ──────────────────────────────────────────────────────────────────────────────────────────────────
-- Ben is in the live room alone. A change of his status makes the rule of the pair write a membership in the test room as well.
create or replace function pg_temp.memberships(n int) returns text language sql as $f$
  select coalesce(string_agg(case m.workspace_id when pg_temp.shop('New live') then 'live' else 'test' end || ' ' || m.status, ', ' order by m.workspace_id = pg_temp.shop('New live') desc, m.status), 'none')
    from public.members m where m.user_id = pg_temp.u(n) and m.workspace_id in (pg_temp.shop('New live'), pg_temp.shop('New shop'))
$f$;
savepoint a_pair;
select is(pg_temp.memberships(14), 'live active', 'somebody came for Ben, who is in one room');
savepoint of_its_own;
update public.members set status = 'paused' where id = pg_temp.u(105);
update public.members set status = 'active' where user_id = pg_temp.u(14) and workspace_id = pg_temp.shop('New shop');
select is(pg_temp.memberships(14), 'live paused, test active', 'the rule of the pair makes a membership in the other room');
insert into public.kiosk_devices (workspace_id, company_id, name, secret_hash, enrolled_by)
select workspace_id, workspace_id, 'Test door', repeat('e', 64), id from public.members where user_id = pg_temp.u(14) and workspace_id = pg_temp.shop('New shop');
select is(pg_temp.undo(3, 105) || ', ' || pg_temp.memberships(14), 'true, none', 'the undo ends that one too: no membership of either room is left to the account');
select is((select count(*)::int from public.kiosk_devices where name = 'Test door' and revoked_at is null), 0, 'and what was connected with it');
select is((select count(*)::int from public.members m join public.profiles p on p.person_id = m.person_id where p.id = pg_temp.u(14) and m.workspace_id in (pg_temp.shop('New live'), pg_temp.shop('New shop'))), 0, 'and no record of the business is this person in the directory');
rollback to savepoint of_its_own;
set local session_replication_role = replica;
insert into public.members (id, workspace_id, company_id, user_id, status, person_id, created_datetime, modified_datetime)
select pg_temp.u(124), pg_temp.shop('New shop'), pg_temp.shop('New shop'), p.id, 'active', p.person_id, now() - interval '1 year', now() - interval '1 year' from public.profiles p where p.id = pg_temp.u(14);
set local session_replication_role = origin;
select is(pg_temp.undo(3, 105) || ', ' || pg_temp.memberships(14), 'true, test active', 'a membership the account had before it came is not touched');
rollback to savepoint a_pair;

-- ── the profile ─────────────────────────────────────────────────────────────────────────────────────────────────────
insert into keep values ('dan', pg_temp.new_code(3, 107));
select is(pg_temp.conf(18, pg_temp.kept('dan')), 'yes New live', 'somebody comes for Dan');
select is((select first_name || ' ' || last_name from public.profiles where id = pg_temp.u(18)), 'Dan Old', 'and the empty fields of the profile are filled');
update public.profiles set last_name = 'Mine' where id = pg_temp.u(18);
savepoint foreign_notes;
select is(pg_temp.conf(18, 'code7'), 'yes New live', 'the code of the old server brings what is personal');
-- notes of the copy that name what is not his: the record of another person, one of another business, and a key that is only half there
insert into public.workspace_favorites (user_id, workspace_id)
select pg_temp.u(n), pg_temp.shop(s) from (values (18, 'New live'), (16, 'New live'), (18, 'New shop')) f(n, s) on conflict do nothing;
insert into public.moved_rows_waiting (move_id, workspace_id, table_name, old_user_id, record, done_at, done_how)
select pg_temp.u(41), pg_temp.shop('New live'), 'workspace_favorites', pg_temp.u(57), r, now(), 'placed'
  from (values (jsonb_build_object('user_id', pg_temp.u(16), 'workspace_id', pg_temp.shop('New live'))),
               (jsonb_build_object('user_id', pg_temp.u(18), 'workspace_id', pg_temp.shop('New shop'))),
               (jsonb_build_object('workspace_id', pg_temp.shop('New live')))) x(r);
select is(pg_temp.undo(3, 107), 'true', 'the owner ends it, with notes that name rows of others');
select is((select string_agg(right(user_id::text, 2) || case when workspace_id = pg_temp.shop('New live') then ' live' else ' test' end, ', ' order by user_id, workspace_id = pg_temp.shop('New live'))
             from public.workspace_favorites where user_id in (pg_temp.u(16), pg_temp.u(18))), right(pg_temp.u(16)::text, 2) || ' live, ' || right(pg_temp.u(18)::text, 2) || ' test, ' || right(pg_temp.u(18)::text, 2) || ' live',
  'a note takes back a row of this person in this business, told by its whole key, and no other');
rollback to savepoint foreign_notes;
select is(pg_temp.undo(3, 107), 'true', 'the owner ends it');
select is((select first_name || '/' || last_name from public.profiles where id = pg_temp.u(18)), '/Mine', 'what was filled goes, what the person changed since stays');
select is((select identity ->> 'first_name' from public.managed_identities where member_id = pg_temp.u(107)), 'Dan', 'and the business has its own words about Dan again');

-- ── who may, and what is kept ───────────────────────────────────────────────────────────────────────────────────────
select is((select count(*)::int from unnest(array['anon', 'authenticated', 'service_role']) r, unnest(array['business_move_owner_codes', 'business_move_before', 'business_move_undone']) t
            where has_table_privilege(r, 'public.' || t, 'select')), 0, 'no role of the app reads the codes, the values from before or the history');
select is((select count(*)::int from unnest(array['business_move_owner_code_v1(uuid, uuid)', 'business_move_undo_v1(uuid, uuid, text)', 'business_access_ended_v1()']) f
            where has_function_privilege('anon', 'public.' || f, 'execute')), 0, 'nobody calls anything without a sign-in');
select is((select count(*)::int from public.business_move_before where member_id in (pg_temp.u(104), pg_temp.u(107))), 1, 'the values from before go with the undo; those of the person who is in stay for thirty days');
select public.member_records_erase(pg_temp.shop('New live'), pg_temp.u(104));
select is((select count(*)::int from public.business_move_before where member_id = pg_temp.u(104)) || ' ' || (select count(*) from public.business_move_undone where member_id = pg_temp.u(104) and reason <> ''), '0 0',
  'when the member is erased, so are the values from before and the words about them');

select * from finish();
rollback;
