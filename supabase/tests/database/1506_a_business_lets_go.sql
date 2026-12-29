-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The switch of a business to another server, each step of it and what each refuses. One database plays both servers: "Go shop" leaves
-- it, and "New shop" arrives here. That never two servers may write is counted in scripts/business_move_switch_check.sh. Rolled back.
begin;
select no_plan();

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8506-%s', lpad(n::text, 12, '0'))::uuid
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

-- person 1 runs the server, 2 owns Go shop, 3 owns New shop, 4 is a member of Go shop
do $$
declare r text;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'go-' || n || '@test.example', '', now(), now(), now()
    from generate_series(1, 4) n;
  insert into public.platform_admins (user_id) values (pg_temp.u(1));
  r := pg_temp.as_user(2, format('select public.create_workspace_once(%L, ''Go shop'', ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', false, ''{}'')::text', pg_temp.u(11)));
  if r like 'ERR%' then raise exception 'fixture: %', r; end if;
  r := pg_temp.as_user(3, format('select public.create_workspace_once(%L, ''New shop'', ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', false, ''{}'')::text', pg_temp.u(12)));
  if r like 'ERR%' then raise exception 'fixture: %', r; end if;
  insert into public.members (workspace_id, user_id, status) values (pg_temp.shop('Go shop'), pg_temp.u(4), 'active');
end $$;
set local session_replication_role = replica;
delete from public.push_config;
insert into public.push_config (id, functions_url, anon_key) values (true, 'https://old.example/functions/v1', 'anon');
insert into public.remote_business_links (link_id, workspace_id, company_id, inviting, side, member_id, state, peer_origin, peer_name)
select pg_temp.u(60), m.workspace_id, m.company_id, true, 'seller', m.id, 'active', 'https://partner.example', 'Bean Partner'
  from public.members m where m.workspace_id = pg_temp.shop('Go shop') and m.is_owner;
insert into public.business_outbox (event_id, workspace_id, company_id, link_id, generation, kind, body, sequence)
select pg_temp.u(61), w.id, w.company_id, pg_temp.u(60), 1, 'order', '{}', 1 from public.workspaces w where w.id = pg_temp.shop('Go shop');
set local session_replication_role = origin;

-- the pass
select is(pg_temp.as_user(1, 'select public.operator_move_pass_v1() ->> ''pass''', 'aal1') like 'ERR%', true, 'no pass without the second factor');
select is(pg_temp.as_user(2, 'select public.operator_move_pass_v1() ->> ''pass''') like 'ERR%', true, 'and none for who does not run the server');
insert into keep values ('pass', pg_temp.as_user(1, 'select public.operator_move_pass_v1() ->> ''pass'''));
select matches(pg_temp.kept('pass'), '^[0-9a-f]{40}$', 'the operator gets a pass of 160 bits');
select is((select count(*)::int from public.business_move_passes p where to_jsonb(p)::text like '%' || pg_temp.kept('pass') || '%'), 0, 'the server keeps only its SHA-256');

-- the owner's yes
insert into keep values ('text', jsonb_build_object('format', 1, 'place', pg_temp.u(70), 'business', pg_temp.shop('Go shop'), 'server', pg_temp.u(80),
  'address', 'https://new.example', 'key', 'publishable', 'name', 'New house', 'country', 'DE', 'hand_back', public.business_move_print('the way back'))::text);
create or replace function pg_temp.agrees(n int, p jsonb, p_aal text default 'aal2') returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.business_move_agree_v1(%L, %L) ->> ''address''', pg_temp.shop('Go shop'), p), p_aal)
$f$;
select is(pg_temp.agrees(4, pg_temp.kept('text')::jsonb), 'ERR DKR27 not_owner', 'a member does not decide where the business goes');
select is(pg_temp.agrees(1, pg_temp.kept('text')::jsonb), 'ERR DKR27 not_owner', 'nor does the operator');
select is(pg_temp.agrees(2, pg_temp.kept('text')::jsonb, 'aal1'), 'ERR DKR27 second_factor', 'the owner gives the second factor');
select is(pg_temp.agrees(2, '[]'), 'ERR DKR27 place_text', 'a list is no place');
select is(pg_temp.agrees(2, pg_temp.kept('text')::jsonb - 'hand_back'), 'ERR DKR27 place_text', 'nor is a part of a text');
select is(pg_temp.agrees(2, pg_temp.kept('text')::jsonb || '{"address": "http://new.example"}'), 'ERR DKR27 place_text', 'nor an address without https');
select is(pg_temp.agrees(2, pg_temp.kept('text')::jsonb || jsonb_build_object('business', pg_temp.u(99))), 'ERR DKR27 other_business', 'nor a place for another business');
select is(pg_temp.agrees(2, pg_temp.kept('text')::jsonb || '{"address": "https://old.example"}'), 'ERR DKR27 same_server', 'nor a place on this server');
create or replace function pg_temp.last(p_place uuid default pg_temp.u(70), p_pass text default pg_temp.kept('pass')) returns jsonb language sql as $f$
  select public.business_move_last_copy(p_pass, pg_temp.shop('Go shop'), p_place)
$f$;
select is(pg_temp.said(pg_temp.last(), 'release'), 'no: not_agreed', 'no last copy before the owner agreed');
select is(pg_temp.agrees(2, pg_temp.kept('text')::jsonb), 'https://new.example', 'the owner agrees');
select is(pg_temp.agrees(2, pg_temp.kept('text')::jsonb), 'https://new.example', 'and may say it again');
select is((select count(*)::int from public.business_departures where business_id = pg_temp.shop('Go shop')), 1, 'which writes nothing');
-- another business of this server with the number of the same place
create or replace function pg_temp.other_agrees() returns text language sql as $f$
  select pg_temp.as_user(3, format('select public.business_move_agree_v1(%L, %L) ->> ''address''', pg_temp.shop('New shop'),
                                   pg_temp.kept('text')::jsonb || jsonb_build_object('business', pg_temp.shop('New shop'))))
