-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3633 (1073, studio S4.A): what pays for a session. A person's session entitlements are spent by the server's booking
-- command, beside the half-day credits, which stay untouched; the one that expires first is taken, then the oldest; a
-- category not covered, nothing left or a quota reached is refused, never a negative balance; a weekly quota follows the
-- session's date in the business's time zone; giving back restores the use once and extends nothing; a freeze moves the
-- validity once, never back in time, never twice over the same days, and a frozen day pays for nothing. A person reads what
-- they hold; a member neither writes it nor spends it. S3 has no booking command yet: the bookings are written as the
-- server. Rolled back.
begin;
select plan(33);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00003633' || lpad(n::text, 4, '0'))::uuid;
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
  return coalesce(v, 'null');
end $f$;
-- the server's take or give-back of a booking: its answer, or its error code and detail
create function pg_temp.call(p_fn text, p_booking int) returns text language plpgsql as $f$
declare v text; d text;
begin
  execute format('select public.%I(%L, %L)::text', p_fn, pg_temp.u(101), pg_temp.u(p_booking)) into v;
  return v;
exception when others then
  get stacked diagnostics d = pg_exception_detail;
  return 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
end $f$;
create function pg_temp.freeze(p_user int, p_req int, p_entitlement int, p_from text, p_to text) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.session_entitlement_freeze_v1(%L, %L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_entitlement), p_from, p_to))
$f$;
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
create function pg_temp.left_of(p_entitlement int) returns int language sql as $f$
  select sessions_left from public.session_entitlements where id = pg_temp.u(p_entitlement)
$f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'studio3633-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 5) n;
-- a studio on the US west coast: its week starts on its own Monday, not on UTC's
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Studio West', 'US', 'USD', 'America/Los_Angeles', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionPasses": true, "invoiceCreditNotes": true, "standaloneInvoicing": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01'),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(5), false, false, 'active', '2026-01-01');
insert into public.service_categories (id, workspace_id, code, label) values
  (pg_temp.u(601), pg_temp.u(101), 'yoga', 'Yoga'),
  (pg_temp.u(602), pg_temp.u(101), 'pilates', 'Pilates');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery, category_id) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 1500, 60, 'class', 12, 'on_site', pg_temp.u(601)),
  (pg_temp.u(302), pg_temp.u(101), 'Pilates', 1500, 60, 'class', 12, 'on_site', pg_temp.u(602));
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(501), pg_temp.u(101), 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301)), (pg_temp.u(101), pg_temp.u(501), pg_temp.u(302));
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
select pg_temp.u(700 + n), pg_temp.u(101), pg_temp.u(svc), pg_temp.u(501), pg_temp.u(401), t::timestamptz, t::timestamptz + interval '1 hour',
       8, 'single', 'scheduled'
  from (values (1, 301, '2030-02-04 18:00Z'), (2, 301, '2030-02-05 18:00Z'), (3, 302, '2030-02-06 18:00Z'),
               (4, 302, '2030-02-07 18:00Z'),
               -- Monday 06:00 UTC is still Sunday in Los Angeles; Monday 18:00 UTC is Monday there
               (5, 301, '2030-03-04 06:00Z'), (6, 301, '2030-03-04 18:00Z'), (7, 301, '2030-03-05 18:00Z'),
               (8, 301, '2030-05-05 18:00Z'), (9, 301, '2030-05-20 18:00Z')) v(n, svc, t);
