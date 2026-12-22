-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Switching one right of a role changes that right and no other. A role nothing was stored for holds its usual rights:
-- the administrators a fixed list, the co-owners everything, the members nothing. The first switch starts from them, by
-- the role manager at once or through a request somebody else decides; a list that is stored already stays as it is but
-- for the right switched. The three readers of a role's rights answer alike.
begin;
select plan(35);

-- a1 owns every business below, a2 is its administrator, a3 a co-owner, a4 a member
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select ('00000000-0000-4000-8000-0000549000'||suffix)::uuid,'00000000-0000-0000-0000-000000000000',
 'authenticated','authenticated',suffix||'@one-right.test','',now(),now(),now()
  from unnest(array['a1','a2','a3','a4']) suffix;

create function pg_temp.u(p text) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-0000549000' || p)::uuid;
$$;
-- the business [p_ws] with its four people, nothing stored for any role unless [p_stored] says so
create function pg_temp.business(p_ws text, p_stored jsonb default '{}') returns void language sql as $$
  insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,role_permissions)
  values (pg_temp.u(p_ws), 'Business ' || p_ws, 'FR', 'EUR', 'Europe/Paris', pg_temp.u('a1'), 'dev', p_stored);
  delete from public.validation_policies where workspace_id = pg_temp.u(p_ws);
  insert into public.members(workspace_id,user_id,is_owner,is_admin,co_owner,status)
  select pg_temp.u(p_ws), pg_temp.u(p.who), p.who = 'a1', p.who in ('a1','a2'), case when p.who = 'a3' then 'active' else 'none' end, 'active'
    from (values ('a1'),('a2'),('a3'),('a4')) p(who);
$$;
create function pg_temp.sign_in(p_who text) returns void language sql as $$
  select set_config('request.jwt.claims',
    json_build_object('sub', pg_temp.u(p_who), 'role', 'authenticated', 'aal', 'aal2')::text, true);
$$;
-- the statement [p_sql] asked by the person [p_who]: its answer, or the refusal's code
create function pg_temp.does(p_who text, p_sql text) returns text language plpgsql as $$
declare v text;
begin
  perform pg_temp.sign_in(p_who);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return v;
exception when others then
  reset role;
  return 'ERR ' || sqlstate || ' ' || sqlerrm;
end;
$$;

-- every right that something on the server asks for by name, beside the catalogue
create function pg_temp.words(p_text text, p_call text) returns setof text language sql as $$
  select (regexp_matches(m[1], '(\w+)', 'g'))[1] from regexp_matches(p_text, p_call, 'g') m;
$$;
create temp table asked as
  select unnest(public.role_permission_catalog()) as perm
  union select pg_temp.words(p.prosrc, '(?:has_permission|permission_raw)\([^()]*(?:\([^()]*\)[^()]*)*,\s*''(\w+)''\s*\)')
          from pg_proc p where p.pronamespace = 'public'::regnamespace
  union select pg_temp.words(concat_ws(' ', qual, with_check), 'has_permission\([^()]*(?:\([^()]*\)[^()]*)*,\s*''(\w+)''') from pg_policies
  union select w from pg_policies, pg_temp.words(concat_ws(' ', qual, with_check), 'workspaces_permitting\(([^)]*)\)') w
         where w not in ('ARRAY', 'text')
  union select edit_permission from public.setting_definitions
  union select required_permission from public.export_tables
  union select p from jsonb_each(public.kpi_registry()) k, jsonb_array_elements_text(k.value -> 'permissions') p
  union select p #>> '{}' from jsonb_path_query(public.mcp_operation_catalogue(), '$.operations.*.permission') p;
delete from asked where perm is null;

-- the rights of the person [p_who] of [p_ws]
create function pg_temp.held(p_ws text, p_who text) returns text[] language plpgsql as $$
begin
  perform pg_temp.sign_in(p_who);
  return array(select perm from asked where public.has_permission_raw(pg_temp.u(p_ws), perm) order by perm collate "C");
end;
$$;
-- how they differ from [p_before]: '+right' for one that came, '-right' for one that went
create function pg_temp.change(p_before text[], p_now text[]) returns text language sql as $$
  select coalesce(string_agg(d, ' ' order by d collate "C"), 'nothing') from (
    select '+' || x as d from unnest(p_now) x where x <> all(p_before)
    union all select '-' || x from unnest(p_before) x where x <> all(p_now)) t;
