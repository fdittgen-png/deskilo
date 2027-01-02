-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What the administrators of a new business may do from its first day, and that a business that exists keeps what it has. Rolled back.
begin;
select plan(15);

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('00000000-0000-4000-8000-000016030001', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'new-business@example.test', '', now(), now(), now());
create temp table made (env text primary key, id uuid);

set local request.jwt.claims = '{"sub": "00000000-0000-4000-8000-000016030001", "role": "authenticated", "aal": "aal2"}';
insert into made select 'asked', public.create_workspace('New business', 'FR', 'EUR', 'Europe/Paris', 'dev', true);
insert into made select 'twin', w.id from public.workspaces w join public.workspaces o on o.pair_id = w.pair_id and o.id <> w.id
 where o.id = (select id from made where env = 'asked');
insert into public.workspaces (name, country_code, currency_code, timezone, created_by)
values ('Business from before', 'FR', 'EUR', 'Europe/Paris', '00000000-0000-4000-8000-000016030001');
insert into made select 'before', id from public.workspaces where name = 'Business from before';

select ok((select bool_and(public.role_holds(m.id, 'admin', p)) from made m, unnest(array['useMessages', 'makeReservations', 'viewCalendar']) p where m.env = 'asked'),
  'the administrators of a new business read its messages, book and open its calendar');
select ok((select bool_and(public.role_holds(m.id, 'admin', p)) from made m, unnest(array['useMessages', 'makeReservations', 'viewCalendar']) p where m.env = 'twin'),
  'so do those of its second space');
select ok((select bool_and(public.role_holds(m.id, 'admin', p)) from made m, unnest(public.role_default_permissions('admin')) p where m.env = 'asked'),
  'they keep every usual right of their role');
select ok(not public.role_holds((select id from made where env = 'asked'), 'admin', 'manageRoles'), 'and get no other right');
select ok(not public.role_holds((select id from made where env = 'asked'), 'member', 'makeReservations'), 'what members may do is the owner''s to say');
select is((select array_agg(k) from public.workspaces w, jsonb_object_keys(w.role_permissions) k where w.id = (select id from made where env = 'asked')),
  array['admin'], 'only the administrators are written down');
select ok(not public.role_holds((select id from made where env = 'before'), 'admin', 'makeReservations'), 'a business that exists keeps the rights it has');
select is(cardinality(public.role_default_permissions('admin')), 21, 'the usual rights of the role stay as they are');

-- a business from a template: ready-made ones name no rights; somebody's own may
insert into public.workspace_templates (id, key, name, visibility, owner_workspace_id, schema_version, template_version, entities, configuration)
select ('00000000-0000-4000-8000-00001603010' || n)::uuid, 'rights_' || n, 'Rights ' || n, 'shared', (select id from made where env = 'asked'), t.schema_version, 1, array['roles'],
       jsonb_build_object('workspace', jsonb_build_object('role_permissions', r)) 
  from (select schema_version from public.workspace_templates where key = 'tiny') t,
       (values (1, '{"member": ["makeReservations"]}'::jsonb), (2, '{"admin": ["manageMembers"]}'::jsonb)) v(n, r);
insert into made select 'from ' || k, public.create_workspace_once(gen_random_uuid(), 'From ' || k, 'FR', 'EUR', 'Europe/Paris', 'dev', false, null,
    (select id from public.workspace_templates where key = k)) from unnest(array['tiny', 'association_fr', 'ready_studio', 'rights_1', 'rights_2']) k;
select is((select string_agg(m.env, ', ' order by m.env) from made m where m.env in ('from tiny', 'from association_fr', 'from ready_studio', 'from rights_1')
             and public.role_holds(m.id, 'admin', 'useMessages') and public.role_holds(m.id, 'admin', 'makeReservations') and public.role_holds(m.id, 'admin', 'viewCalendar')),
  'from association_fr, from ready_studio, from rights_1, from tiny', 'a template without rights for the administrators leaves the three');
select ok(public.role_holds((select id from made where env = 'from rights_1'), 'member', 'makeReservations'), 'and brings the rights it names');
select is((select role_permissions -> 'admin' from public.workspaces where id = (select id from made where env = 'from rights_2')), '["manageMembers"]'::jsonb,
  'a template that names the rights of the administrators keeps its own');

-- who may book: everybody, or whoever holds a role of the business
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values ('00000000-0000-4000-8000-000016030002', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'student@example.test', '', now(), now(), now());
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, subscription_pct, origin)
select '00000000-0000-4000-8000-000016030022', id, '00000000-0000-4000-8000-000016030002', false, false, 'active', 0, 'invited' from made where env = 'asked';
insert into public.workspace_roles (id, workspace_id, key, permissions)
select '00000000-0000-4000-8000-000016030031', id, 'student', array['makeReservations'] from made where env = 'asked';
update public.workspaces set feature_flags = feature_flags || '{"roleManagement": true, "roleAssignment": true, "customRoles": true}' where id = (select id from made where env = 'asked');
select ok(not public.members_may_book((select id from made where env = 'asked')), 'a role nobody holds lets nobody book, and an administrator is not a member who books');
insert into public.workspace_role_members (workspace_id, role_id, member_id)
select id, '00000000-0000-4000-8000-000016030031', '00000000-0000-4000-8000-000016030022' from made where env = 'asked';
select ok(public.members_may_book((select id from made where env = 'asked')), 'a role of the business that somebody holds counts');
update public.members set status = 'paused' where id = '00000000-0000-4000-8000-000016030022';
select ok(not public.members_may_book((select id from made where env = 'asked')), 'but not while the only person who holds it is away');
select ok(public.members_may_book((select id from made where env = 'from rights_1')), 'the role of every member counts as before');
select * from finish();
rollback;
