-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- Who waits to be let in is let in by the join decision, and so is somebody who left and is taken back. Each row below
-- is one business with its own rule for joining, one person who asks and one who left. Rolled back.
begin;
select plan(71);

create or replace function pg_temp.uid(p text) returns uuid language sql immutable as $$ select md5('joins-' || p)::uuid $$;
create or replace function pg_temp.act(p text, p_assistant boolean default false) returns void language sql as $$
  select set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.uid(p), 'role', 'authenticated')
    || case when p_assistant then '{"client_id": "claude-test"}'::jsonb else '{}'::jsonb end)::text, true)
$$;
create or replace function pg_temp.ws(p text) returns uuid language sql as $$ select id from public.workspaces where name = 'JOINS-' || p $$;
-- a member by login (owner, admin, member, login, first) or by name (nologin)
create or replace function pg_temp.mid(p text, p_who text) returns uuid language sql as $$
  select m.id from public.members m where m.workspace_id = pg_temp.ws(p)
     and case when p_who = 'nologin' then m.user_id is null else m.user_id = pg_temp.uid(p_who) end
$$;
-- one business: how many yeses joining needs (null: none asked), whether the owner decides their own, whether there is an
-- administrator, whether a change of status is confirmed too
create or replace function pg_temp.biz(p text, p_yeses int, p_self boolean, p_admin boolean, p_status boolean,
                                       p_env text default 'prod', p_pair uuid default null) returns void language plpgsql as $$
declare v_ws uuid; v_role uuid;
begin
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, environment, pair_id)
  values ('JOINS-' || p, 'FR', 'EUR', 'Europe/Paris', pg_temp.uid('owner'), p_env, p_pair) returning id into v_ws;
  if p_pair is not null then
    update public.workspaces set role_permissions = coalesce(role_permissions, '{}'::jsonb) || '{"member": ["accessProd"], "admin": ["accessProd", "manageMembers"]}' where id = v_ws;
  end if;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, co_owner, managed_access, managed_name,
                              joined_at, member_number, subscription_pct)
  select v_ws, x.u, x.o, x.a, x.s, x.c, x.acc, x.n, '2025-01-01', x.nr, x.pct
    from (values
      (pg_temp.uid('owner'), true, true, 'active', 'none', '{}'::jsonb, '', 'J-1', 100),
      (pg_temp.uid('admin'), false, true, 'active', 'none', '{}'::jsonb, '', 'J-2', 100),
      (pg_temp.uid('member'), false, false, 'active', 'none', '{}'::jsonb, '', 'J-3', 100),
      (pg_temp.uid('first'), false, false, 'pending', 'none', '{}'::jsonb, '', 'J-4', 100),
      (pg_temp.uid('login'), false, true, 'exited', 'active', '{"k": 1}'::jsonb, '', 'J-5', 60),
      (null::uuid, false, false, 'exited', 'none', '{"k": 1}'::jsonb, 'No login', 'J-6', 60)) x(u, o, a, s, c, acc, n, nr, pct)
   where p_admin or x.nr <> 'J-2';
  insert into public.workspace_roles (workspace_id, key, permissions) values (v_ws, 'helper', '{manageMembers}') returning id into v_role;
  insert into public.workspace_role_members (workspace_id, role_id, member_id)
  select v_ws, v_role, m.id from public.members m where m.workspace_id = v_ws and m.status = 'exited';
  delete from public.validation_policies where workspace_id = v_ws;
  if p_yeses is not null then
    insert into public.validation_policies (workspace_id, event_type, required_count, admins_may_validate, owner_may_self_validate)
    values (v_ws, 'member_join', p_yeses, true, p_self);
  end if;
  if p_status then
    insert into public.validation_policies (workspace_id, event_type, required_count, admins_may_validate)
    values (v_ws, 'member_status_change', 1, true);
  end if;
end $$;
-- the answer to a change of status, or its refusal
create or replace function pg_temp.ask(p text, p_by text, p_who text, p_status text, p_request uuid default null,
                                       p_assistant boolean default false) returns text language plpgsql as $$