-- the bookings, as S3's command will write them
insert into public.session_bookings (id, workspace_id, session_id, member_id)
select pg_temp.u(800 + n), pg_temp.u(101), pg_temp.u(700 + s), pg_temp.u(m)
  from (values (1, 1, 202), (3, 2, 203), (4, 3, 203), (5, 4, 203), (6, 5, 204), (7, 6, 204), (8, 7, 204),
               (9, 8, 205), (10, 9, 205)) v(n, s, m);
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, quota_period, quota, validity_days,
                                                 category_ids, price_minor, currency) values
  (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Ten classes', 10, null, null, 180, '{}', 12000, 'USD'),
  (pg_temp.u(902), pg_temp.u(101), 'trial', 'Pilates trial', 1, null, null, 30, array[pg_temp.u(602)], 0, 'USD'),
  (pg_temp.u(903), pg_temp.u(101), 'membership', 'One class a week', null, 'week', 1, null, '{}', 4900, 'USD');
-- what each holds, granted (S4.B sells and grants; here the server writes them)
insert into public.session_entitlements (id, workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                         state, source_kind, granted_by_member_id, grant_reason)
select pg_temp.u(1000 + n), pg_temp.u(101), pg_temp.u(m), pg_temp.u(p),
       (select jsonb_build_object('kind', x.kind, 'name', x.name, 'sessions', x.sessions, 'quota_period', x.quota_period,
                                  'quota', x.quota, 'validity_days', x.validity_days, 'category_ids', to_jsonb(x.category_ids),
                                  'revision', x.revision)
          from public.session_entitlement_products x where x.id = pg_temp.u(p)),
       lft, '2030-01-01'::date, upto::date, 'active', 'grant', pg_temp.u(201), 'test'
  from (values (1, 202, 901, 3, '2030-12-31'), (2, 202, 901, 2, '2030-06-30'), (3, 203, 902, 1, '2030-12-31'),
               (4, 204, 903, null, null), (6, 205, 901, 2, '2030-12-31')) v(n, m, p, lft, upto);
-- the half-day credits of the place engine, held by the same person
insert into public.member_credits (id, workspace_id, member_id, half_days, source) values
  (pg_temp.u(1100), pg_temp.u(101), pg_temp.u(202), 10, 'carnet');

-- ── who reads and who spends ──
-- #4718: the catalogue also holds the place engine's carnet (and the share) as half-days; the sessions are the studio's
select is(pg_temp.run_as(2, 'select count(*)::text from public.session_entitlements where unit = ''session'''), '2', 'a person reads what they hold, and only that');
select is(pg_temp.run_as(2, format('select public.session_entitlement_take(%L, %L)::text', pg_temp.u(101), pg_temp.u(801))),
          'ERR 42501', 'a member does not spend for a booking: only the server''s booking command does');
select is(left(pg_temp.run_as(2, format($s$insert into public.session_entitlements (workspace_id, member_id, product_id, product,
          sessions_left, valid_from, state, source_kind) values (%L, %L, %L, '{}', 99, '2030-01-01', 'active', 'sale') returning 'x'$s$,
          pg_temp.u(101), pg_temp.u(202), pg_temp.u(901))), 9), 'ERR 42501', 'nor writes what they hold');

-- ── the rules of a row, met by the person who writes it ──
select is(pg_temp.run_as(1, format($s$update public.session_entitlement_products set workspace_id = %L where id = %L returning 'x'$s$,
          pg_temp.u(102), pg_temp.u(901))), 'ERR DKO03 {"reason": "business_fixed"}', 'a product stays with its business');
update public.workspaces set feature_flags = feature_flags || '{"sessionPasses": false}' where id = pg_temp.u(101);
select is(pg_temp.run_as(1, format($s$insert into public.session_entitlement_products (workspace_id, kind, name, sessions,
          validity_days, price_minor, currency) values (%L, 'session_pass', 'Five classes', 5, 90, 6000, 'USD') returning 'x'$s$,
          pg_temp.u(101))), 'ERR DKN01', 'no product is written while the passes are off');
update public.workspaces set feature_flags = feature_flags || '{"sessionPasses": true}' where id = pg_temp.u(101);
select is(pg_temp.run_as(1, format($s$update public.session_entitlement_products set price_minor = 12500 where id = %L returning price_minor::text$s$,
          pg_temp.u(901))), '12500', 'while they are on, whoever manages the services writes it');

-- ── spending, beside the half-days ──
select set_config('t.b1', pg_temp.call('session_entitlement_take', 801), true);
select is(pg_temp.f(current_setting('t.b1'), 'entitlement_id'), pg_temp.u(1002)::text, 'the entitlement that expires first is taken');
select is(array[pg_temp.left_of(1002), pg_temp.left_of(1001)], array[1, 3], 'one session of it, the other untouched');
select is((select half_days from public.member_credits where id = pg_temp.u(1100)), 10, 'the half-day credits stay as they were');
select is((select count(*)::int from public.member_credit_uses where credit_id = pg_temp.u(1100)), 0, 'and nothing is spent of them');
select is((select paid_kind || ' ' || (paid_ref::text = pg_temp.f(current_setting('t.b1'), 'use_id'))::text
             from public.session_bookings where id = pg_temp.u(801)), 'session_entitlement true', 'the booking names what paid for it');
select is(pg_temp.f(pg_temp.call('session_entitlement_take', 801), 'replayed'), 'true', 'taken again, the same use');
select is(pg_temp.left_of(1002), 1, 'and nothing more is spent');

-- ── the categories, and the last session ──
select is(pg_temp.call('session_entitlement_take', 803), 'ERR DKO03 {"reason": "nothing_to_take", "period_date": "2030-02-05"}',
          'a pilates trial pays for no yoga class');
select ok(pg_temp.call('session_entitlement_take', 804) like '{%', 'it pays for a pilates class');
select is(pg_temp.left_of(1003), 0, 'its one session is spent');
select is(left(pg_temp.call('session_entitlement_take', 805), 9), 'ERR DKO03', 'nothing left: the next class is refused');
select is(pg_temp.left_of(1003), 0, 'never below nothing');

-- ── a weekly quota follows the business's week ──
select ok(pg_temp.call('session_entitlement_take', 806) like '{%', 'one class a week: Sunday in Los Angeles');
select ok(pg_temp.call('session_entitlement_take', 807) like '{%', 'Monday there is another week, though it is the same UTC day');
select is(left(pg_temp.call('session_entitlement_take', 808), 9), 'ERR DKO03', 'a second class in that week is refused');

-- ── giving back ──
select is(pg_temp.f(pg_temp.call('session_entitlement_give_back', 801), 'given_back'), 'true', 'a booking cancelled in time gives back');
select is(pg_temp.left_of(1002), 2, 'its session comes back to what paid for it');
select is((select valid_until::text from public.session_entitlements where id = pg_temp.u(1002)), '2030-06-30',
          'and its validity stays as it is');
select is((select paid_kind from public.session_bookings where id = pg_temp.u(801)), null, 'the booking no longer names it');
select is(pg_temp.f(pg_temp.call('session_entitlement_give_back', 801), 'given_back'), 'false', 'given back once');
select is(pg_temp.left_of(1002), 2, 'never twice');

-- ── freezing ──
select is(pg_temp.freeze(2, 1201, 1001, '2030-05-01', '2030-05-10'), 'ERR DKN01', 'a member does not freeze');
select is(pg_temp.f(pg_temp.freeze(1, 1201, 1001, '2030-05-01', '2030-05-10'), 'valid_until'), '2031-01-10',
          'ten frozen days move the validity by ten days');
select is(pg_temp.f(pg_temp.freeze(1, 1201, 1001, '2030-05-01', '2030-05-10'), 'valid_until'), '2031-01-10', 'asked again: once');
select is(pg_temp.freeze(1, 1202, 1001, '2030-05-08', '2030-05-12'), 'ERR DKO04 {"reason": "overlap"}', 'overlapping days are refused');
select is(pg_temp.freeze(1, 1203, 1001, '2020-01-01', '2020-01-02'), 'ERR DKO04 {"reason": "in_the_past"}', 'never back in time');
do $d$ begin perform pg_temp.freeze(1, 1204, 1006, '2030-05-01', '2030-05-10'); end $d$;
select is(left(pg_temp.call('session_entitlement_take', 809), 9) || ' ' || (pg_temp.call('session_entitlement_take', 810) like '{%')::text,
          'ERR DKO03 true', 'a frozen day pays for nothing; a day after the freeze does');
select * from finish();
rollback;