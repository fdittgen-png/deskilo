-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Who works alone decides their own request, and it is recorded; as soon as somebody else can decide under the rule in
-- force for it, the owner waits for them and reads who they are. A rule for two people is never fulfilled by one. Whoever
-- asked takes a waiting request back, which ends what waited for it. Names go to whoever may see the members.
begin;
select plan(78);

insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select ('00000000-0000-4000-8000-0000543920'||suffix)::uuid,'00000000-0000-0000-0000-000000000000',
 'authenticated','authenticated',suffix||'@own-request.test','',now(),now(),now()
  from unnest(array['a1','a2','a3','a4','a5','a9']) suffix;
update public.profiles p set display_name = n.name
  from (values ('a1', 'Olga'), ('a2', 'Marc'), ('a3', 'Ines'), ('a4', 'Ben'), ('a5', 'Eva'), ('a9', 'Foreign')) n(suffix, name)
 where p.id = ('00000000-0000-4000-8000-0000543920'||n.suffix)::uuid;

insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,role_permissions,feature_flags) values
 ('00000000-0000-4000-8000-0000543920b1','One owner','FR','EUR','Europe/Paris','00000000-0000-4000-8000-0000543920a1','prod','{}',
  '{"moneyTab":true,"priceNegotiations":true,"purchases":true,"services":true,"invoicing":true}'),
 ('00000000-0000-4000-8000-0000543920b2','Next door','FR','EUR','Europe/Paris','00000000-0000-4000-8000-0000543920a9','prod','{}','{}');
delete from public.validation_policies where workspace_id in
 ('00000000-0000-4000-8000-0000543920b1', '00000000-0000-4000-8000-0000543920b2');
-- Olga owns the business; Ben is a member with a login. Marc and Ines come later. Dora has no login.
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status,managed_name) values
 ('00000000-0000-4000-8000-0000543920c1','00000000-0000-4000-8000-0000543920b1','00000000-0000-4000-8000-0000543920a1',true,true,'active',''),
 ('00000000-0000-4000-8000-0000543920c4','00000000-0000-4000-8000-0000543920b1','00000000-0000-4000-8000-0000543920a4',false,false,'active',''),
 ('00000000-0000-4000-8000-0000543920c5','00000000-0000-4000-8000-0000543920b1',null,false,false,'active','Dora'),
 ('00000000-0000-4000-8000-0000543920c9','00000000-0000-4000-8000-0000543920b2','00000000-0000-4000-8000-0000543920a9',true,true,'active',''),
 ('00000000-0000-4000-8000-0000543920d2','00000000-0000-4000-8000-0000543920b2','00000000-0000-4000-8000-0000543920a2',false,true,'active','');

create function pg_temp.u(p text) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-0000543920' || p)::uuid;
$$;
-- the statement [p_sql] asked by the person [p_user], through an assistant when [p_delegated]
create function pg_temp.as_user(p_user text, p_sql text, p_delegated boolean default false) returns jsonb language plpgsql as $$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2')
    || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return v;
end;
$$;
-- 'done', or the refusal as its code and the reason or status of its detail
create function pg_temp.does(p_user text, p_sql text, p_delegated boolean default false) returns text language plpgsql as $$
declare v_detail text;
begin
  perform pg_temp.as_user(p_user, p_sql, p_delegated);
  return 'done';
exception when others then
  get stacked diagnostics v_detail = pg_exception_detail;
  reset role;
  return trim(concat_ws(' ', sqlstate, case when v_detail like '{%'
    then coalesce(v_detail::jsonb ->> 'reason', v_detail::jsonb ->> 'status') end));
end;
$$;
create function pg_temp.answer(p_event text, p_accept boolean default true) returns text language sql as $$
  select format('select to_jsonb(true) from (select public.respond_to_event(%L, %L)) x', p_event, p_accept);
