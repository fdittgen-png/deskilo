-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The end of a membership, and every other change of its status, is asked for once (1447): a repeated request gets the first
-- answer whatever became of it, a second one finds the one that waits, and only a new request after the decision opens another.
begin;
select plan(78);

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

-- ── a payment of somebody who left and stays a customer ──
-- 5 left with an account and is kept as a customer; 210 is run by the business, has no account, left and is kept
update public.workspaces set environment = 'prod' where id = pg_temp.u(101);
update public.workspaces set feature_flags = feature_flags || '{"billingCustomers": true, "invoicing": true, "standaloneInvoicing": true, "managedProfiles": true, "moneyTab": true}' where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, status, origin, managed_by, managed_name, joined_at)
values (pg_temp.u(210), pg_temp.u(101), null, 'active', 'delegated', pg_temp.u(1), 'Hana Kept', '2026-01-01');
insert into public.managed_identities (member_id, workspace_id, identity) values (pg_temp.u(210), pg_temp.u(101), '{"first_name": "Hana", "last_name": "Kept"}');
do $$ begin perform pg_temp.q(1, format('select public.request_member_status_change(%L, %L)::text', pg_temp.u(210), 'exited')); end $$;
create function pg_temp.keep(n int, p_req int) returns text language sql as $$
  select pg_temp.q(1, format('select public.former_member_stays_customer_v1(%L, %L, 0, %L)::text', pg_temp.u(101), pg_temp.u(n), pg_temp.u(p_req)));
$$;
create function pg_temp.pay(n int, p_req int) returns text language sql as $$
  select pg_temp.q(1, format('select public.record_payment(p_workspace_id => %L, p_member_id => %L, p_amount_cents => 4200, p_method => %L, p_request_id => %L)::text',
    pg_temp.u(101), pg_temp.u(n), 'cash', pg_temp.u(p_req)));
$$;
create function pg_temp.held(n int) returns text language sql as $$
  select count(*) || '/' || coalesce(sum(amount_cents), 0) from public.ledger_entries where member_id = pg_temp.u(n) and category = 'payment' and kind = 'credit';
$$;
select unalike(pg_temp.keep(210, 401), 'ERR%', 'who left without an account stays a customer');
select unalike(pg_temp.keep(205, 402), 'ERR%', 'and so does who left with one');
select is(pg_temp.status(210) || ' ' || pg_temp.status(205), 'exited exited', 'both have left');
create temp table p as select pg_temp.pay(210, 411) as bare, pg_temp.pay(205, 412) as held;
select unalike((select bare from p), 'ERR%', 'the owner records a payment for who has no account');
select is((select status from public.events where id::text = (select bare from p)), 'confirmed', 'it is confirmed at once');
select is(pg_temp.held(210), '1/4200', 'and the account holds it once');
select unalike((select held from p), 'ERR%', 'the owner records a payment for who has an account');
create function pg_temp.st(p_event text) returns text language sql as $$ select status from public.events where id::text = p_event $$;
create function pg_temp.left_said(p_event text) returns text language sql as $$ select payload ->> 'subject_left' from public.events where id::text = p_event $$;
create function pg_temp.say(n int, p_event text, p_yes boolean default true) returns text language sql as $$
  select pg_temp.q(n, format('select public.respond_to_event(%L, %L)::text', p_event, p_yes));
$$;
-- what the owner is told of a request that waits
create function pg_temp.waits(p_event text) returns jsonb language sql as $$
  select public.request_waits_json(e, pg_temp.u(201), true) from public.events e where e.id::text = p_event;
$$;
select is(pg_temp.st((select held from p)), 'pending', 'it waits for a validator: the owner confirms nothing alone where somebody else can');
select is((pg_temp.waits((select held from p)) -> 'away') is null and not (pg_temp.waits((select held from p)) ->> 'short')::boolean, true,
  'and nobody is told that it waits for the person');
