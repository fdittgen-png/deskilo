-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5157 (1204): one quota calculation. member_month_units answers a member's month (its bounds, open days, units used,
-- included and extended); the booking guard (assert_member_quota), the shortfall (member_quota_shortfall) and the
-- statement (member_statement) read it, and the price preview's one pass (member_months_extra_half_days) gives the
-- statement's extra half-days. One fixture is read through all of them: the exact limit, one unit over, a pay-as-you-go
-- member, a credit used and then released, a granted extension, a month end, half-days and hours, and a day the clocks
-- go forward. Today's answers are pinned, the extension's included: it raises what the guard allows and lowers the
-- shortfall, and it does not lower the statement's extra half-days (a question for the owner on #5157). #5246: the
-- month runs from local midnight to local midnight, east of UTC (Paris) and west of it (New York). The month is fixed
-- (March 2027: 31 days, every day open, summer time from the 28th in Paris and from the 14th in New York), so no
-- answer depends on the day the pipeline runs. Rolled back.
begin;
select plan(35);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00005157' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.act_as(p uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
end $$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'units' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 3) n;
-- open every day, all day: no booking of this file is outside the working hours, and every day of the month is open
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, booking_rules)
values (pg_temp.u(101), 'Units by the half-day', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"open_weekdays": [1, 2, 3, 4, 5, 6, 7], "work_start_minutes": 0, "work_end_minutes": 1440}'),
       (pg_temp.u(102), 'Units by the hour', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(2),
        '{"open_weekdays": [1, 2, 3, 4, 5, 6, 7], "work_start_minutes": 0, "work_end_minutes": 1440,
          "granularity": "hours", "half_day_hours": 4}'),
       (pg_temp.u(103), 'Units west of UTC', 'US', 'USD', 'America/New_York', pg_temp.u(3),
        '{"open_weekdays": [1, 2, 3, 4, 5, 6, 7], "work_start_minutes": 0, "work_end_minutes": 1440}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', now() - interval '1 year'),
       (pg_temp.u(202), pg_temp.u(102), pg_temp.u(2), true, true, 'active', now() - interval '1 year'),
       (pg_temp.u(203), pg_temp.u(103), pg_temp.u(3), true, true, 'active', now() - interval '1 year');
-- a share of 5: ceil(31 open days x 2 x 5 / 100) = 4 half-days included in March 2027
insert into public.members (id, workspace_id, managed_name, status, subscription_pct, overage_policy, joined_at)
values (pg_temp.u(211), pg_temp.u(101), 'Blocked', 'active', 5, 'blocked', now() - interval '1 year'),
       (pg_temp.u(212), pg_temp.u(101), 'Pay as you go', 'active', 5, 'payg', now() - interval '1 year'),
       (pg_temp.u(221), pg_temp.u(102), 'Hours', 'active', 5, 'blocked', now() - interval '1 year'),
       -- a share of 0: nothing included, every unit used is extra
       (pg_temp.u(231), pg_temp.u(103), 'West', 'active', 0, 'blocked', now() - interval '1 year');

insert into public.levels (id, workspace_id, name) values
  (pg_temp.u(301), pg_temp.u(101), 'L'), (pg_temp.u(311), pg_temp.u(102), 'L'), (pg_temp.u(321), pg_temp.u(103), 'L');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u(302), pg_temp.u(101), pg_temp.u(301), 'O', 0, 0, 10, 10),
  (pg_temp.u(312), pg_temp.u(102), pg_temp.u(311), 'O', 0, 0, 10, 10),
  (pg_temp.u(322), pg_temp.u(103), pg_temp.u(321), 'O', 0, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, name, x, y, w, h) values
  (pg_temp.u(303), pg_temp.u(101), pg_temp.u(302), 'D', 1, 1, 4, 2),
  (pg_temp.u(313), pg_temp.u(102), pg_temp.u(312), 'D', 1, 1, 4, 2),
  (pg_temp.u(323), pg_temp.u(103), pg_temp.u(322), 'D', 1, 1, 4, 2);