$$;
create function pg_temp.withdraw(p_event text, p_request uuid default gen_random_uuid(), p_ws text default 'b1') returns text language sql as $$
  select format('select public.withdraw_event_v1(%L, %L, %L)', pg_temp.u(p_ws), p_request, p_event);
$$;
-- a deal of 180.00 the owner proposes for Ben, as its request's id
create function pg_temp.deal(p_user text default 'a1') returns text language plpgsql as $$
declare v_id uuid;
begin
  v_id := (pg_temp.as_user(p_user, format('select to_jsonb(public.propose_price_negotiation(%L, 18000))', pg_temp.u('c4'))) #>> '{}')::uuid;
  return (select event_id::text from public.price_negotiations where id = v_id);
end;
$$;
-- a waiting request of the kind [p_type] that [p_actor] asked about [p_subject]
create function pg_temp.ask(p_type text, p_actor text default 'c1', p_subject text default null, p_payload jsonb default '{}') returns text
language plpgsql as $$
declare v_id uuid;
begin
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (pg_temp.u('b1'), p_type, 'submitted', pg_temp.u(p_actor), pg_temp.u(coalesce(p_subject, p_actor)), p_payload, 'pending')
  returning id into v_id;
  return v_id::text;
end;
$$;
create function pg_temp.status_of(p_event text) returns text language sql as $$
  select status from public.events where id = p_event::uuid;
$$;
create function pg_temp.deal_of(p_event text) returns text language sql as $$
  select status from public.price_negotiations where event_id = p_event::uuid;
$$;
-- what the person reads of one waiting request
create function pg_temp.waits(p_event text, p_user text default 'a1') returns jsonb language sql as $$
  select r - 'event_id' from jsonb_array_elements(
    pg_temp.as_user(p_user, format('select public.decision_waits_v1(%L)', pg_temp.u('b1'))) -> 'requests') r
   where r ->> 'event_id' = p_event;
$$;
-- the decisions recorded as taken alone, sorted by their words (rows of one test carry the same time)
create function pg_temp.alone() returns text language sql as $$
  select coalesce(string_agg(d.words, ', ' order by d.words collate "C"), '')
    from (select concat_ws(' ', e.payload ->> 'what', e.payload ->> 'event_type', e.payload ->> 'amount_cents',
                   e.payload ->> 'currency', right(e.actor_member_id::text, 2), e.status) as words
            from public.events e where e.workspace_id = pg_temp.u('b1') and e.type = 'sole_decision') d;
$$;
-- the rule for price deals
create function pg_temp.rule(p_required int, p_scope text default 'admins', p_people text[] default '{}', p_owner boolean default false,
  p_self boolean default false) returns void language sql as $$
  delete from public.validation_policies where workspace_id = pg_temp.u('b1');
  insert into public.validation_policies (workspace_id, event_type, required_count, admins_may_validate, eligible_admin_ids,
                                          owner_required, validator_scope, owner_may_self_validate)
  values (pg_temp.u('b1'), 'price_negotiation', p_required, true,
          array(select pg_temp.u(x) from unnest(p_people) x), p_owner, p_scope, p_self);
$$;

-- ── 1. alone ────────────────────────────────────────────────────────────
select set_config('t.e1', pg_temp.deal(), true);
select is(pg_temp.waits(current_setting('t.e1')),
  '{"alone": true, "required": 1, "able": 1, "short": false, "can_withdraw": true, "who": [], "more": 0}'::jsonb,
  'the owner reads that nobody else can decide the deal they proposed');
select is(pg_temp.does('a1', pg_temp.answer(current_setting('t.e1'))), 'done', 'and decides it');
select is(pg_temp.status_of(current_setting('t.e1')) || ' ' || pg_temp.deal_of(current_setting('t.e1')), 'confirmed active',
  'the deal applies');
select is(pg_temp.alone(), 'request_accepted price_negotiation c1 applied',
  'it is recorded once: who, what kind of request, and no amount, because whoever approves bills may not read deals');
select is(pg_temp.does('a1', pg_temp.answer(current_setting('t.e1'))), 'DKD01', 'a second answer is refused');
select is(pg_temp.does('a1', pg_temp.answer(current_setting('t.e1'), false)), 'DKD01', 'and so is the opposite one');
select is(pg_temp.alone(), 'request_accepted price_negotiation c1 applied', 'neither records anything');
select is((select count(*)::int from public.event_decisions where event_id = current_setting('t.e1')::uuid), 1, 'there is one decision');
select set_config('t.e2', pg_temp.deal(), true);
select is(pg_temp.does('a1', pg_temp.answer(current_setting('t.e2'), false)), 'done', 'alone, the owner also declines their own');
select is(pg_temp.deal_of(current_setting('t.e2')), 'rejected', 'the declined deal ends');
select set_config('t.e3', pg_temp.ask('expense', p_payload => '{"amount_cents": 4200}'), true);
select is(pg_temp.does('a1', pg_temp.answer(current_setting('t.e3'))), 'done', 'an expense of the owner is theirs to decide, alone');
select is(pg_temp.alone(), 'request_accepted expense 4200 EUR c1 applied, '
  || 'request_accepted price_negotiation c1 applied, request_declined price_negotiation c1 applied', 'its amount is recorded: whoever reads these records may read expenses');
select is(pg_temp.does('a1', pg_temp.answer(pg_temp.ask('service_charge', 'c1', 'c5',
    '{"amount_cents": 900, "name": "Coffee", "quantity": 1}'))), 'done',
  'what the owner puts on the account of somebody without a login needs no yes nobody can give');

-- ── 2. who counts as somebody else ──────────────────────────────────────
select set_config('t.e4', pg_temp.deal(), true);
create function pg_temp.alone_now() returns boolean language sql as $$
  select (pg_temp.waits(current_setting('t.e4')) ->> 'alone')::boolean;
$$;
select ok(pg_temp.alone_now(), 'an administrator of another business does not count');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 (pg_temp.u('c2'), pg_temp.u('b1'), pg_temp.u('a2'), false, true, 'pending');
select ok(pg_temp.alone_now(), 'nor does an administrator who has not joined yet');
update public.members set status = 'active' where id = pg_temp.u('c2');
select ok(not pg_temp.alone_now(), 'an active administrator does');
select is(pg_temp.does('a1', pg_temp.answer(current_setting('t.e4'))), 'DKN01',
  'who joined after the page was read counts when the owner decides: the owner waits');
select is(pg_temp.status_of(current_setting('t.e4')), 'pending', 'and nothing is decided');
select is(pg_temp.waits(current_setting('t.e4')),
  '{"alone": false, "required": 1, "able": 1, "short": false, "can_withdraw": true, "who": ["Marc"], "more": 0}'::jsonb,
  'the owner reads for whom it waits');
update public.members set status = 'paused' where id = pg_temp.u('c2');
select ok(pg_temp.alone_now(), 'a paused administrator does not count');
update public.members set status = 'active' where id = pg_temp.u('c2');
update public.workspaces set role_permissions = '{"admin": ["manageMembers"]}' where id = pg_temp.u('b1');
select ok(pg_temp.alone_now(), 'an administrator who may not read deals cannot decide one and does not count');
select is(pg_temp.does('a2', pg_temp.answer(current_setting('t.e4'))), 'DKN01', 'they are refused, as before');
update public.workspaces set role_permissions = '{}' where id = pg_temp.u('b1');
update public.members set status = 'paused' where id = pg_temp.u('c2');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 (pg_temp.u('c7'), pg_temp.u('b1'), pg_temp.u('a9'), false, true, 'exited');
select ok(pg_temp.alone_now(), 'an administrator who left does not count');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status,managed_name) values
 (pg_temp.u('c6'), pg_temp.u('b1'), null, false, true, 'active', 'No login');
