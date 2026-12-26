-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The studio's customers at the desk (session_desk_customers_v1). Who books for any practitioner reads every active
-- person the business gives sessions to -- someone booked once, or holding something -- with what they hold now and
-- until when (a frozen one with the day it thaws; a revoked or ended one left out), the last visit, the late
-- cancellations and the no-shows. A practitioner who only reads rosters reads their own clients: the name and the last
-- visit with them, none of the desk's figures. Nobody reads money here. A finance-only account, another business's owner,
-- another business's id or the sessions off: nothing is read. Rolled back.
begin;
select plan(17);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00036380' || lpad(n::text, 4, '0'))::uuid;
$$;
-- as person n: the answer's text, or the refusal's state
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
create function pg_temp.customers(n int, p_workspace int default 101) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_desk_customers_v1(%L)::text', pg_temp.u(p_workspace)))
$f$;
-- the member ids an answer lists, in its order
create function pg_temp.ids(p text) returns text language sql immutable as $f$
  select string_agg(c ->> 'member_id', ',' order by i)
    from jsonb_array_elements(p::jsonb -> 'customers') with ordinality x (c, i)
$f$;
-- one customer's row of an answer
create function pg_temp.row_of(p text, p_member int) returns jsonb language sql immutable as $f$
  select c from jsonb_array_elements(p::jsonb -> 'customers') c where c ->> 'member_id' = pg_temp.u(p_member)::text
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner; 2 Ana, a practitioner who reads rosters; 3 Clara, a client without an account (her row only); 4 Dora;
-- 5 Finn, who reads the finances only; 6 the owner of another business; 7 Gus, a member who never came to a session.
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'desk3638-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 7) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Desk', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionPasses": true, "invoiceCreditNotes": true, "standaloneInvoicing": true, "customRoles": true}', '{"member": ["makeReservations"]}'),
  (pg_temp.u(102), 'Other Studio', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(6),
   '{"services": true, "sessions": true}', '{"member": ["makeReservations"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at, managed_name) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01', ''),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01', ''),
  (pg_temp.u(203), pg_temp.u(101), null, false, false, 'active', '2026-01-01', 'Clara Petit'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01', ''),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(5), false, false, 'active', '2026-01-01', ''),
  (pg_temp.u(207), pg_temp.u(101), pg_temp.u(7), false, false, 'active', '2026-01-01', ''),
  (pg_temp.u(208), pg_temp.u(101), null, false, false, 'exited', '2026-01-01', 'Claude Parti'),
  (pg_temp.u(206), pg_temp.u(102), pg_temp.u(6), true, true, 'active', '2026-01-01', '');
-- Ana's roster rights and Finn's finance right, each through a role of the business (the business's own roles are on).
-- Every member also holds the mirror of their coworking share: it makes nobody a customer of the studio.
do $$
declare r uuid;
begin
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (pg_temp.u(101), 'practitioner', array['viewRoster', 'checkInSessions', 'bookOwnAppointments']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(101), r, pg_temp.u(202));
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (pg_temp.u(101), 'bookkeeper', array['viewFinances']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(101), r, pg_temp.u(205));
end $$;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, room_kind,
                             delivery, session_step_minutes) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 0, 60, 'class', 4, null, 'on_site', null);
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Hall', 'yoga', 12);
-- Ana is linked to her account; Eva gives classes without one
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana', pg_temp.u(202)), (pg_temp.u(502), pg_temp.u(101), 'Eva', null);
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301)), (pg_temp.u(101), pg_temp.u(502), pg_temp.u(301));
-- Ana's class a week ago Clara came to; Eva's classes two and three weeks ago: Dora's no-show and late cancellation,
-- and Claude, who has left the business since
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
select pg_temp.u(700 + n), pg_temp.u(101), pg_temp.u(301), pg_temp.u(p), pg_temp.u(401),
       date_trunc('minute', now()) - make_interval(days => d), date_trunc('minute', now()) - make_interval(days => d, mins => -60),
       4, 'single', 'completed'
  from (values (1, 501, 7), (2, 502, 14), (3, 502, 21)) v(n, p, d);
insert into public.session_bookings (id, workspace_id, session_id, member_id, state, cancelled_at, cancelled_late) values
  (pg_temp.u(801), pg_temp.u(101), pg_temp.u(701), pg_temp.u(203), 'attended', null, null),
  (pg_temp.u(802), pg_temp.u(101), pg_temp.u(702), pg_temp.u(204), 'no_show', null, null),
  (pg_temp.u(803), pg_temp.u(101), pg_temp.u(703), pg_temp.u(204), 'cancelled', now() - interval '22 days', true),
  (pg_temp.u(804), pg_temp.u(101), pg_temp.u(702), pg_temp.u(208), 'attended', null, null);