$$;
-- where the three readers disagree about a role of [p_ws]
create function pg_temp.disagree(p_ws text) returns text language plpgsql as $$
declare r record; v_out text := '';
begin
  for r in select a.perm, m.id, x.who, x.role from asked a,
             (values ('a1','owner'),('a2','admin'),('a3','co_owner'),('a4','member')) x(who, role)
             join public.members m on m.workspace_id = pg_temp.u(p_ws) and m.user_id = pg_temp.u(x.who) loop
    perform pg_temp.sign_in(r.who);
    if public.has_permission_raw(pg_temp.u(p_ws), r.perm) is distinct from public.member_permission_raw(r.id, r.perm)
       or public.has_permission_raw(pg_temp.u(p_ws), r.perm) is distinct from public.role_holds(pg_temp.u(p_ws), r.role, r.perm) then
      v_out := v_out || r.role || ':' || r.perm || ' ';
    end if;
  end loop;
  return v_out;
end;
$$;
-- the role manager switches one right
create function pg_temp.switch(p_ws text, p_role text, p_perm text, p_on boolean, p_who text default 'a1') returns text language sql as $$
  select pg_temp.does(p_who, format('select (public.request_matrix_permission(%L, %L, %L, %L) ->> ''pending'')', pg_temp.u(p_ws), p_role, p_perm, p_on));
$$;

-- ── nothing stored: the usual rights ──
select pg_temp.business('b1');
create temp table usual as select pg_temp.held('b1', 'a2') as admin, pg_temp.held('b1', 'a3') as co_owner, pg_temp.held('b1', 'a4') as member;
select is((select role_permissions from public.workspaces where id = pg_temp.u('b1')), '{}'::jsonb, 'a new business has nothing stored for its roles');
select is((select admin from usual),
  array(select x from unnest(array['manageMembers','manageDocuments','manageServices','approveExpenses','viewFinances',
    'viewNegotiations','manageNegotiations','paymentTermsEdit','manageSites','manageReservations','operateKiosk','exportData',
    'viewPersonalData','deployToDev','accessProd','viewAnalytics','configureTill','overrideTillPrice','approveCounterDiscounts',
    'viewRoster','checkInSessions']) x order by x collate "C"),
  'an administrator holds the usual rights of the administrators');
select is((select co_owner from usual), array(select perm from asked order by perm collate "C"),
  'a co-owner holds every right the server asks for');
select is((select member from usual), '{}'::text[], 'a member starts with none');
select is(pg_temp.disagree('b1'), '', 'the three readers answer alike while nothing is stored');

-- ── the first switch, applied at once ──
select is(pg_temp.switch('b1', 'admin', 'viewStock', true), 'false', 'the owner gives the administrators one more right');
select is(pg_temp.change((select admin from usual), pg_temp.held('b1', 'a2')), '+viewStock', 'they hold their usual rights and the new one');
select is(pg_temp.switch('b1', 'admin', 'manageServices', false), 'false', 'then takes one usual right away');
select is(pg_temp.change((select admin from usual), pg_temp.held('b1', 'a2')), '+viewStock -manageServices', 'only that one is gone');
select is(pg_temp.switch('b1', 'co_owner', 'manageBilling', false), 'false', 'the owner takes one right from the co-owners');
select is(pg_temp.change((select co_owner from usual), pg_temp.held('b1', 'a3')), '-manageBilling', 'only that one is gone');
select is(pg_temp.switch('b1', 'co_owner', 'manageBilling', true), 'false', 'and gives it back');
select is(pg_temp.change((select co_owner from usual), pg_temp.held('b1', 'a3')), 'nothing', 'the co-owners hold all again');
select is(pg_temp.switch('b1', 'member', 'viewCalendar', true), 'false', 'the members are given their first right');
select is(pg_temp.held('b1', 'a4'), array['viewCalendar'], 'and hold that one only');
select is(pg_temp.disagree('b1'), '', 'the three readers answer alike once rights are stored');