$f$;
select is(pg_temp.other_agrees(), 'ERR DKR27 place_taken', 'a place belongs to one business');
-- who owns only the test room does not decide, and hears no more than a stranger
savepoint before_a_pair;
set local session_replication_role = replica;
update public.workspaces set environment = 'prod', pair_id = pg_temp.u(50) where id = pg_temp.shop('Go shop');
update public.workspaces set pair_id = pg_temp.u(50) where id = pg_temp.shop('New shop');
set local session_replication_role = origin;
select is(pg_temp.as_user(3, format('select public.business_move_agree_v1(%L, %L)::text', pg_temp.shop('New shop'), pg_temp.kept('text'))), 'ERR DKR27 not_owner', 'the owner of the test room alone does not agree');
select is(pg_temp.as_user(3, format('select public.business_move_v1(%L)::text', pg_temp.shop('New shop'))), 'ERR DKR27 not_owner', 'nor reads where the business goes');
select is(pg_temp.as_user(3, format('select public.business_move_v1(%L)::text', pg_temp.u(99))), 'ERR DKR27 not_owner', 'the same answer as for a number nobody has');
select is(pg_temp.as_user(2, format('select public.business_move_v1(%L) ->> ''address''', pg_temp.shop('New shop'))), 'https://new.example', 'the owner of the live room reads it from either room');
rollback to savepoint before_a_pair;

-- the last copy
select is(pg_temp.said(pg_temp.last(p_pass := 'wrong'), 'release'), 'no: pass', 'no step without a pass');
update public.business_move_passes set until = now() - interval '1 second';
select is(pg_temp.said(pg_temp.last(), 'release'), 'no: pass', 'nor with one that ran out');
update public.business_move_passes set until = now() + interval '15 minutes';
select is(pg_temp.said(pg_temp.last(pg_temp.u(71)), 'release'), 'no: not_agreed', 'nor for a place the owner does not know');
select is(pg_temp.said(pg_temp.last(), 'release'), 'no: not_at_rest', 'nor while people work in it');
create or replace function pg_temp.rests() returns text language sql as $f$
  select pg_temp.as_user(1, format('select public.operator_rest_business_v1(%L, ''moving_away'') ->> ''reason''', pg_temp.shop('Go shop')))