-- Clara holds a pass frozen today and tomorrow, one that ended yesterday and one taken back; the days are the business's
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, quota_period, quota, validity_days,
                                                 category_ids, price_minor, currency) values
  (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Ten classes', 10, null, null, 180, '{}', 12000, 'EUR');
insert into public.session_entitlements (id, workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                         state, source_kind, granted_by_member_id, grant_reason)
select pg_temp.u(1000 + n), pg_temp.u(101), pg_temp.u(203), pg_temp.u(901),
       jsonb_build_object('kind', 'session_pass', 'name', 'Ten classes', 'sessions', 10, 'validity_days', 180),
       left_, public.workspace_today(pg_temp.u(101)) - 40, public.workspace_today(pg_temp.u(101)) + until_, state_,
       'grant', pg_temp.u(201), 'welcome'
  from (values (1, 5, 30, 'active'), (2, 3, -1, 'active'), (3, 10, 30, 'revoked')) v(n, left_, until_, state_);
insert into public.session_entitlement_freezes (workspace_id, entitlement_id, from_date, to_date, request_id)
values (pg_temp.u(101), pg_temp.u(1001), public.workspace_today(pg_temp.u(101)), public.workspace_today(pg_temp.u(101)) + 1,
        pg_temp.u(1101));

-- Dora's account names her
update public.profiles set display_name = 'Dora Martin' where id = pg_temp.u(4);

create temp table answers (n int primary key, a text);
insert into answers values (1, pg_temp.customers(1)), (2, pg_temp.customers(2));

-- ── the desk ──
select is((select a::jsonb ->> 'scope' from answers where n = 1), 'all', 'who books for anyone reads the whole desk');
select is((select pg_temp.ids(a) from answers where n = 1), pg_temp.u(203) || ',' || pg_temp.u(204),
          'every active person booked once or holding something, by name: not a member who never came, not one who left');
select is((select a::jsonb ->> 'complete' from answers where n = 1), 'true', 'the answer says it holds every customer');
select is((select jsonb_array_length(pg_temp.row_of(a, 203) -> 'holdings') from answers where n = 1), 1,
          'what Clara holds now: not the pass that ended yesterday, not the one taken back');
select is((select pg_temp.row_of(a, 203) -> 'holdings' -> 0 ->> 'sessions_left' from answers where n = 1), '5',
          'the sessions left on her pass');
select is((select (pg_temp.row_of(a, 203) -> 'holdings' -> 0 ->> 'valid_until')::date from answers where n = 1),
          public.workspace_today(pg_temp.u(101)) + 30, 'and until when, on the business''s calendar');
select is((select (pg_temp.row_of(a, 203) -> 'holdings' -> 0 ->> 'frozen_until')::date from answers where n = 1),
          public.workspace_today(pg_temp.u(101)) + 1, 'frozen today, with the day the freeze ends');
select is((select (pg_temp.row_of(a, 203) ->> 'last_visit')::timestamptz from answers where n = 1),
          (select starts_at from public.sessions where id = pg_temp.u(701)), 'her last visit is the class she came to');
select is((select (pg_temp.row_of(a, 204) ->> 'late_cancellations') || '/' || (pg_temp.row_of(a, 204) ->> 'no_shows')
             from answers where n = 1), '1/1', 'Dora cancelled late once and did not come once');
select is((select pg_temp.row_of(a, 204) ->> 'last_visit' from answers where n = 1), null,
          'a no-show is no visit');
select ok((select a not like '%amount%' and a not like '%cents%' and a not like '%minor%' from answers where n = 1),
          'no money in the desk''s answer: the open amount is the finance readers'' own read');

-- ── a practitioner who reads rosters ──
select is((select (a::jsonb ->> 'scope') || ':' || pg_temp.ids(a) from answers where n = 2), 'own:' || pg_temp.u(203),
          'Ana reads her own clients only: Clara came to her class, Dora never did');
select is((select array(select jsonb_object_keys(pg_temp.row_of(a, 203)) order by 1)::text from answers where n = 2),
          '{has_account,last_visit,member_id,name}',
          'the name and the last visit with her: nothing of what the client holds, no late cancellation, no no-show');

-- ── nothing read ──
select is(pg_temp.customers(5), 'ERR DKN01', 'a finance-only account reads nothing here');
select is(pg_temp.customers(6), 'ERR DKN01', 'the owner of another business reads nothing of this one');
select is(pg_temp.customers(1, 102), 'ERR DKN01', 'the owner reads nothing of another business');
update public.workspaces set feature_flags = feature_flags || '{"sessions": false}' where id = pg_temp.u(101);
select is(pg_temp.customers(1), 'ERR DKN01', 'with the sessions off nothing is read');

select * from finish();
rollback;