select ok(pg_temp.alone_now(), 'an administrator without a login does not count');
update public.members set status = 'exited' where id = pg_temp.u('c6');
select pg_temp.rule(1, 'listed', array['c4']);
select ok(pg_temp.alone_now() is false, 'the person the deal is about can decide when the rule names nobody else');
select is(pg_temp.waits(current_setting('t.e4')) -> 'who', '["Ben"]'::jsonb, 'and the owner waits for them');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 (pg_temp.u('c3'), pg_temp.u('b1'), pg_temp.u('a3'), false, false, 'active');
select pg_temp.rule(1, 'admins');
select ok(pg_temp.alone_now(), 'a plain member does not count under a rule for administrators');
select pg_temp.rule(1, 'listed', array['c3']);
select is(pg_temp.waits(current_setting('t.e4')) -> 'who', '["Ines"]'::jsonb, 'a member the rule names does');
select is(pg_temp.does('a1', pg_temp.answer(current_setting('t.e4'))), 'DKN01', 'and the owner waits for that person');
select pg_temp.rule(1, 'members');
select is(pg_temp.waits(current_setting('t.e4')) -> 'who', '["Ines"]'::jsonb, 'under a rule for every member too, except whom the deal is about');
select is(pg_temp.does('a3', pg_temp.answer(current_setting('t.e4'))), 'done', 'who decides it, as before');
select is(pg_temp.alone(), 'request_accepted expense 4200 EUR c1 applied, '
  || 'request_accepted price_negotiation c1 applied, request_accepted service_charge c1 applied, request_declined price_negotiation c1 applied', 'and nothing is recorded as decided alone');

