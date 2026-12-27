-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The end of a membership, and every other change of its status, is asked for once (1447): a repeated request gets the first
-- answer whatever became of it, a second one finds the one that waits, and only a new request after the decision opens another.
begin;
select plan(37);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00001447' || lpad(n::text, 4, '0'))::uuid;
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'once-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 9) n;
-- 1 the owner, 2 an admin who validates, 3 whoever manages the members and asks, 4 to 9 members
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, role_permissions, feature_flags)
values (pg_temp.u(101), 'Once', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"member": ["makeReservations"]}', '{"customRoles": true}');
delete from public.validation_policies where workspace_id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n in (1, 2), 'active', '2026-01-01' from generate_series(1, 9) n;
do $$ declare r uuid; begin
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (pg_temp.u(101), 'people', array['manageMembers']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(101), r, pg_temp.u(203));
end $$;

-- as person n: the text of a scalar, or ERR with the code and the words
create function pg_temp.q(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return coalesce(v, 'null');
exception when others then
  execute 'reset role';
  return 'ERR ' || sqlstate || ' ' || sqlerrm;
end $f$;
-- the status of member n asked for by person 3 with request p_req; without one, the call of an app of the last release
create function pg_temp.ask(n int, p_status text, p_req int default null) returns text language sql as $$
  select pg_temp.q(3, case when p_req is null
    then format('select public.request_member_status_change(p_member_id => %L, p_status => %L)::text', pg_temp.u(n), p_status)
    else format('select public.request_member_status_change(p_member_id => %L, p_status => %L, p_request_id => %L)::text',
                pg_temp.u(n), p_status, pg_temp.u(p_req)) end);
$$;
-- the event an answer names, or the refusal itself
create function pg_temp.event_of(p_answer text) returns text language sql as $$
  select case when p_answer like 'ERR%' then p_answer else p_answer::jsonb ->> 'event_id' end;
$$;
-- how many changes of member n wait, and how many there ever were
create function pg_temp.waiting(n int) returns bigint language sql as $$
  select count(*) from public.events where type = 'member_status_change' and subject_member_id = pg_temp.u(n) and status = 'pending';
$$;
create function pg_temp.ever(n int) returns bigint language sql as $$
  select count(*) from public.events where type = 'member_status_change' and subject_member_id = pg_temp.u(n);
$$;
create function pg_temp.status(n int) returns text language sql as $$ select status from public.members where id = pg_temp.u(n) $$;
-- the owner's decision on the event an answer names
create function pg_temp.decide(p_answer text, p_yes boolean) returns text language sql as $$
  select pg_temp.q(1, format('select public.respond_to_event(%L, %L)::text', pg_temp.event_of(p_answer), p_yes));
$$;

-- ── where a validator decides ──
insert into public.validation_policies (workspace_id, event_type, required_count, admins_may_validate)
values (pg_temp.u(101), 'member_status_change', 1, true);

do $$ begin perform pg_temp.ask(204, 'exited'); perform pg_temp.ask(204, 'exited'); end $$;
select is(pg_temp.waiting(204), 1::bigint, 'an end asked for twice waits once');
select is(pg_temp.status(204), 'active', 'and the member has not left yet');

create temp table a as select pg_temp.ask(205, 'exited', 301) as first;
create temp table b as select pg_temp.ask(205, 'exited', 301) as again, pg_temp.ask(205, 'exited', 302) as other, pg_temp.ask(205, 'exited') as bare;
select is((select first::jsonb ->> 'pending' from a), 'true', 'a request with an id waits');
select is((select pg_temp.event_of(again) from b), (select pg_temp.event_of(first) from a), 'the same request names the same event');
select is((select again::jsonb ->> 'replayed' from b), 'true', 'and says that it is the answer of before');
select is((select pg_temp.event_of(other) from b), (select pg_temp.event_of(first) from a), 'another request finds the one that waits');
select is((select pg_temp.event_of(bare) from b), (select pg_temp.event_of(first) from a), 'and so does a call without an id');
select is(pg_temp.waiting(205), 1::bigint, 'one waits');
select is((select count(*) from public.events where subject_member_id = pg_temp.u(205)), 1::bigint,
  'one event for the validators, which is what they are told of');

-- the validators are told, nobody else
select is((select status || ' ' || action from public.events where subject_member_id = pg_temp.u(205)), 'pending submitted',
  'it waits as it was submitted');
select is(pg_temp.q(2, format('select count(*)::text from public.events where id = %L', (select pg_temp.event_of(first) from a))), '1',
  'whoever validates reads it');
select is(pg_temp.q(6, format('select count(*)::text from public.events where id = %L', (select pg_temp.event_of(first) from a))), '0',
  'another member does not');

-- an id that already holds a request asks for nothing else
select alike(pg_temp.ask(206, 'exited', 301), 'ERR DKG30%', 'the same id for another member is refused');
select alike(pg_temp.ask(205, 'paused', 301), 'ERR DKG30%', 'the same id for another status is refused');
select is(pg_temp.ever(206) || '/' || pg_temp.ever(205), '0/1', 'and neither leaves an event');

-- another status is another request
select isnt(pg_temp.event_of(pg_temp.ask(205, 'paused', 303)), (select pg_temp.event_of(first) from a), 'a pause beside a waiting end is its own request');
select is(pg_temp.waiting(205), 2::bigint, 'and both wait');

-- a pause from a day on is not the pause of today
do $$ begin perform pg_temp.q(3, format('select public.schedule_member_pause(%L, %L, null, %L)::text', pg_temp.u(207), public.workspace_today(pg_temp.u(101)) + 40, pg_temp.u(304))); end $$;
select is(pg_temp.waiting(207), 1::bigint, 'a pause from a later day waits');
do $$ begin perform pg_temp.ask(207, 'paused', 305); perform pg_temp.ask(207, 'paused', 306); end $$;
select is(pg_temp.waiting(207), 2::bigint, 'a pause of today waits beside it, once');

-- refused by the validator: the same request stays refused, a new one is new
select unalike(pg_temp.decide((select first from a), false), 'ERR%', 'the validator refuses the end');
select is(pg_temp.event_of(pg_temp.ask(205, 'exited', 301)), (select pg_temp.event_of(first) from a), 'the same request still names the refused one');
select is(pg_temp.event_of(pg_temp.ask(205, 'exited', 302)), (select pg_temp.event_of(first) from a), 'and so does the one that found it waiting');
select is((select status from public.events where id = (select pg_temp.event_of(first) from a)::uuid) || ' ' || pg_temp.status(205), 'rejected active',
  'it stays refused and the member stays');
create temp table c as select pg_temp.ask(205, 'exited', 307) as fresh;
select isnt((select pg_temp.event_of(fresh) from c), (select pg_temp.event_of(first) from a), 'a new request is another event');
select unalike(pg_temp.decide((select fresh from c), true), 'ERR%', 'which the validator grants');
select is(pg_temp.status(205), 'exited', 'and the member has left');
-- pausing somebody who left is refused; a repeated request of before is answered, not judged again
select is(pg_temp.event_of(pg_temp.ask(205, 'paused', 303)) is not null and pg_temp.ask(205, 'paused', 303) not like 'ERR%', true,
  'a repeated request is answered before the state is looked at');
select alike(pg_temp.ask(205, 'paused', 308), 'ERR DKM01%', 'a new one is refused as before');

-- ── where nobody decides ──
delete from public.validation_policies where workspace_id = pg_temp.u(101);
create temp table d as select pg_temp.ask(208, 'exited', 311) as first;
select is((select first::jsonb ->> 'pending' from d) || ' ' || pg_temp.status(208), 'false exited', 'the end is made at once');
select is(pg_temp.ask(208, 'exited', 311)::jsonb ->> 'pending', 'false', 'the same request gets the same answer');
select is(pg_temp.ever(208), 1::bigint, 'and was made once');
select alike(pg_temp.ask(209, 'exited', 311), 'ERR DKG30%', 'the same id for another member is refused here too');
do $$ begin perform pg_temp.ask(208, 'active', 312); end $$;
select isnt(pg_temp.status(208), 'exited', 'the person came back');
do $$ begin perform pg_temp.ask(208, 'exited', 311); end $$;
select isnt(pg_temp.status(208), 'exited', 'and the late repetition of the end does not end it again');
select is(pg_temp.ask(209, 'exited')::jsonb ->> 'pending', 'false', 'a call without an id is made at once as before');
select is(pg_temp.status(209), 'exited', 'and the member has left');

-- one function, whoever calls it by its two names
select is((select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.proname = 'request_member_status_change'), 1::bigint, 'there is one function of the name');

select * from finish();
rollback;
