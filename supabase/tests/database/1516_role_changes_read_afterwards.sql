-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What a role may do, changed on every way there is: one right of a base role, its whole list, the matrix of a setup that is
-- brought in, a role of the business on its page and in an import, and the preset an assistant sets. On each: only what one
-- holds can be handed on, taking away is free, one change leaves one entry with before and after, and where the business asks
-- for a second person nothing changes until they agree, and nothing that moved meanwhile is overwritten.
begin;
select plan(152);

-- a1 the owner, a2 a co-owner, a3 manages the roles without owning, a4 a member, a5 the administrator who decides
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select ('00000000-0000-4000-8000-0000574800'||suffix)::uuid,'00000000-0000-0000-0000-000000000000',
 'authenticated','authenticated',suffix||'@role-changes.test','',now(),now(),now()
  from unnest(array['a1','a2','a3','a4','a5']) suffix;

create function pg_temp.u(p text) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-0000574800' || p)::uuid;
$$;
create sequence pg_temp.next_business;
-- A new business with its five people: the members may see their money and issue invoices, the administrators (a3, a5) manage the
-- members; the board (a3) manages the roles and the setup and
-- takes it out, and sees the stock; the readers (a4) see the calendar. It asks for a second person when [p_second] says so, and it is a day
-- old unless [p_born] says that it is being created.
create function pg_temp.business(p_second boolean default false, p_born boolean default false) returns uuid language plpgsql as $$
declare ws uuid; m uuid;
begin
  perform set_config('request.jwt.claims', '', true); -- nobody signed in: the test makes more businesses than a server takes
  insert into public.workspaces(name,country_code,currency_code,timezone,created_by,environment,feature_flags,role_permissions,created_at)
  values ('Business ' || nextval('pg_temp.next_business'), 'FR', 'EUR', 'Europe/Paris', pg_temp.u('a1'), 'dev',
          '{"customRoles": true, "roleManagement": true}', '{"member": ["viewMyMoney", "issueInvoices"], "admin": ["manageMembers"]}',
          case when p_born then now() else now() - interval '1 day' end)
  returning id into ws;
  delete from public.validation_policies where workspace_id = ws;
  if p_second then
    insert into public.validation_policies(workspace_id, event_type, validator_scope, required_count) values (ws, 'matrix_change', 'admins', 1);
  end if;
  insert into public.members(workspace_id,user_id,is_owner,is_admin,co_owner,status)
  select ws, pg_temp.u(p.who), p.who = 'a1', p.who in ('a1','a3','a5'), case when p.who = 'a2' then 'active' else 'none' end, 'active'
    from (values ('a1'),('a2'),('a3'),('a4'),('a5')) p(who);
  insert into public.workspace_roles(workspace_id, key, permissions, names, sort_order) values
    (ws, 'board', array['manageRoles','manageConfiguration','exportData','viewStock'], '{"en": "Board"}', 1),
    (ws, 'readers', array['viewCalendar','issueInvoices'], '{"en": "Readers"}', 2);
  insert into public.workspace_role_members(workspace_id, role_id, member_id)
  select ws, r.id, x.id from public.workspace_roles r
    join public.members x on x.workspace_id = ws and x.user_id = pg_temp.u(case r.key when 'board' then 'a3' else 'a4' end)
   where r.workspace_id = ws and r.key in ('board', 'readers');
  delete from public.events where workspace_id = ws;
  return ws;
end;
$$;
create function pg_temp.member(p_ws uuid, p_who text) returns uuid language sql as $$
  select id from public.members where workspace_id = p_ws and user_id = pg_temp.u(p_who);
$$;
-- the statement [p_sql] asked by the person [p_who]: its answer, or the refusal's code, its reason and the rights it names
create function pg_temp.does(p_who text, p_sql text) returns text language plpgsql as $$
declare v text; d text; j jsonb;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(p_who), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return coalesce(v, 'done');
exception when others then
  get stacked diagnostics d = pg_exception_detail;
  reset role;
  if d like '{%' then j := d::jsonb; end if;
  return concat_ws(' ', 'refused', sqlstate, j ->> 'reason', j -> 'rights', case when j is null then sqlerrm end);
end;
$$;
-- what the members (a base role) and the readers (a role of the business) of [p_ws] may do
create function pg_temp.members_may(p_ws uuid) returns text[] language sql as $$
  select array(select x from public.workspaces w, jsonb_array_elements_text(w.role_permissions -> 'member') x where w.id = p_ws order by x collate "C");
$$;
create function pg_temp.readers_may(p_ws uuid) returns text[] language sql as $$
  select array(select x from public.workspace_roles r, unnest(r.permissions) x where r.workspace_id = p_ws and r.key = 'readers' order by x collate "C");
