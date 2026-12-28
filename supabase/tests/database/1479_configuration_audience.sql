-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A configuration shared with a linked business or with the houses of an organisation is read while the link or the
-- house stands, and by who configures there. A business is told which configuration it used has a newer version, and the
-- preview of that version says what this business changed since.
begin;
select plan(56);

create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('00000000-0000-4000-8000-00014780' || lpad(n::text, 4, '0'))::uuid $$;
create function pg_temp.act_as(p_who int) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(p_who), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
end $f$;
-- what person [p_who] gets when asking for configuration [p_tpl]
create function pg_temp.reads(p_who int, p_tpl int default 501) returns boolean language plpgsql as $f$
declare v boolean;
begin
  perform pg_temp.act_as(p_who);
  select public.workspace_template_readable(pg_temp.u(p_tpl)) and exists (select 1 from public.workspace_templates where id = pg_temp.u(p_tpl)) into v;
  reset role;
  return v;
end $f$;
-- the answer of [p_sql] to person [p_who], or the code of the refusal
create function pg_temp.says(p_who int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform pg_temp.act_as(p_who);
  begin execute p_sql into v; exception when others then v := sqlstate || coalesce(' ' || nullif(sqlerrm, ''), ''); end;
  reset role;
  return v;
end $f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'audience-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 12) n;
-- 1 shares; 2 customer; 3 supplier's customer (the other direction); 4 waits; 5 no link; 6 house; 7 copy only
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags)
select pg_temp.u(100 + n), (array['Sharing', 'Customer', 'Buyer', 'Waiting', 'Stranger', 'House', 'Copied'])[n], 'FR', 'EUR', 'Europe/Paris', pg_temp.u(n), 'prod',
       '{"workspaceLibrary": true, "sessions": true}' from generate_series(1, 7) n;
-- the buyer offers no classes, so it takes no rooms for them
update public.workspaces set feature_flags = '{"workspaceLibrary": true, "sessions": false}' where id = pg_temp.u(103);
-- a test copy of the sharing business, which is paired with it below, once its customers are in
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, pair_id, feature_flags)
values (pg_temp.u(108), 'Sharing test', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'dev', pg_temp.u(900), '{"workspaceLibrary": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
select pg_temp.u(200 + n), pg_temp.u(100 + n), pg_temp.u(n), true, true, 'active' from generate_series(1, 7) n
union all select pg_temp.u(208), pg_temp.u(108), pg_temp.u(1), true, true, 'active'
union all select pg_temp.u(211), pg_temp.u(102), pg_temp.u(8), false, false, 'active'
union all select pg_temp.u(212), pg_temp.u(102), pg_temp.u(9), true, true, 'paused'
-- the customer, the waiting business and the copied one as customers in the sharing business and in its copy
union all select pg_temp.u(221), pg_temp.u(101), pg_temp.u(10), false, false, 'active'
union all select pg_temp.u(222), pg_temp.u(101), pg_temp.u(11), false, false, 'active'
union all select pg_temp.u(223), pg_temp.u(108), pg_temp.u(12), false, false, 'active';
update public.workspaces set pair_id = pg_temp.u(900) where id = pg_temp.u(101);
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(301), pg_temp.u(103), '1', 'Sharing');
insert into public.billing_party_links (id, workspace_id, member_id, target_workspace_id, state, request_id, decided_at) values
  (pg_temp.u(401), pg_temp.u(101), pg_temp.u(221), pg_temp.u(102), 'confirmed', gen_random_uuid(), now()),
  (pg_temp.u(402), pg_temp.u(101), pg_temp.u(222), pg_temp.u(104), 'requested', gen_random_uuid(), null),
  (pg_temp.u(403), pg_temp.u(108), pg_temp.u(223), pg_temp.u(107), 'confirmed', gen_random_uuid(), now());
insert into public.party_links (id, workspace_id, subject_kind, supplier_id, target_workspace_id, state, request_id, decided_at) values
  (pg_temp.u(404), pg_temp.u(103), 'supplier', pg_temp.u(301), pg_temp.u(101), 'confirmed', gen_random_uuid(), now());