insert into public.seats (id, workspace_id, desk_id, name, x, y) values
  (pg_temp.u(304), pg_temp.u(101), pg_temp.u(303), 'S1', 1, 1),
  (pg_temp.u(305), pg_temp.u(101), pg_temp.u(303), 'S2', 2, 1),
  (pg_temp.u(314), pg_temp.u(102), pg_temp.u(313), 'S1', 1, 1),
  (pg_temp.u(324), pg_temp.u(103), pg_temp.u(323), 'S1', 1, 1);

-- a booking of a member on a seat, local times of Paris
create function pg_temp.book(p_ws int, p_member int, p_seat int, p_day date, p_from interval, p_to interval)
returns uuid language sql as $$
  insert into public.reservations (workspace_id, member_id, seat_id, starts_at, ends_at)
  values (pg_temp.u(p_ws), pg_temp.u(p_member), pg_temp.u(p_seat),
          (p_day + p_from) at time zone 'Europe/Paris', (p_day + p_to) at time zone 'Europe/Paris')
  returning id $$;
create function pg_temp.units(p_member int, p_period text default '2027-03') returns text language sql as $$
  select q.open_days || ' days, used ' || q.used_units || ', included ' || q.included_units
      || ', extended ' || q.extended_units
    from public.member_month_units(pg_temp.u(p_member), p_period) q $$;
-- the guard on a day of the month: 'allowed', or the refusal's code and words
create function pg_temp.guard(p_member int, p_at timestamptz default '2027-03-15 10:00+01')
returns text language plpgsql as $$
begin
  perform public.assert_member_quota(pg_temp.u(p_member), p_at);
  return 'allowed';
exception when others then
  return sqlstate || ' ' || sqlerrm;
end $$;
create function pg_temp.shortfall(p_member int) returns int language sql as $$
  select public.member_quota_shortfall(pg_temp.u(p_member), '2027-03-15 10:00+01') $$;
-- the statement's quota figures, read as the business's owner
create function pg_temp.statement(p_owner_user int, p_member int, p_period text default '2027-03') returns text
language plpgsql as $$
declare v jsonb;
begin
  perform pg_temp.act_as(pg_temp.u(p_owner_user));
  v := public.member_statement(pg_temp.u(p_member), p_period);
  return 'open ' || (v ->> 'open_days') || ', used ' || (v ->> 'used_half_days')
      || ', included ' || (v ->> 'included_half_days') || ', extra ' || (v ->> 'extra_half_days')
      || ', granted ' || (v ->> 'granted_half_days') || ', remaining ' || (v ->> 'remaining_half_days');
end $$;
-- the price preview's one pass for one member-month
create function pg_temp.one_pass(p_ws int, p_member int, p_period text default '2027-03') returns int
language sql as $$
  select x.extra_half_days from public.member_months_extra_half_days(pg_temp.u(p_ws),
           array[pg_temp.u(p_member)], array[p_period]) x $$;

-- ── the helper itself ──────────────────────────────────────────────────────
select is(pg_temp.units(211), '31 days, used 0, included 4, extended 0', 'an empty month: its open days and its share');
select is((select to_char(q.period_end - q.period_start, 'DD HH24')
             from public.member_month_units(pg_temp.u(211), '2027-03') q), '30 23',
  'March in Paris runs from local midnight to local midnight: one hour short of 31 days, the clocks go forward (#5246)');
select ok(not has_function_privilege('authenticated', 'public.member_month_units(uuid,text)', 'execute')
          and not has_function_privilege('anon', 'public.member_month_units(uuid,text)', 'execute'),
  'member_month_units is not executable by a signed-in client or an anonymous caller');

-- ── the exact limit: four mornings ──────────────────────────────────────────
select pg_temp.book(101, 211, 304, d::date, interval '8 hours', interval '11 hours')
  from generate_series(date '2027-03-01', date '2027-03-04', interval '1 day') d;