$$;
create function pg_temp.entries(p_ws uuid) returns int language sql as $$
  select count(*)::int from public.events where workspace_id = p_ws and type = 'matrix_change';
$$;
create function pg_temp.list(p text[]) returns text language sql as $$
  select 'array[' || coalesce(string_agg(quote_literal(x), ','), '') || ']::text[]' from unnest(p) x;
$$;
-- the statement that gives ([p_on]) or takes the right [p_perm] on the way [p_way]
create function pg_temp.way(p_way text, p_ws uuid, p_perm text, p_on boolean) returns text language plpgsql as $$
declare
  v text[] := case when p_way in ('page', 'import') then pg_temp.readers_may(p_ws) else pg_temp.members_may(p_ws) end;
begin
  v := array(select x from unnest(v) x where x <> p_perm) || case when p_on then array[p_perm] else '{}'::text[] end;
  return case p_way
    when 'switch' then format('select public.request_matrix_permission(%L, ''member'', %L, %L) ->> ''pending''', p_ws, p_perm, p_on)
    when 'list' then format('select public.request_matrix_change(%L, ''member'', %s) ->> ''pending''', p_ws, pg_temp.list(v))
    when 'setup' then format('select ''done'' from (select public.import_workspace_configuration(%L, %L, ''merge'')) x', p_ws,
      -- a setup carries the whole matrix: a role it leaves out has its usual rights again
      jsonb_build_object('workspace', jsonb_build_object('role_permissions', jsonb_build_object('member', to_jsonb(v), 'admin', '["manageMembers"]'::jsonb))))
    when 'page' then format('select ''done'' from (select public.set_workspace_role(%L, ''readers'', %s, ''{"en": "Readers"}'', 2, true)) x', p_ws, pg_temp.list(v))
    when 'import' then format('select ''done'' from (select public.import_workspace_configuration(%L, %L, ''merge'')) x', p_ws,
      jsonb_build_object('tables', jsonb_build_object('workspace_roles', jsonb_build_array(
        jsonb_build_object('key', 'readers', 'permissions', to_jsonb(v), 'names', '{"en": "Readers"}'::jsonb, 'sort_order', 2, 'active', true)))))
  end;
end;
$$;
create function pg_temp.may(p_way text, p_ws uuid, p_perm text) returns boolean language sql as $$
  select p_perm = any(case when p_way in ('page', 'import') then pg_temp.readers_may(p_ws) else pg_temp.members_may(p_ws) end);
$$;
-- one change in a new business: whether it was refused, whether the role may do it afterwards, how many entries there are
create function pg_temp.outcome(p_way text, p_who text, p_perm text, p_on boolean) returns text language plpgsql as $$
declare ws uuid := pg_temp.business(); v text;
begin
  v := pg_temp.does(p_who, pg_temp.way(p_way, ws, p_perm, p_on));
  return concat_ws(' ', case when v like 'refused%' then 'refused' else 'done' end,
    case when pg_temp.may(p_way, ws, p_perm) then 'may' else 'may not' end, pg_temp.entries(ws));
end;
$$;

-- ── only what one holds can be handed on: every way, every person ──
-- a role of the business is changed by an owner only, whatever somebody else holds
select is(pg_temp.outcome(way, c.who, c.perm, c.on_),
          case when c.who = 'a3' and way in ('page', 'import') then case when c.on_ then 'refused may not 0' else 'refused may 0' end else c.expected end,
          way || ': ' || c.says)
  from unnest(array['switch', 'list', 'setup', 'page', 'import']) way
  cross join (values
    (1, 'a3', 'viewStock', true, 'done may 1', 'who manages the roles gives a right they hold'),
    (2, 'a3', 'viewFinances', true, 'refused may not 0', 'only what one holds can be handed on'),
    (3, 'a3', 'manageRoles', true, 'refused may not 0', 'the right to manage roles is given by an owner'),
    (4, 'a3', 'issueInvoices', false, 'done may not 1', 'who manages the roles takes away a right they do not hold'),
    (5, 'a1', 'manageRoles', true, 'done may 1', 'the owner gives every right'),
    (6, 'a2', 'viewFinances', true, 'done may 1', 'an active co-owner gives every right')) c(n, who, perm, on_, expected, says)
 order by way, c.n;
select is(pg_temp.does('a3', pg_temp.way(w, pg_temp.business(), 'viewFinances', true)), 'refused DKN01 rights_not_handed_on ["viewFinances"]',
          w || ': the refusal names the right')
  from unnest(array['switch', 'list', 'setup']) w;