insert into public.organisations (id, name, head_workspace_id) values (pg_temp.u(601), 'Two houses', pg_temp.u(101));
update public.workspaces set organisation_id = pg_temp.u(601) where id in (pg_temp.u(101), pg_temp.u(106), pg_temp.u(108));

create function pg_temp.room(p_n int, p_name text, p_seats int) returns jsonb language sql as $$
  select jsonb_build_object('row_key', 'r' || lpad(p_n::text, 32, '0'), 'name', p_name, 'capacity', p_seats) $$;
create function pg_temp.rooms(variadic p jsonb[]) returns jsonb language sql as $$
  select jsonb_build_object('workspace', '{}'::jsonb, 'tables', jsonb_build_object('session_rooms', to_jsonb(p))) $$;
insert into public.workspace_templates (id, key, name, visibility, owner_workspace_id, schema_version, template_version, entities, configuration) values
  (pg_temp.u(501), 'audience_one', 'Rooms', 'shared', pg_temp.u(101), 1, 1, '{class_rooms}',
   pg_temp.rooms(pg_temp.room(1, 'Practice room', 12), pg_temp.room(2, 'Quiet room', 4), pg_temp.room(3, 'Garden room', 8))),
  (pg_temp.u(502), 'audience_copy', 'From the copy', 'shared', pg_temp.u(108), 1, 1, '{class_rooms}', pg_temp.rooms(pg_temp.room(4, 'Copy room', 4)));

-- ── a linked business reads it, after the link ends it does not ──
select ok(not pg_temp.reads(2), 'before it is shared the linked business does not read it');
select matches(pg_temp.says(1, format('select public.grant_workspace_template_business(%L, %L)', pg_temp.u(501), pg_temp.u(102))), '^[0-9a-f-]{36}$', 'the owner shares it with a linked business');
select ok(pg_temp.reads(2), 'a linked business reads it');
select ok(not pg_temp.reads(8), 'a member there without the right does not');
select ok(not pg_temp.reads(9), 'a paused owner there does not');
select ok(not pg_temp.reads(5), 'a stranger does not');
select is(pg_temp.says(5, format('select public.preview_workspace_template(%L, %L, null)', pg_temp.u(105), pg_temp.u(501))),
  pg_temp.says(5, format('select public.preview_workspace_template(%L, %L, null)', pg_temp.u(105), pg_temp.u(999))),
  'and is told the same as for a configuration that does not exist');
update public.workspace_templates set visibility = 'private' where id = pg_temp.u(501);
select ok(not pg_temp.reads(2), 'taken back to private, nobody reads it through a link');
update public.workspace_templates set visibility = 'shared' where id = pg_temp.u(501);
-- what is applied before the link ends stays
select alike(pg_temp.says(2, format('select public.apply_workspace_template(%L::uuid, %L::uuid, null)', pg_temp.u(102), pg_temp.u(501))), '%applied_entities%', 'the linked business applies it');
update public.billing_party_links set state = 'revoked', revoked_at = now() where id = pg_temp.u(401);
select ok(not pg_temp.reads(2), 'after the link ends it does not read it');
select is((select count(*)::int from public.session_rooms where workspace_id = pg_temp.u(102)), 3, 'what it applied stays');
select is(pg_temp.says(1, format($q$select string_agg(g->>'name' || ' ' || (g->>'holds'), ', ') from jsonb_array_elements(public.workspace_template_audiences_v1(%L)->'given') g$q$, pg_temp.u(501))),
  'Customer false', 'and the owner sees that it holds no more');
update public.billing_party_links set state = 'confirmed', revoked_at = null where id = pg_temp.u(401);

