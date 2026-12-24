-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Who works alone decides their own supplier bill, and it is recorded; as soon as somebody else can decide, it is refused
-- and says who can. Every way to be alone or not is a case of its own: who has not joined, who is paused or gone, who has
-- no login, who belongs to another business, and who holds the right through the matrix, a custom role or several roles.
begin;
select plan(47);

insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select ('00000000-0000-4000-8000-0000543910'||suffix)::uuid,'00000000-0000-0000-0000-000000000000',
 'authenticated','authenticated',suffix||'@alone.test','',now(),now(),now()
  from unnest(array['a1','a2','a3','a9']) suffix;
update public.profiles p set display_name = n.name
  from (values ('a1', 'Olga'), ('a2', 'Marc'), ('a3', 'Ines'), ('a9', 'Foreign')) n(suffix, name)
 where p.id = ('00000000-0000-4000-8000-0000543910'||n.suffix)::uuid;

insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,role_permissions,feature_flags) values
 ('00000000-0000-4000-8000-0000543910b1','One person','FR','EUR','Europe/Paris','00000000-0000-4000-8000-0000543910a1','prod','{}',
  '{"moneyTab":true,"services":true,"supplyExpenses":true,"purchases":true,"configurableSettings":true,"customRoles":true}'),
 ('00000000-0000-4000-8000-0000543910b2','Next door','FR','EUR','Europe/Paris','00000000-0000-4000-8000-0000543910a9','prod','{}',
  '{"moneyTab":true,"purchases":true}');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 ('00000000-0000-4000-8000-0000543910c1','00000000-0000-4000-8000-0000543910b1','00000000-0000-4000-8000-0000543910a1',true,true,'active'),
 ('00000000-0000-4000-8000-0000543910c9','00000000-0000-4000-8000-0000543910b2','00000000-0000-4000-8000-0000543910a9',true,true,'active'),
 ('00000000-0000-4000-8000-0000543910d2','00000000-0000-4000-8000-0000543910b2','00000000-0000-4000-8000-0000543910a2',false,true,'active');
insert into public.suppliers (id, workspace_id, supplier_number, name, status) values
 ('00000000-0000-4000-8000-0000543910f1','00000000-0000-4000-8000-0000543910b1','1','Alpha','active');

create function pg_temp.u(p text) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-0000543910' || p)::uuid;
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
-- the refusal of it, as code, words and detail; an empty object when it was done
create function pg_temp.refused(p_user text, p_sql text, p_delegated boolean default false) returns jsonb language plpgsql as $$
declare v_detail text;
begin
  perform pg_temp.as_user(p_user, p_sql, p_delegated);
  return '{}';
exception when others then
  get stacked diagnostics v_detail = pg_exception_detail;
  reset role;
  return jsonb_build_object('code', sqlstate, 'words', sqlerrm,
    'detail', case when v_detail like '{%' then v_detail::jsonb else to_jsonb(v_detail) end);
end;
$$;
-- the decisions recorded as taken alone, in the order of their words (all of them carry the time of this transaction):
-- what, how much, in which currency, by whom
create function pg_temp.alone() returns text language sql security definer as $$
  select coalesce(string_agg(e.words, ', ' order by e.words collate "C"), '')
    from (select concat_ws(' ', x.payload ->> 'what', x.payload ->> 'amount_cents', x.payload ->> 'currency',
                           right(x.actor_member_id::text, 2), x.status) as words from public.events x
           where x.workspace_id = pg_temp.u('b1') and x.type = 'sole_decision') e;
$$;

-- a bill of [p_gross], captured and sent for approval by [p_user]
create function pg_temp.pending(p_ref text, p_gross int, p_user text default 'a1') returns text language plpgsql as $$
declare v_id text;
begin
  v_id := pg_temp.as_user(p_user, format('select public.save_purchase_draft_v1(%L, %L, 0, %L::jsonb)', pg_temp.u('b1'), gen_random_uuid(),
    jsonb_build_object('kind', 'bill', 'original_date', public.workspace_today(pg_temp.u('b1')), 'supplier_id', pg_temp.u('f1'), 'original_reference', p_ref, 'payer_kind', 'unpaid',
      'lines', jsonb_build_array(jsonb_build_object('description', 'Goods', 'gross_cents', p_gross))))) ->> 'purchase_id';
  perform pg_temp.as_user(p_user, format('select public.submit_purchase_v1(%L, %L, 1, %L)', pg_temp.u('b1'), v_id, gen_random_uuid()));
  return v_id;