declare v jsonb;
begin
  perform pg_temp.act(p_by, p_assistant);
  v := public.request_member_status_change(pg_temp.mid(p, p_who), p_status, p_request);
  return 'pending ' || (v ->> 'pending') || case when v ? 'event_id' then ' with its request' else '' end;
exception when others then return sqlstate;
end $$;
-- a member's status now, and how many yeses their open request has
create or replace function pg_temp.status(p text, p_who text) returns text language sql as $$
  select status from public.members where id = pg_temp.mid(p, p_who)
$$;
create or replace function pg_temp.yeses(p text, p_who text) returns int language sql as $$
  select count(*)::int from public.event_decisions d join public.events e on e.id = d.event_id
   where e.subject_member_id = pg_temp.mid(p, p_who) and e.status = 'pending'
$$;
-- the open requests about somebody
create or replace function pg_temp.open(p text, p_who text) returns text language sql as $$
  select coalesce(string_agg(e.type, ',' order by e.type), 'none') from public.events e
   where e.subject_member_id = pg_temp.mid(p, p_who) and e.status = 'pending'
$$;
create or replace function pg_temp.say(p text, p_by text, p_who text, p_yes boolean, p_type text default 'member_join')
returns text language plpgsql as $$
begin
  perform pg_temp.act(p_by);
  perform public.respond_to_event((select e.id from public.events e where e.subject_member_id = pg_temp.mid(p, p_who)
                                      and e.type = p_type and e.status = 'pending'), p_yes);
  return 'said';
exception when others then return sqlstate;
end $$;
-- somebody's status and terms: administrator, co-owner, access, number, share, roles
create or replace function pg_temp.terms(p text, p_who text) returns text language sql as $$
  select concat_ws(' ', m.status, m.is_admin, m.co_owner, m.managed_access ->> 'k', m.member_number, m.subscription_pct,
           (select count(*) from public.workspace_role_members r where r.member_id = m.id))
    from public.members m where m.id = pg_temp.mid(p, p_who)
$$;
-- the whole row, without when it was last touched
create or replace function pg_temp.whole(p text, p_who text) returns jsonb language sql as $$
  select to_jsonb(m) - 'modified_datetime' - 'modified_by_user' || jsonb_build_object('roles',
           (select jsonb_agg(r.role_id order by r.role_id) from public.workspace_role_members r where r.member_id = m.id))
    from public.members m where m.id = pg_temp.mid(p, p_who)
$$;
do $$
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.uid(u), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', u || '@joins.test', '',
         now(), now(), now() from unnest(array['owner', 'admin', 'member', 'first', 'login']) u;
  perform pg_temp.biz('neither', null, false, true, false);
  perform pg_temp.biz('status only', null, false, true, true);
  perform pg_temp.biz('join only', 1, false, true, false);
  perform pg_temp.biz('both', 1, false, true, true);
  perform pg_temp.biz('switched', null, false, true, true);
  perform pg_temp.biz('switched two', null, false, true, true);
  perform pg_temp.biz('alone', 1, false, false, false);
  perform pg_temp.biz('alone two', 2, false, false, false);
  perform pg_temp.biz('one', 1, false, true, true);
  perform pg_temp.biz('self', 1, true, true, false);
  perform pg_temp.biz('two', 2, true, true, false);
  perform pg_temp.biz('code', 1, false, true, false);
  perform pg_temp.biz('old', 1, false, true, true);
  perform pg_temp.biz('old two', 2, false, true, true);
  perform pg_temp.biz('robot', 1, true, true, false);
  perform pg_temp.biz('real side', 1, false, false, false, 'prod', pg_temp.uid('pair'));
  perform pg_temp.biz('test side', 1, false, false, false, 'dev', pg_temp.uid('pair'));
end $$;

-- ── who waits to be let in ──
select is(pg_temp.ask('one', b, 'first', s, null, a), 'DKM02', format('%s%s: %s is not asked for somebody who waits', b,
         case when a then ' through an assistant' else '' end, s))
  from (values ('admin', false), ('owner', false), ('owner', true)) w(b, a), unnest(array['active', 'paused', 'exited']) s;