-- ── the other direction, a link that waits, a copy ──
select matches(pg_temp.says(1, format('select public.grant_workspace_template_business(%L, %L)', pg_temp.u(501), pg_temp.u(103))), '^[0-9a-f-]{36}$', 'a business that buys here is linked too');
select ok(pg_temp.reads(3), 'and reads it');
select is(pg_temp.says(1, format('select public.grant_workspace_template_business(%L, %L)', pg_temp.u(501), pg_temp.u(104))), 'DKN02 unknown business', 'a link that waits shares nothing');
select is(pg_temp.says(1, format('select public.grant_workspace_template_business(%L, %L)', pg_temp.u(501), pg_temp.u(999))), 'DKN02 unknown business', 'a business that does not exist gets the same answer');
select is(pg_temp.says(1, format('select public.grant_workspace_template_business(%L, %L)', pg_temp.u(501), pg_temp.u(107))), 'DKN02 unknown business', 'a link of the test copy shares nothing');
select matches(pg_temp.says(1, format('select public.grant_workspace_template_business(%L, %L)', pg_temp.u(502), pg_temp.u(102))), '^[0-9a-f-]{36}$', 'a configuration of the test copy goes by the links of the real business');
select ok(pg_temp.reads(2, 502), 'and is read by them');
insert into public.workspace_template_audiences (template_id, target_workspace_id) values (pg_temp.u(501), pg_temp.u(104));
select ok(not pg_temp.reads(4), 'a row without a confirmed link opens nothing');
delete from public.workspace_template_audiences where target_workspace_id = pg_temp.u(104);

-- ── the organisation ──
select ok(not pg_temp.reads(6), 'a house does not read it before');
select is(pg_temp.says(1, format($q$select public.workspace_template_audiences_v1(%L)->'organisation'->>'name'$q$, pg_temp.u(501))), 'Two houses', 'the organisation can be chosen');
select matches(pg_temp.says(1, format('select public.grant_workspace_template_organisation(%L, %L)', pg_temp.u(501), pg_temp.u(601))), '^[0-9a-f-]{36}$', 'it is shared with all houses');
select ok(pg_temp.reads(6), 'a house of the organisation reads it');
update public.workspaces set organisation_id = null where id = pg_temp.u(106);
select ok(not pg_temp.reads(6), 'a house that left does not');
update public.workspaces set organisation_id = pg_temp.u(601) where id = pg_temp.u(106);
update public.workspaces set organisation_id = null where id in (pg_temp.u(101), pg_temp.u(108));
select ok(not pg_temp.reads(6), 'nor does a house once the sharing business has left');
select is(pg_temp.says(1, format('select public.grant_workspace_template_organisation(%L, %L)', pg_temp.u(501), pg_temp.u(601))), 'DKN02 unknown organisation', 'an organisation it is not in cannot be chosen');
update public.workspaces set organisation_id = pg_temp.u(601) where id in (pg_temp.u(101), pg_temp.u(108));

-- ── the owner's list, withdrawal, and who may ask ──
select is(pg_temp.says(1, format($q$select string_agg((g->>'kind') || ' ' || (g->>'name') || ' ' || (g->>'holds'), ', ') from jsonb_array_elements(public.workspace_template_audiences_v1(%L)->'given') g$q$, pg_temp.u(501))),
  'organisation Two houses true, business Buyer true, business Customer true', 'the owner sees whom it is shared with');
select is(pg_temp.says(1, format($q$select public.workspace_template_audiences_v1(%L)->>'businesses'$q$, pg_temp.u(501))), '[]', 'and nobody is left to choose');
select is(pg_temp.says(1, format($q$select b->>'name' from jsonb_array_elements(public.workspace_template_audiences_v1(%L)->'businesses') b$q$, pg_temp.u(502))), 'Buyer', 'for the other one a linked business is left');
select is(left(pg_temp.says(2, format('select public.workspace_template_audiences_v1(%L)', pg_temp.u(501))), 5), 'DKN01', 'a business it is shared with does not see who else has it');
select is(left(pg_temp.says(2, format('select public.grant_workspace_template_business(%L, %L)', pg_temp.u(501), pg_temp.u(103))), 5), 'DKN01', 'nor does it share it on');
select is(left(pg_temp.says(6, format('select public.grant_workspace_template_organisation(%L, %L)', pg_temp.u(501), pg_temp.u(601))), 5), 'DKN01', 'nor does a house');
select is(left(pg_temp.says(2, format('select public.revoke_workspace_template_audience(%L, (select null::uuid))', pg_temp.u(501))), 5), 'DKN01', 'nor does it withdraw it');
select is(left(pg_temp.says(1, 'select count(*) from public.workspace_template_audiences'), 5), '42501', 'nobody reads the table itself');
select is(left(pg_temp.says(1, format('select public.holds_template_audience(%L)', pg_temp.u(501))), 5), '42501', 'nor asks the predicate behind it');
update public.workspaces set feature_flags = '{"workspaceLibrary": false}' where id = pg_temp.u(101);
select is(left(pg_temp.says(1, format('select public.grant_workspace_template_business(%L, %L)', pg_temp.u(501), pg_temp.u(102))), 5), 'DKG01', 'with the library off a business is not added');
select is(left(pg_temp.says(1, format('select public.grant_workspace_template_organisation(%L, %L)', pg_temp.u(501), pg_temp.u(601))), 5), 'DKG01', 'nor the organisation');
do $$ declare v uuid; begin
  select id into v from public.workspace_template_audiences where template_id = pg_temp.u(501) and target_workspace_id = pg_temp.u(103);
  perform pg_temp.act_as(1);
  perform public.revoke_workspace_template_audience(pg_temp.u(501), v);
  reset role;
