-- SPDX-License-Identifier: AGPL-3.0-or-later
-- On the test side of a business its owner decides alone what waits for a second person on the live side, and the history
-- says that it was the test side. The same people and the same steps stand in two businesses, one live and one test: what
-- the test side takes, the live side refuses. Nobody but the owner gets this, and no assistant acting for them.
begin;
select plan(58);

create function pg_temp.u(p text) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-0000543590' || p)::uuid;
$$;
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select pg_temp.u(s),'00000000-0000-0000-0000-000000000000','authenticated','authenticated',s||'@side.test','',now(),now(),now()
  from unnest(array['a1','a2','a4']) s;
update public.profiles p set display_name = n.name
  from (values ('a1', 'Olga'), ('a2', 'Marc'), ('a4', 'Ben')) n(s, name) where p.id = pg_temp.u(n.s);
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,role_permissions,feature_flags)
select pg_temp.u(w.id), 'Atelier', 'FR', 'EUR', 'Europe/Paris', pg_temp.u('a1'), w.side,
       '{"admin":["viewFinances","managePurchases","approveExpenses","recordOutgoingPayments","manageMembers","manageBilling","manageNegotiations","viewNegotiations","accessProd"],"member":["accessProd"]}',
       '{"moneyTab":true,"services":true,"supplyExpenses":true,"purchases":true,"configurableSettings":true,"priceNegotiations":true,"invoicing":true}'
  from (values ('b1', 'dev'), ('b2', 'prod')) w(id, side);
delete from public.validation_policies where workspace_id in (pg_temp.u('b1'), pg_temp.u('b2'));
-- Olga owns both sides, Marc administers both, Ben is a member of both: ids end in the digit of the side
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status)
select pg_temp.u(m.id || w.n), pg_temp.u('b' || w.n), pg_temp.u(m.who), m.owner, m.admin, 'active'
  from (values ('c', 'a1', true, true), ('d', 'a2', false, true), ('e', 'a4', false, false)) m(id, who, owner, admin)
 cross join (values ('1'), ('2')) w(n);
insert into public.suppliers (id, workspace_id, supplier_number, name, status)
select pg_temp.u('f' || n), pg_temp.u('b' || n), '1', 'Alpha', 'active' from (values ('1'), ('2')) w(n);
insert into public.setting_values (scope, workspace_id, key, value)
select 'workspace', pg_temp.u('b' || n), 'purchase.payment_checker_from_units', '10' from (values ('1'), ('2')) w(n);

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
-- 'done', or the code of its refusal
create function pg_temp.does(p_user text, p_sql text, p_delegated boolean default false) returns text language plpgsql as $$
begin
  perform pg_temp.as_user(p_user, p_sql, p_delegated);
  return 'done';
exception when others then
  reset role;
  return sqlstate;
end;
$$;
-- a bill of 1,200.00 on the side [p_n], captured and sent for approval by [p_user]
create function pg_temp.bill(p_n text, p_user text default 'a1') returns text language plpgsql as $$
declare v_id text;
begin
  v_id := pg_temp.as_user(p_user, format('select public.save_purchase_draft_v1(%L, %L, 0, %L::jsonb)', pg_temp.u('b' || p_n), gen_random_uuid(),
    jsonb_build_object('kind', 'bill', 'supplier_id', pg_temp.u('f' || p_n), 'original_reference', 'F-' || gen_random_uuid(), 'original_date', (now() at time zone 'Europe/Paris')::date, 'payer_kind', 'unpaid',
      'lines', jsonb_build_array(jsonb_build_object('description', 'Oak', 'gross_cents', 120000))))) ->> 'purchase_id';
  perform pg_temp.as_user(p_user, format('select public.submit_purchase_v1(%L, %L, 1, %L)', pg_temp.u('b' || p_n), v_id, gen_random_uuid()));
  return v_id;
end;
$$;
create function pg_temp.decide(p_n text, p_id text, p_approve boolean default true) returns text language sql as $$
  select format('select public.decide_purchase_v1(%L, %L, 1, %L, %L, %L)', pg_temp.u('b' || p_n), p_id, p_approve,
                case when p_approve then '' else 'typed twice' end, gen_random_uuid());
$$;
create function pg_temp.asks(p_n text, p_id text) returns text language sql as $$
  select format('select public.purchase_decision_state_v1(%L, %L)', pg_temp.u('b' || p_n), p_id);
