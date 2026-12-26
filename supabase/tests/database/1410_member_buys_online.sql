-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The account that bought a pass online as a guest goes on with the one record the business has, also after that customer
-- became a member (1410): the next purchase makes no second record and no customer of them again, and it opens nothing a
-- member has. Once somebody signs in with the record, the account of before is a guest with a record of its own.
begin;
select plan(22);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00014060' || lpad(n::text, 4, '0'))::uuid;
$$;
-- [p_sql] as person [n]: its answer, or the refusal's code with its reason (or its detail)
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || (case when d like '{%' then d::jsonb ->> 'reason' else nullif(d, '') end), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb #>> string_to_array(k, '.') else p end
$f$;
-- the records of the test by name: customers are numbered by the server, so their ids are kept here
create temp table who (key text primary key, id uuid not null);
create function pg_temp.m(p_key text) returns uuid language sql stable as $f$ select id from who where key = p_key $f$;
-- the owner adds a customer for an invoice
create function pg_temp.customer(p_key text, p_party jsonb, p_owner int default 1, p_workspace int default 101) returns void
language sql as $f$
  insert into who select p_key, pg_temp.run_as(p_owner, format('select public.billing_customer_create_v1(%L, %L::jsonb)::text',
                                                              pg_temp.u(p_workspace), p_party))::uuid
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner; 2 Camille, a member; 3 Ana, a teacher who reads rosters; 4 the reception (roster, check-in, bookings);
-- 5 Dirk, who checks people in and reads the directory, but books for nobody; 6 the owner of another business; 7 Gaston, who
-- is no member and buys a pass online; 8 Paul, a member without any of these rights
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'desk1406-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 8) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, default_locale) values
  (pg_temp.u(101), 'Studio Every Customer', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "onlinePayments": true, "services": true,
     "sessions": true, "sessionPasses": true, "sessionAppointments": true, "customRoles": true,
     "workspaceOverview": true, "billingCustomers": true}',
   '{"member": ["makeReservations"], "admin": ["viewRoster", "checkInSessions", "manageReservations"]}',
   'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
   '4 avenue de Castelnau, 34120 Pézenas', 'fr'),
  (pg_temp.u(102), 'Another studio', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(6), '{"services": true, "sessions": true, "invoicing": true, "billingCustomers": true}',
   '{}', 'vat_registered', '', '', '', '', '', '', 'fr');
-- its first invoice waits for no answer about VAT, and no approval policy: an invoice is issued at once
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
delete from public.validation_policies where workspace_id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(case when n = 6 then 102 else 101 end), pg_temp.u(n), n in (1, 6), n in (1, 4, 6), 'active',
       '2026-01-01' from generate_series(1, 8) n where n <> 7;
update public.profiles set display_name = 'Person ' || right(id::text, 1) where id in (select pg_temp.u(n) from generate_series(1, 8) n);
do $$
declare r uuid;
begin
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (pg_temp.u(101), 'practitioner', array['viewRoster', 'checkInSessions', 'bookOwnAppointments']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(101), r, pg_temp.u(203));
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (pg_temp.u(101), 'greeter', array['checkInSessions', 'viewDirectory']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(101), r, pg_temp.u(205));
end $$;
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values
  (pg_temp.u(601), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
insert into public.services (id, workspace_id, name, price_cents, vat_rate_id, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yin yoga', 2000, pg_temp.u(601), 60, 'class', 12, 'on_site'),
  (pg_temp.u(302), pg_temp.u(101), 'Massage', 6000, pg_temp.u(601), 60, 'appointment', 1, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity)
select pg_temp.u(400 + n), pg_temp.u(101), 'Studio ' || n, 'yoga', 12 from generate_series(1, 4) n;
insert into public.session_practitioners (id, workspace_id, display_name, member_id, public_consent) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana', pg_temp.u(203), true), (pg_temp.u(502), pg_temp.u(101), 'Ben', null, true),
  (pg_temp.u(503), pg_temp.u(101), 'Cleo', pg_temp.u(202), true);
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(p), pg_temp.u(s) from generate_series(501, 503) p, generate_series(301, 302) s;
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, on_date, starts, ends, available)
select pg_temp.u(101), pg_temp.u(501), d, null, '09:00', '12:00', true from generate_series(1, 7) d;
insert into public.session_course_series (id, workspace_id, service_id, title, occurrences)
values (pg_temp.u(801), pg_temp.u(101), pg_temp.u(301), 'Yoga for beginners', 2);
-- 701 Ben's class next week; 702 the week after; 703 Ana's class in ten minutes, its check-in open; 704 one place, taken by
-- Camille; 705 and 706 a course; 707 the class of Camille Gaston buys, 708 his next one; 709 a class that asks before a place is given
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, course_series_id, starts_at, ends_at, capacity,
                             origin, state, offered_price_minor, currency)
