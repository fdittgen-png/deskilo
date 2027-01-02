-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A planned pause that was told to the member and ends before its first day is told once more: that it does not come (1611).
-- Rolled back.
begin;
select plan(40);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001611' || lpad(n::text, 4, '0'))::uuid;
$$;
-- From here on person [n] asks, as the app does.
create function pg_temp.who(n int) returns void language sql as $$
  select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
$$;
-- Person [n] pauses member [m] from today plus [p_from] days for 20 days; [p_request] numbers the request. The change.
create function pg_temp.pauses(n int, m int, p_from int, p_request int) returns uuid language plpgsql as $f$
declare
  v jsonb;
  v_member uuid := pg_temp.u(m);
  v_day date := public.workspace_today(pg_temp.u(100)) + p_from;
  v_id uuid := pg_temp.u(p_request);
begin
  perform pg_temp.who(n);
  set local role authenticated;
  v := public.schedule_member_pause(v_member, v_day, v_day + 20, v_id);
  reset role;
  return (v ->> 'change_id')::uuid;
end $f$;
-- Person [n] calls off the change [p_change]; how many rows it ended.
create function pg_temp.calls_off(n int, p_change uuid) returns int language plpgsql as $f$
declare v int;
begin
  perform pg_temp.who(n);
  set local role authenticated;
  v := public.cancel_member_term_change(p_change);
  reset role;
  return v;
end $f$;
-- How many entries about the membership of member [m] person [n] reads; only those that call a pause off with [p_off].
create function pg_temp.entries(n int, m int, p_off boolean default false) returns int language plpgsql as $f$
declare
  v int;
  v_member uuid := pg_temp.u(m);
begin
  perform pg_temp.who(n);
  set local role authenticated;
  select count(*) into v from public.events
   where subject_member_id = v_member and type = 'member_status_change'
     and (not p_off or payload ->> 'called_off' = 'true');
  reset role;
  return v;
end $f$;
-- Person [n] accepts the request [p_event]; the code of the refusal, null where it was accepted.
create function pg_temp.accepts(n int, p_event uuid) returns text language plpgsql as $f$
declare v text;
begin
  perform pg_temp.who(n);
  set local role authenticated;
  begin
    perform public.respond_to_event(p_event, true);
  exception when others then v := sqlstate;
  end;
  reset role;
  return v;
end $f$;
-- The change of member [m] that plans the pause.
create function pg_temp.pause_of(m int) returns uuid language sql as $$
  select id from public.member_term_changes where member_id = pg_temp.u(m) and to_status = 'paused' and source = 'scheduled' order by seq desc limit 1;
$$;
-- Lets [p_days] days go by for what is planned for member [m], and does what is due.
create function pg_temp.days_pass(m int, p_days int) returns void language plpgsql as $f$
begin
  update public.member_term_changes set due_on = due_on - p_days where member_id = pg_temp.u(m);
  perform public.apply_due_member_term_changes(pg_temp.u(100));
end $f$;

-- 1 owner · 2 administrator who manages members · 3 to 9 members
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'p' || n || '@pause.test', '', now(), now(), now()
  from generate_series(1, 9) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, invite_code, role_permissions, feature_flags)