end;
$$;
create function pg_temp.decide(p_id text, p_approve boolean default true, p_request uuid default gen_random_uuid()) returns text language sql as $$
  select format('select public.decide_purchase_v1(%L, %L, 1, %L, %L, %L)', pg_temp.u('b1'), p_id, p_approve,
                case when p_approve then '' else 'typed twice' end, p_request);
$$;
create function pg_temp.state_of(p_id text) returns text language sql security definer as $$
  select state from public.purchase_documents where id = p_id::uuid;
$$;
create function pg_temp.asks(p_id text) returns text language sql as $$
  select format('select public.purchase_decision_state_v1(%L, %L)', pg_temp.u('b1'), p_id);
$$;
-- why the member [p_member] may decide a bill of their own of [p_gross], asked as that person
create function pg_temp.rule(p_member text default 'c1', p_gross bigint default null, p_delegated boolean default false) returns text
language plpgsql as $$
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(replace(p_member, 'c', 'a')), 'role', 'authenticated')
    || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text, true);
  return coalesce(public.may_decide_own(pg_temp.u('b1'), 'approveExpenses', pg_temp.u(p_member), p_gross), 'nobody lifts it');
end;
$$;

-- ── 1. alone ────────────────────────────────────────────────────────────
select set_config('t.b1', pg_temp.pending('F-110', 266400), true);
select is(pg_temp.as_user('a1', pg_temp.asks(current_setting('t.b1')))
            - array['purchase_id', 'revision', 'history', 'may_set_limit'],
  '{"own": true, "rule": "sole", "can_approve": true, "can_reject": true, "limit": 0, "who": [], "more": 0}'::jsonb,
  'the page of an own bill says that its reader may decide it, being the only one who can');
select is((pg_temp.as_user('a1', format('select public.purchase_approval_page_v1(%L)', pg_temp.u('b1'))) ->> 'count')::int, 1,
  'the bill waits in the list of bills to approve');
select set_config('t.q1', gen_random_uuid()::text, true);
select set_config('t.r1', pg_temp.as_user('a1', pg_temp.decide(current_setting('t.b1'), true, current_setting('t.q1')::uuid))::text, true);
select is(current_setting('t.r1')::jsonb ->> 'state', 'approved', 'a business of one approves its own bill of 2,664.00');
select is(pg_temp.alone(), 'bill_approved 266400 EUR c1 applied', 'and it is recorded: who, what and how much');
select is(pg_temp.as_user('a1', pg_temp.decide(current_setting('t.b1'), true, current_setting('t.q1')::uuid)), current_setting('t.r1')::jsonb,
  'the same request sent again answers what it answered');
select is(pg_temp.alone(), 'bill_approved 266400 EUR c1 applied', 'and records nothing a second time');
select is((select jsonb_agg(h - 'id' - 'at') from jsonb_array_elements(
             pg_temp.as_user('a1', pg_temp.asks(current_setting('t.b1'))) -> 'history') h),
  '[{"what": "bill_approved", "amount_cents": 266400, "currency": "EUR", "who": "Olga"}]'::jsonb,
  'the history of the bill shows the decision');
select set_config('t.b0', pg_temp.pending('F-111', 1000), true);
select is(pg_temp.as_user('a1', pg_temp.decide(current_setting('t.b0'), false)) ->> 'state', 'rejected', 'alone, the owner also rejects a bill they sent');
select is(pg_temp.alone(), 'bill_approved 266400 EUR c1 applied, bill_rejected 1000 EUR c1 applied', 'which is recorded too');

-- ── 2. who counts as somebody else ──────────────────────────────────────
select is(pg_temp.rule(), 'sole', 'an administrator of another business does not count');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 (pg_temp.u('c2'), pg_temp.u('b1'), pg_temp.u('a2'), false, true, 'pending');
select is(pg_temp.rule(), 'sole', 'nor does an administrator who has not joined yet');
update public.members set status = 'active' where id = pg_temp.u('c2');
select is(pg_temp.rule(), 'nobody lifts it', 'an active administrator counts: the matrix gives them the right');
update public.members set status = 'paused' where id = pg_temp.u('c2');
select is(pg_temp.rule(), 'sole', 'a paused administrator cannot decide and does not count');
update public.members set status = 'active' where id = pg_temp.u('c2');
update public.workspaces set role_permissions = '{"admin": ["viewFinances"]}' where id = pg_temp.u('b1');
select is(pg_temp.rule(), 'sole', 'an administrator whose role lost the right in the matrix does not count');
update public.workspaces set role_permissions = '{}' where id = pg_temp.u('b1');
update public.members set status = 'exited' where id = pg_temp.u('c2');
select is(pg_temp.rule(), 'sole', 'a member who left does not count');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status,managed_name) values
 (pg_temp.u('c4'), pg_temp.u('b1'), null, false, true, 'active', 'No login');
