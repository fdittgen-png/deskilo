-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- "Owner may validate their own": with the switch on, the owner decides a request they made about themselves, also while
-- somebody else could. Nothing else moves: not an admin's own request, not a request somebody else made about the owner,
-- not the number of approvals a rule asks for, and not a business that wants them one after another. With the switch off only an owner who is alone decides.
begin;
select plan(16);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
-- Person p_n approves request p_id: its state afterwards, or the code of the refusal.
create or replace function pg_temp.yes(p_n int, p_id int) returns text language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  perform public.respond_to_event(pg_temp.u(p_id), true);
  return (select e.status || coalesce(' ' || (e.payload ->> 'validation_stage'), '') from public.events e where e.id = pg_temp.u(p_id));
exception when others then
  return sqlstate;
end
$f$;
-- Request p_id: person p_actor asks for an expense (or p_type) about person p_subject in business p_ws.
create or replace function pg_temp.ask(p_id int, p_ws int, p_actor int, p_subject int, p_type text default 'expense') returns void language sql as $f$
  insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (pg_temp.u(p_id), pg_temp.u(p_ws), p_type, 'submitted', pg_temp.u(p_ws * 10 + p_actor), pg_temp.u(p_ws * 10 + p_subject),
          '{"amount_cents": 1000, "note": "Paper"}'::jsonb, 'pending')
$f$;
create or replace function pg_temp.rule(p_ws int, p_own boolean, p_count int default 1, p_sequence boolean default false) returns void language sql as $f$
  update public.validation_policies set owner_may_self_validate = p_own, required_count = p_count, sequential = p_sequence
   where workspace_id = pg_temp.u(p_ws)
$f$;

do $seed$
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'own-request-' || n || '@deskilo.test', '', now(), now(), now()
    from unnest(array[1, 2, 3]) n;
  insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags)
  select pg_temp.u(n), 'Own ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'prod', '{"moneyTab": true}'::jsonb from unnest(array[101, 102]) n;
  -- business 101: the owner (1) and two admins (2, 3); business 102: the owner alone
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (pg_temp.u(1011), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
         (pg_temp.u(1012), pg_temp.u(101), pg_temp.u(2), false, true, 'active', '2026-01-01'),
         (pg_temp.u(1013), pg_temp.u(101), pg_temp.u(3), false, true, 'active', '2026-01-01'),
         (pg_temp.u(1021), pg_temp.u(102), pg_temp.u(1), true, true, 'active', '2026-01-01');
  insert into public.validation_policies (workspace_id, event_type, required_count, admins_may_validate, validator_scope)
  select pg_temp.u(n), null, 1, true, 'admins' from unnest(array[101, 102]) n;
end
$seed$;

select pg_temp.rule(101, false), pg_temp.rule(102, false);
select pg_temp.ask(501, 101, 1, 1), pg_temp.ask(502, 102, 1, 1);
select is(pg_temp.yes(1, 501), 'DKN01', 'switch off, somebody else could: the owner''s own request is not theirs to decide');
select is(pg_temp.yes(2, 501), 'confirmed', 'an admin decides it');
select is(pg_temp.yes(1, 502), 'confirmed', 'switch off, nobody else could: the owner decides alone');

select pg_temp.rule(101, true), pg_temp.rule(102, true);
select pg_temp.ask(511, 101, 1, 1), pg_temp.ask(512, 102, 1, 1);
select is(pg_temp.yes(1, 511), 'confirmed', 'switch on, somebody else could: the owner decides');
select is((select count(*) || ' ' || sum(le.amount_cents) from public.ledger_entries le where le.event_id = pg_temp.u(511)), '1 1000', 'and it is booked once');
select is(pg_temp.yes(1, 512), 'confirmed', 'switch on, nobody else could: the owner decides');

select pg_temp.ask(521, 101, 2, 2), pg_temp.ask(522, 101, 2, 1), pg_temp.ask(523, 101, 2, 1, 'payment');
select is(pg_temp.yes(2, 521), 'DKN01', 'an admin does not decide their own request');
select is(pg_temp.yes(1, 521), 'confirmed', 'the owner decides it');
select is(pg_temp.yes(1, 522), 'DKN01', 'what an admin asked about the owner is not the owner''s to decide');
select is(pg_temp.yes(3, 522), 'confirmed', 'another admin decides it');
select is(pg_temp.yes(1, 523), 'confirmed', 'a payment somebody recorded for the owner still asks the owner');

select pg_temp.rule(101, true, 2);
select pg_temp.ask(531, 101, 1, 1);
select is(pg_temp.yes(1, 531), 'pending', 'a rule for two: the owner''s approval is one of them');
select is(pg_temp.yes(2, 531), 'confirmed', 'and the second one is still asked for');
select pg_temp.rule(101, true, 2, true);
select pg_temp.ask(541, 101, 1, 1);
select is(pg_temp.yes(1, 541), 'DKN01', 'one after another: the owner''s own request stays with the others');
select is(pg_temp.yes(2, 541), 'pending 2', 'the first of them approves it');
select is(pg_temp.yes(3, 541), 'confirmed 3', 'and the next one closes it');

select * from finish();
rollback;
