-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Who confirms a payment somebody else recorded (respond_to_event). A subject with a login gives their own yes; one without
-- a login never can, so the business's validation rule decides alone. Whoever recorded the payment does not confirm it,
-- except the owner under a rule that allows it. A charge for somebody without a login is decided the same way.
-- Rolled back.
begin;
select plan(16);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00536955' || lpad(n::text, 4, '0'))::uuid;
$$;
-- runs p_sql as user n; a refusal reads as ERR and its code
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  execute 'reset role';
  return coalesce(v, 'null');
end $f$;
-- a step of the fixture: refused, it stops the file
create function pg_temp.must(n int, p_sql text) returns text language plpgsql as $f$
declare v text := pg_temp.run_as(n, p_sql);
begin
  if v like 'ERR %' then raise exception 'fixture step refused (%): %', v, p_sql; end if;
  return v;
end $f$;
-- the owner records 40.00 received from member p_member under request p_r; answers the payment
create function pg_temp.recorded(p_member int, p_r int) returns text language sql as $$
  select pg_temp.must(1, format('select public.record_standalone_payment_v1(%L, %L, 4000, ''Deposit'', ''bank_transfer'', null, null, %L)::text',
    pg_temp.u(101), pg_temp.u(p_member), pg_temp.u(p_r)))
$$;
-- user n answers event p_event: ok, or the refusal
create function pg_temp.decide(n int, p_event text, p_accept boolean default true) returns text language sql as $$
  select case when r like 'ERR %' then r else 'ok' end
    from (select pg_temp.run_as(n, format('select public.respond_to_event(%L, %L)::text', p_event, p_accept)) as r) x
$$;
-- where event p_event stands, how many ledger entries it made and what they come to
create function pg_temp.state(p_event text) returns text language sql as $$
  select e.status || '|' || count(l.id) || '|' || coalesce(sum(l.amount_cents), 0)
    from public.events e left join public.ledger_entries l on l.event_id = e.id
   where e.id = p_event::uuid group by e.status
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'paymentsubject' || n || '@example.test', '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, role_permissions)
values (pg_temp.u(101), 'Payment subject', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'prod',
        '{"admin": ["viewFinances", "accessProd"], "member": ["makeReservations", "accessProd"]}'::jsonb);
-- 1 the owner; 2 an admin; 3 a member with a login; 204 a member an admin runs, without one
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(101), null, false, false, 'active', '2026-01-01');
insert into public.services (id, workspace_id, name, price_cents) values (pg_temp.u(401), pg_temp.u(101), 'Coffee', 150);
-- the rule for a payment: one validation by any admin
delete from public.validation_policies where workspace_id = pg_temp.u(101);
insert into public.validation_policies (workspace_id, event_type, required_count, admins_may_validate)
values (pg_temp.u(101), 'payment', 1, true);
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── a subject without a login: the rule decides alone ──
select set_config('ps.a', pg_temp.recorded(204, 501), false);
select is(pg_temp.decide(1, current_setting('ps.a')), 'ERR DKN01', 'who recorded the payment does not confirm it alone');
select is(pg_temp.state(current_setting('ps.a')), 'pending|0|0', 'so it waits, and nothing is booked');
select is(pg_temp.decide(2, current_setting('ps.a')), 'ok', 'a second validator accepts it');
select is(pg_temp.state(current_setting('ps.a')), 'confirmed|1|4000', 'and it is confirmed with one credit');
select set_config('ps.b', pg_temp.recorded(204, 502), false);
select is(pg_temp.decide(2, current_setting('ps.b'), false), 'ok', 'a second validator refuses another');
select is(pg_temp.state(current_setting('ps.b')), 'rejected|0|0', 'and nothing is booked');

-- ── a subject with a login: their own yes is still needed ──
select set_config('ps.c', pg_temp.recorded(203, 503), false);
select is(pg_temp.decide(2, current_setting('ps.c')), 'ok', 'a validator accepts a payment recorded for a member with a login');
select is(pg_temp.state(current_setting('ps.c')), 'pending|0|0', 'it still waits for that member');
select is(pg_temp.decide(3, current_setting('ps.c')), 'ok', 'who accepts it');
select is(pg_temp.state(current_setting('ps.c')), 'confirmed|1|4000', 'and then it is confirmed with one credit');

-- ── a charge to a person without a login: nobody waits for a yes they cannot give ──
select set_config('ps.d', pg_temp.must(1, format('select public.record_service_charge(%L, %L, %L, 1)::text',
  pg_temp.u(101), pg_temp.u(204), pg_temp.u(401))), false);
select is(pg_temp.decide(2, current_setting('ps.d')), 'ok', 'a validator accepts a service charged to the member without a login');
select is(pg_temp.state(current_setting('ps.d')), 'confirmed|1|150', 'and it is booked once');

-- ── the owner whose rule allows it confirms their own entry ──
delete from public.validation_policies where workspace_id = pg_temp.u(101);
insert into public.validation_policies (workspace_id, event_type, required_count, owner_may_self_validate)
values (pg_temp.u(101), 'payment', 1, true);
select set_config('ps.e', pg_temp.recorded(204, 504), false);
select is(pg_temp.decide(1, current_setting('ps.e')), 'ok', 'the owner whose rule allows it confirms the payment they recorded');
select is(pg_temp.state(current_setting('ps.e')), 'confirmed|1|4000', 'with one credit');
select set_config('ps.f', pg_temp.recorded(203, 505), false);
select is(pg_temp.decide(1, current_setting('ps.f')), 'ok', 'they accept one recorded for a member with a login too');
select is(pg_temp.state(current_setting('ps.f')), 'pending|0|0', 'but that one still waits for the member');

select * from finish();
rollback;