select is(pg_temp.ask('one', 'member', 'first', 'active'), 'DKN01', 'who may not manage members is told only that');
select pg_temp.act('admin');
select throws_ok(format('select public.schedule_member_pause(%L, public.workspace_today(%L), null, gen_random_uuid())',
    pg_temp.mid('one', 'first'), pg_temp.ws('one')), 'DKM02', 'whoever waits to be let in is let in by the join decision',
  'no pause from a later day for somebody who waits');
select pg_temp.act('member');
select throws_ok(format('select public.schedule_member_pause(%L, public.workspace_today(%L), null, gen_random_uuid())',
    pg_temp.mid('one', 'first'), pg_temp.ws('one')), 'DKN01', null, 'and who may not manage members is told only that');

-- a change of status that was asked before is confirmed for nobody who waits, or waited when it was asked
do $$
begin
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  select pg_temp.ws(b), 'member_status_change', 'submitted', pg_temp.mid(b, 'admin'), pg_temp.mid(b, w),
         jsonb_build_object('member_id', pg_temp.mid(b, w), 'before', f, 'after', 'active'), 'pending'
    from (values ('one', 'first', 'active'), ('two', 'login', 'pending'), ('old', 'login', 'exited'),
                 ('old two', 'login', 'exited')) x(b, w, f);
end $$;
select is(pg_temp.say('one', 'owner', 'first', true, 'member_status_change'), 'DKM02', 'nobody who waits now is changed by a confirmation');
select is((select status from public.members where id = pg_temp.mid('one', 'first')), 'pending', 'they go on waiting');
select is(pg_temp.say('one', 'owner', 'first', false, 'member_status_change'), 'said', 'the request is declined');
select is(pg_temp.open('one', 'first'), 'none', 'and is open no longer');
select is(pg_temp.say('two', 'owner', 'login', true, 'member_status_change'), 'DKM02', 'nor somebody who waited when it was asked and was declined since');
select is((select status from public.members where id = pg_temp.mid('two', 'login')), 'exited', 'they have left, as before');
select is(pg_temp.say('two', 'owner', 'login', false, 'member_status_change'), 'said', 'that request is declined too');

-- a change planned for a day goes from active to paused and back
do $$
begin
  insert into public.member_term_changes (id, workspace_id, member_id, kind, to_status, due_on, state, source, group_id, request_id)
  select pg_temp.uid('plan-' || s), pg_temp.ws('one'), pg_temp.mid('one', 'first'), 'status', s,
         public.workspace_today(pg_temp.ws('one')), 'scheduled', 'scheduled', gen_random_uuid(), gen_random_uuid()
    from unnest(array['paused', 'active']) s;
end $$;
select is(public.apply_member_term_change(pg_temp.uid('plan-' || s)), 'refused', format('a planned change to %s passes by who waits', s))
  from unnest(array['paused', 'active']) s;

-- ── somebody who left is taken back ──
-- which of the two rules the business has: the join decision alone where joining is confirmed, else the change of status
select is(concat_ws(', ', pg_temp.ask(b, 'admin', 'login', 'active'), pg_temp.open(b, 'login'), pg_temp.terms(b, 'login')), want, 'asked, ' || b || ' confirmed')
  from (values ('neither', 'pending false, none, active f none J-5 100 0'),
               ('join only', 'pending true with its request, member_join, pending t active 1 J-5 60 1'),
               ('status only', 'pending true with its request, member_status_change, exited t active 1 J-5 60 1'),
               ('both', 'pending true with its request, member_join, pending t active 1 J-5 60 1')) c(b, want);
select is(concat_ws(', ', pg_temp.ask('status only', 'owner', 'login', 'active'), pg_temp.open('status only', 'login')),
  'pending true with its request, member_status_change', 'asked twice, a return that waits as a change of status stays one request');
select is(concat_ws(', ', pg_temp.say(b, 'owner', 'login', true, t), pg_temp.open(b, 'login'), pg_temp.terms(b, 'login')),
          'said, none, active f none J-5 100 0', 'one confirmation lets the person in as a new member, ' || b || ' confirmed')
  from (values ('join only', 'member_join'), ('status only', 'member_status_change'), ('both', 'member_join')) c(b, t);