end $$;
select ok(not pg_temp.reads(3), 'withdrawn, also with the library off, it is read no more');
select ok(pg_temp.reads(2), 'the others keep it');
update public.workspaces set feature_flags = '{"workspaceLibrary": true}' where id = pg_temp.u(101);

-- ── a newer version is there ──
create function pg_temp.newer(p_who int, p_ws int) returns text language sql as $$
  select pg_temp.says(p_who, format($q$select coalesce(string_agg((e->>'name') || ' ' || (e->>'used_version') || '>' || (e->>'version'), ', '), 'none') from jsonb_array_elements(public.newer_workspace_templates_v1(%L)) e$q$, pg_temp.u(p_ws))) $$;
select is(pg_temp.newer(2, 102), 'none', 'the version used is the present one: nothing is said');
-- renamed here, and one room deleted here
update public.session_rooms set name = 'Blue room' where workspace_id = pg_temp.u(102) and name = 'Practice room';
delete from public.session_rooms where workspace_id = pg_temp.u(102) and name = 'Garden room';
update public.workspace_template_applications set applied_at = now() - interval '2 days' where workspace_id = pg_temp.u(102);
-- the configuration renames the same room, gives the quiet one more places, and has one more
update public.workspace_templates set template_version = 2, words = '{"Rooms": {"fr": "Salles"}}', configuration = pg_temp.rooms(pg_temp.room(1, 'Movement room', 12),
  pg_temp.room(2, 'Quiet room', 6), pg_temp.room(3, 'Garden room', 8), pg_temp.room(5, 'New room', 3)) where id = pg_temp.u(501);
select is(pg_temp.newer(2, 102), 'Salles 1>2', 'the business is told the version it uses and the one there now, in its language');
select is(left(pg_temp.newer(8, 102), 5), 'DKN01', 'a member who does not configure is refused');
select is(left(pg_temp.newer(5, 102), 5), 'DKN01', 'and so is a stranger');
select is(pg_temp.newer(5, 105), 'none', 'a business that used nothing gets an empty answer');
update public.billing_party_links set state = 'revoked', revoked_at = now() where id = pg_temp.u(401);
select is(pg_temp.newer(2, 102), 'none', 'a configuration it may no longer read is left out');
update public.billing_party_links set state = 'confirmed', revoked_at = null where id = pg_temp.u(401);

-- ── the preview of the newer version ──
create function pg_temp.shown(p_tpl int) returns text language sql as $$
  select pg_temp.says(2, format($q$select coalesce(string_agg((i->>'op') || ' ' || (i->>'key') || case when i->>'customized' = 'true' then ' changed here' else '' end, ', ' order by i->>'key' collate "C"), 'nothing')
    from jsonb_array_elements(public.preview_workspace_template(%L, %L, null)->'groups') g, jsonb_array_elements(g->'items') i$q$, pg_temp.u(102), pg_temp.u(p_tpl))) $$;
create function pg_temp.rooms_here() returns text language sql as $$
  select string_agg(name || ' ' || capacity, ', ' order by name collate "C") from public.session_rooms where workspace_id = pg_temp.u(102) $$;
select is(pg_temp.shown(501), 'add Garden room changed here, change Movement room changed here, add New room, change Quiet room',
  'the renamed room is one conflict, the deleted one would come again, and what only the configuration changed is no change of here');