create temp table mine as select pg_temp.business() as ws;
select matches(pg_temp.does('a3', format('select public.request_matrix_permission(%L, ''admin'', ''viewFinances'', true)', ws)), '^refused DKN01 rights_not_handed_on',
  'the role one has oneself: only what one holds can be handed on') from mine;
select matches(pg_temp.does('a3', format('select public.request_matrix_change(%L, ''admin'', array[''manageMembers'', ''manageRoles''])', ws)), '^refused DKN01 rights_not_handed_on',
  'and so with its whole list') from mine;

-- an assistant that sets the preset of the members for somebody
create function pg_temp.preset(p_ws uuid) returns text language sql as $$
  select format('select public.mcp_op_set_member_permissions_preset(jsonb_populate_record(null::public.mcp_call_context, %L), ''{"preset": "members_can_book"}'')',
    jsonb_build_object('workspace_id', p_ws));
$$;
grant execute on function public.mcp_op_set_member_permissions_preset(public.mcp_call_context, jsonb) to authenticated;
create temp table asked as select pg_temp.business() as ws;
select matches(pg_temp.does('a3', pg_temp.preset(ws)), '^refused DKN01 rights_not_handed_on', 'the preset of an assistant: only what one holds can be handed on') from asked;
select is(pg_temp.members_may(ws) || pg_temp.entries(ws)::text, array['issueInvoices', 'viewMyMoney', '0'], 'and nothing of it stays') from asked;
select matches(pg_temp.does('a1', pg_temp.preset(ws)), '"status": "completed"', 'the owner lets an assistant set it') from asked;
select is(pg_temp.entries(ws), 3, 'with one entry for each right that came') from asked;

-- ── the same change twice leaves one entry ──
create function pg_temp.twice(p_way text, p_second boolean) returns text language plpgsql as $$
declare ws uuid := pg_temp.business(p_second); v text := pg_temp.way(p_way, ws, 'viewFinances', true);
begin
  return concat_ws(' ', left(pg_temp.does('a1', v), 5), left(pg_temp.does('a1', v), 5), pg_temp.may(p_way, ws, 'viewFinances'), pg_temp.entries(ws));
end;
$$;
select is(pg_temp.twice(w, false), case when w in ('switch', 'list') then 'false false t 1' else 'done done t 1' end, w || ': the same change twice leaves one entry')
  from unnest(array['switch', 'list', 'setup', 'page', 'import']) w;

-- ── what an entry says ──
create temp table said as select pg_temp.business() as ws;
select pg_temp.does('a1', format('select public.set_workspace_role(%L, ''readers'', array[''viewCalendar'', ''viewStock''], ''{"en": "Readers"}'', 2, true)', ws)) from said;
select is((select payload - 'role_id' from public.events e where e.workspace_id = ws and type = 'matrix_change'),
  '{"role": "readers", "role_key": "readers", "role_names": {"en": "Readers"}, "added": ["viewStock"], "removed": ["issueInvoices"],
    "before": ["issueInvoices", "viewCalendar"], "after": ["viewCalendar", "viewStock"], "active_before": true, "active_after": true, "holders": 1}'::jsonb,
  'a role of the business: its name, what came and went, before, after, and how many hold it') from said;
select is((select concat_ws(' ', e.status, (payload ->> 'role_id')::uuid = r.id, e.actor_member_id = pg_temp.member(ws, 'a1')) from public.events e, public.workspace_roles r
            where e.workspace_id = ws and e.type = 'matrix_change' and r.workspace_id = ws and r.key = 'readers'), 'applied t t', 'which role, who, and that it is done') from said;
select pg_temp.does('a1', format('select public.set_workspace_role(%L, ''readers'', array[''viewStock'', ''viewCalendar''], ''{"en": "Guests"}'', 7, true)', ws)) from said;
select is((select names ->> 'en' || sort_order from public.workspace_roles where workspace_id = ws and key = 'readers') || ' ' || pg_temp.entries(ws), 'Guests7 1',
  'another name, order or sequence of the rights is no change of rights') from said;
select pg_temp.does('a1', format('select public.set_workspace_role(%L, ''readers'', array[''viewCalendar'', ''viewStock''], ''{"en": "Guests"}'', 7, %L)', ws, on_))
  from said, (values (1, false), (2, false), (3, true)) v(n, on_) order by n;
select is(array(select concat(payload ->> 'active_before', '>', payload ->> 'active_after', payload -> 'added', payload -> 'removed') from public.events e
                 where e.workspace_id = ws and type = 'matrix_change' and payload ->> 'active_before' <> payload ->> 'active_after' order by payload ->> 'active_before'),
  array['false>true[][]', 'true>false[][]'], 'a role put aside and back: one entry each') from said;