$f$;
select is(pg_temp.rests(), 'moving_away', 'the business goes to rest');
select is(pg_temp.said(pg_temp.last(), 'release'), 'no: too_early', 'the last copy waits for two hours');
update public.businesses_at_rest set rested_at = now() - interval '121 minutes';
select is(pg_temp.said(pg_temp.last(), 'release'), 'no: message_waits', 'a message to a partner still waits');
select ok(pg_temp.last() ->> 'said' like '%Bean Partner%', 'and the refusal names the partner');
set local session_replication_role = replica;
delete from public.business_outbox where event_id = pg_temp.u(61);
set local session_replication_role = origin;
insert into keep values ('first', pg_temp.said(pg_temp.last(), 'release'));
select matches(pg_temp.kept('first'), '^[0-9a-f]{64}$', 'the last copy gets the SHA-256 of the release');
create or replace function pg_temp.receipt(p_release text) returns jsonb language sql as $f$
  select jsonb_build_object('format', 1, 'business', pg_temp.shop('Go shop'), 'place', pg_temp.u(70), 'server', pg_temp.u(80), 'copy', repeat('a', 64), 'release', p_release, 'rows', 12, 'files', 3)
$f$;
create or replace function pg_temp.go(p jsonb) returns text language sql as $f$
  select pg_temp.said(public.business_move_let_go(pg_temp.kept('pass'), p), 'again')
$f$;
select is(pg_temp.go(pg_temp.receipt(pg_temp.kept('first'))), 'no: no_copy', 'a copy that never ended lets nothing go');
insert into keep values ('second', pg_temp.said(pg_temp.last(), 'release'));
select is(pg_temp.said(public.business_move_copied(pg_temp.shop('Go shop'), pg_temp.u(70), pg_temp.kept('first'), repeat('b', 64), 12, 3), 'copied'), 'no: newer_copy', 'the older copy is worthless');
select is(pg_temp.said(public.business_move_copied(pg_temp.shop('Go shop'), pg_temp.u(70), pg_temp.kept('second'), repeat('a', 64), 12, 3), 'copied'), 'true', 'the newer one is whole');