select pg_temp.business('b2');
select is(pg_temp.switch('b2', 'admin', 'manageServices', false), 'false', 'the first switch of a role may take a right away');
select is(pg_temp.change((select admin from usual), pg_temp.held('b2', 'a2')), '-manageServices', 'the others stay');
select is(pg_temp.switch('b2', 'admin', 'manageMembers', true), 'false', 'switching on what is held already');
select is(pg_temp.change((select admin from usual), pg_temp.held('b2', 'a2')), '-manageServices', 'changes nothing');
select is(pg_temp.change((select co_owner from usual), pg_temp.held('b2', 'a3')) || '/' || cardinality(pg_temp.held('b2', 'a4')), 'nothing/0',
  'the other roles keep theirs');

-- ── through a request somebody else decides ──
select pg_temp.business('b3');
insert into public.validation_policies(workspace_id, event_type, validator_scope, required_count) values (pg_temp.u('b3'), 'matrix_change', 'admins', 1);
create function pg_temp.accept_all(p_who text) returns text language sql as $$
  select string_agg(coalesce(pg_temp.does(p_who, format('select ''done'' from (select public.respond_to_event(%L, true)) x', id)), 'none'), ' ' order by created_at)
    from public.events where workspace_id = pg_temp.u('b3') and type = 'matrix_change' and status = 'pending';
$$;
select is(pg_temp.switch('b3', 'admin', 'viewStock', true) || ' ' || pg_temp.switch('b3', 'admin', 'countStock', true) || ' '
          || pg_temp.switch('b3', 'admin', 'manageServices', false) || ' ' || pg_temp.switch('b3', 'co_owner', 'manageBilling', false),
  'true true true true', 'four switches wait for a decision');
select is(pg_temp.change((select admin from usual), pg_temp.held('b3', 'a2')) || '/' || pg_temp.change((select co_owner from usual), pg_temp.held('b3', 'a3')),
  'nothing/nothing', 'nothing changes meanwhile');
select is(pg_temp.accept_all('a2'), 'done done done done', 'an administrator accepts them');
select is(pg_temp.change((select admin from usual), pg_temp.held('b3', 'a2')), '+countStock +viewStock -manageServices',
  'the administrators hold every switch asked for, and their other usual rights');
select is(pg_temp.change((select co_owner from usual), pg_temp.held('b3', 'a3')), '-manageBilling', 'the co-owners miss that one right only');
select is(pg_temp.disagree('b3'), '', 'the three readers answer alike after the decisions');

-- ── what is stored already stays ──
select pg_temp.business('b4', '{"admin": ["viewStock"], "co_owner": []}');
select is(pg_temp.switch('b4', 'admin', 'countStock', true) || ' ' || pg_temp.switch('b4', 'co_owner', 'viewFinances', true), 'false false',
  'a switch in a business that chose its rights before');
select is(pg_temp.held('b4', 'a2')::text || pg_temp.held('b4', 'a3')::text, '{countStock,viewStock}{viewFinances}',
  'adds the right to the stored ones, an empty list included; no usual right comes back');

-- ── who may switch, and what ──
select matches(pg_temp.switch('b2', 'member', 'viewStock', true, 'a2'), '^ERR DKN01', 'an administrator does not switch rights');
select matches(pg_temp.switch('b2', 'admin', 'unheardOf', true), 'unknown permission', 'a right nobody knows is refused');

-- ── the usual rights ──
select is(public.role_default_permissions('admin') @> (select admin from usual) and (select admin from usual) @> public.role_default_permissions('admin'), true,
  'the usual rights of the administrators are what an administrator holds');
select is(public.role_default_permissions('member') || public.role_default_permissions('unheardOf'), '{}'::text[], 'the members and an unknown role have none');
select ok(not has_function_privilege('anon', 'public.role_default_permissions(text)', 'execute')
      and not has_function_privilege('authenticated', 'public.role_default_permissions(text)', 'execute'), 'only the server reads the usual rights');
select ok(not exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prosrc like '%''operateKiosk'',%'
                         and p.proname not in ('role_permission_catalog', 'role_default_permissions')
                         and p.prosrc like '%''manageMembers'',''manageDocuments''%'), 'the list stands in one function');

select * from finish();
rollback;
