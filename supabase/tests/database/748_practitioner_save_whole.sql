-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4798 (1148): a practitioner is saved whole in one call. Its services and its week and exceptions are replaced as the
-- sheet holds them; a refusal halfway (an hour that ends before it starts, a service of another business) keeps
-- everything it had; a member without manageServices is refused through the call exactly as through the tables; a
-- practitioner of another business is refused; nobody signed out may call it. Rolled back.
begin;
select plan(13);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004798' || lpad(n::text, 4, '0'))::uuid;
$$;
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select pg_temp.u(n),'00000000-0000-0000-0000-000000000000','authenticated','authenticated',
       'practitioner4798-'||n||'@example.test','',now(),now(),now() from generate_series(1, 2) n;
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,feature_flags) values
 (pg_temp.u(101),'Studio','FR','EUR','Europe/Paris',pg_temp.u(1),'{"services":true,"sessions":true}'),
 (pg_temp.u(102),'Other studio','FR','EUR','Europe/Paris',pg_temp.u(1),'{"services":true,"sessions":true}');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 (pg_temp.u(201),pg_temp.u(101),pg_temp.u(1),true,true,'active'),
 (pg_temp.u(202),pg_temp.u(101),pg_temp.u(2),false,false,'active'),
 (pg_temp.u(203),pg_temp.u(102),pg_temp.u(1),true,true,'active');
insert into public.services(id,workspace_id,name,price_cents,duration_minutes,offered_as,usual_capacity,delivery) values
 (pg_temp.u(401),pg_temp.u(101),'Yoga',1500,60,'class',12,'on_site'),
 (pg_temp.u(402),pg_temp.u(101),'Pilates',1500,60,'class',10,'on_site'),
 (pg_temp.u(403),pg_temp.u(102),'Elsewhere',1500,60,'class',10,'on_site');

create function pg_temp.kept(p_id uuid) returns text language sql as $$
  select (select count(*) from public.session_practitioner_services where practitioner_id = p_id)::text || ' services, '
      || (select count(*) from public.session_practitioner_hours where practitioner_id = p_id and weekday is not null)::text
      || ' weekly, '
      || (select count(*) from public.session_practitioner_hours where practitioner_id = p_id and on_date is not null)::text
      || ' exceptions'
$$;
create function pg_temp.save(p_id uuid, p_services uuid[], p_hours jsonb) returns uuid language sql as $$
  select public.session_practitioner_save_v1(pg_temp.u(101), p_id, ' Inès ', 'Yoga teacher', p_services, p_hours)
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create temp table saved(id uuid);
grant all on saved to authenticated;

-- ── the owner saves a practitioner whole ──
set local role authenticated;
select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
insert into saved select pg_temp.save(null, array[pg_temp.u(401), pg_temp.u(402)],
  '[{"weekday":2,"starts":"09:00","ends":"13:00"},{"weekday":4,"starts":"14:00","ends":"18:00"},
    {"on_date":"2026-12-24","starts":"09:00","ends":"12:00","available":false}]');
reset role;
select is(pg_temp.kept((select id from saved)), '2 services, 2 weekly, 1 exceptions', 'a new practitioner is saved whole');
select is((select display_name from public.session_practitioners where id = (select id from saved)), 'Inès',
          'its name is kept trimmed');

set local role authenticated;
select pg_temp.save((select id from saved), array[pg_temp.u(402)], '[{"weekday":3,"starts":"10:00","ends":"12:00"}]');
reset role;
select is(pg_temp.kept((select id from saved)), '1 services, 1 weekly, 0 exceptions',
          'a second save replaces the services and the week as the sheet holds them');

-- ── a refusal halfway keeps everything ──
set local role authenticated;
select throws_ok(
  format($q$select pg_temp.save(%L, array[%L::uuid], '[{"weekday":1,"starts":"09:00","ends":"10:00"},
           {"weekday":2,"starts":"12:00","ends":"11:00"}]')$q$, (select id from saved), pg_temp.u(401)),
  '23514', null, 'an hour that ends before it starts refuses the whole save');
reset role;
select is(pg_temp.kept((select id from saved)), '1 services, 1 weekly, 0 exceptions',
          'nothing of that save is kept: the services and the week are as before');
set local role authenticated;
select throws_ok(
  format($q$select pg_temp.save(%L, array[%L::uuid], '[]')$q$, (select id from saved), pg_temp.u(403)),
  null, null, 'a service of another business refuses the whole save');
reset role;
select is(pg_temp.kept((select id from saved)), '1 services, 1 weekly, 0 exceptions',
          'and the hours were not deleted on the way');

-- ── a member without manageServices: refused through the call as through the tables ──
set local role authenticated;
select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(2), 'role', 'authenticated')::text, true);
select throws_ok(
  format($q$select pg_temp.save(%L, null, '[]')$q$, (select id from saved)),
  'DKN01', null, 'through the call: a member who does not manage the services is refused');
select throws_ok(
  format($q$insert into public.session_practitioner_hours(workspace_id,practitioner_id,weekday,starts,ends)
           values (%L,%L,1,'09:00','10:00')$q$, pg_temp.u(101), (select id from saved)),
  '42501', null, 'through the table: the same member writes no hour');
select lives_ok(
  format($q$delete from public.session_practitioner_hours where practitioner_id = %L$q$, (select id from saved)),
  'through the table: a delete the guard hides takes nothing');
reset role;
select is(pg_temp.kept((select id from saved)), '1 services, 1 weekly, 0 exceptions',
          'the practitioner keeps everything after both attempts');

-- ── another business's practitioner; nobody signed out ──
set local role authenticated;
select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
select throws_ok(
  format($q$select public.session_practitioner_save_v1(%L, %L, 'X', '', null, '[]')$q$, pg_temp.u(102), (select id from saved)),
  'DKO01', null, 'a practitioner of another business is not saved through this one');
reset role;
select ok(not has_function_privilege('anon', 'public.session_practitioner_save_v1(uuid,uuid,text,text,uuid[],jsonb,int,jsonb,int)', 'execute'),
          'nobody signed out may call it');

select * from finish();
rollback;
