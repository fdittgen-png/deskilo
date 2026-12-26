-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The desk gives a session back (session_entitlement_give_back_v1). Whoever manages the services restores the session a
-- use took, with who did it and why, and the same request answers the same give-back; another use or another reason under
-- that request id is refused. A revoked entitlement, a use already given back and a booking still to come are refused; a
-- practitioner who reads rosters, a desk person whose right was taken away before confirming, another business's owner
-- and a business with the passes off write nothing. No money moves: the booking keeps what paid for it. Rolled back.
begin;
select plan(16);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00053460' || lpad(n::text, 4, '0'))::uuid;
$$;
-- as person n: the answer's text, or the refusal's state and its detail's reason
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare
  v text;
  v_detail text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics v_detail = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || (nullif(v_detail, '')::jsonb ->> 'reason'), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
create function pg_temp.give_back(n int, p_request int, p_use int, p_reason text, p_workspace int default 101)
returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_entitlement_give_back_v1(%L, %L, %L, %L)::text',
                                  pg_temp.u(p_workspace), pg_temp.u(p_request), pg_temp.u(p_use), p_reason))
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner; 2 Ana, a practitioner who reads rosters; 3 Clara, a client without an account (her row only); 4 Dan, at
-- the desk through a role that manages the services; 6 the owner of another business.
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'giveback5346-' || n || '@example.test',
       '', now(), now(), now() from (values (1), (2), (4), (6)) v(n);
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Desk', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionPasses": true, "invoiceCreditNotes": true, "standaloneInvoicing": true, "customRoles": true}', '{"member": ["makeReservations"]}'),
  (pg_temp.u(102), 'Other Studio', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(6),
   '{"services": true, "sessions": true, "sessionPasses": true, "invoiceCreditNotes": true, "standaloneInvoicing": true}', '{"member": ["makeReservations"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at, managed_name) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01', ''),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01', ''),
  (pg_temp.u(203), pg_temp.u(101), null, false, false, 'active', '2026-01-01', 'Clara Petit'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01', ''),
  (pg_temp.u(206), pg_temp.u(102), pg_temp.u(6), true, true, 'active', '2026-01-01', '');
insert into public.workspace_roles (id, workspace_id, key, permissions) values
  (pg_temp.u(151), pg_temp.u(101), 'practitioner', array['viewRoster', 'checkInSessions']),
  (pg_temp.u(152), pg_temp.u(101), 'desk', array['manageServices', 'manageReservations']);
insert into public.workspace_role_members (workspace_id, role_id, member_id) values
  (pg_temp.u(101), pg_temp.u(151), pg_temp.u(202)), (pg_temp.u(101), pg_temp.u(152), pg_temp.u(204));
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, room_kind,
                             delivery, session_step_minutes) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 0, 60, 'class', 4, null, 'on_site', null);
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Hall', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana', pg_temp.u(202));
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301));
-- four classes Clara came to, a week to four weeks ago, and one tomorrow she is booked into; the minutes are whole so
-- each hour of the day gives the same dates
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
select pg_temp.u(700 + n), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401),
       date_trunc('minute', now()) - make_interval(days => d), date_trunc('minute', now()) - make_interval(days => d, mins => -60),
       4, 'single', case when d > 0 then 'completed' else 'scheduled' end
  from (values (1, 7), (2, 14), (3, 21), (4, 28), (5, -1)) v(n, d);
insert into public.session_bookings (id, workspace_id, session_id, member_id, state, paid_kind, paid_ref)
select pg_temp.u(800 + n), pg_temp.u(101), pg_temp.u(700 + n), pg_temp.u(203), case when n = 5 then 'booked' else 'attended' end,
       'session_entitlement', pg_temp.u(1100 + n)
  from generate_series(1, 5) n;
