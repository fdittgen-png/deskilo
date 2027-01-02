-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Who joins with a code reads the plan and its price first; a pause nobody has to decide writes one entry for the member;
-- who has left finds the business among their own data until they erase it (1609). Rolled back.
begin;
select plan(40);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001609' || lpad(n::text, 4, '0'))::uuid;
$$;
-- From here on person [n] asks, as the app does.
create function pg_temp.who(n int) returns void language sql as $$
  select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
$$;
-- What person [n] is answered about [p_code] before they join.
create function pg_temp.asks(n int, p_code text) returns jsonb language plpgsql as $f$
declare v jsonb;
begin
  perform pg_temp.who(n);
  set local role authenticated;
  v := public.invitation_preview(p_code);
  reset role;
  return v;
end $f$;
-- Person [n] pauses member [m] from today plus [p_from] days, until [p_days] days later; [p_request] numbers the request.
create function pg_temp.pauses(n int, m int, p_from int, p_days int, p_request int) returns jsonb language plpgsql as $f$
declare
  v jsonb;
  v_member uuid := pg_temp.u(m);
  v_day date := public.workspace_today(pg_temp.u(100)) + p_from;
  v_id uuid := pg_temp.u(p_request);
begin
  perform pg_temp.who(n);
  set local role authenticated;
  v := public.schedule_member_pause(v_member, v_day, v_day + p_days, v_id);
  reset role;
  return v;
end $f$;
-- How many entries of [p_type] about member [m] person [n] reads.
create function pg_temp.entries(n int, m int, p_type text) returns int language plpgsql as $f$
declare
  v int;
  v_member uuid := pg_temp.u(m);
begin
  perform pg_temp.who(n);
  set local role authenticated;
  select count(*) into v from public.events where subject_member_id = v_member and type = p_type;
  reset role;
  return v;
end $f$;
-- The businesses person [n] has left, as they are answered.
create function pg_temp.left_by(n int) returns jsonb language plpgsql as $f$
declare v jsonb;
begin
  perform pg_temp.who(n);
  set local role authenticated;
  v := public.my_left_businesses_v1();
  reset role;
  return v;
end $f$;

-- 1 owner · 2 administrator who manages members · 3 and 4 members · 5 and 6 join · 7 and 10 have left · 8 stranger
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'p' || n || '@plan.test', '', now(), now(), now()
  from generate_series(1, 10) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, invite_code, role_permissions, feature_flags)
values (pg_temp.u(100), 'Plan shop', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'dev', 'PLAN1609', '{"admin":["manageMembers"]}', '{}'),
       (pg_temp.u(101), 'Free shop', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'dev', 'FREE1609', '{}', '{}'),
       (pg_temp.u(102), 'No money shop', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'dev', 'NONE1609', '{}', '{"moneyTab": false}');
delete from public.fee_bands where workspace_id in (pg_temp.u(100), pg_temp.u(101), pg_temp.u(102));
insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents)
values (pg_temp.u(100), 0, 50, 15000, 1000), (pg_temp.u(100), 50, 100, 25000, 1000),
       (pg_temp.u(101), 0, 100, 0, 0), (pg_temp.u(102), 0, 100, 25000, 1000);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, subscription_pct)
select pg_temp.u(200 + n), pg_temp.u(100), pg_temp.u(n), n = 1, n in (1, 2), 'active', 50
  from unnest(array[1, 2, 3, 4, 7, 10]) n;
update public.members set status = 'exited' where id in (pg_temp.u(207), pg_temp.u(210));
insert into public.members (id, workspace_id, user_id, status, subscription_pct, origin, managed_name)
values (pg_temp.u(209), pg_temp.u(100), null, 'active', 40, 'delegated', 'Kept record');
insert into public.invitations (workspace_id, code, is_admin, member_id, created_by, expires_at)
values (pg_temp.u(100), 'ADMIN1609', true, null, pg_temp.u(1), now() + interval '1 day'),
       (pg_temp.u(100), 'KEPT1609', false, pg_temp.u(209), pg_temp.u(1), now() + interval '1 day'),
       (pg_temp.u(100), 'LATE1609', false, null, pg_temp.u(1), now() - interval '1 day');

-- ── the plan and its price before joining ───────────────────────────────────────────────────────────────────────────
select is(pg_temp.asks(5, 'PLAN1609') ->> 'plan_pct', '100', 'the code of the business says the plan');
select is(pg_temp.asks(5, 'PLAN1609') ->> 'plan_month_minor', '25000', 'and what it costs a month');
select is(pg_temp.asks(5, 'plan1609 ') ->> 'currency_code', 'EUR', 'in the currency of the business, however the code is typed');
select is(pg_temp.asks(5, 'PLAN1609') ->> 'offered_role', 'member', 'its code makes a member');
select is(pg_temp.asks(5, 'ADMIN1609') ->> 'offered_role', 'admin', 'the code of an administrator says so');
select is(pg_temp.asks(5, 'ADMIN1609') ->> 'plan_month_minor', '25000', 'and the same price');
select is(pg_temp.asks(5, 'KEPT1609') ->> 'plan_month_minor', '15000', 'a record kept for the person brings its own plan');
select is(pg_temp.asks(7, 'PLAN1609') ->> 'plan_pct', '100', 'who comes back begins as a new member, not with the old plan');
select is(pg_temp.asks(5, 'FREE1609') ? 'plan_pct', false, 'a plan that costs nothing is not named');
select is(pg_temp.asks(5, 'FREE1609') ->> 'state', 'valid', 'and its code is as good as before');
select is(pg_temp.asks(5, 'NONE1609') ? 'plan_pct', false, 'without the money functions no plan is named');
select is(pg_temp.asks(5, 'WRONG1609'), '{"state": "invalid"}'::jsonb, 'a wrong code is told nothing');
select is(pg_temp.asks(5, 'LATE1609'), '{"state": "expired"}'::jsonb, 'a code that ran out neither');
select is(pg_temp.asks(3, 'PLAN1609') ? 'plan_pct', false, 'a member is told nothing of a new plan');
select is((select count(*)::int from public.members where user_id = pg_temp.u(5)), 0, 'asking writes no membership');
select is((select redeemed_at from public.invitations where code = 'ADMIN1609'), null, 'and uses no code');
select is(pg_temp.asks(5, 'PLAN1609') ? 'workspace_id', false, 'the answer names no id of the business');
do $$ begin perform pg_temp.who(5); set local role authenticated; perform public.join_workspace('PLAN1609'); reset role; end $$;
select is((select subscription_pct from public.members where user_id = pg_temp.u(5) and workspace_id = pg_temp.u(100)), 100,
  'who joins gets the plan that was named');