select is(pg_temp.units(211), '31 days, used 4, included 4, extended 0', 'four mornings use the four half-days');
select is(pg_temp.guard(211), 'allowed', 'the guard allows the exact limit');
select is(pg_temp.shortfall(211), 0, 'no shortfall at the limit');
select is(pg_temp.statement(1, 211), 'open 31, used 4, included 4, extra 0, granted 0, remaining 0',
  'the statement reads the same four of four');

-- ── one unit over: an afternoon of a booked day is the second half ─────────
select pg_temp.book(101, 211, 304, date '2027-03-04', interval '14 hours', interval '17 hours');
select is(pg_temp.units(211), '31 days, used 5, included 4, extended 0', 'the afternoon of a booked morning is one more');
select is(pg_temp.guard(211), 'DKK02 half-day quota exceeded — request additional half-days',
  'one over: DKK02, with the words the client pins');
select is(pg_temp.shortfall(211), 1, 'the shortfall is the one unit');
select is(pg_temp.statement(1, 211), 'open 31, used 5, included 4, extra 1, granted 0, remaining 0',
  'the statement counts it as extra');
select is(pg_temp.one_pass(101, 211), 1, 'the price preview''s one pass agrees with the statement');

-- ── a pay-as-you-go member goes over and is billed ─────────────────────────
select pg_temp.book(101, 212, 305, d::date, interval '8 hours', interval '11 hours')
  from generate_series(date '2027-03-01', date '2027-03-05', interval '1 day') d;
select is(pg_temp.guard(212), 'allowed', 'pay as you go: over the quota is allowed');
select is(pg_temp.shortfall(212) || ' ' || pg_temp.one_pass(101, 212), '1 1',
  'and counted: a shortfall of one, one extra on the price preview');

-- ── a credit used for the unit over ─────────────────────────────────────────
insert into public.member_credits (id, workspace_id, member_id, half_days, source, expires_at)
values (pg_temp.u(901), pg_temp.u(101), pg_temp.u(211), 2, 'gift', '2027-12-31 00:00+01');
insert into public.member_credit_uses (id, workspace_id, credit_id, reservation_id, half_days)
select pg_temp.u(902), pg_temp.u(101), pg_temp.u(901), r.id, 1
  from public.reservations r where r.member_id = pg_temp.u(211)
 order by r.starts_at desc limit 1;
select is(pg_temp.guard(211), 'allowed', 'a credit used covers the unit over');
select is(pg_temp.shortfall(211), 1, 'the shortfall stays gross: a credit is not subtracted');
select is(pg_temp.statement(1, 211), 'open 31, used 5, included 4, extra 0, granted 0, remaining 0',
  'the statement subtracts the credit used');
select is(pg_temp.one_pass(101, 211), 0, 'and the one pass with it');

-- ── the credit released (as when it expires unused) ────────────────────────
update public.member_credit_uses set released_at = now() where id = pg_temp.u(902);
select is(pg_temp.guard(211), 'DKK02 half-day quota exceeded — request additional half-days',
  'a released credit covers nothing: the guard refuses again');
select is(pg_temp.statement(1, 211), 'open 31, used 5, included 4, extra 1, granted 0, remaining 0',
  'and the statement counts the unit as extra again');

-- ── a granted extension: the difference kept ────────────────────────────────
insert into public.quota_extensions (workspace_id, member_id, period, half_days)
values (pg_temp.u(101), pg_temp.u(211), '2027-03', 1);
select is(pg_temp.units(211), '31 days, used 5, included 4, extended 1', 'the extension is the month''s extended unit');
select is(pg_temp.guard(211), 'allowed', 'the guard allows the extended unit');
select is(pg_temp.shortfall(211), 0, 'the extension lowers the shortfall');
select is(pg_temp.statement(1, 211), 'open 31, used 5, included 4, extra 0, granted 1, remaining 0',
  'the statement shows it granted and does not count the unit as extra: an extension without a request was paid for');
select is(pg_temp.one_pass(101, 211), 0, 'the one pass keeps the statement''s answer');