$$;
-- pays the payable of the bill [p_id] in full
create function pg_temp.pay(p_n text, p_id text) returns text language sql security definer as $$
  select format('select public.record_supplier_payment_v1(%L, %L, %s, %s, %L, %L)', o.workspace_id, o.id, o.amount_cents, o.revision,
                gen_random_uuid(), (now() at time zone 'Europe/Paris')::date)
    from public.purchase_obligations o where o.purchase_id = p_id::uuid;
$$;
-- why the member may decide a bill of their own, asked as that person
create function pg_temp.rule(p_member text, p_user text, p_delegated boolean default false, p_gross bigint default null) returns text
language plpgsql as $$
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated')
    || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text, true);
  return coalesce(public.may_decide_own(pg_temp.u('b' || right(p_member, 1)), 'approveExpenses', pg_temp.u(p_member), p_gross), 'nobody lifts it');
end;
$$;
-- the decisions of the side [p_n] kept as taken alone, and whether each says that it was the test side
create function pg_temp.alone(p_n text) returns text language sql security definer as $$
  select coalesce(string_agg(d.words, ', ' order by d.words collate "C"), '')
    from (select concat_ws(' ', e.payload ->> 'what', e.payload ->> 'event_type', e.payload ->> 'test_side', right(e.actor_member_id::text, 2)) as words
            from public.events e where e.workspace_id = pg_temp.u('b' || p_n) and e.type = 'sole_decision') d;
$$;

-- ── 1. a supplier bill from draft to paid ───────────────────────────────
select is(pg_temp.rule('c1', 'a1') || ', ' || pg_temp.rule('c2', 'a1'), 'test_side, nobody lifts it',
  'with an administrator there, the owner decides their own on the test side and not on the live side');
select is(pg_temp.rule('d1', 'a2'), 'nobody lifts it', 'the administrator does not get this on the test side');
select is(pg_temp.rule('c1', 'a1', true), 'nobody lifts it', 'nor does an assistant acting for the owner');
select set_config('t.b1', pg_temp.bill('1'), true), set_config('t.b2', pg_temp.bill('2'), true);
select is(pg_temp.as_user('a1', pg_temp.asks('1', current_setting('t.b1'))) - array['purchase_id', 'revision', 'history', 'limit', 'may_set_limit'],
  '{"own": true, "rule": "test_side", "can_approve": true, "can_reject": true, "who": [], "more": 0, "live": {"who": ["Marc"], "more": 0}}'::jsonb,
  'the page of the bill offers the decision and names who would take it on the live side');
select is(pg_temp.as_user('a1', pg_temp.asks('2', current_setting('t.b2'))) - array['purchase_id', 'revision', 'history', 'limit', 'may_set_limit'],
  '{"own": true, "rule": null, "can_approve": false, "can_reject": false, "who": ["Marc"], "more": 0}'::jsonb,
  'the live side answers as before: it waits for Marc');
select is((pg_temp.as_user('a1', format('select public.purchase_approval_page_v1(%L)', pg_temp.u('b1'))) ->> 'count')::int, 1,
  'the bill stands among those the owner can approve on the test side');
select is((pg_temp.as_user('a1', format('select public.purchase_approval_page_v1(%L)', pg_temp.u('b2'))) ->> 'count')::int, 0,
  'and not on the live side');