-- somebody who left on the plan of 50 % comes back with the code of the business, and is let in
select is(pg_temp.asks(10, 'PLAN1609') ->> 'plan_pct', '100', 'who left on another plan reads the one of a new member');
do $$
declare
  v_event uuid;
begin
  perform pg_temp.who(10); set local role authenticated; perform public.join_workspace('PLAN1609'); reset role;
  select e.id into v_event from public.events e
   where e.subject_member_id = pg_temp.u(210) and e.type = 'member_join' and e.status = 'pending';
  perform pg_temp.who(1); set local role authenticated; perform public.respond_to_event(v_event, true);
  reset role;
end $$;
select is((select m.status || ' ' || m.subscription_pct from public.members m where m.id = pg_temp.u(210)), 'active 100',
  'let in, they have the plan that was named and not the old one');
update public.workspaces set billing_rules = '{"new_member_defaults": {"subscription_pct": 50}}' where id = pg_temp.u(100);
select is(pg_temp.asks(6, 'PLAN1609') ->> 'plan_month_minor', '15000', 'the plan the business chose for new members is the one named');
select is(has_function_privilege('authenticated', 'public.joining_plan(uuid, uuid)', 'execute'), false, 'nobody asks for a plan without a code');
select is(has_function_privilege('authenticated', 'public.plan_month_fee(uuid, int)', 'execute'), false, 'nor for a price');
select is(has_function_privilege('anon', 'public.my_left_businesses_v1()', 'execute'), false, 'nobody without an account asks what they left');

-- ── a pause that nobody has to decide ────────────────────────────────────────────────────────────────────
delete from public.validation_policies where workspace_id = pg_temp.u(100) and event_type = 'member_status_change';
select is(pg_temp.pauses(2, 203, 0, 20, 501) ->> 'state', 'applied', 'a pause from today applies');
select is(pg_temp.entries(3, 203, 'member_status_change'), 1, 'the member reads one entry of it');
select is((select e.status || ' ' || (e.payload ->> 'after') || ' ' || ((e.payload ->> 'until')::date - (e.payload ->> 'effective_on')::date)
             from public.events e where e.subject_member_id = pg_temp.u(203) and e.type = 'member_status_change'), 'applied paused 20',
  'with its first and its last day');
select is(pg_temp.pauses(2, 203, 0, 20, 501) ->> 'replayed', 'true', 'the same request again is a replay');
select is(pg_temp.entries(3, 203, 'member_status_change'), 1, 'and writes no second entry');
select is(pg_temp.entries(2, 203, 'member_status_change'), 1, 'who manages the members reads it too');
select is(pg_temp.entries(4, 203, 'member_status_change'), 0, 'another member does not');
select is(pg_temp.entries(8, 203, 'member_status_change'), 0, 'nor a stranger');
select is(pg_temp.pauses(2, 204, 10, 20, 502) ->> 'state', 'scheduled', 'a pause from a later day is planned');
select is(pg_temp.entries(4, 204, 'member_status_change'), 1, 'and told when it is planned');
update public.member_term_changes set due_on = due_on - 15 where member_id = pg_temp.u(204);
do $$ begin perform public.apply_due_member_term_changes(); end $$;
select is((select status from public.members where id = pg_temp.u(204)), 'paused', 'on its first day it applies');
select is(pg_temp.entries(4, 204, 'member_status_change'), 1, 'and writes no second entry');
select throws_ok($$select pg_temp.pauses(4, 203, 0, 20, 503)$$, 'DKN01', null, 'a member pauses nobody');
reset role;

-- ── what one has left ───────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.left_by(7), jsonb_build_array(jsonb_build_object('workspace_id', pg_temp.u(100), 'name', 'Plan shop', 'environment', 'dev')),
  'who has left finds the business');
select is(pg_temp.left_by(3) || pg_temp.left_by(8), '[]'::jsonb, 'a member and a stranger find none');
do $$ begin perform pg_temp.who(7); set local role authenticated; perform public.erase_my_membership('00000000-0000-4000-8000-000016090100'); reset role; end $$;
select is(pg_temp.left_by(7), '[]'::jsonb, 'after the erasure it is on the list no more');

select * from finish();
rollback;