-- ── 3. rules one person cannot fulfil ───────────────────────────────────
update public.members set status = 'paused' where id = pg_temp.u('c3');
select pg_temp.rule(2);
select set_config('t.e5', pg_temp.deal(), true);
select is(pg_temp.does('a1', pg_temp.answer(current_setting('t.e5'))), 'DKN01', 'a rule for two people is not fulfilled by one');
select is(pg_temp.waits(current_setting('t.e5')),
  '{"alone": false, "required": 2, "able": 0, "short": true, "can_withdraw": true, "who": [], "more": 0}'::jsonb,
  'the request says that its rule is short');
update public.members set status = 'active' where id = pg_temp.u('c2');
select is(pg_temp.waits(current_setting('t.e5')) - 'can_withdraw',
  '{"alone": false, "required": 2, "able": 1, "short": true, "who": ["Marc"], "more": 0}'::jsonb, 'with one other person it still is');
select is(pg_temp.does('a2', pg_temp.answer(current_setting('t.e5'))), 'done', 'that person gives their yes');
select is(pg_temp.status_of(current_setting('t.e5')), 'pending', 'which is not enough');
select is(pg_temp.waits(current_setting('t.e5')) - 'can_withdraw',
  '{"alone": false, "required": 2, "able": 1, "short": true, "who": [], "more": 0}'::jsonb, 'nobody is left to wait for');
select is(pg_temp.does('a1', pg_temp.answer(current_setting('t.e5'))), 'DKN01', 'and the owner does not fill the gap');
select pg_temp.rule(1, 'admins', p_owner => true);
select ok((pg_temp.waits(current_setting('t.e5')) ->> 'alone')::boolean,
  'a rule for one person that asks for the owner''s yes leaves the request of the only owner to that owner');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 (pg_temp.u('c8'), pg_temp.u('b1'), pg_temp.u('a5'), true, true, 'active');
select is(pg_temp.waits(current_setting('t.e5')) - 'can_withdraw',
  '{"alone": false, "required": 1, "able": 2, "short": false, "who": ["Eva"], "more": 0}'::jsonb, 'a second owner decides it instead');
select is(pg_temp.does('a1', pg_temp.answer(current_setting('t.e5'))), 'DKN01', 'and the first one waits for them');
update public.members set status = 'paused' where id = pg_temp.u('c8');
select pg_temp.rule(2, 'admins', p_self => true);
select is(pg_temp.waits(current_setting('t.e5')) - 'can_withdraw',
  '{"alone": false, "required": 2, "able": 2, "short": false, "who": [], "more": 0}'::jsonb, 'where the rule lets the owner decide their own, their yes counts');
