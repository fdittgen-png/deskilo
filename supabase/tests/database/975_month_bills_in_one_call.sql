-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- The bills of a month in one call: for every person asked the lines and the total preview_invoice answers, nothing for
-- a person who has nothing in the month or belongs to another business, and a person whose bill cannot be computed named
-- as such beside the others. Whoever may not see the bills of others is refused. Rolled back.
begin;
select plan(28);

create function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select ('00000000-0000-4000-8000-00000975' || lpad(n::text, 4, '0'))::uuid
$f$;
-- the answer of a statement run as a signed-in user, or ERR, its code and its detail; a stopped call is an answer too
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when query_canceled or others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  return coalesce(v, 'null');
end $f$;
-- the month as user [n] reads it for the people named
create function pg_temp.month(n int, p_people int[], p_period text default '2026-09') returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.preview_invoices_v1(%L, %L, %L)::text', pg_temp.u(101), p_period,
    (select array_agg(pg_temp.u(p)) from unnest(p_people) p)))
$f$;
-- what the month says of one person, without the id; null when it does not name them
create function pg_temp.said(p_month text, p_person int) returns jsonb language sql immutable as $f$
  select e - 'member_id' from jsonb_array_elements(case when p_month like '{%' then p_month::jsonb -> 'members' end) e
   where e ->> 'member_id' = pg_temp.u(p_person)::text
$f$;
-- the same person's bill as their own page asks it
create function pg_temp.single(p_person int) returns jsonb language sql as $f$
  select pg_temp.run_as(1, format('select public.preview_invoice(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_person), '2026-09'))::jsonb
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'month' || n || '@example.test', '', now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Bills', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"customRoles": true, "priceNegotiations": true}'),
  (pg_temp.u(102), 'Next door', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(5), '{}');
-- the bands a new business starts with give way to one
delete from public.fee_bands where workspace_id in (pg_temp.u(101), pg_temp.u(102));
insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents) values
  (pg_temp.u(101), 0, 100, 3500, 1000), (pg_temp.u(102), 0, 100, 3500, 1000);
insert into public.levels (id, workspace_id, name, price_cents) values (pg_temp.u(301), pg_temp.u(101), 'Upstairs', 700);
-- 1 the owner, 2 a member, 3 reads the finances, 4 issues invoices, 5 the owner next door
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, subscription_pct, overage_policy, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', 0, 'blocked', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', 100, 'blocked', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', 0, 'blocked', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', 0, 'blocked', '2026-01-01'),
  (pg_temp.u(205), pg_temp.u(102), pg_temp.u(5), true, true, 'active', 100, 'blocked', '2026-01-01');
insert into public.members (id, workspace_id, status, subscription_pct, overage_policy, joined_at) values
  (pg_temp.u(211), pg_temp.u(101), 'active', 100, 'payg', '2026-01-01'),     -- a plan, and bookings beyond it
  (pg_temp.u(212), pg_temp.u(101), 'active', 0, 'blocked', '2026-01-01'),    -- a charge
  (pg_temp.u(213), pg_temp.u(101), 'active', 0, 'blocked', '2026-01-01'),    -- a credit
  (pg_temp.u(214), pg_temp.u(101), 'active', 0, 'blocked', '2026-01-01'),    -- nothing
  (pg_temp.u(215), pg_temp.u(101), 'active', 100, 'blocked', '2026-10-05'),  -- a plan that began after the month
  (pg_temp.u(216), pg_temp.u(101), 'active', 0, 'blocked', '2026-01-01'),    -- amounts no bill can hold
  (pg_temp.u(217), pg_temp.u(101), 'active', 0, 'blocked', '2026-01-01'),    -- a fee of their own, no plan
  (pg_temp.u(218), pg_temp.u(101), 'active', 0, 'blocked', '2026-01-01'),    -- a booking of a paid level, no plan
  (pg_temp.u(219), pg_temp.u(101), 'paused', 100, 'blocked', '2026-01-01');  -- a plan, on pause