select alike(pg_temp.say(1, (select held from p)), 'ERR DKN01%', 'the owner who recorded it does not confirm it');
select alike(pg_temp.say(5, (select held from p)), 'ERR DKN01%', 'nor does who left');
select unalike(pg_temp.say(2, (select held from p)), 'ERR%', 'a validator says yes');
select is(pg_temp.st((select held from p)) || ' ' || pg_temp.held(205), 'confirmed 1/4200',
  'a payment for a customer who left with an account is confirmed by a validator, and the account holds it once');
select is(pg_temp.left_said((select held from p)), 'true', 'the request keeps that the person was not asked because they had left');

-- a no books nothing
create temp table no as select pg_temp.pay(205, 413) as id;
select unalike(pg_temp.say(2, (select id from no), false), 'ERR%', 'a validator says no to another one');
select is(pg_temp.st((select id from no)) || ' ' || pg_temp.held(205) || ' ' || pg_temp.left_said((select id from no)), 'rejected 1/4200 true',
  'it books nothing, and says too that the person had left');

-- active: their own yes is asked for, as before; once they leave, the yes that was given is enough
create temp table w as select pg_temp.pay(206, 414) as id;
select unalike(pg_temp.say(2, (select id from w)), 'ERR%', 'a validator says yes to a payment of an active member');
select is(pg_temp.st((select id from w)) || ' ' || pg_temp.held(206), 'pending 0/0', 'which does not confirm it: the member is asked');
select alike(pg_temp.say(2, (select id from w)), 'ERR DKD01%', 'and the validator cannot say it again');
do $$ begin perform pg_temp.ask(206, 'exited', 415); end $$;
select is(pg_temp.status(206) || ' ' || pg_temp.st((select id from w)) || ' ' || pg_temp.held(206), 'exited confirmed 1/4200',
  'when the member leaves it is confirmed and booked once');
select is(pg_temp.left_said((select id from w)), 'true', 'and says why the member was not asked');

-- the rule of the business stays: of two yeses one is still missing after the person left
insert into public.validation_policies (workspace_id, event_type, required_count, admins_may_validate) values (pg_temp.u(101), 'payment', 2, true);
update public.members set is_admin = true where id = pg_temp.u(204);
create temp table two as select pg_temp.pay(207, 416) as id;
do $$ begin perform pg_temp.say(2, (select id from two)); perform pg_temp.ask(207, 'exited', 417); end $$;
select is(pg_temp.status(207) || ' ' || pg_temp.st((select id from two)) || ' ' || pg_temp.held(207), 'exited pending 0/0',
  'a rule for two waits for the second validator after the person left');
select alike(pg_temp.say(1, (select id from two)), 'ERR DKN01%', 'which is not whoever recorded it');
select unalike(pg_temp.say(4, (select id from two)), 'ERR%', 'the second validator says yes');
select is(pg_temp.st((select id from two)) || ' ' || pg_temp.held(207), 'confirmed 1/4200', 'and it is booked once');
delete from public.validation_policies where workspace_id = pg_temp.u(101);

-- the other kinds: a charge, a booking and a usage taken back, recorded by the owner for member n
create function pg_temp.rec(p_type text, n int) returns text language sql as $$
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (pg_temp.u(101), p_type, 'submitted', pg_temp.u(201), pg_temp.u(n),
          case p_type when 'service_charge' then '{"name": "Print", "quantity": 1, "amount_cents": 700}'::jsonb else '{}'::jsonb end, 'pending')
  returning id::text;
$$;
create temp table kinds as
  select k.type, pg_temp.rec(k.type, 209) as gone, pg_temp.rec(k.type, 208) as here
    from (values ('service_charge'), ('reservation'), ('usage_record_delete')) k(type);
