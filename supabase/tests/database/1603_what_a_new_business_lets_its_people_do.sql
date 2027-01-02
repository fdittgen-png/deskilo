-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What the administrators of a new business may do from its first day, and that a business that exists keeps what it has. Rolled back.
begin;
select plan(8);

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
select * from finish();
rollback;