select is(pg_temp.rule(), 'sole', 'a member without a login can never decide and does not count');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 (pg_temp.u('c3'), pg_temp.u('b1'), pg_temp.u('a3'), false, false, 'active');
select is(pg_temp.rule(), 'sole', 'a plain member does not hold the right');
update public.workspaces set role_permissions = '{"member": ["approveExpenses"]}' where id = pg_temp.u('b1');
select is(pg_temp.rule(), 'nobody lifts it', 'unless the matrix gives it to every member');
update public.workspaces set role_permissions = '{}' where id = pg_temp.u('b1');
insert into public.workspace_roles (id, workspace_id, key, permissions) values
 (pg_temp.u('e1'), pg_temp.u('b1'), 'approver', array['approveExpenses']),
 (pg_temp.u('e2'), pg_temp.u('b1'), 'second_approver', array['approveExpenses', 'viewFinances']);
insert into public.workspace_role_members (workspace_id, role_id, member_id) values
 (pg_temp.u('b1'), pg_temp.u('e1'), pg_temp.u('c3')), (pg_temp.u('b1'), pg_temp.u('e2'), pg_temp.u('c3'));
select is(pg_temp.rule(), 'nobody lifts it', 'a custom role that carries the right counts');
delete from public.workspace_role_members where role_id = pg_temp.u('e1');
select is(pg_temp.rule(), 'nobody lifts it', 'and with two such roles, losing one of them changes nothing');
update public.workspace_roles set active = false where id = pg_temp.u('e2');
select is(pg_temp.rule(), 'sole', 'a role put aside gives nothing');
update public.workspace_roles set active = true where id = pg_temp.u('e2');
update public.workspaces set feature_flags = feature_flags || '{"customRoles": false}' where id = pg_temp.u('b1');
select is(pg_temp.rule(), 'sole', 'nor does any custom role while custom roles are off');
update public.workspaces set feature_flags = feature_flags || '{"customRoles": true}' where id = pg_temp.u('b1');
delete from public.workspace_role_members where role_id = pg_temp.u('e2');
update public.members set co_owner = 'active' where id = pg_temp.u('c3');
select is(pg_temp.rule(), 'nobody lifts it', 'a co-owner counts');
update public.members set co_owner = 'none' where id = pg_temp.u('c3');
select is(pg_temp.rule('c3'), 'nobody lifts it', 'a member who does not hold the right is never the only one who can decide');
select is(pg_temp.rule(), 'sole', 'the owner is alone again');
select is(public.may_decide_own(pg_temp.u('b2'), 'approveExpenses', pg_temp.u('c1')), null, 'and is nobody in another business');
select is(pg_temp.rule('c1', null, true), 'nobody lifts it', 'an assistant acting for the owner never decides the owner''s own');
select ok(not has_function_privilege('authenticated', 'public.may_decide_own(uuid,text,uuid,bigint,text,text)', 'execute')
      and not has_function_privilege('authenticated', 'public.decision_holders(uuid,text,uuid,text)', 'execute')
      and not has_function_privilege('authenticated', 'public.decision_waits_for(uuid,text,uuid,text)', 'execute')
      and not has_function_privilege('authenticated', 'public.record_sole_decision(uuid,uuid,text,bigint,text,uuid,uuid)', 'execute'),
  'no client asks these functions itself');

-- ── 3. a second person joins ────────────────────────────────────────────
select set_config('t.n', pg_temp.alone(), true);
select set_config('t.b2', pg_temp.pending('F-112', 5000), true);
-- who left comes back through an invitation, which this setting stands for
select set_config('deskilo.member_return', pg_temp.u('c2')::text, true);
update public.members set status = 'active', is_admin = true where id = pg_temp.u('c2');
select is(pg_temp.refused('a1', pg_temp.decide(current_setting('t.b2'))),
  '{"code": "DKX11", "words": "another person must decide a purchase you submitted",
    "detail": {"problem": "self", "who": ["Marc"], "more": 0, "limit": 0}}'::jsonb,
  'the next own bill is refused and names who can decide');
select is(pg_temp.refused('a1', pg_temp.decide(current_setting('t.b2'), false)) ->> 'code', 'DKX11', 'rejecting it is refused as well');
select is(pg_temp.state_of(current_setting('t.b2')) || ' ' || (pg_temp.alone() = current_setting('t.n'))::text, 'pending true',
  'the bill still waits and nothing is recorded');