select is(concat_ws(', ', pg_temp.ask('status only', 'admin', 'nologin', 'active'),
    pg_temp.say('status only', 'owner', 'nologin', false, 'member_status_change'), pg_temp.terms('status only', 'nologin')),
  'pending true with its request, said, exited f none 1 J-6 60 1', 'declined as a change of status, the person is as they were');
-- the business begins to confirm joining while such a request waits: the join decision holds
do $$
begin
  perform pg_temp.ask(b, 'admin', 'login', 'active') from unnest(array['switched', 'switched two']) b;
  insert into public.validation_policies (workspace_id, event_type, required_count, admins_may_validate)
  values (pg_temp.ws('switched'), 'member_join', 1, true), (pg_temp.ws('switched two'), 'member_join', 2, true);
end $$;
select is(concat_ws(', ', pg_temp.say(b, 'owner', 'login', true, 'member_status_change'), pg_temp.open(b, 'login'), pg_temp.terms(b, 'login')), want, n)
  from (values ('switched', 'said, none, active f none J-5 100 0', 'joining confirmed since, one yes: the confirmation is that yes'),
               ('switched two', 'said, member_join, pending t active 1 J-5 60 1', 'joining confirmed since, two yeses: the join request waits for the second')) c(b, want, n);
select is(pg_temp.ask('alone', 'owner', w, 'active') || ', ' || pg_temp.status('alone', w),
          'pending false, active', format('an owner alone: at once (%s)', w)) from unnest(array['login', 'nologin']) w;
select is(pg_temp.terms('alone', 'login') || ' / ' || pg_temp.terms('alone', 'nologin'),
          'active f none J-5 100 0 / active f none J-6 100 0', 'both as new members');
select is(pg_temp.ask('alone two', 'owner', 'login', 'active'), 'pending true with its request', 'an owner alone and two yeses: it waits, as every join there');
select is(pg_temp.ask('self', 'owner', 'login', 'active'), 'pending false', 'an owner who decides their own: at once beside an administrator');
select is(pg_temp.ask('one', 'owner', 'nologin', 'active'), 'pending true with its request', 'owner and administrator: the owner''s request waits for the administrator');
select is(pg_temp.open('one', 'nologin'), 'member_join', 'one request, also where a change of status is confirmed');
select is(pg_temp.say('one', 'admin', 'nologin', true) || ' ' || pg_temp.terms('one', 'nologin'), 'said active f none J-6 100 0', 'whose yes lets the person in as a new member');

-- an administrator asks: somebody else decides, and meanwhile the person has no right
-- they were a customer of a group too
insert into public.billing_parties (member_id, workspace_id, company, country_code)
values (pg_temp.mid('one', 'login'), pg_temp.ws('one'), 'Old', 'FR') on conflict do nothing;
insert into public.customer_groups (id, workspace_id, code, name) values (pg_temp.uid('group'), pg_temp.ws('one'), 'O', 'Old');
update public.members set customer_group_id = pg_temp.uid('group') where id = pg_temp.mid('one', 'login');
select isnt((select customer_group_id from public.members where id = pg_temp.mid('one', 'login')), null, 'a former customer of a group');
create temp table before_return as select pg_temp.whole('one', 'login') as whole;
select is(pg_temp.ask('one', 'admin', 'login', 'active', pg_temp.uid('request')), 'pending true with its request', 'an administrator''s request waits');
select is(pg_temp.ask('one', 'admin', 'login', 'active', pg_temp.uid('request')), 'pending true with its request', 'the same request again has the same answer');
select is(pg_temp.ask('one', 'admin', 'login', 'active'), 'DKM02', 'another one is told that the join decision decides');
select is(pg_temp.say('one', 'admin', 'login', true), 'DKN01', 'who asked does not decide it');
select is((select pg_temp.whole('one', 'login') - 'status') , (select whole - 'status' from before_return), 'while they wait nothing but the status is written');
select pg_temp.act('login');
select is((select count(*)::int from unnest(public.role_permission_catalog()) p where public.has_permission(pg_temp.ws('one'), p)
              or public.member_has_permission(pg_temp.mid('one', 'login'), p)), 0, 'and no right of before is theirs');