select pg_temp.does('a1', format('select public.set_workspace_role(%L, ''fresh'', array[''viewStock''], ''{"en": "Fresh"}'', 9, true)', ws)) from said;
select is((select (payload -> 'before') || (payload -> 'active_before') || (payload -> 'added') from public.events e
            where e.workspace_id = ws and payload ->> 'role_key' = 'fresh'), '[null, null, "viewStock"]'::jsonb, 'a new role had nothing before') from said;
select pg_temp.does('a1', format('select public.set_workspace_role(%L, ''empty'', ''{}'', ''{"en": "Empty"}'', 9, true)', ws)) from said;
select is((select count(*)::int from public.events e where e.workspace_id = ws and payload ->> 'role_key' = 'empty'), 0, 'a new role without a right changes none') from said;
create temp table base as select pg_temp.business() as ws;
select pg_temp.does('a1', pg_temp.way('switch', ws, 'viewStock', true)) from base;
select is((select payload from public.events e where e.workspace_id = ws and type = 'matrix_change'),
  '{"role": "member", "permission": "viewStock", "enabled": true, "before": ["viewMyMoney", "issueInvoices"], "added": ["viewStock"], "removed": []}'::jsonb,
  'one right of a base role') from base;
select pg_temp.does('a1', format('select public.request_matrix_change(%L, ''co_owner'', public.role_permission_catalog())', ws)) from base;
select is(pg_temp.entries(ws), 1, 'the usual rights, chosen where nothing was stored, change nothing') from base;
select matches(pg_temp.does('a1', format('select public.request_matrix_change(%L, ''nobody'', ''{}'')', ws)), 'unknown role', 'a role nobody knows is refused') from base;

-- ── an import with several roles ──
create temp table several as select pg_temp.business() as ws;
create function pg_temp.bring(p_ws uuid, p_mode text, p_active boolean default true) returns text language sql as $$
  select format('select ''done'' from (select public.import_workspace_configuration(%L, %L, %L)) x', p_ws, jsonb_build_object('tables', jsonb_build_object('workspace_roles',
    jsonb_build_array(
      jsonb_build_object('key', 'readers', 'permissions', array['viewCalendar'], 'names', '{"en": "Readers"}'::jsonb, 'sort_order', 2, 'active', p_active),
      jsonb_build_object('key', 'fresh', 'permissions', array['viewStock'], 'names', '{"en": "Fresh"}'::jsonb, 'sort_order', 3, 'active', true),
      jsonb_build_object('key', 'renamed', 'permissions', array[]::text[], 'names', '{"en": "Renamed"}'::jsonb, 'sort_order', 4, 'active', true)))), p_mode);
$$;
create function pg_temp.keys(p_ws uuid) returns text[] language sql as $$
  select array(select payload ->> 'role_key' from public.events where workspace_id = p_ws and type = 'matrix_change' order by payload ->> 'role_key' collate "C");
$$;
select is(pg_temp.does('a1', pg_temp.bring(ws, 'merge')), 'done', 'the owner brings roles in') from several;
select is(pg_temp.keys(ws), array['fresh', 'readers'], 'one entry for each role that changed, none for the others') from several;
select pg_temp.does('a1', pg_temp.bring(ws, 'mirror')) from several;
select is(pg_temp.keys(ws), array['board', 'fresh', 'readers'], 'a role the setup does not name is put aside, with an entry') from several;
select pg_temp.does('a1', pg_temp.bring(ws, 'mirror')) from several;
select is(cardinality(pg_temp.keys(ws)), 3, 'the same setup again changes nothing') from several;
select matches(pg_temp.does('a3', pg_temp.bring(pg_temp.business(), 'merge', false)), '^refused DKN01 only an owner defines', 'only an owner changes a role of the business');

-- ── a second person ──
create function pg_temp.decide(p_ws uuid, p_yes boolean, p_who text default 'a5') returns text language plpgsql as $$
declare v uuid := (select id from public.events where workspace_id = p_ws and type = 'matrix_change' and status = 'pending' order by created_at limit 1);
begin
  if v is null then return 'nothing waits'; end if;
  return pg_temp.does(p_who, format('select ''done'' from (select public.respond_to_event(%L, %L)) x', v, p_yes));
end;
$$;
create function pg_temp.story(p_way text, p_ws uuid) returns text language sql as $$
  select concat_ws(' ', case when pg_temp.may(p_way, p_ws, 'viewFinances') then 'may' else 'may not' end,
    (select string_agg(status, ',' order by status) from public.events where workspace_id = p_ws and type = 'matrix_change'));