insert into public.workspace_roles (id, workspace_id, key, permissions) values
  (pg_temp.u(401), pg_temp.u(101), 'reader', array['viewFinances']),
  (pg_temp.u(402), pg_temp.u(101), 'issuer', array['issueInvoices']);
insert into public.workspace_role_members (workspace_id, role_id, member_id) values
  (pg_temp.u(101), pg_temp.u(401), pg_temp.u(203)), (pg_temp.u(101), pg_temp.u(402), pg_temp.u(204));
insert into public.price_negotiations (workspace_id, member_id, fee_cents, valid_from, status) values
  (pg_temp.u(101), pg_temp.u(217), 900, '2026-01-01', 'active');
insert into public.ledger_entries (workspace_id, member_id, kind, category, period, amount_cents, description, vat_percent) values
  (pg_temp.u(101), pg_temp.u(211), 'charge', 'service', '2026-09', 1250, 'Locker', 20),
  (pg_temp.u(101), pg_temp.u(212), 'charge', 'service', '2026-09', 1200, 'Coffee', 10),
  (pg_temp.u(101), pg_temp.u(213), 'credit', 'payment', '2026-09', 500, 'Paid ahead', null),
  (pg_temp.u(101), pg_temp.u(214), 'charge', 'service', '2026-08', 800, 'The month before', 20),
  (pg_temp.u(101), pg_temp.u(216), 'charge', 'service', '2026-09', 2000000000, 'Too much', 20),
  (pg_temp.u(101), pg_temp.u(216), 'charge', 'service', '2026-09', 2000000000, 'Too much again', 20);
-- 50 half-days of a month that includes 44, and one morning upstairs
insert into public.reservations (workspace_id, member_id, starts_at, ends_at, status, space_label)
select pg_temp.u(101), pg_temp.u(211), (d + t) at time zone 'Europe/Paris', (d + t + interval '4 hours') at time zone 'Europe/Paris',
       'completed', 'Desk'
  from generate_series(timestamp '2026-09-01', timestamp '2026-09-25', interval '1 day') d,
       unnest(array[interval '8 hours', interval '13 hours']) t;
insert into public.reservations (workspace_id, member_id, level_id, starts_at, ends_at, status, space_label) values
  (pg_temp.u(101), pg_temp.u(218), pg_temp.u(301), '2026-09-30 08:00+02', '2026-09-30 11:00+02', 'completed', 'Upstairs');

select set_config('t.month', pg_temp.month(1, array[211, 212, 213, 214, 215, 216, 217, 218, 219, 205]), true);

-- 1-9. the same bill as preview_invoice, for each kind of person
select is(pg_temp.said(current_setting('t.month'), 211), pg_temp.single(211), 'a plan: the lines and the total of the single preview');
select is((select string_agg(l ->> 'kind', ',') from jsonb_array_elements(pg_temp.said(current_setting('t.month'), 211) -> 'lines') l),
  'subscription,overage,service', 'and they are the fee, the half-days beyond it and the charge');
select is(pg_temp.said(current_setting('t.month'), 212), pg_temp.single(212), 'a charge: the same');
select is(pg_temp.said(current_setting('t.month'), 212) ->> 'total_cents', '1200', 'and it is the charge');
select is(pg_temp.single(213), '{"lines": [], "total_cents": 0}'::jsonb, 'a credit alone is no bill: it stays on the account');
select ok(pg_temp.said(current_setting('t.month'), 213) is null, 'and the month leaves the person out');
select is(pg_temp.said(current_setting('t.month'), 217), pg_temp.single(217), 'a fee of their own without a plan: the same');
select is(pg_temp.said(current_setting('t.month'), 218), pg_temp.single(218), 'a booking without a plan: the same');
select is(pg_temp.said(current_setting('t.month'), 218) ->> 'total_cents', '700', 'and it is the price of the level');