select ok(not public.is_admin_of(pg_temp.ws('one')) and not public.is_member_of(pg_temp.ws('one')), 'neither as administrator nor as member');
grant execute on all functions in schema pg_temp to authenticated;
set local role authenticated;
select is((select count(*)::int from public.members m where m.user_id is distinct from auth.uid() and m.workspace_id = (
             select x.workspace_id from public.members x where x.user_id = auth.uid() and x.status = 'pending' limit 1)), 0, 'they read no other member');
reset role;
select is(pg_temp.say('one', 'owner', 'login', false), 'said', 'the owner declines');
select pg_temp.act('login');
select is((select concat_ws(' ', m.status, m.is_admin, m.co_owner, public.has_permission(m.workspace_id, 'manageMembers'),
                            public.is_admin_of(m.workspace_id), public.is_owner_of(m.workspace_id), public.is_member_of(m.workspace_id))
             from public.members m where m.id = pg_temp.mid('one', 'login')),
  'exited t active f f f f', 'whoever was declined holds no right, whatever their row says');
select is(pg_temp.whole('one', 'login'), (select whole from before_return), 'and the person is as they were');
do $$
begin
  perform pg_temp.ask('one', 'admin', 'login', 'active');
  update public.events set created_at = created_at - interval '8 days'
   where subject_member_id = pg_temp.mid('one', 'login') and status = 'pending';
  perform pg_temp.act('owner');
  perform public.sweep_pending_events(pg_temp.ws('one'));
end $$;
select is(pg_temp.whole('one', 'login'), (select whole from before_return), 'the same when nobody answers in time');
do $$
begin
  perform pg_temp.ask('one', 'admin', 'login', 'active');
  perform pg_temp.act('login');
  perform public.leave_workspace(pg_temp.ws('one'));
end $$;
select is(pg_temp.whole('one', 'login'), (select whole from before_return), 'and when the person takes it back');
select is(pg_temp.ask('one', 'admin', 'login', 'active') || ', ' || pg_temp.open('one', 'login'),
  'pending true with its request, member_join', 'they are taken back again with one open request');
select is(pg_temp.say('one', 'owner', 'login', true) || ' ' || pg_temp.terms('one', 'login'), 'said active f none J-5 100 0', 'and let in as a new member');

-- two yeses, the owner's own among them
select is(pg_temp.ask('two', 'owner', 'login', 'active') || ', ' || pg_temp.yeses('two', 'login'), 'pending true with its request, 1', 'two yeses: the owner''s own is the first');
select is(pg_temp.say('two', 'admin', 'login', true) || ' ' || pg_temp.terms('two', 'login'), 'said active f none J-5 100 0', 'the administrator''s is the second');

-- an assistant asks, and gives no yes
select is(pg_temp.ask('robot', 'owner', 'login', 'active', null, true) || ', ' || pg_temp.yeses('robot', 'login'),
  'pending true with its request, 0', 'through an assistant the request waits without a yes');

select is((public.mcp_outcome_of('DKM02', 'whoever waits to be let in is let in by the join decision') -> 'data' ->> 'reason'),
  'whoever waits to be let in is let in by the join decision', 'and reads why somebody who waits is not changed');

-- a pair: the side the person is taken back on, and their rights on the other one
select is(pg_temp.ask('real side', 'owner', 'login', 'active') || ' ' || pg_temp.terms('real side', 'login'),
  'pending false active f none J-5 100 0', 'one side of a pair takes the person back');
select is((select concat_ws(' ', status, is_admin, co_owner) from public.members where id = pg_temp.mid('test side', 'login')),
  'exited f none', 'the other side stays left, without the rights of before');

-- the pair follows a membership that runs. One side has an ended membership with a right, the other a plain one that runs;
-- the person is asked for on the ended side, declined, asked for again and let in
create or replace function pg_temp.flags(p text, p_who text) returns text language sql as $$
  select concat_ws(' ', is_admin, co_owner) from public.members where id = pg_temp.mid(p, p_who)
