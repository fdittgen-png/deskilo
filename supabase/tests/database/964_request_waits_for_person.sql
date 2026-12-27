-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A request about a person with an account waits for that person, also while they are paused or wait to be let in (who left is
-- not waited for: 1447_membership_end_once.sql): the
-- owner who asked does not decide it alone, reads for whom it waits, and can take it back. A person without an account
-- cannot answer, so the owner alone decides.
begin;
select plan(43);

insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select ('00000000-0000-4000-8000-0000543964'||suffix)::uuid,'00000000-0000-0000-0000-000000000000',
 'authenticated','authenticated',suffix||'@waits-for-person.test','',now(),now(),now()
  from unnest(array['a1','a2','a4','a5']) suffix;
update public.profiles p set display_name = n.name
  from (values ('a1', 'Olga'), ('a2', 'Marc'), ('a4', 'Ben'), ('a5', 'Eva')) n(suffix, name)
 where p.id = ('00000000-0000-4000-8000-0000543964'||n.suffix)::uuid;
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,role_permissions,feature_flags) values
 ('00000000-0000-4000-8000-0000543964b1','One owner','FR','EUR','Europe/Paris','00000000-0000-4000-8000-0000543964a1','prod','{}',
  '{"moneyTab":true,"services":true,"invoicing":true}');
delete from public.validation_policies where workspace_id = '00000000-0000-4000-8000-0000543964b1';
-- Olga owns the business; Ben is paused and Eva waits to be let in, both with an account; Dora has none. Marc comes later.
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status,managed_name) values
 ('00000000-0000-4000-8000-0000543964c1','00000000-0000-4000-8000-0000543964b1','00000000-0000-4000-8000-0000543964a1',true,true,'active',''),
 ('00000000-0000-4000-8000-0000543964c2','00000000-0000-4000-8000-0000543964b1','00000000-0000-4000-8000-0000543964a2',false,true,'paused',''),
 ('00000000-0000-4000-8000-0000543964c4','00000000-0000-4000-8000-0000543964b1','00000000-0000-4000-8000-0000543964a4',false,false,'paused',''),
 ('00000000-0000-4000-8000-0000543964c5','00000000-0000-4000-8000-0000543964b1','00000000-0000-4000-8000-0000543964a5',false,false,'pending',''),
 ('00000000-0000-4000-8000-0000543964c6','00000000-0000-4000-8000-0000543964b1',null,false,false,'active','Dora');
insert into public.levels(id,workspace_id,name) values
 ('00000000-0000-4000-8000-0000543964d1','00000000-0000-4000-8000-0000543964b1','L');
insert into public.offices(id,workspace_id,level_id,name,x,y,w,h) values
 ('00000000-0000-4000-8000-0000543964d2','00000000-0000-4000-8000-0000543964b1','00000000-0000-4000-8000-0000543964d1','O',0,0,10,10);
insert into public.desks(id,workspace_id,office_id,x,y,w,h) values
 ('00000000-0000-4000-8000-0000543964d3','00000000-0000-4000-8000-0000543964b1','00000000-0000-4000-8000-0000543964d2',1,1,4,2);
insert into public.seats(id,workspace_id,desk_id,x,y) values
 ('00000000-0000-4000-8000-0000543964d4','00000000-0000-4000-8000-0000543964b1','00000000-0000-4000-8000-0000543964d3',1,1);

create function pg_temp.u(p text) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-0000543964' || p)::uuid;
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
-- 'done', or the refusal as its code and the reason or status of its detail
create function pg_temp.does(p_user text, p_sql text, p_delegated boolean default false) returns text language plpgsql as $$
declare v_detail text;
begin
  perform pg_temp.as_user(p_user, p_sql, p_delegated);
  return 'done';
exception when others then
  get stacked diagnostics v_detail = pg_exception_detail;
  reset role;
  return trim(concat_ws(' ', sqlstate, case when v_detail like '{%'
    then coalesce(v_detail::jsonb ->> 'reason', v_detail::jsonb ->> 'status') end));
end;
$$;
create function pg_temp.answer(p_event text, p_accept boolean default true) returns text language sql as $$
  select format('select to_jsonb(true) from (select public.respond_to_event(%L, %L)) x', p_event, p_accept);
$$;
create function pg_temp.withdraw(p_event text, p_request uuid default gen_random_uuid(), p_ws text default 'b1') returns text language sql as $$
  select format('select public.withdraw_event_v1(%L, %L, %L)', pg_temp.u(p_ws), p_request, p_event);
$$;
-- the waiting request of the kind [p_type] the owner made about [p_subject]; the same one when asked again
create function pg_temp.ask(p_type text, p_subject text) returns text language plpgsql as $$
declare v_id uuid;
begin
  select id into v_id from public.events
   where workspace_id = pg_temp.u('b1') and type = p_type and subject_member_id = pg_temp.u(p_subject) and status = 'pending';
  if v_id is null then
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (pg_temp.u('b1'), p_type, 'submitted', pg_temp.u('c1'), pg_temp.u(p_subject),
            jsonb_build_object('amount_cents', 900, 'name', 'Tea', 'quantity', 1, 'period', '2026-10', 'record_id', gen_random_uuid()), 'pending')
    returning id into v_id;
  end if;
  return v_id::text;
