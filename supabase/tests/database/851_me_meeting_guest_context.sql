-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5223: two people to invite who bear the same name are two rows, each with the businesses the organiser shares with
-- them; one person shared through two businesses is one row naming both; a business the organiser is not in is never
-- named. Rolled back.
begin;
select plan(5);

create or replace function pg_temp.seed() returns void language plpgsql as $seed$
declare
  u_o uuid := '00000000-0000-4000-8000-0000052230a1';
  u_n1 uuid := '00000000-0000-4000-8000-0000052230a2';
  u_n2 uuid := '00000000-0000-4000-8000-0000052230a3';
  ws_1 uuid; ws_2 uuid; ws_3 uuid;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
         'namesake-' || u || '@deskilo.test', '', now(), now(), now()
    from unnest(array[u_o, u_n1, u_n2]) u;
  update public.profiles set first_name = 'Olga', last_name = 'Organiser' where id = u_o;
  update public.profiles set first_name = 'Avery', last_name = 'Cedar' where id in (u_n1, u_n2);
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by)
  values ('Atelier Nord', 'FR', 'EUR', 'Europe/Paris', u_o) returning id into ws_1;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by)
  values ('Atelier Sud', 'FR', 'EUR', 'Europe/Paris', u_o) returning id into ws_2;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by)
  values ('Private Club', 'FR', 'EUR', 'Europe/Paris', u_n2) returning id into ws_3;
  -- N1 shares both ateliers with O; N2 shares only Sud, and is also in a club O is not in
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (ws_1, u_o, true, true, 'active', '2026-01-01'), (ws_2, u_o, true, true, 'active', '2026-01-01'),
         (ws_1, u_n1, false, false, 'active', '2026-01-01'), (ws_2, u_n1, false, false, 'active', '2026-01-01'),
         (ws_2, u_n2, false, false, 'active', '2026-01-01'), (ws_3, u_n2, true, true, 'active', '2026-01-01');
end;
$seed$;
select pg_temp.seed();

select set_config('request.jwt.claims',
  jsonb_build_object('sub', '00000000-0000-4000-8000-0000052230a1', 'role', 'authenticated')::text, true);
set local role authenticated;

create temp table found as select p from jsonb_array_elements(public.me_meeting_invitable_v1('Avery')) p;

select is((select count(*)::int from found), 2, 'two namesakes are two people');
select is((select count(distinct p ->> 'id')::int from found), 2, 'each by their own account');
select is((select p -> 'spaces' from found where p ->> 'id' = '00000000-0000-4000-8000-0000052230a2'),
          '["Atelier Nord", "Atelier Sud"]'::jsonb, 'one person shared through two businesses: one row naming both');
select is((select p -> 'spaces' from found where p ->> 'id' = '00000000-0000-4000-8000-0000052230a3'),
          '["Atelier Sud"]'::jsonb, 'the other names only what the organiser shares with them');
select ok(not exists (select 1 from found where (p -> 'spaces') ? 'Private Club'),
          'a business the organiser is not in is never named');

select * from finish();
rollback;