$$;
create temp table waits as select w, pg_temp.business(true) as yes, pg_temp.business(true) as no, pg_temp.business(true) as moved, pg_temp.business(true) as gone
  from unnest(array['switch', 'list', 'setup', 'page', 'import']) w;
select pg_temp.does('a2', pg_temp.way(w, b, 'viewFinances', true)) from waits, unnest(array[yes, no, moved, gone]) b;
select is(pg_temp.story(w, yes), 'may not pending', w || ': it waits, and nothing changes') from waits;
select is(pg_temp.decide(yes, true) || ' ' || pg_temp.story(w, yes), 'done may confirmed', w || ': agreed, and it is done') from waits;
select is(pg_temp.decide(no, false) || ' ' || pg_temp.story(w, no), 'done may not rejected', w || ': refused, and nothing changed') from waits;
-- somebody else changed the role meanwhile: another right went
update public.workspaces set role_permissions = '{"member": ["viewMyMoney"]}' where id in (select moved from waits);
update public.workspace_roles set permissions = array['viewCalendar'] where key = 'readers' and workspace_id in (select moved from waits);
select is(pg_temp.decide(moved, true) || ' ' || pg_temp.story(w, moved),
  case when w = 'switch' then 'done may confirmed' else 'refused DK409 role_changed may not pending' end,
  w || case when w = 'switch' then ': one right is added to the role as it is now' else ': a role that changed meanwhile is not overwritten' end) from waits;
update public.members set co_owner = 'none' where co_owner = 'active' and workspace_id in (select gone from waits);
select matches(pg_temp.decide(gone, true) || ' ' || pg_temp.story(w, gone), '^refused DK409 asker_may_no_longer.* may not pending$',
  w || ': whoever asked must still be allowed to when it is agreed') from waits;

-- ── more about waiting ──
create function pg_temp.readers_are(p_ws uuid) returns text language sql as $$
  select concat_ws(' ', names ->> 'en', array_to_string(permissions, ',')) from public.workspace_roles where key = 'readers' and workspace_id = p_ws;
$$;
create temp table more as select pg_temp.business(true) as ws, pg_temp.business(true) as lost, pg_temp.business(true, true) as born;
select is(pg_temp.twice(w, true) , case when w = 'switch' then 'true true f 1' else 'done done f 1' end, w || ': asked twice, it waits once') from unnest(array['switch', 'page']) w;
select is((pg_temp.does('a1', format('select public.request_workspace_role(%L, ''fresh'', array[''viewStock''], ''{"en": "Fresh"}'', 3, true)', ws)))::jsonb ->> 'pending',
  'true', 'the page is told that a new role waits') from more;
select is((select count(*)::int from public.workspace_roles where workspace_id = ws and key = 'fresh'), 0, 'and there is no such role yet') from more;
select pg_temp.decide(ws, true) from more;
select is((select names ->> 'en' || permissions::text || active || ((select payload ->> 'role_id' from public.events e where e.workspace_id = ws and type = 'matrix_change') = r.id::text)
             from public.workspace_roles r where workspace_id = ws and key = 'fresh'), 'Fresh{viewStock}truetrue', 'agreed, it is there as it was asked for') from more;
-- the board loses the right it handed on, while that waits
select pg_temp.does('a3', pg_temp.way('switch', lost, 'viewStock', true)) from more;
update public.workspace_roles set permissions = array['manageRoles'] where key = 'board' and workspace_id = (select lost from more);
select is(pg_temp.decide(lost, true) || ' ' || pg_temp.members_may(lost)::text, 'refused DK409 asker_may_no_longer ["viewStock"] {issueInvoices,viewMyMoney}',
  'a right the asker lost meanwhile is not handed on') from more;
select is((pg_temp.does('a1', format('select public.request_workspace_role(%L, ''readers'', array[''viewStock''], ''{"en": "Guests"}'', 2, true)', lost)))::jsonb ->> 'pending'
          || ' ' || pg_temp.readers_are(lost), 'true Guests viewCalendar,issueInvoices', 'another name is there at once, the rights wait') from more;
select is(pg_temp.does('a1', pg_temp.way('setup', born, 'viewFinances', true)) || ' ' || pg_temp.story('setup', born), 'done may applied',
  'a business that is being created waits for nobody') from more;