$$;
create or replace function pg_temp.pair_walk(p_flag text, p_ended text, p_runs text) returns text language plpgsql as $$
declare v_a text := p_flag || ' ' || p_ended; v_b text := p_flag || ' ' || p_runs; v_out text := ''; v_yes boolean;
begin
  perform pg_temp.biz(v_a, 1, false, true, false, p_ended, pg_temp.uid(p_flag || p_ended));
  update public.members set is_admin = p_flag = 'administrator', co_owner = case when p_flag = 'co-owner' then 'active' else 'none' end
   where id = pg_temp.mid(v_a, 'login');
  perform pg_temp.biz(v_b, 1, false, true, false, p_runs, pg_temp.uid(p_flag || p_ended));
  update public.members set is_admin = false, co_owner = 'none' where id = pg_temp.mid(v_b, 'login');
  perform set_config('deskilo.member_return', pg_temp.mid(v_b, 'login')::text, true);
  update public.members set status = 'active' where id = pg_temp.mid(v_b, 'login');
  perform set_config('deskilo.member_return', '', true);
  foreach v_yes in array array[false, true] loop
    v_out := v_out || pg_temp.ask(v_a, 'admin', 'login', 'active') || ': '
      || pg_temp.flags(v_b, 'login');
    v_out := v_out || ', ' || pg_temp.say(v_a, 'owner', 'login', v_yes) || ' ' || pg_temp.status(v_a, 'login') || ': '
      || pg_temp.flags(v_b, 'login') || '; ';
  end loop;
  return v_out;
end $$;
select is(pg_temp.pair_walk(f, e, r), 'pending true with its request: f none, said exited: f none; pending true with its request: f none, said active: f none; ',
    format('an ended %s of the %s side leaves the plain membership of the other side plain', f, e))
  from unnest(array['administrator', 'co-owner']) f, (values ('prod', 'dev'), ('dev', 'prod')) s(e, r);

-- a return asked as a change of status goes the way of the join decision when it is confirmed
select is(pg_temp.say('old', 'owner', 'login', true, 'member_status_change') || ' ' || pg_temp.terms('old', 'login'),
  'said active f none J-5 100 0', 'one confirmation lets the person in where one yes is enough');
select is(pg_temp.say('old two', 'owner', 'login', true, 'member_status_change') || ', ' || pg_temp.open('old two', 'login'),
  'said, member_join', 'where two are asked for, the join request waits for the second');

-- ── the ways a person takes by themselves ──
do $$
begin
  insert into public.invitations (workspace_id, code, is_admin, created_by, expires_at)
  values (pg_temp.ws('code'), 'JOINSADM', true, pg_temp.uid('owner'), now() + interval '1 day');
  perform pg_temp.act('login');
  perform public.join_workspace('JOINSADM');
end $$;
select is(pg_temp.terms('code', 'login'), 'pending t active 1 J-5 60 1', 'by an invitation: nothing is written while they wait');
select is(pg_temp.say('code', 'owner', 'login', true) || ' ' || pg_temp.terms('code', 'login'), 'said active t none J-5 100 1',
  'let in as a new member with what the invitation gives');

-- ── each way into a membership ──
select is((select string_agg(p.proname, ' ' order by p.proname collate "C") from pg_proc p
            where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
              and (p.prosrc ~* 'insert\s+into\s+public\.members\M'
                   or p.prosrc ~* 'update\s+public\.members(\s+\w+)?\s+set\s[^;]*\mstatus\s*=\s*(?!\s|''exited''|''pending'')')),
  'apply_member_term_change apply_validated_decision_0181 billing_customer_becomes_member_v1 billing_customer_make '
  || 'class_buy_v1 class_reserve_v1 create_managed_member create_organisation_house_once create_sample_data create_workspace '
  || 'create_workspace_twin join_workspace member_taken_back members_mirror_to_twin request_house_membership '
  || 'request_member_status_change respond_to_event save_customer_order_draft_core sell_guest_pass session_client_create', 'each way into a membership');

select * from finish();
rollback;