-- ── the month end ────────────────────────────────────────────────────────────
select pg_temp.book(101, 211, 304, date '2027-03-31', interval '14 hours', interval '17 hours');
select pg_temp.book(101, 211, 304, date '2027-04-01', interval '30 minutes', interval '90 minutes');
select is(pg_temp.units(211) || ' | ' || pg_temp.units(211, '2027-04'),
  '31 days, used 6, included 4, extended 1 | 30 days, used 1, included 3, extended 0',
  'the last afternoon of March counts in March; half past midnight on 1 April, Paris time, counts in April (#5246)');
select is(pg_temp.guard(211, '2027-04-01 10:00+02'), 'allowed', 'the guard reads the month of the booking');

-- ── by the hour, and the day the clocks go forward ──────────────────────────
-- 9-15 is six hours: two half-day equivalents; 1:00-5:30 on the 28th is 3.5 hours elapsed (the clock skips 2-3): one
select pg_temp.book(102, 221, 314, date '2027-03-10', interval '9 hours', interval '15 hours');
select pg_temp.book(102, 221, 314, date '2027-03-28', interval '1 hour', interval '5 hours 30 minutes');
select is(pg_temp.units(221), '31 days, used 3, included 4, extended 0',
  'by the hour: six hours are two units, the short night of the 28th one');
select pg_temp.book(102, 221, 314, date '2027-03-11', interval '9 hours', interval '15 hours');
select is(pg_temp.guard(221) || ' | ' || pg_temp.shortfall(221),
  'DKK02 half-day quota exceeded — request additional half-days | 1', 'by the hour, one over is refused and short by one');
select is(pg_temp.statement(2, 221) || ' | ' || pg_temp.one_pass(102, 221),
  'open 31, used 5, included 4, extra 1, granted 0, remaining 0 | 1', 'and the statement and the one pass agree');

-- ── the statement's refusals carry their code ────────────────────────────────
create function pg_temp.refused_statement(p_user int, p_member uuid) returns text language plpgsql as $$
begin
  perform pg_temp.act_as(pg_temp.u(p_user));
  perform public.member_statement(p_member, '2027-03');
  return 'read';
exception when others then
  return sqlstate || ' ' || sqlerrm;
end $$;
select is(pg_temp.refused_statement(3, pg_temp.u(211)), 'DKN01 not your statement',
  'another business''s owner may not read the statement: DKN01, its words unchanged');
select is(pg_temp.refused_statement(1, pg_temp.u(999)), 'DKN01 unknown member',
  'an unknown member reads as a permission refusal too: DKN01');

-- ── west of UTC: the last evening of March is March (#5246) ─────────────────
insert into public.reservations (workspace_id, member_id, seat_id, starts_at, ends_at)
values (pg_temp.u(103), pg_temp.u(231), pg_temp.u(324),
        timestamp '2027-03-31 22:00' at time zone 'America/New_York',
        timestamp '2027-03-31 23:30' at time zone 'America/New_York');
select is((select to_char(q.period_start at time zone 'America/New_York', 'MM-DD HH24:MI') || ' '
                  || to_char(q.period_end - q.period_start, 'DD HH24')
             from public.member_month_units(pg_temp.u(231), '2027-03') q), '03-01 00:00 30 23',
  'March in New York starts at local midnight and is one hour short of 31 days');
select is(pg_temp.units(231) || ' | ' || pg_temp.units(231, '2027-04'),
  '31 days, used 1, included 0, extended 0 | 30 days, used 0, included 0, extended 0',
  'ten in the evening of 31 March, New York time, counts in March, not in April');
select is(pg_temp.statement(3, 231) || ' | ' || pg_temp.one_pass(103, 231) || ' ' || pg_temp.one_pass(103, 231, '2027-04'),
  'open 31, used 1, included 0, extra 1, granted 0, remaining 0 | 1 0',
  'the statement and the price preview read the same local month');

select * from finish();
rollback;