select is(pg_temp.does('a1', pg_temp.answer(current_setting('t.e5'))), 'done', 'and completes it');
select is(pg_temp.status_of(current_setting('t.e5')), 'confirmed', 'as it always did');
select is((select count(*)::int from public.events where workspace_id = pg_temp.u('b1') and type = 'sole_decision'), 4,
  'which is no decision taken alone');

-- ── 4. only the owner ───────────────────────────────────────────────────
select pg_temp.rule(1);
select set_config('t.e6', pg_temp.deal('a2'), true);
select is(pg_temp.waits(current_setting('t.e6'), 'a2') -> 'who', '["Olga"]'::jsonb, 'an administrator who asked waits for the owner');
select is(pg_temp.does('a2', pg_temp.answer(current_setting('t.e6'))), 'DKN01', 'and does not decide their own');
select pg_temp.rule(2);
select is(pg_temp.waits(current_setting('t.e6'), 'a2') - 'can_withdraw',
  '{"alone": false, "required": 2, "able": 1, "short": true, "who": ["Olga"], "more": 0}'::jsonb, 'nor when the rule asks for more people than there are');
select pg_temp.rule(1);
select is(pg_temp.does('a1', pg_temp.answer(current_setting('t.e6'))), 'done', 'the owner decides what the administrator asked');
update public.members set status = 'paused' where id = pg_temp.u('c2');
select set_config('t.e7', pg_temp.deal(), true);
select is(pg_temp.does('a1', pg_temp.answer(current_setting('t.e7')), true), 'DKN01', 'an assistant does not decide its person''s own request');
select is(pg_temp.does('a1', format('select public.decision_waits_v1(%L)', pg_temp.u('b1')), true), 'DKN01 member', 'nor reads whom it waits for');
select is(pg_temp.does('a1', pg_temp.withdraw(current_setting('t.e7')), true), 'DKN01 member', 'nor takes it back');
select set_config('t.e8', pg_temp.ask('service_charge', 'c1', 'c4', '{"amount_cents": 900, "name": "Tea", "quantity": 1}'), true);
select is(pg_temp.waits(current_setting('t.e8')) -> 'who', '["Ben"]'::jsonb, 'what is put on somebody''s account waits for them');
select is(pg_temp.does('a1', pg_temp.answer(current_setting('t.e8'))), 'DKN01', 'and never for whoever put it there, alone or not');

-- ── 5. taking a request back ────────────────────────────────────────────
select set_config('t.q7', gen_random_uuid()::text, true);
select is(pg_temp.does('a4', pg_temp.withdraw(current_setting('t.e7'))), 'DKN01 event', 'only whoever asked takes it back, not the person it is about');
select is(pg_temp.does('a9', pg_temp.withdraw(current_setting('t.e7'), p_ws => 'b2')), 'DKN01 event', 'nor somebody of another business');
select is(pg_temp.as_user('a1', pg_temp.withdraw(current_setting('t.e7'), current_setting('t.q7')::uuid)),
  jsonb_build_object('event_id', current_setting('t.e7'), 'status', 'withdrawn', 'replayed', false), 'whoever asked does');
select is(pg_temp.status_of(current_setting('t.e7')) || ' ' || pg_temp.deal_of(current_setting('t.e7')), 'withdrawn rejected',
  'the proposed deal ends as a refused one does');
select is(pg_temp.as_user('a1', pg_temp.withdraw(current_setting('t.e7'), current_setting('t.q7')::uuid)) - 'replayed',
  jsonb_build_object('event_id', current_setting('t.e7'), 'status', 'withdrawn'), 'the same request answers the same');
select is(pg_temp.does('a1', pg_temp.withdraw(current_setting('t.e8'), current_setting('t.q7')::uuid)), 'DKG30',
  'its id is not used for another request');
