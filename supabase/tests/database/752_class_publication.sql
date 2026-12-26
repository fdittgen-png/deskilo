-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- #4993 — a class is seen and booked outside its business only when the business publishes, the teacher consents
-- and the class is listed for registered accounts; a guest booking creates no access to the business.
begin;
select plan(19);
create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00003632' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return case v when 't' then 'true' when 'f' then 'false' else coalesce(v, 'null') end;
end $f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'studio3632-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Booking', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionPasses": true, "invoiceCreditNotes": true, "standaloneInvoicing": true}', '{"member": ["makeReservations"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01'),
  -- a local customer with no account, booked by the staff
  (pg_temp.u(206), pg_temp.u(101), null, false, false, 'active', '2026-01-01');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 0, 60, 'class', 1, 'on_site'),
  (pg_temp.u(302), pg_temp.u(101), 'Pilates', 1500, 60, 'class', 4, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12), (pg_temp.u(402), pg_temp.u(101), 'Studio 2', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana'), (pg_temp.u(502), pg_temp.u(101), 'Ben');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301)), (pg_temp.u(101), pg_temp.u(502), pg_temp.u(302)),
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(302));
-- 701: a free class of one place in three days; 702: a priced class at the same hour (another room and teacher);
-- 703: a priced class the day after; 704: a class in thirty days (not open); 705: a priced class in two hours
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state,
                             offered_price_minor, currency)
select pg_temp.u(700 + n), pg_temp.u(101), pg_temp.u(svc), pg_temp.u(pr), pg_temp.u(room),
       date_trunc('hour', now()) + start_after, date_trunc('hour', now()) + start_after + interval '1 hour',
       cap, 'single', 'scheduled', price, case when price is null then null else 'EUR' end
  from (values (1, 301, 501, 401, interval '3 days', 1, null::bigint),
               (2, 302, 502, 402, interval '3 days', 4, 1500::bigint),
               (3, 302, 502, 402, interval '4 days', 4, 1500::bigint),
               (4, 301, 501, 401, interval '30 days', 1, null::bigint),
               (5, 302, 502, 402, interval '2 hours', 4, 1500::bigint)) v(n, svc, pr, room, start_after, cap, price);

update public.session_practitioners set member_id=pg_temp.u(202) where id=pg_temp.u(501);
create function pg_temp.act(n int, kind text, value text) returns text language sql as $$
  select pg_temp.run_as(n,format('select public.class_publish_v1(%L,%L,%L,%L)',
    pg_temp.u(101),kind,pg_temp.u(case when kind='teacher' then 501 else 701 end),value))
$$;
create function pg_temp.sees(n int) returns text language sql as $$
  select pg_temp.run_as(n,format('select (public.class_feed_v1()->''items'') @> %L::jsonb',
    jsonb_build_array(jsonb_build_object('id',pg_temp.u(701)))))
$$;
create function pg_temp.take(n int) returns text language sql as $$
  select pg_temp.run_as(n,format('select public.class_reserve_v1(%L,%L)',pg_temp.u(101),pg_temp.u(701)))
$$;
select is(pg_temp.sees(3),'false','private by default');
select ok(pg_temp.act(3,'workspace','on') like 'ERR DKN01%', 'members cannot change workspace publication');
select pg_temp.act(1,'listing','members');
select is(pg_temp.sees(3),'true','active affiliate sees a members class');
select is(pg_temp.sees(5),'false','unaffiliated user cannot discover it');
select ok(pg_temp.take(5) like 'ERR DKN01%', 'direct booking also refused');
select pg_temp.act(1,'workspace','on');
select ok(pg_temp.act(1,'listing','registered') like 'ERR DKN01%', 'manager cannot bypass the teacher');
select pg_temp.act(2,'teacher','on');
select pg_temp.act(1,'listing','registered');
select is(pg_temp.sees(5),'true','registered guest sees the published class');
select is(pg_temp.take(5),'booked','guest takes the last place');
select is(pg_temp.take(5),'booked','repeat tap is idempotent');
select ok(not exists(select from public.members where user_id=pg_temp.u(5) and workspace_id=pg_temp.u(101)), 'no workspace access created');
select ok(pg_temp.take(3) like 'ERR DKO08%', 'no overselling or implicit waiting list');
select pg_temp.act(2,'teacher','off');
select is(pg_temp.sees(5),'true','guest retains own booking after withdrawal');
-- the guest's booking read the business's booking rules through the private read, which no person reaches, and which
-- answers the booking-rule keys and no other; a person outside the business still reads none of its settings
select ok(pg_temp.run_as(5,format('select public.setting_value(%L,%L)',pg_temp.u(101),'sessions.booking_opens_days')) like 'ERR P0001%',
  'a non-member reads no setting of the business');
select ok(pg_temp.run_as(5,format('select public.session_rule_setting(%L,%L)',pg_temp.u(101),'sessions.booking_opens_days')) like 'ERR 42501%',
  'no person reaches the private booking-rule read');
select is(public.session_rule_setting(pg_temp.u(101),'apps.promises_ios'),null::jsonb,
  'the private read answers nothing for a key that is no booking rule');
-- a purchase makes the guest record a customer: the bookings it made as a guest stay the person's
do $$ declare v_guest uuid := (select member_id from public.class_guest_keys where account_id = pg_temp.u(5)); begin
  perform set_config('deskilo.guest_customer', v_guest::text, true);
  perform set_config('deskilo.member_return', v_guest::text, true);
  update public.members set status = 'customer' where id = v_guest;
  perform set_config('deskilo.guest_customer', '', true);
  perform set_config('deskilo.member_return', '', true);
end $$;
select is(public.class_guest_of(pg_temp.u(101), pg_temp.u(5)),
  (select member_id from public.class_guest_keys where account_id = pg_temp.u(5)), 'a customer record is still the guest''s own');
select is(pg_temp.sees(5),'true','the directory still shows them the class they booked');
select is(jsonb_array_length(public.me_calendar_page(pg_temp.u(5), now(), now() + interval '10 days') -> 'items'), 1,
  'and their calendar too');
select is(pg_temp.run_as(5,format('select public.class_reserve_v1(%L,%L,%L)',pg_temp.u(101),pg_temp.u(701),
    (select b.id from public.session_bookings b where b.session_id = pg_temp.u(701) and b.state = 'booked'))),
  'cancelled','and they cancel it themselves');
select * from finish();
rollback;