-- letting go
select is(pg_temp.go('{"format": 1}'), 'no: receipt_place', 'a receipt names its place');
select is(pg_temp.go(pg_temp.receipt(pg_temp.kept('first'))), 'no: receipt', 'the receipt of the older copy lets nothing go');
select is(pg_temp.go(pg_temp.receipt(pg_temp.kept('second')) || jsonb_build_object('business', pg_temp.shop('New shop'))), 'no: receipt_place', 'nor one for another business');
select is(pg_temp.go(pg_temp.receipt(pg_temp.kept('second')) || '{"rows": 13}'), 'no: receipt', 'nor does a changed one');
select is(pg_temp.said(public.business_move_release(pg_temp.kept('pass'), pg_temp.shop('Go shop'), pg_temp.u(70)), 'release'), 'no: not_released', 'nobody sees the release before');
select is(pg_temp.as_user(2, format('select public.business_move_v1(%L) ->> ''release''', pg_temp.shop('Go shop'))), null, 'nor does the owner');
savepoint before_a_right;
select is(pg_temp.as_user(4, format('select public.leave_workspace(%L)::text', pg_temp.shop('Go shop'))) like 'ERR%', false, 'somebody leaves after the last copy');
select is(pg_temp.go(pg_temp.receipt(pg_temp.kept('second'))), 'no: changed', 'then a new last copy is needed');
rollback to savepoint before_a_right;
savepoint before_a_file;
insert into storage.objects (bucket_id, name) values ('floor-plans', pg_temp.shop('Go shop') || '/late');
select is(pg_temp.go(pg_temp.receipt(pg_temp.kept('second'))), 'no: changed', 'a file that came after it needs one too');
rollback to savepoint before_a_file;
savepoint before_waking;
select is(pg_temp.as_user(1, format('select public.operator_wake_business_v1(%L) ->> ''at_rest''', pg_temp.shop('Go shop'))), 'false', 'the operator wakes it');
select is((select release from public.business_departures where place_id = pg_temp.u(70)), null, 'which destroys the release');
select is(pg_temp.go(pg_temp.receipt(pg_temp.kept('second'))), 'no: no_copy', 'so it is not let go any more');
rollback to savepoint before_waking;
select is(pg_temp.go(pg_temp.receipt(pg_temp.kept('second'))), 'false', 'the server lets go');
select is(pg_temp.go(pg_temp.receipt(pg_temp.kept('second'))), 'true', 'asked again it says the same');
insert into keep values ('release', pg_temp.said(public.business_move_release(pg_temp.kept('pass'), pg_temp.shop('Go shop'), pg_temp.u(70)), 'release'));
select is(public.business_move_print(pg_temp.kept('release')), pg_temp.kept('second'), 'the release is the one of the newest copy');
select is(pg_temp.as_user(2, format('select public.business_move_v1(%L) ->> ''release''', pg_temp.shop('Go shop'))), pg_temp.kept('release'), 'the owner sees it as well');
select is(pg_temp.as_user(1, format('select public.operator_wake_business_v1(%L)::text', pg_temp.shop('Go shop'))), 'ERR DKR26 moved_away', 'nobody wakes it');
select is(pg_temp.agrees(2, pg_temp.kept('text')::jsonb || jsonb_build_object('place', pg_temp.u(72))), 'ERR DKR27 released', 'and nobody sends it elsewhere');
select is(pg_temp.said(pg_temp.last(), 'release'), 'no: released', 'there is no newer copy');
select is(public.business_move_left(jsonb_build_array(jsonb_build_object('business', pg_temp.shop('Go shop'), 'place', pg_temp.u(70)),
  jsonb_build_object('business', pg_temp.shop('New shop'), 'place', pg_temp.u(70)), jsonb_build_object('business', pg_temp.shop('Go shop'), 'place', pg_temp.u(79)))), jsonb_build_array(pg_temp.u(70), pg_temp.u(79)), 'which business the server does not know as left, by its place and its own number');

-- the way back
create or replace function pg_temp.back(p_code text) returns text language sql as $f$
  select pg_temp.said(public.business_move_wake(pg_temp.kept('pass'), pg_temp.shop('Go shop'), pg_temp.u(70), p_code), 'again')
$f$;
savepoint before_tries;
select is(array(select pg_temp.back('wrong ' || n) from generate_series(1, 11) n), array_fill('no: code'::text, array[10]) || 'no: tries'::text, 'ten wrong codes an hour');
select is(pg_temp.back('the way back'), 'no: tries', 'then the right one waits too');
rollback to savepoint before_tries;
select is(pg_temp.back('the way back'), 'false', 'the code of the hand-back wakes it');
select is(public.business_at_rest(pg_temp.shop('Go shop')), false, 'it goes on here');
select is(pg_temp.other_agrees(), 'ERR DKR27 place_taken', 'the place stays with the business that used it');
select is(pg_temp.agrees(2, pg_temp.kept('text')::jsonb), 'ERR DKR27 place_taken', 'and is not used a second time');
select is(pg_temp.back('the way back'), 'true', 'asked again it says the same');

-- the new server: a place
create or replace function pg_temp.place(p_business uuid, p_country text default 'DE') returns jsonb language sql as $f$
  select public.business_move_place(pg_temp.kept('pass'), p_business, 'New house', p_country, 'publishable')