-- ── the matrix is taken only in its own form ──
create temp table form as select pg_temp.business() as ws, pg_temp.business(true) as later;
create temp table shapes(n int, says text, value jsonb) on commit drop;
insert into shapes values (1, 'an object', '{"viewFinances": true}'), (2, 'a text', '"viewFinances"'), (3, 'a list in a list', '[["viewFinances"]]'),
  (4, 'a number', '5'), (5, 'null', 'null'), (6, 'a list with a number', '["viewCalendar", 5]'), (7, 'a list with an object', '[{"viewFinances": true}]');
create function pg_temp.brings(p_ws uuid, p_configuration jsonb) returns text language sql as $$
  select format('select public.import_workspace_configuration(%L, %L, ''merge'') -> ''refused''', p_ws, p_configuration);
$$;
-- what is kept for the roles of [p_ws], and whether its member may see the money of the business
create function pg_temp.kept(p_ws uuid) returns text language sql as $$
  select concat_ws(' ', (select role_permissions::text from public.workspaces where id = p_ws),
    (select permissions::text from public.workspace_roles where workspace_id = p_ws and key = 'readers'),
    public.member_has_permission(pg_temp.member(p_ws, 'a4'), 'viewFinances'), pg_temp.entries(p_ws));
$$;
create temp table unmoved as select pg_temp.kept(ws) as ws, pg_temp.kept(later) as later from form;
select is(left(pg_temp.does('a1', pg_temp.brings(f.ws, jsonb_build_object('workspace', jsonb_build_object('role_permissions', jsonb_build_object('member', value))))), 7)
          || ' ' || pg_temp.kept(f.ws), 'refused ' || u.ws, 'setup, a role: ' || says) from shapes, form f, unmoved u order by n;
select is(left(pg_temp.does('a1', pg_temp.brings(f.ws, jsonb_build_object('workspace', jsonb_build_object('role_permissions', value)))), 7)
          || ' ' || pg_temp.kept(f.ws), 'refused ' || u.ws, 'setup, the matrix: ' || says) from shapes, form f, unmoved u where n in (1, 2, 3, 4, 5) order by n;
select is(left(pg_temp.does('a1', pg_temp.brings(f.ws, jsonb_build_object('tables', jsonb_build_object('workspace_roles', jsonb_build_array(
            jsonb_build_object('key', 'readers', 'names', '{"en": "Readers"}'::jsonb, 'sort_order', 2, 'permissions', value)))))), 7)
          || ' ' || pg_temp.kept(f.ws), 'refused ' || u.ws, 'import: ' || says) from shapes, form f, unmoved u order by n;
select is(left(pg_temp.does('a1', format(c.sql_, f.ws)), 7) || ' ' || pg_temp.kept(f.ws), 'refused ' || u.ws, c.says) from form f, unmoved u, (values
  (1, 'list: a list in a list', 'select public.request_matrix_change(%L, ''member'', array[array[''viewFinances'']])'),
  (2, 'list: null among the rights', 'select public.request_matrix_change(%L, ''member'', array[''viewFinances'', null])'),
  (3, 'list: an unknown right', 'select public.request_matrix_change(%L, ''member'', array[''unheardOf''])'),
  (4, 'list: an unknown role', 'select public.request_matrix_change(%L, ''nobody'', array[''viewFinances''])'),
  (5, 'list: no role', 'select public.request_matrix_change(%L, null, array[''viewFinances''])'),
  (6, 'switch: no right', 'select public.request_matrix_permission(%L, ''member'', null, true)'),
  (7, 'switch: no role', 'select public.request_matrix_permission(%L, null, ''viewFinances'', true)'),
  (8, 'page: a list in a list', 'select public.set_workspace_role(%L, ''readers'', array[array[''viewFinances'']], ''{"en": "Readers"}'', 2, true)'),
  (9, 'page: null among the rights', 'select public.set_workspace_role(%L, ''readers'', array[''viewFinances'', null], ''{"en": "Readers"}'', 2, true)'),
  (10, 'page: an unknown right', 'select public.set_workspace_role(%L, ''readers'', array[''unheardOf''], ''{"en": "Readers"}'', 2, true)')) c(n, says, sql_) order by c.n;
select is(left(pg_temp.does('a1', pg_temp.brings(f.ws, '{"tables": {"workspace_roles": [{"key": "readers", "permissions": ["unheardOf"]}]}}')), 7)
          || ' ' || pg_temp.kept(f.ws), 'refused ' || u.ws, 'import: an unknown right') from form f, unmoved u;
select is(left(pg_temp.does('a1', pg_temp.brings(f.ws, '{"workspace": {"role_permissions": {"member": ["viewMyMoney"], "nobody": ["viewFinances"]}}}')), 7)
          || ' ' || pg_temp.kept(f.ws), 'refused ' || u.ws, 'setup: an unknown role') from form f, unmoved u;