select is(pg_temp.does('a1', pg_temp.decide('1', current_setting('t.b1')), true), 'DKN01', 'an assistant approves nothing');
select is(pg_temp.does('a1', pg_temp.decide('1', current_setting('t.b1'))), 'done', 'the owner approves their own bill on the test side');
select is(pg_temp.does('a1', pg_temp.decide('2', current_setting('t.b2'))), 'DKX11', 'and is refused on the live side');
select is(pg_temp.alone('1'), 'bill_approved true c1', 'the history says that it was decided alone on the test side');
select is(pg_temp.as_user('a1', pg_temp.asks('1', current_setting('t.b1'))) #>> '{history,0,test_side}', 'true', 'and so does the page of the bill');
select is(pg_temp.as_user('a1', format('select public.purchase_payables_page_v1(%L, null, 200) -> ''rows''', pg_temp.u('b1'))) #> '{0,obligation,own}',
  '{"rule": "test_side", "offset_rule": null, "who": [], "more": 0, "live": {"who": ["Marc"], "more": 0}}'::jsonb,
  'whoever approved it may pay it on the test side, though the business asks for a second person');
select is(pg_temp.does('a1', pg_temp.pay('1', current_setting('t.b1'))), 'done', 'the owner pays it: from draft to paid alone');
select is((select sum(a.amount_cents)::int from public.purchase_settlement_allocations a join public.purchase_obligations o on o.id = a.obligation_id
            where o.purchase_id = current_setting('t.b1')::uuid), 120000, 'the bill is paid in full');
select is(pg_temp.alone('1'), 'bill_approved true c1, bill_paid true c1', 'and the payment is in the history');
select set_config('t.b3', pg_temp.bill('2', 'a2'), true);
select is(pg_temp.does('a1', pg_temp.decide('2', current_setting('t.b3'))), 'done', 'on the live side the owner approves a bill of the administrator');
select is(pg_temp.does('a1', pg_temp.pay('2', current_setting('t.b3'))), 'DKX11', 'and somebody else pays it');
select is(pg_temp.alone('2'), '', 'nothing of that is a decision taken alone');
select set_config('t.b4', pg_temp.bill('1'), true);
select is(pg_temp.does('a1', pg_temp.decide('1', current_setting('t.b4'), false)), 'done', 'the owner also rejects their own on the test side');
select set_config('t.b5', pg_temp.bill('1', 'a2'), true);
select is(pg_temp.does('a2', pg_temp.decide('1', current_setting('t.b5'))), 'DKX11', 'the administrator''s own bill waits there as it does live');
-- the tax of an approved bill of one's own: 200.00 of 1,200.00 at 20 %
create function pg_temp.states_tax(p_n text, p_id text) returns text language sql as $$
  select format('select public.qualify_purchase_tax_v1(%L, %L, %L, %L::jsonb)', pg_temp.u('b' || p_n), gen_random_uuid(), p_id,
                '[{"line_no": 1, "tax_rate_percent": 20, "tax_cents": 20000, "recoverable_tax_cents": 20000}]');
$$;
select is(pg_temp.does('a1', pg_temp.states_tax('1', current_setting('t.b1')), true), 'DKN01', 'an assistant states no tax');
select is(pg_temp.does('a1', pg_temp.states_tax('1', current_setting('t.b1'))), 'done', 'the owner states the tax of their own bill on the test side');
select ok(pg_temp.alone('1') like '%bill_tax_stated true c1%', 'and the history says that it was the test side');
select is(pg_temp.does('a2', pg_temp.states_tax('2', current_setting('t.b3'))), 'DKX11', 'on the live side the tax of one''s own bill waits for somebody else');

-- ── 2. which reason comes first ─────────────────────────────────────────
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u('b1'), 'purchase.single_approval_below_units', '50');
select is(pg_temp.rule('c1', 'a1', false, 4999) || ', ' || pg_temp.rule('c1', 'a1', false, 5000), 'limit, test_side',
  'below the amount the business allows, that is the reason, on the test side too');
update public.members set status = 'paused' where id = pg_temp.u('d1');
select is(pg_temp.rule('c1', 'a1'), 'sole', 'while nobody else holds the right, the owner is the only one who can');
update public.members set status = 'active' where id = pg_temp.u('d1');
-- the tenth is the link of a teacher's invoice, which withdraws the approved bill of the app; the eleventh takes an applied
-- credit note back
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prosrc like '%record_sole_decision%'
             and p.prosrc like '%may_decide_own%' and p.prosrc like '%if v_rule in (''sole'', ''test_side'') then%'), 11,
  'every decision on one''s own purchases keeps the history for both reasons');
select is_empty($q$select p.proname from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prosrc like '%v_rule = ''sole''%'$q$,
  'and none looks for one reason only');

-- ── 3. a claim of the owner's own ───────────────────────────────────────
insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status, decided_at)
select pg_temp.u('9' || n), pg_temp.u('b' || n), 'expense', 'submitted', pg_temp.u('c' || n), pg_temp.u('c' || n),
       '{"amount_cents": 30000, "category": "cleaning", "note": "Cleaning"}', 'confirmed', now() from (values ('1'), ('2')) w(n);
insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, event_id, created_at)
select pg_temp.u('b' || n), pg_temp.u('c' || n), 'credit', 'expense', 30000, 'Cleaning', to_char(now(), 'YYYY-MM'), pg_temp.u('9' || n), now()
  from (values ('1'), ('2')) w(n);
create function pg_temp.reimburse(p_n text) returns text language sql security definer as $$
  select format('select public.record_member_reimbursement_v1(%L, %L, 30000, %s, %L, %L, ''bank_transfer'', ''wire'')', o.workspace_id, o.id, o.revision,
                gen_random_uuid(), (now() at time zone 'Europe/Paris')::date)
    from public.purchase_obligations o where o.creditor_member_id = pg_temp.u('c' || p_n);