$f$;
select is(pg_temp.said(pg_temp.place(pg_temp.shop('New shop')), 'place'), 'no: is_here', 'no place for a business that is here');
select is(pg_temp.said(pg_temp.place(pg_temp.u(90), 'Germany'), 'place'), 'no: place_words', 'nor without the country as two capitals');
insert into keep select 'place', pg_temp.place(pg_temp.u(90)) ->> 'place';
select is(pg_temp.place(pg_temp.u(90)) ->> 'place', pg_temp.kept('place'), 'asked again it is the same place');
select ok(position((select hand_back from public.business_places where id = pg_temp.kept('place')::uuid) in pg_temp.place(pg_temp.u(90))::text) = 0, 'its text does not hold the code of the hand-back');
-- New shop stands in for the business that arrived there
update public.business_places set business_id = pg_temp.shop('New shop') where id = pg_temp.kept('place')::uuid;
select is(public.business_move_place_problem(pg_temp.u(99), public.installation_id(), array[pg_temp.shop('New shop')]) is null, false, 'a copy for a place of another server does not come in');
select is(public.business_move_place_problem(pg_temp.kept('place')::uuid, public.installation_id(), array[pg_temp.u(91)]) is null, false, 'nor does another business');
create or replace function pg_temp.starts(p_release text) returns text language sql as $f$
  select pg_temp.said(public.business_move_start(pg_temp.kept('pass'), pg_temp.kept('place')::uuid, p_release), 'again')
$f$;
select is(pg_temp.starts('the release'), 'no: not_arrived', 'nothing starts before it arrived');
insert into public.business_moves (id, workspace_id, from_server, copy_fingerprint, row_counts)
values (pg_temp.u(95), pg_temp.shop('New shop'), pg_temp.u(80), repeat('c', 64), '{}');
insert into public.businesses_at_rest (workspace_id, reason) values (pg_temp.shop('New shop'), 'arrived');
select is(public.business_move_arrive(pg_temp.kept('place')::uuid, public.installation_id(), array[pg_temp.shop('New shop')], pg_temp.u(95), repeat('c', 64),
                                      public.business_move_print('the release')), null, 'the copy takes its place');
select is(public.business_move_arrive(pg_temp.kept('place')::uuid, public.installation_id(), array[pg_temp.shop('New shop')], pg_temp.u(96), repeat('d', 64),
                                      public.business_move_print('another')) is null, false, 'a second copy finds it taken');
-- start or hand back
select is(pg_temp.starts(''), 'no: release', 'no start without the release');
select is(pg_temp.starts(pg_temp.kept('release')), 'no: release', 'nor with another one');
savepoint elsewhere;
update public.push_config set functions_url = 'https://clone.example/functions/v1';
select is(pg_temp.starts('the release'), 'no: other_server', 'nor on a clone under another address');
rollback to savepoint elsewhere;
savepoint before_hand_back;
select is(pg_temp.said(public.business_move_hand_back(pg_temp.kept('pass'), pg_temp.kept('place')::uuid), 'again'), 'false', 'the copy is handed back');
select is(pg_temp.starts('the release'), 'no: handed_back', 'then it never starts');
select is(pg_temp.said(public.business_move_hand_back_code(pg_temp.kept('pass'), pg_temp.kept('place')::uuid), 'code'), 'no: not_handed_back', 'no code while the copy lies here');
set local session_replication_role = replica;
delete from public.business_moves where id = pg_temp.u(95);
set local session_replication_role = origin;
select is(public.business_move_print(pg_temp.said(public.business_move_hand_back_code(pg_temp.kept('pass'), pg_temp.kept('place')::uuid), 'code')),
          (select public.business_move_print(hand_back) from public.business_places where id = pg_temp.kept('place')::uuid), 'the code comes when it is gone');
rollback to savepoint before_hand_back;
select is(pg_temp.starts(' THE RELEASE '), 'false', 'it starts with the release');
select is(public.business_at_rest(pg_temp.shop('New shop')), false, 'and people work in it');
select is(pg_temp.starts('the release'), 'true', 'asked again nothing is written');
select is(pg_temp.said(public.business_move_hand_back(pg_temp.kept('pass'), pg_temp.kept('place')::uuid), 'again'), 'no: started', 'it is not handed back any more');
select is((select count(*)::int from public.database_authority_audit a where a.actor = 'instance_operator:' || pg_temp.u(1)
            and a.action in ('business_move_pass', 'business_last_copy', 'business_let_go', 'business_place_made', 'business_woken')), 7, 'each step names its person in the audit');
select is((select count(*)::int from public.database_authority_audit a, pg_temp.keep k where k.name in ('pass', 'release') and position(k.v in a.detail::text) > 0), 0, 'and no code');
select * from finish();
rollback;