select is(pg_temp.says(2, format($q$select g->>'customized' from jsonb_array_elements(public.preview_workspace_template(%L, %L, null)->'groups') g where jsonb_array_length(g->'items') > 0$q$, pg_temp.u(102), pg_temp.u(501))),
  'true', 'so its group is marked as changed here');
select is(pg_temp.rooms_here(), 'Blue room 12, Quiet room 4', 'looking changes nothing, and nothing is there twice');
do $$ begin perform pg_temp.says(2, format('select public.apply_workspace_template(%L::uuid, %L::uuid, null)', pg_temp.u(102), pg_temp.u(501))); end $$;
select is(pg_temp.rooms_here(), 'Blue room 12, Garden room 8, New room 3, Quiet room 6', 'taken in all the same, the room keeps the name it has here');
do $$ begin perform pg_temp.says(2, format('select public.apply_workspace_template(%L::uuid, %L::uuid, null)', pg_temp.u(102), pg_temp.u(501))); end $$;
select is(pg_temp.rooms_here(), 'Blue room 12, Garden room 8, New room 3, Quiet room 6', 'a second time changes nothing');
select is(pg_temp.newer(2, 102), 'none', 'and nothing newer is announced any more');

-- what never came in is no change of the business
insert into public.workspace_template_audiences (template_id, target_workspace_id) values (pg_temp.u(501), pg_temp.u(103));
do $$ begin perform pg_temp.says(3, format('select public.apply_workspace_template(%L::uuid, %L::uuid, null)', pg_temp.u(103), pg_temp.u(501))); end $$;
select is(pg_temp.says(3, format($q$select (i->>'op') || coalesce(i->>'customized', ' not changed here') from jsonb_array_elements(public.preview_workspace_template(%L, %L, null)->'groups') g, jsonb_array_elements(g->'items') i where i->>'key' = 'Quiet room'$q$, pg_temp.u(103), pg_temp.u(501))),
  'add not changed here', 'rooms this business could not take are not called changed here');

-- ── a floor plan knows its places by name: the position says which one was renamed on both sides ──
create function pg_temp.plan(p_first text, p_more jsonb default '[]') returns jsonb language sql as $$
  select jsonb_build_array(jsonb_build_object('name', 'Ground', 'offices', jsonb_build_array(jsonb_build_object('name', p_first, 'x', 10, 'y', 10, 'w', 200, 'h', 200,
    'desks', jsonb_build_array(jsonb_build_object('name', 'T1', 'x', 20, 'y', 20, 'w', 80, 'h', 60, 'seats', jsonb_build_array(jsonb_build_object('name', 'S1', 'x', 0, 'y', 0))))))
    || p_more)) $$;
insert into public.workspace_templates (id, key, name, visibility, owner_workspace_id, schema_version, template_version, entities, floor_plan)
values (pg_temp.u(503), 'audience_plan', 'Plan', 'public', pg_temp.u(101), 1, 1, '{floor_plan}', pg_temp.plan('Studio'));
select alike(pg_temp.says(2, format('select public.apply_workspace_template(%L::uuid, %L::uuid, null)', pg_temp.u(102), pg_temp.u(503))), '%applied_entities%', 'the plan is applied');
update public.workspace_template_applications set applied_at = now() - interval '2 days' where template_id = pg_temp.u(503);
update public.offices o set name = 'Atelier' from public.levels l where l.id = o.level_id and l.workspace_id = pg_temp.u(102) and o.name = 'Studio';
select is(pg_temp.shown(503), 'add D:Ground/Studio/T1 changed here, add O:Ground/Studio changed here, add S:Ground/Studio/T1/S1 changed here', 'a room renamed here would come again: it says so');
update public.workspace_templates set template_version = 2, floor_plan = pg_temp.plan('Hall', '[{"name": "Annex", "x": 400, "y": 10, "w": 100, "h": 100, "desks": []}]') where id = pg_temp.u(503);
select is(pg_temp.shown(503), 'add D:Ground/Hall/T1 changed here, add O:Ground/Annex, add O:Ground/Hall changed here, add S:Ground/Hall/T1/S1 changed here',
  'renamed there too it is still the room of here; a new room beside it is new');

select * from finish();
rollback;