select pg_temp.u(v.id), pg_temp.u(101), pg_temp.u(301), pg_temp.u(v.who), pg_temp.u(v.room), pg_temp.u(v.course),
       date_trunc('minute', now()) + v.at, date_trunc('minute', now()) + v.at + interval '1 hour', v.cap, 'single', 'scheduled',
       v.price, case when v.price is not null then 'EUR' end
  from (values (701, 502, 401, null, interval '7 days', 12, null), (702, 502, 401, null, interval '14 days', 12, null),
               (703, 501, 402, null, interval '10 minutes', 12, null), (704, 502, 401, null, interval '9 days', 1, null),
               (705, 502, 401, 801, interval '10 days', 12, null), (706, 502, 401, 801, interval '11 days', 12, null),
               (707, 503, 403, null, interval '15 minutes', 12, 1800), (708, 503, 403, null, interval '6 days', 12, 1800),
               (709, 502, 404, null, interval '5 days', 12, null)) v(id, who, room, course, at, cap, price);
insert into public.class_public_workspaces (workspace_id) values (pg_temp.u(101));
insert into public.class_teacher_opt_ins (workspace_id, practitioner_id, member_id, account_id)
values (pg_temp.u(101), pg_temp.u(503), pg_temp.u(202), pg_temp.u(2));
insert into public.class_listings (session_id, workspace_id, service_id, practitioner_id, audience)
select s.id, s.workspace_id, s.service_id, s.practitioner_id, 'registered' from public.sessions s
 where s.id in (pg_temp.u(707), pg_temp.u(708));
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, category_ids, price_minor,
                                                 currency, catalogue_item_id)
values (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Three classes', 3, 180, '{}', 6000, 'EUR', null);
insert into public.setting_values (scope, workspace_id, key, value, note)
values ('workspace', pg_temp.u(101), 'sessions.guest_purchases', 'true'::jsonb, 'the studio sells to guests');

create function pg_temp.buy(p_req int, p_session int) returns text language sql as $f$
  select pg_temp.run_as(7, format('select public.class_buy_v1(%L, %L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
    pg_temp.u(p_session), pg_temp.u(901),
    '{"first_name": "Gaston", "last_name": "Roux", "street": "2 rue Y", "postal_code": "69001", "city": "Lyon", "country_code": "FR"}'))
$f$;
create function pg_temp.reserve(p_session int) returns text language sql as $f$
  select pg_temp.run_as(7, format('select public.class_reserve_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(p_session)))
$f$;
grant execute on all functions in schema pg_temp to authenticated;
update public.workspaces set feature_flags = feature_flags || '{"managedProfiles": true}' where id = pg_temp.u(101);

do $$ begin
  perform pg_temp.buy(1061, 707);
  insert into who select 'gaston', g.member_id from public.class_guest_keys g where g.account_id = pg_temp.u(7);
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status)
  select pg_temp.u(101), i.id, 6000, 'exact', 'confirmed' from public.invoices i where i.member_id = pg_temp.m('gaston');
end $$;
select is((select m.status from public.members m where m.id = pg_temp.m('gaston')), 'customer', 'the purchase made a customer of the guest');
select is(pg_temp.run_as(1, format('select public.billing_customer_becomes_member_v1(%L, %L, (select revision from public.billing_parties where member_id = %L), %L, p_keep_access => true)::text',
  pg_temp.u(101), pg_temp.m('gaston'), pg_temp.m('gaston'), pg_temp.u(1062))) like 'ERR%', false, 'who becomes a member');
select is(pg_temp.reserve(707), 'booked', 'their place is found with the same account');
-- the pass of before is used up, so the next class is bought
update public.session_entitlements set sessions_left = 0 where member_id = pg_temp.m('gaston');
select is(pg_temp.buy(1063, 708)::jsonb ->> 'state', 'held', 'the next class is bought');
select is((select count(*) || ' ' || count(distinct i.member_id) from public.invoices i where i.member_id = pg_temp.m('gaston')), '2 1', 'both invoices are on the one record');
select is((select concat_ws(' ', m.status, m.user_id is null, m.managed_name) from public.members m where m.id = pg_temp.m('gaston')), 'active t Gaston ROUX',
  'which stays a member''s, without a login');
select is((select count(*)::int from public.members m where m.workspace_id = pg_temp.u(101) and m.origin = 'guest'), 1, 'and there is no second one');
select is((select count(*)::int from public.billing_access_grants g where g.financial_subject_id = pg_temp.m('gaston') and g.revoked_at is null), 1, 'the access to the invoices is one');
-- a guest's account stays a guest's
select is(pg_temp.run_as(7, 'select count(*)::text from public.members'), '0', 'the account sees no member of the business');
update public.class_listings set audience = 'members' where session_id = pg_temp.u(708);
update public.session_bookings set state = 'cancelled', held_until = null, cancelled_at = now() where session_id = pg_temp.u(708) and member_id = pg_temp.m('gaston');
select is(left(pg_temp.reserve(708), 9), 'ERR DKN01', 'a class for the members is not open to it');
update public.class_listings set audience = 'registered' where session_id = pg_temp.u(708);
update public.sessions set offered_price_minor = null, currency = null where id = pg_temp.u(708);
-- the passes account [n] lists, and its notice of withdrawal for the first purchase
create function pg_temp.passes(n int) returns text language sql as $f$
  select jsonb_array_length(pg_temp.run_as(n, format('select public.class_passes_v1(%L)::text', pg_temp.u(101)))::jsonb)::text
$f$;
create function pg_temp.withdraw(n int, p_req int) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.class_withdraw_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req),
    (select pp.id from public.session_place_purchases pp where pp.request_id = pg_temp.u(1061))))