select is(pg_temp.status(209) || ' ' || pg_temp.status(208), 'exited active', 'one has left, one left and came back');
do $$ begin perform pg_temp.say(2, gone), pg_temp.say(2, here) from kinds; end $$;
select is((select string_agg(distinct pg_temp.st(gone), ',') from kinds), 'confirmed', 'for who left a validator decides every kind');
select is((select string_agg(distinct pg_temp.st(here), ',') from kinds), 'pending', 'for who is here the validator alone decides none');
select is((select count(*) || '/' || sum(amount_cents) from public.ledger_entries where member_id = pg_temp.u(209) and kind = 'charge' and category = 'service'),
  '1/700', 'the charge stands once');
select alike(pg_temp.q(1, format('select public.admin_create_reservation_for(%L, %L, %L, now(), now() + interval ''1 hour'')::text',
  pg_temp.u(101), pg_temp.u(205), pg_temp.u(299))), 'ERR DKN04%', 'a place is still booked for nobody who left');

-- who came back is asked again
create temp table back as select pg_temp.pay(208, 418) as id;
do $$ begin perform pg_temp.say(2, (select id from back)); end $$;
select is(pg_temp.st((select id from back)), 'pending', 'who came back is asked for what is recorded from then on');
select unalike(pg_temp.say(8, (select id from back)), 'ERR%', 'they say yes');
select is(pg_temp.st((select id from back)) || ' ' || pg_temp.held(208), 'confirmed 1/4200', 'which confirms it');
select is(pg_temp.left_said((select id from back)), null, 'and it says nothing of having left');

-- a pause is no end: the request waits for the person
update public.members set status = 'paused' where id = pg_temp.u(208);
create temp table rest as select pg_temp.pay(208, 419) as id;
do $$ begin perform pg_temp.say(2, (select id from rest)); end $$;
select is(pg_temp.st((select id from rest)) || ' ' || (pg_temp.waits((select id from rest)) ->> 'away'), 'pending true',
  'somebody whose membership pauses is waited for');
update public.members set status = 'active' where id = pg_temp.u(208);

-- a day in a closed period of the books keeps nobody from leaving: the request stays, and whoever recorded it takes it back
insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
values (pg_temp.u(501), pg_temp.u(101), 'payment', 'submitted', pg_temp.u(201), pg_temp.u(204),
        '{"amount_cents": 900, "paid_on": "2026-05-10", "period": "2026-05"}', 'pending');
do $$ begin perform pg_temp.say(2, pg_temp.u(501)::text); end $$;
insert into public.book_periods (workspace_id, period_from, period_to, reason, closed_by_member_id)
values (pg_temp.u(101), '2026-05-01', '2026-05-31', 'owner', pg_temp.u(201));
do $$ begin perform pg_temp.decide(pg_temp.ask(204, 'exited', 421), true); end $$;
select is(pg_temp.status(204) || ' ' || pg_temp.st(pg_temp.u(501)::text) || ' ' || pg_temp.held(204), 'exited pending 0/0',
  'a payment of a closed period is not booked, and the member leaves all the same');
select unalike(pg_temp.q(1, format('select public.withdraw_event_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(422), pg_temp.u(501))), 'ERR%',
  'whoever recorded it takes it back');

-- where nobody else can decide, the owner decides their own recording alone, and that is kept
update public.members set is_admin = false where id in (pg_temp.u(202), pg_temp.u(204));
create temp table sole as select pg_temp.pay(205, 420) as id;
select is(pg_temp.waits((select id from sole)) ->> 'alone', 'true', 'nobody else can decide: it is the owner''s');
select unalike(pg_temp.say(1, (select id from sole)), 'ERR%', 'the owner says yes');
select is(pg_temp.st((select id from sole)) || ' ' || pg_temp.held(205), 'confirmed 2/8400', 'and it is booked once');
select is((select count(*) from public.events where workspace_id = pg_temp.u(101) and type = 'sole_decision' and payload ->> 'event_id' = (select id from sole)),
  1::bigint, 'the business keeps that the owner decided it alone');

select * from finish();
rollback;