select is(pg_temp.as_user('a1', pg_temp.asks(current_setting('t.b2'))) - array['purchase_id', 'revision', 'history'],
  '{"own": true, "rule": null, "can_approve": false, "can_reject": false, "limit": 0, "who": ["Marc"], "more": 0, "may_set_limit": true}'::jsonb,
  'its page says for whom it waits, and that its reader may allow an amount');
select is(pg_temp.as_user('a2', pg_temp.asks(current_setting('t.b2'))) - array['purchase_id', 'revision', 'history'],
  '{"own": false, "rule": null, "can_approve": true, "can_reject": true, "limit": 0, "who": [], "more": 0, "may_set_limit": false}'::jsonb,
  'the second person reads that they can decide');
select is(pg_temp.refused('a3', pg_temp.asks(current_setting('t.b2'))) ->> 'code', 'DKN01', 'a member who may not read the bill learns nothing');
select is(pg_temp.refused('a9', pg_temp.asks(current_setting('t.b2'))) ->> 'code', 'DKN01', 'nor does the owner of another business');
select is(pg_temp.refused('a1', pg_temp.asks(current_setting('t.b2')), true) ->> 'code', 'DKN01', 'nor an assistant');
update public.workspaces set role_permissions = '{"member": ["managePurchases"]}' where id = pg_temp.u('b1');
select set_config('t.b3', pg_temp.pending('F-113', 700, 'a3'), true);
select is(pg_temp.as_user('a3', pg_temp.asks(current_setting('t.b3'))) - array['purchase_id', 'revision', 'history'],
  '{"own": true, "rule": null, "can_approve": false, "can_reject": false, "limit": 0, "who": ["Marc", "Olga"], "more": 0, "may_set_limit": false}'::jsonb,
  'whoever sent a bill without the right to approve reads for whom it waits');
update public.workspaces set role_permissions = '{}' where id = pg_temp.u('b1');

-- ── 4. the amount the business allows ───────────────────────────────────
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u('b1'), 'purchase.single_approval_below_units', '50');
select is(pg_temp.rule('c1', 4999) || ', ' || pg_temp.rule('c1', 5000), 'limit, nobody lifts it', 'below the amount, not at it');
select is(pg_temp.refused('a1', pg_temp.decide(current_setting('t.b2'))) #>> '{detail,limit}', '50', 'the refusal says the amount allowed now');
select set_config('t.b4', pg_temp.pending('F-114', 4999), true);
select is(pg_temp.refused('a1', pg_temp.decide(current_setting('t.b4'), false)) ->> 'code', 'DKX11', 'no amount lets anybody reject their own');
select is(pg_temp.as_user('a1', pg_temp.asks(current_setting('t.b4'))) ->> 'rule', 'limit', 'the page of a bill below it says why it can be approved');
select is(pg_temp.as_user('a1', pg_temp.decide(current_setting('t.b4'))) ->> 'state', 'approved', 'below the amount the owner approves their own');
select is(pg_temp.as_user('a2', pg_temp.decide(current_setting('t.b3'))) ->> 'state', 'approved', 'the second person approves the bill of a third');
select is(pg_temp.alone(), current_setting('t.n'), 'neither is recorded as a decision taken alone');
delete from public.setting_values where workspace_id = pg_temp.u('b1') and key = 'purchase.single_approval_below_units';

-- ── 5. the second person leaves ─────────────────────────────────────────
update public.members set status = 'exited' where id = pg_temp.u('c2');
select is(pg_temp.as_user('a1', pg_temp.decide(current_setting('t.b2'))) ->> 'state', 'approved', 'alone again, the owner approves the bill that waited');
select is(pg_temp.alone(), (select string_agg(w, ', ' order by w collate "C")
                              from unnest(string_to_array(current_setting('t.n') || ', bill_approved 5000 EUR c1 applied', ', ')) w),
          'and that is recorded once');

-- ── 6. more people than a sentence names ────────────────────────────────
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select pg_temp.u('0' || i), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'n' || i || '@alone.test', '', now(), now(), now()
  from generate_series(1, 7) i;
update public.profiles p set display_name = case when i = 7 then '' else 'Person ' || i end from generate_series(1, 7) i where p.id = pg_temp.u('0' || i);
insert into public.members(workspace_id, user_id, is_owner, is_admin, status)
select pg_temp.u('b1'), pg_temp.u('0' || i), false, true, 'active' from generate_series(1, 7) i;
select is(public.decision_waits_for(pg_temp.u('b1'), 'approveExpenses', pg_temp.u('c1')),
  '{"who": ["Person 1", "Person 2", "Person 3", "Person 4", "Person 5"], "more": 2}'::jsonb, 'five names, and how many more');

select * from finish();
rollback;