$$;
select is(pg_temp.does('a1', pg_temp.reimburse('1')), 'done', 'the owner pays back their own claim on the test side');
select is(pg_temp.does('a1', pg_temp.reimburse('2')), 'DKX11', 'and is refused on the live side');

-- ── 4. requests ─────────────────────────────────────────────────────────
-- a deal of 180.00 the owner proposes for Ben, or for the member [p_for], as its request
create function pg_temp.deal(p_n text, p_user text default 'a1', p_for text default 'e') returns text language plpgsql as $$
declare v_id uuid;
begin
  v_id := (pg_temp.as_user(p_user, format('select to_jsonb(public.propose_price_negotiation(%L, 18000))', pg_temp.u(p_for || p_n))) #>> '{}')::uuid;
  return (select event_id::text from public.price_negotiations where id = v_id);
end;
$$;
create function pg_temp.answer(p_event text, p_accept boolean default true) returns text language sql as $$
  select format('select to_jsonb(true) from (select public.respond_to_event(%L, %L)) x', p_event, p_accept);
$$;
create function pg_temp.waits(p_n text, p_event text) returns jsonb language sql as $$
  select r - 'event_id' from jsonb_array_elements(
    pg_temp.as_user('a1', format('select public.decision_waits_v1(%L)', pg_temp.u('b' || p_n))) -> 'requests') r where r ->> 'event_id' = p_event;
$$;
create function pg_temp.status_of(p_event text) returns text language sql security definer as $$
  select status from public.events where id = p_event::uuid;
$$;
insert into public.validation_policies (workspace_id, event_type, required_count, admins_may_validate)
select pg_temp.u('b' || n), 'price_negotiation', 2, true from (values ('1'), ('2')) w(n);
select set_config('t.r1', pg_temp.deal('1'), true), set_config('t.r2', pg_temp.deal('2'), true);
select is(pg_temp.waits('1', current_setting('t.r1')) - array['able', 'can_withdraw'],
  '{"alone": true, "test_side": true, "required": 2, "short": false, "who": ["Marc"], "more": 0}'::jsonb,
  'the owner''s own request can be decided on the test side, and it says who would decide it live');
select ok(not pg_temp.waits('2', current_setting('t.r2')) ? 'test_side' and (pg_temp.waits('2', current_setting('t.r2')) ->> 'alone') = 'false',
  'the live side answers as before');
select is(pg_temp.does('a1', pg_temp.answer(current_setting('t.r1')), true), 'DKN01', 'an assistant does not decide it');
select is(pg_temp.does('a1', pg_temp.answer(current_setting('t.r1'))), 'done', 'the owner decides it as the second person');
select is(pg_temp.status_of(current_setting('t.r1')), 'confirmed', 'one decision is enough there, though the rule asks for two');
select is(pg_temp.does('a1', pg_temp.answer(current_setting('t.r2'))), 'DKN01', 'the live side refuses it');
select is(pg_temp.status_of(current_setting('t.r2')), 'pending', 'and the request waits');
select ok(pg_temp.alone('1') like '%request_accepted price_negotiation true c1%', 'the history of the test side keeps the request');
select set_config('t.r3', pg_temp.deal('1'), true);
select is(pg_temp.does('a1', pg_temp.answer(current_setting('t.r3'), false)), 'done', 'the owner can decline it as well');
select is(pg_temp.status_of(current_setting('t.r3')), 'rejected', 'which ends it');
select set_config('t.r4', pg_temp.deal('1', 'a2'), true);
select is(pg_temp.does('a2', pg_temp.answer(current_setting('t.r4'))), 'DKN01', 'the administrator''s own request waits for others on the test side');
select is(pg_temp.does('a1', pg_temp.answer(current_setting('t.r4'))) || ' ' || pg_temp.status_of(current_setting('t.r4')), 'done pending',
  'and a request of somebody else still needs the two voices of its rule');
select is(pg_temp.alone('2'), '', 'nothing on the live side was decided alone');

-- ── 5. who may ask ──────────────────────────────────────────────────────
select ok(not has_function_privilege('authenticated', 'public.is_test_side(uuid)', 'execute')
      and not has_function_privilege('authenticated', 'public.outgoing_recipient(uuid,text)', 'execute')
      and not has_function_privilege('anon', 'public.outgoing_recipient(uuid,text)', 'execute'),
  'no client asks for the side or the address itself');
-- the business goes live: from then on the second person decides
update public.workspaces set environment = 'prod' where id = pg_temp.u('b1');
select is(pg_temp.rule('c1', 'a1'), 'nobody lifts it', 'a business that goes live asks for the second person from then on');

-- ── 6. a business that was live ─────────────────────────────────────────
-- since when the side is or was live: empty for one that only ever was a test side
create function pg_temp.was_live(p_workspace uuid) returns boolean language sql security definer as $$
  select to_jsonb(w) ->> 'live_since' is not null from public.workspaces w where w.id = p_workspace;
$$;
-- writes [p_value] into it as the server, and says what stands there afterwards
create function pg_temp.writes_live_since(p_workspace uuid, p_value text) returns text language plpgsql as $$
begin
  execute format('update public.workspaces set live_since = %L where id = %L', p_value, p_workspace);
  return (select to_jsonb(w) ->> 'live_since' from public.workspaces w where w.id = p_workspace);
exception when undefined_column then
  return 'no such column';
end;
$$;
update public.workspaces set environment = 'dev' where id = pg_temp.u('b1');
select is(pg_temp.rule('c1', 'a1'), 'nobody lifts it', 'and still does after it was switched back to test');
select set_config('t.b6', pg_temp.bill('2'), true);
select is(pg_temp.does('a1', format('select to_jsonb(true) from (select public.set_workspace_environment(%L, ''dev'')) x', pg_temp.u('b2'))), 'done',
  'the owner switches the live business to test');
select is(pg_temp.does('a1', pg_temp.decide('2', current_setting('t.b6'))), 'DKX11', 'their own bill still waits for the second person');
select is(pg_temp.as_user('a1', pg_temp.asks('2', current_setting('t.b6'))) - array['purchase_id', 'revision', 'history', 'limit', 'may_set_limit'],
  '{"own": true, "rule": null, "can_approve": false, "can_reject": false, "who": ["Marc"], "more": 0}'::jsonb,
  'and its page says for whom');
select is(pg_temp.does('a1', pg_temp.answer(current_setting('t.r2'))) || ' ' || pg_temp.status_of(current_setting('t.r2')), 'DKN01 pending',
  'so does their own request');
select set_config('t.b7', pg_temp.bill('2'), true), set_config('t.r6', pg_temp.deal('2', 'a1', 'd'), true);
select is(pg_temp.does('a1', pg_temp.decide('2', current_setting('t.b7'))) || ' ' || pg_temp.does('a1', pg_temp.answer(current_setting('t.r6'))), 'DKX11 DKN01',
  'and what is made after the switch');
select is((pg_temp.waits('2', current_setting('t.r6')) ->> 'alone') || ' ' || pg_temp.alone('2'), 'false ', 'nothing is offered or kept as decided alone');
select ok(pg_temp.writes_live_since(pg_temp.u('b2'), null) is distinct from 'no such column' and pg_temp.was_live(pg_temp.u('b2')),
  'nobody empties since when it was live');
select is(pg_temp.writes_live_since(pg_temp.u('b2'), '2001-01-01'), pg_temp.writes_live_since(pg_temp.u('b2'), null), 'nor moves it');
-- a pair: made at once, and as the twin of a business that exists
select set_config('t.p1', pg_temp.as_user('a1', $q$select to_jsonb(public.create_workspace('Pair', 'FR', 'EUR', 'Europe/Paris', 'dev', true))$q$) #>> '{}', true);
select set_config('t.p2', pg_temp.as_user('a1', $q$select to_jsonb(public.create_workspace('Single', 'FR', 'EUR', 'Europe/Paris', 'prod', false))$q$) #>> '{}', true);
update public.workspaces set feature_flags = coalesce(feature_flags, '{}') || '{"environmentPairs": true}' where id = current_setting('t.p2')::uuid;
select is(pg_temp.does('a1', format('select to_jsonb(public.create_workspace_twin(%L))', current_setting('t.p2'))), 'done', 'a live business gets its test side');
select is((select string_agg(w.name || ' ' || w.environment || ' ' || pg_temp.was_live(w.id)::text, ', ' order by w.name, w.environment)
             from public.workspaces w where w.pair_id in (select s.pair_id from public.workspaces s where s.id in (current_setting('t.p1')::uuid, current_setting('t.p2')::uuid))),
  'Pair dev false, Pair prod true, Single dev false, Single prod true', 'the live side of a pair carries the day, the test side none');
select ok(not has_function_privilege('authenticated', to_regprocedure('public.practises_alone(uuid)'), 'execute')
      and not has_function_privilege('anon', to_regprocedure('public.practises_alone(uuid)'), 'execute'), 'and no client asks for it itself');

select * from finish();
rollback;