-- a request that waits is read the same way when somebody agrees
create function pg_temp.agreed(p_ws uuid, p_payload jsonb) returns text language plpgsql as $$
declare v uuid;
begin
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (p_ws, 'matrix_change', 'submitted', pg_temp.member(p_ws, 'a1'), pg_temp.member(p_ws, 'a1'), p_payload, 'pending') returning id into v;
  p_payload := to_jsonb(left(pg_temp.does('a5', format('select ''done'' from (select public.respond_to_event(%L, true)) x', v)), 7));
  delete from public.event_decisions where event_id = v;
  delete from public.events where id = v;
  return p_payload #>> '{}';
end;
$$;
select is(pg_temp.agreed(f.later, jsonb_build_object('role', 'member', 'after', value)) || ' ' || pg_temp.kept(f.later), 'refused ' || u.later, 'agreed: ' || says)
  from shapes, form f, unmoved u order by n;
select is(pg_temp.agreed(f.later, c.payload) || ' ' || pg_temp.kept(f.later), 'refused ' || u.later, c.says) from form f, unmoved u, (values
  (1, 'agreed: an unknown role', '{"role": "nobody", "after": ["viewFinances"]}'::jsonb),
  (2, 'agreed: an unknown right', '{"role": "member", "after": ["unheardOf"]}'),
  (3, 'agreed, a role of the business: an object', '{"role_key": "readers", "before": ["issueInvoices", "viewCalendar"], "active_before": true, "active_after": true, "after": {"viewFinances": true}}')) c(n, says, payload) order by c.n;
-- a setup of another version may know a right this server does not: it is left out and named, the rest arrives
select is(pg_temp.does('a1', pg_temp.brings(ws, '{"workspace": {"role_permissions": {"member": ["viewStock", "unheardOf", "viewStock"], "admin": ["manageMembers"]}}}'))::jsonb,
  '[{"entity": "roles", "code": "unknown_here", "name": "unheardOf", "field": "member"}]'::jsonb, 'setup: a right this server does not know is left out and named') from form;
select is((select role_permissions from public.workspaces where id = ws), '{"member": ["viewStock"], "admin": ["manageMembers"]}'::jsonb,
  'what is kept is what was judged, each right once') from form;
select throws_ok(format($$update public.workspaces set role_permissions = %L where id = %L$$, v, ws), '23514', null, 'the table keeps the matrix in its own form only: ' || v)
  from form, unnest(array['[]', '{"member": {"viewFinances": true}}', '{"member": "viewFinances"}', '{"member": [5]}', '{"nobody": []}']) v;

-- ── a matrix kept in another form is written as the rights it was read as ──
create temp table old_forms as select n, v, pg_temp.business() as ws, null::text as read
  from (values (1, '{"member": {"viewFinances": true}, "admin": "viewStock"}'::jsonb), (2, '{"member": [5, "viewStock"], "admin": null, "nobody": ["viewStock"]}'), (3, '"admin"'), (4, '[]')) o(n, v);
alter table public.workspaces drop constraint workspaces_role_permissions_form;
update public.workspaces w set role_permissions = o.v from old_forms o where w.id = o.ws;
create function pg_temp.read_as(p_ws uuid) returns text language sql as $$
  select string_agg(m.user_id || ' ' || p, ',' order by m.user_id, p collate "C") from public.members m, unnest(public.role_permission_catalog()) p
   where m.workspace_id = p_ws and public.member_has_permission(m.id, p);
$$;
update old_forms set read = pg_temp.read_as(ws);
-- BEGIN UPGRADE 1521_role_changes_read_afterwards.sql
update public.workspaces w
   set role_permissions = (
         select coalesce(jsonb_object_agg(r, case jsonb_typeof(w.role_permissions -> r)
                  when 'array' then (select coalesce(jsonb_agg(x), '[]'::jsonb) from jsonb_array_elements(w.role_permissions -> r) x where jsonb_typeof(x) = 'string')
                  when 'object' then (select coalesce(jsonb_agg(k), '[]'::jsonb) from jsonb_object_keys(w.role_permissions -> r) k)
                  when 'string' then jsonb_build_array(w.role_permissions -> r)
                  else '[]'::jsonb end), '{}'::jsonb)
           from unnest(array['co_owner', 'admin', 'member']) r where w.role_permissions ? r)
 where jsonb_typeof(w.role_permissions) <> 'object'
    or w.role_permissions - array['co_owner', 'admin', 'member'] <> '{}'::jsonb
    or jsonb_path_exists(w.role_permissions, 'strict $.* ? (@.type() <> "array")')
    or jsonb_path_exists(w.role_permissions, 'strict $.*[*] ? (@.type() <> "string")', '{}', true);