-- her pass with three sessions left, and one the business took back
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, quota_period, quota, validity_days,
                                                 category_ids, price_minor, currency) values
  (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Ten classes', 10, null, null, 180, '{}', 12000, 'EUR');
insert into public.session_entitlements (id, workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                         state, source_kind, granted_by_member_id, grant_reason)
select pg_temp.u(1000 + n), pg_temp.u(101), pg_temp.u(203), pg_temp.u(901),
       jsonb_build_object('kind', 'session_pass', 'name', 'Ten classes', 'sessions', 10, 'validity_days', 180),
       3, public.workspace_today(pg_temp.u(101)) - 40, public.workspace_today(pg_temp.u(101)) + 140, state_,
       'grant', pg_temp.u(201), 'welcome'
  from (values (1, 'active'), (2, 'revoked')) v(n, state_);
-- the uses: 1101 a class she came to; 1102 one already given back; 1103 one on the pass taken back; 1104 another class
-- she came to; 1105 tomorrow's class
insert into public.session_entitlement_uses (id, workspace_id, entitlement_id, booking_id, period_date, state, given_back_at)
select pg_temp.u(1100 + n), pg_temp.u(101), pg_temp.u(case when n = 3 then 1002 else 1001 end), pg_temp.u(800 + n),
       public.workspace_today(pg_temp.u(101)) - 7 * n, case when n = 2 then 'given_back' else 'used' end,
       case when n = 2 then now() end
  from generate_series(1, 5) n;

create function pg_temp.left_() returns int language sql as $f$
  select sessions_left from public.session_entitlements where id = pg_temp.u(1001)
$f$;
create function pg_temp.use_state(n int) returns text language sql as $f$
  select state from public.session_entitlement_uses where id = pg_temp.u(1100 + n)
$f$;

-- ── given back ──
select is((pg_temp.give_back(1, 9001, 1101, ' the teacher was ill ')::jsonb ->> 'restored'), 'true',
          'the owner gives a session back: the entitlement is restored');
select is(pg_temp.left_(), 4, 'the session comes back to the pass');
select is((select state || '|' || given_back_by_member_id || '|' || given_back_reason
             from public.session_entitlement_uses where id = pg_temp.u(1101)),
          'given_back|' || pg_temp.u(201) || '|the teacher was ill', 'the use says who gave it back and why');
select is((select paid_kind || '|' || paid_ref from public.session_bookings where id = pg_temp.u(801)),
          'session_entitlement|' || pg_temp.u(1101), 'no money moves: the booking keeps what paid for it');
select is((pg_temp.give_back(1, 9001, 1101, 'the teacher was ill')::jsonb ->> 'replayed'), 'true',
          'the same request answers the same give-back');
select is(pg_temp.left_(), 4, 'and gives nothing back twice');
select is(pg_temp.give_back(1, 9001, 1101, 'another reason'), 'ERR DKO10', 'the same request id with another reason is refused');
select is(pg_temp.give_back(1, 9001, 1104, 'the teacher was ill'), 'ERR DKO10', 'and with another use');

-- ── refused ──
select is(pg_temp.give_back(1, 9002, 1102, 'again'), 'ERR DKO04 given_back', 'a use already given back is refused');
select is(pg_temp.give_back(1, 9003, 1103, 'gesture'), 'ERR DKO04 revoked', 'a revoked entitlement gets nothing back');
select is(pg_temp.give_back(1, 9004, 1105, 'gesture'), 'ERR DKO04 upcoming',
          'a booking still to come is cancelled instead');
select is(pg_temp.give_back(1, 9005, 1104, '  '), 'ERR DKO04 give_back_shape', 'a give-back says why');
select is(pg_temp.give_back(2, 9006, 1104, 'gesture'), 'ERR DKN01', 'a practitioner who reads rosters gives nothing back');
-- Dan opened the task at the desk; his right is taken away before he confirms
delete from public.workspace_role_members where member_id = pg_temp.u(204);
select is(pg_temp.give_back(4, 9007, 1104, 'gesture') || '|' || pg_temp.use_state(4) || '|' || pg_temp.left_(),
          'ERR DKN01|used|4', 'a right taken away before confirming refuses, with nothing written');
select is(pg_temp.give_back(6, 9008, 1104, 'gesture', 101), 'ERR DKN01', 'the owner of another business gives nothing back');
update public.workspaces set feature_flags = feature_flags || '{"sessionPasses": false}' where id = pg_temp.u(101);
select is(pg_temp.give_back(1, 9009, 1104, 'gesture'), 'ERR DKN01', 'with the passes off, nothing is given back');

select * from finish();
rollback;