$f$;
select is(pg_temp.passes(7), '1', 'the account lists the pass it bought');
-- the account itself takes the invitation: the same pass, once
savepoint own;
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(7), 'role', 'authenticated')::text, true);
update public.members set user_id = pg_temp.u(7), claimed_at = now() where id = pg_temp.m('gaston');
select is(pg_temp.passes(7), '1', 'signed in as the member it lists the pass once');
select is(pg_temp.reserve(708), 'booked', 'and books on the same record');
select is((select b.member_id from public.session_bookings b where b.session_id = pg_temp.u(708) and b.state = 'booked'), pg_temp.m('gaston'), 'which is the member''s');
rollback to savepoint own;
-- the business ended the access to the invoices: the next purchase does not open it again
savepoint ended;
update public.sessions set offered_price_minor = 1800, currency = 'EUR' where id = pg_temp.u(708);
select pg_temp.run_as(1, format('select public.billing_access_revoke_v1(%L, %L)::text', g.id, ''))
  from public.billing_access_grants g where g.financial_subject_id = pg_temp.m('gaston') and g.revoked_at is null;
select is(pg_temp.buy(1075, 708)::jsonb ->> 'state', 'held', 'an account whose access was ended still buys a class');
select is((select count(*)::int from public.billing_access_grants g where g.financial_subject_id = pg_temp.m('gaston') and g.revoked_at is null), 0,
  'which gives it no access to the invoices of the member');
select is((select concat_ws(' ', m.status, m.id <> pg_temp.m('gaston')) from public.class_guest_keys g join public.members m on m.id = g.member_id where g.account_id = pg_temp.u(7)),
  'customer t', 'and stands on a record of its own');
rollback to savepoint ended;
-- somebody signs in with the record: the account of before is a guest again
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(9), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'desk1410-9@example.test', '', now(), now(), now());
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(9), 'role', 'authenticated')::text, true);
update public.members set user_id = pg_temp.u(9), claimed_at = now() where id = pg_temp.m('gaston');
select is(pg_temp.passes(7), '0', 'the account of before lists none of the member''s passes');
select is(left(pg_temp.withdraw(7, 1071), 9), 'ERR DKN01', 'and withdraws from none of their purchases');
select is(pg_temp.passes(9), '1', 'the member lists theirs');
select is(pg_temp.reserve(708), 'booked', 'when somebody signs in with the record, the account books as a guest');
select is((select concat_ws(' ', m.status, m.origin, m.id <> pg_temp.m('gaston')) from public.class_guest_keys g join public.members m on m.id = g.member_id where g.account_id = pg_temp.u(7)),
  'exited guest t', 'on a guest record of its own');
select * from finish();
rollback;