values (pg_temp.u(100), 'Pause shop', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'dev', 'PAUSE1611', '{"admin":["manageMembers"]}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, subscription_pct)
select pg_temp.u(200 + n), pg_temp.u(100), pg_temp.u(n), n = 1, n in (1, 2), 'active', 50 from generate_series(1, 9) n;
delete from public.validation_policies where workspace_id = pg_temp.u(100) and event_type = 'member_status_change';

select is(has_function_privilege('authenticated', 'public.tell_pause_called_off(uuid, uuid)', 'execute'), false, 'no account writes the entry itself');
select is(has_function_privilege('anon', 'public.tell_pause_called_off(uuid, uuid)', 'execute'), false, 'nor anybody without one');

-- ── called off by whoever manages the members ───────────────────────────────────────────────────────────────────────
select isnt(pg_temp.pauses(2, 203, 10, 501), null, 'a pause is planned');
select throws_ok($$select pg_temp.calls_off(4, pg_temp.pause_of(203))$$, 'DKN01', null, 'a member calls nothing off');
reset role;
select is(pg_temp.entries(3, 203, true), 0, 'and nothing is told');
select is(pg_temp.calls_off(2, pg_temp.pause_of(203)), 2, 'its first and its last day end with it');
select is(pg_temp.entries(3, 203), 2, 'the member reads that it was planned, and that it does not come');
select is((select e.payload - 'effective_on' from public.events e where e.subject_member_id = pg_temp.u(203) and e.payload ? 'called_off'),
  jsonb_build_object('member_id', pg_temp.u(203), 'change_id', pg_temp.pause_of(203), 'called_off', true),
  'the entry names the change and no status: an older app says a change of the membership, not a pause');
select is((select (e.payload ->> 'effective_on')::date from public.events e where e.subject_member_id = pg_temp.u(203) and e.payload ? 'called_off'),
  public.workspace_today(pg_temp.u(100)) + 10, 'and the day it was planned from');
select is((select e.actor_member_id from public.events e where e.subject_member_id = pg_temp.u(203) and e.payload ? 'called_off'),
  pg_temp.u(202), 'and who called it off');
select throws_ok($$select pg_temp.calls_off(2, pg_temp.pause_of(203))$$, '55000', null, 'a second time it is refused');
reset role;
select is(pg_temp.entries(3, 203, true), 1, 'and told once');
select is(pg_temp.entries(4, 203, true), 0, 'another member reads none of it');
select is((select status from public.members where id = pg_temp.u(203)), 'active', 'the membership stays as it was');

-- by its last day: the whole pause ends
select isnt(pg_temp.pauses(2, 204, 10, 502), null, 'another one is planned');
select is(pg_temp.calls_off(2, (select id from public.member_term_changes where member_id = pg_temp.u(204) and to_status = 'active')), 2,
  'whoever takes its last day ends the whole of it');
select is(pg_temp.entries(4, 204, true), 1, 'which is told too');

-- a pause that has begun is not called off: only its last day is
select isnt(pg_temp.pauses(2, 205, 0, 503), null, 'a pause from today');
select is(pg_temp.calls_off(2, (select id from public.member_term_changes where member_id = pg_temp.u(205) and to_status = 'active')), 1,
  'loses its last day');
select is(pg_temp.entries(5, 205, true), 0, 'and no entry says it does not come');

-- ── refused on its first day ────────────────────────────────────────────────────────────────────────────────────────
select isnt(pg_temp.pauses(2, 206, 10, 504), null, 'a pause is planned for somebody');
update public.members set status = 'paused' where id = pg_temp.u(206);
do $$ begin perform pg_temp.days_pass(206, 10); perform pg_temp.days_pass(206, 0); end $$;
select is((select state from public.member_term_changes where id = pg_temp.pause_of(206)), 'refused', 'who is paused already on its first day');
select is(pg_temp.entries(6, 206, true), 1, 'that is told once');

-- a server that cannot pause them refuses it as well, and the day goes on
create function pg_temp.no_pause() returns trigger language plpgsql as $f$
begin
  raise exception 'the days of % cannot be counted', new.id using errcode = 'P0001';
end $f$;
select isnt(pg_temp.pauses(2, 209, 10, 507), null, 'a pause that cannot be made on its day');
create trigger no_pause before update of status on public.members for each row when (new.id = pg_temp.u(209)) execute function pg_temp.no_pause();
do $$ begin perform pg_temp.days_pass(209, 10); end $$;
drop trigger no_pause on public.members;
select is((select state from public.member_term_changes where id = pg_temp.pause_of(209)), 'refused', 'is refused');
select is(pg_temp.entries(9, 209, true), 1, 'and told once');

-- one that waits for a decision: called off it is told, declined its request says so
insert into public.validation_policies (workspace_id, event_type) values (pg_temp.u(100), 'member_status_change');
select isnt(pg_temp.pauses(2, 204, 30, 508), null, 'a pause that waits for a decision');
select is((select state from public.member_term_changes where id = pg_temp.pause_of(204)), 'pending', 'is not planned yet');
update public.events set status = 'rejected' where id = (select event_id from public.member_term_changes where id = pg_temp.pause_of(204));
select is(pg_temp.entries(4, 204, true), 1, 'declined it writes no entry of its own');
select isnt(pg_temp.pauses(2, 204, 40, 509), null, 'asked for again');
select is(pg_temp.calls_off(2, pg_temp.pause_of(204)), 2, 'and called off before anybody decided');
select is(pg_temp.entries(4, 204, true), 2, 'it is told');
select is((select count(*)::int from public.events where subject_member_id = pg_temp.u(204) and payload ->> 'change_id' = pg_temp.pause_of(204)::text),
  1, 'in one line: the request itself');
select is((select status from public.events where id = (select event_id from public.member_term_changes where id = pg_temp.pause_of(204))),
  'withdrawn', 'which is taken back');
select is(pg_temp.accepts(2, (select event_id from public.member_term_changes where id = pg_temp.pause_of(204))), 'DKD01', 'so nobody accepts it any more');
select is((select count(*)::int from public.member_term_changes where member_id = pg_temp.u(204) and state <> 'cancelled' and state <> 'refused'),
  0, 'and no pause of it is left');
delete from public.validation_policies where workspace_id = pg_temp.u(100) and event_type = 'member_status_change';

-- a plan nobody was told of ends without a word
select isnt(pg_temp.pauses(2, 207, 10, 505), null, 'a pause whose planning was not told');
update public.member_term_changes set event_id = null where member_id = pg_temp.u(207);
do $$ begin perform pg_temp.calls_off(2, pg_temp.pause_of(207)); end $$;
select is(pg_temp.entries(7, 207, true), 0, 'ends without an entry');

-- who leaves reads that they left, not that a pause does not come
select isnt(pg_temp.pauses(2, 208, 10, 506), null, 'a pause of somebody who leaves before it');
update public.members set status = 'exited' where id = pg_temp.u(208);
select is((select count(*)::int from public.events where subject_member_id = pg_temp.u(208) and payload ? 'called_off'), 0, 'no entry about it');

select * from finish();
rollback;