-- END UPGRADE
select is(pg_temp.read_as(ws), read, 'nobody may do more or less than before: ' || v::text) from old_forms order by n;
select is(array(select role_permissions::text from public.workspaces w join old_forms o on o.ws = w.id order by n),
  array['{"admin": ["viewStock"], "member": ["viewFinances"]}', '{"admin": [], "member": ["viewStock"]}', '{"admin": []}', '{}'], 'and every matrix has its own form');

-- ── who may give which role is answered as before ──
create function pg_temp.gave(p_giver uuid, p_role public.workspace_roles) returns boolean language plpgsql as $$
declare g public.members; p text;
begin
  select * into g from public.members where id = p_giver;
  if not p_role.active or not public.member_has_permission(p_giver, 'manageRoles') then return false; end if;
  if g.is_owner or g.co_owner = 'active' then return true; end if;
  if 'manageRoles' = any(p_role.permissions) then return false; end if;
  foreach p in array p_role.permissions loop
    if not public.member_has_permission(p_giver, p) then return false; end if;
  end loop;
  return true;
end;
$$;
create temp table pairs as select pg_temp.business() as ws;
insert into public.workspace_roles(workspace_id, key, permissions, active)
select ws, k, p, a from pairs, (values ('none', '{}'::text[], true), ('stock', array['viewStock'], true), ('money', array['viewStock','viewFinances'], true),
  ('givers', array['manageRoles'], true), ('aside', array['viewStock'], false)) v(k, p, a);
select is(array(select who || ':' || r.key from pairs, public.workspace_roles r, unnest(array['a1','a2','a3','a4','a5']) who
                 where r.workspace_id = ws and not r.builtin
                   and public.member_may_give_role(pg_temp.member(ws, who), r) is distinct from pg_temp.gave(pg_temp.member(ws, who), r)), '{}'::text[],
  'an invitation hands on the same roles, for every pair of a person and a role');
create temp table given as
  select who, r.key, pg_temp.gave(pg_temp.member(ws, who), r) as before,
         pg_temp.does(who, format('select ''done'' from (select public.assign_workspace_role(%L, %L)) x', pg_temp.member(ws, case who when 'a4' then 'a5' else 'a4' end), r.id)) as now
    from pairs, public.workspace_roles r, unnest(array['a1','a2','a3','a4','a5']) who where r.workspace_id = ws and not r.builtin;
select is(array(select who || ':' || key from given where before is distinct from (now = 'done')), '{}'::text[], 'and so does a person, for every pair');
select is(array(select key || ' ' || now from given where who = 'a3' and now <> 'done' order by key collate "C"),
  array['aside refused DK409 that role was put aside', 'board refused DKN01 only an owner gives a role that manages roles',
        'givers refused DKN01 only an owner gives a role that manages roles', 'money refused DKN01 a role is given only by someone who holds what it gives',
        'personal_data_admin refused DKN01 a role is given only by someone who holds what it gives',
        'readers refused DKN01 a role is given only by someone who holds what it gives'], 'in the same words');

-- ── what the page asks, and what nobody calls ──
create temp table page as select pg_temp.business() as ws;
select is(pg_temp.does('a3', format('select public.role_rights_i_may_give(%L)', ws)), '{exportData,manageConfiguration,manageMembers,viewStock}', 'who manages the roles gives what they hold') from page;
select is(cardinality(pg_temp.does('a1', format('select public.role_rights_i_may_give(%L)', ws))::text[]), cardinality(public.role_permission_catalog()), 'the owner everything') from page;
select is(pg_temp.does('a4', format('select public.role_rights_i_may_give(%L)', ws)), '{}', 'who does not manage the roles nothing') from page;
select matches(pg_temp.does('a1', format('update public.workspaces set role_permissions = ''{}'' where id = %L returning ''done''', ws)), '^refused DKN01',
  'nobody writes the rights into the table by hand') from page;
select is(array(select f || ' ' || r from unnest(array['rights_not_handed_on(uuid,text[])', 'require_rights_handed_on(uuid,text[],boolean)', 'role_rights_in(jsonb,text)',
    'base_role_change(uuid,uuid,text,text[],text,boolean)', 'own_role_change(uuid,uuid,text,text[],jsonb,integer,boolean,boolean)',
    'role_matrix_import(uuid,jsonb)', 'role_rights_decided(public.events)']) f, unnest(array['anon', 'authenticated']) r
   where has_function_privilege(r, 'public.' || f, 'execute')), '{}'::text[], 'what stands behind is for functions of the server only');

select * from finish();
rollback;