select is(pg_temp.as_user('a1', pg_temp.withdraw(current_setting('t.e7'))) ->> 'status', 'withdrawn', 'asked once more it is withdrawn, too');
select is((select count(*)::int from public.event_decisions where event_id = current_setting('t.e7')::uuid), 0, 'nobody decided it');
select is(pg_temp.does('a1', pg_temp.answer(current_setting('t.e7'))), 'DKD01', 'and nobody can any more');
select is(pg_temp.does('a1', pg_temp.withdraw(current_setting('t.e6'))), 'DKN01 event', 'a request of somebody else stays');
select is(pg_temp.does('a1', pg_temp.withdraw(current_setting('t.e1'))), 'DKD01 confirmed', 'and so does a decided one');
select isnt(pg_temp.deal(), null, 'after it, a new deal is proposed');
select is((select string_agg(t, ',' order by t) from unnest(array['reservation','space_reservation','member_join','payment','invoice_payment',
    'expense','expense_schedule','session_room_reservation','session_substitute','price_negotiation','quota']) t
   where public.request_withdrawable(t, '{}')), 'payment,price_negotiation,quota,session_substitute',
  'a kind with its own way out is not withdrawn here');
select is(array[public.request_withdrawable('subscription_change', '{}'), public.request_withdrawable('subscription_change', '{"change_id": "x"}')],
  array[true, false], 'a planned change of a share is cancelled where it is planned');
select is(pg_temp.does('a1', pg_temp.withdraw(pg_temp.ask('expense', p_payload => '{"amount_cents": 100}'))), 'DKN01 kind',
  'which the command refuses');
insert into public.expense_repartitions (id, workspace_id, title, amount_cents, method, period, shares, created_by)
values (pg_temp.u('f1'), pg_temp.u('b1'), 'Heating', 3000, 'equal', '2026-10', '[]', pg_temp.u('c1'));
select is(pg_temp.does('a1', pg_temp.withdraw(pg_temp.ask('expense_repartition', p_payload =>
    jsonb_build_object('repartition_id', pg_temp.u('f1'), 'amount_cents', 3000)))), 'done', 'a shared expense is taken back');
select is((select status from public.expense_repartitions where id = pg_temp.u('f1')), 'rejected', 'and its shares end as refused ones do');

-- ── 6. who reads the names ──────────────────────────────────────────────
update public.members set status = 'active' where id in (pg_temp.u('c2'), pg_temp.u('c3'));
select set_config('t.e9', pg_temp.ask('quota', 'c4', p_payload => '{"period": "2026-10", "half_days": 2}'), true);
select is(pg_temp.waits(current_setting('t.e9'), 'a4') - 'can_withdraw',
  '{"alone": false, "required": 1, "able": 2, "short": false, "who": [], "more": 2}'::jsonb,
  'a member who may not see the members reads how many people can decide');
update public.workspaces set role_permissions = '{"member": ["viewDirectory"]}' where id = pg_temp.u('b1');
select is(pg_temp.waits(current_setting('t.e9'), 'a4') -> 'who', '["Marc", "Olga"]'::jsonb, 'one who may see them reads who');
select is(pg_temp.waits(current_setting('t.e9'), 'a3'), null, 'a request somebody may not read is not listed for them');
select is(pg_temp.as_user('a1', format('select public.decision_waits_v1(%L)', pg_temp.u('b1'))) -> 'bills',
  '{"who": ["Marc"], "more": 0}'::jsonb, 'the owner reads who else decides the bills');
select is(pg_temp.as_user('a4', format('select public.decision_waits_v1(%L)', pg_temp.u('b1'))) -> 'bills', 'null'::jsonb,
  'somebody who decides none reads nothing of it');
select is(pg_temp.does('a9', format('select public.decision_waits_v1(%L)', pg_temp.u('b1'))), 'DKN01 member', 'another business reads nothing');

select * from finish();
rollback;