end;
$$;
create function pg_temp.status_of(p_event text) returns text language sql as $$
  select status from public.events where id = p_event::uuid;
$$;
-- what the owner reads of one waiting request
create function pg_temp.waits(p_event text) returns jsonb language sql as $$
  select r - 'event_id' - 'can_withdraw' from jsonb_array_elements(
    pg_temp.as_user('a1', format('select public.decision_waits_v1(%L)', pg_temp.u('b1'))) -> 'requests') r
   where r ->> 'event_id' = p_event;
$$;
create function pg_temp.kinds() returns setof text language sql as $$
  select unnest(array['payment', 'reservation', 'service_charge', 'usage_record_delete']);
$$;

-- ── 1. a person with an account who is not active ───────────────────────
select is(pg_temp.does('a1', pg_temp.answer(pg_temp.ask(k, s))), 'DKN01', format('%s about %s: the owner does not decide it alone', k, s))
  from pg_temp.kinds() k, unnest(array['c4', 'c5']) s;
select is(pg_temp.does('a1', pg_temp.answer(pg_temp.ask(k, 'c4'), false)), 'DKN01', format('%s: nor declines it', k)) from pg_temp.kinds() k;
select is(pg_temp.status_of(pg_temp.ask(k, s)), 'pending', format('%s about %s still waits', k, s))
  from pg_temp.kinds() k, unnest(array['c4', 'c5']) s;
select is(pg_temp.waits(pg_temp.ask(k, n.s)),
  jsonb_build_object('alone', false, 'required', 1, 'able', 1, 'short', false, 'away', true, 'who', jsonb_build_array(n.name), 'more', 0),
  format('%s: the owner reads that it waits for %s, who is not active', k, n.name))
  from pg_temp.kinds() k, (values ('c4', 'Ben'), ('c5', 'Eva')) n(s, name);
select is((select count(*)::int from public.events where workspace_id = pg_temp.u('b1') and type = 'sole_decision'), 0,
  'nothing is recorded as decided alone');

-- ── 2. back, or beside others ───────────────────────────────────────────
update public.members set status = 'active' where id in (pg_temp.u('c2'), pg_temp.u('c4'));
select is(pg_temp.waits(pg_temp.ask('service_charge', 'c4')),
  '{"alone": false, "required": 1, "able": 2, "short": false, "who": ["Ben"], "more": 0}'::jsonb, 'once Ben is back it waits for Ben, as ever');
select is(pg_temp.does('a4', pg_temp.answer(pg_temp.ask('service_charge', 'c4'))), 'done', 'who decides it');
update public.members set status = 'paused' where id = pg_temp.u('c4');
select is(pg_temp.waits(pg_temp.ask('payment', 'c4')) - 'able', '{"alone": false, "required": 1, "short": false, "away": true, "who": ["Ben"], "more": 0}'::jsonb,
  'paused, it waits for Ben, not for the administrator beside the owner');
update public.members set status = 'paused' where id = pg_temp.u('c2');

-- ── 3. the way out ──────────────────────────────────────────────────────
select is(pg_temp.does('a1', pg_temp.withdraw(pg_temp.ask(k, 'c5'))), 'done', format('%s: whoever asked takes it back', k))
  from pg_temp.kinds() k where k <> 'reservation';
select is(pg_temp.does('a1', format('select to_jsonb(true) from (select public.withdraw_payment_declaration(%L)) x', pg_temp.ask('payment', 'c4'))), 'done',
  'a payment also as a declaration');
-- a booking the owner made for Ben, as admin_create_reservation_for leaves it
insert into public.reservations(id,workspace_id,member_id,seat_id,starts_at,ends_at) values
 (pg_temp.u('e1'), pg_temp.u('b1'), pg_temp.u('c4'), pg_temp.u('d4'),
  date_trunc('day', now()) + interval '1 day 9 hours', date_trunc('day', now()) + interval '1 day 13 hours');
update public.events set actor_member_id = pg_temp.u('c1'), status = 'pending' where reservation_id = pg_temp.u('e1') and action = 'created';
select is(pg_temp.does('a1', format('select to_jsonb(true) from (select public.cancel_reservation(%L)) x', pg_temp.u('e1'))), 'done',
  'the booking of a paused person is cancelled by whoever made it');
select is((select status || ' ' || right(payload ->> 'withdrawn_by', 2) from public.events where reservation_id = pg_temp.u('e1') and action = 'created'),
  'withdrawn c1', 'and its request is taken back with it');

-- ── 4. a person without an account ──────────────────────────────────────
select is(pg_temp.does('a1', pg_temp.answer(pg_temp.ask(k, 'c6'))), 'done', format('%s: nobody else can answer for Dora, so the owner decides', k))
  from pg_temp.kinds() k;
select is((select count(*)::int from public.events where workspace_id = pg_temp.u('b1') and type = 'sole_decision'), 4, 'each recorded once');

select * from finish();
rollback;