-- 10-14. nothing in the month: the single preview is empty, and the month does not name the person
select is(pg_temp.single(214), '{"lines": [], "total_cents": 0}'::jsonb, 'nothing: the single preview is empty');
select ok(pg_temp.said(current_setting('t.month'), 214) is null, 'nothing: the month leaves the person out');
select ok(pg_temp.single(215) -> 'lines' = '[]' and pg_temp.said(current_setting('t.month'), 215) is null, 'a plan that began after the month: left out');
select is(pg_temp.said(current_setting('t.month'), 219), pg_temp.single(219), 'a plan paused since: still billed for the month, the same');
select ok(pg_temp.said(current_setting('t.month'), 205) is null, 'a person of another business: left out');

-- 15-16. one bill that cannot be computed
select is(pg_temp.said(current_setting('t.month'), 216), '{"failed": true}'::jsonb, 'a bill that cannot be computed is named as failed');
select is((select count(*)::int from jsonb_array_elements(case when current_setting('t.month') like '{%' then current_setting('t.month')::jsonb -> 'members' end)), 6, 'and sinks nobody else''s: 211, 212, 217, 218 and 219 are there');

-- 17-21. who may
select is(pg_temp.month(2, array[202]), 'ERR DKN01', 'a member without the right is refused, also for their own bill');
select is(pg_temp.month(5, array[211]), 'ERR DKN01', 'a person of another business is refused');
select is(pg_temp.said(pg_temp.month(3, array[212]), 212) ->> 'total_cents', '1200', 'who may see the finances reads the month');
select is(pg_temp.said(pg_temp.month(4, array[212]), 212) ->> 'total_cents', '1200', 'who may issue invoices reads the month');
select ok(coalesce(not has_function_privilege('anon', to_regprocedure('public.preview_invoices_v1(uuid,text,uuid[])'), 'execute'), false), 'nobody signed out may ask');

-- 22-25. what may be asked
select is(pg_temp.month(1, array[212], '2026-13'), 'ERR DKG11 {"field": "period", "reason": "not_a_month"}', 'a period that is no month is refused');
select is(pg_temp.run_as(1, format('select public.preview_invoices_v1(%L, %L, (select array_agg(gen_random_uuid()) from generate_series(1, 101)))::text', pg_temp.u(101), '2026-09')),
  'ERR DKG11 {"field": "member_ids", "reason": "too_many"}', 'more than 100 people are refused');
select is(pg_temp.month(1, null), '{"left": [], "members": []}', 'nobody asked, nobody answered');
select is((select count(*)::int from regexp_matches(pg_temp.month(1, array[212, 212]), 'member_id', 'g')), 1, 'a person named twice is answered once');

-- 26-28. what is computed: with every computation broken, whoever may have something fails, whoever has nothing is spared,
-- and only the time limit ends the call
create function pg_temp.break_bills(p_code text) returns void language plpgsql as $f$
begin
  execute format($q$create or replace function public.invoice_lines_for(p_member_id uuid, p_period text) returns jsonb
    language plpgsql stable security definer set search_path = public as $b$
    begin raise exception 'stopped' using errcode = %L; end $b$ $q$, p_code);
end $f$;
do $$ begin perform pg_temp.break_bills('22003'); end $$;
select set_config('t.month', pg_temp.month(1, array[211, 212, 213, 214, 216, 217, 218]), true);
select is((select count(*)::int from jsonb_array_elements(case when current_setting('t.month') like '{%' then current_setting('t.month')::jsonb -> 'members' end) e where e -> 'failed' = 'true'), 6,
  'whoever may have something is computed');
select ok(current_setting('t.month') like '{%' and pg_temp.said(current_setting('t.month'), 214) is null, 'who has nothing is not');
do $$ begin perform pg_temp.break_bills('57014'); end $$;
select is(pg_temp.month(1, array[211, 212]), 'ERR 57014', 'a call stopped by the time limit ends, and is no answer');

select * from finish();
rollback;
