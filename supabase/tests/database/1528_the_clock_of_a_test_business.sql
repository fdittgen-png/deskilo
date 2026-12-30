-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1528: a test business stands on a date its owner chose. The time itself, who may, what is refused, the days with their jobs,
-- going back, the numbers and the closed period, the header of the app. Rolled back.
begin;
select no_plan();
create function pg_temp.u(n int) returns uuid language sql immutable as $f$ select ('15210000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $f$;
-- what a person gets from a call, or the code of its refusal; 0 is the server itself
create function pg_temp.as_(p_user int, p_sql text, p_more jsonb default '{}') returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', case when p_user > 0 then (jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2') || p_more)::text else '' end, true);
  if p_user > 0 then execute 'set local role authenticated'; end if;
  begin execute p_sql into v;
  exception when others then get stacked diagnostics d = pg_exception_detail; v := 'ERR ' || sqlstate || coalesce(' ' || (case when d like '{%' then d::jsonb ->> 'reason' end), ''); end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'clock-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 6) n;
insert into public.workspaces (id, name, environment, country_code, currency_code, timezone, created_by, street, city, postal_code, vat_regime, vat_id, legal_id, vat_regime_confirmed_at, billing_rules, feature_flags)
select pg_temp.u(100 + n), 'Clock ' || n, case when n = 3 then 'prod' else 'dev' end, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '1 Synthetic Street', 'Capital', '1000', 'vat_registered', 'FR123456789', 'REG-FR', now(),
  '{"subscription_advance_days": 0, "usage_auto": false}',
  '{"systemDate": true, "invoicing": true, "moneyTab": true, "subscriptionInvoices": true, "expenses": true, "scheduledExpenses": true, "services": true}'
  from generate_series(1, 4) n;
update public.workspaces set vat_regime_confirmed_at = now() where id in (select pg_temp.u(100 + n) from generate_series(1, 4) n);
insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from)
select pg_temp.u(100 + n), 'Synthetic standard', 20, 'S', true, true, '2000-01-01' from generate_series(1, 4) n on conflict do nothing;
delete from public.fee_bands where workspace_id = pg_temp.u(101);
insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents) values (pg_temp.u(101), 0, 100, 4000, 1000);
update public.profiles set first_name = 'Synthetic', last_name = 'Person ' || right(id::text, 2), country_code = 'FR', street = '2 Synthetic Street', city = 'Capital', postal_code = '1000', legal_id = 'REG-CUSTOMER'
 where id in (select pg_temp.u(n) from generate_series(1, 6) n);
-- 1 the owner everywhere, 2 a customer, 3 a co-owner, 4 an administrator, 5 the platform owner, 6 nobody here
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, co_owner, status, subscription_pct, overage_policy, joined_at, customer_capacity)
select pg_temp.u(200 + 10 * w + n), pg_temp.u(100 + w), pg_temp.u(n), n = 1, n in (1, 4), case when n = 3 then 'active' else 'none' end, 'active', case when n = 2 then 100 else 0 end, 'blocked', '2020-01-01',
       case when n = 2 then 'business' end
  from generate_series(1, 4) w, generate_series(1, 4) n where w = 1 or n = 1;
insert into public.platform_admins (user_id) values (pg_temp.u(5));
create function pg_temp.rev(w int) returns bigint language sql as $f$ select coalesce((select revision from public.workspace_clocks where workspace_id = pg_temp.u(100 + w)), 0) $f$;
create function pg_temp.set_(p_user int, w int, p_local text, p_more text default '') returns text language sql as $f$
  select pg_temp.as_(p_user, format('select ''ok'' from public.set_workspace_clock_v1(%L, %L, %s%s) x where x is not null', pg_temp.u(100 + w), p_local, pg_temp.rev(w), p_more)) $f$;
create function pg_temp.run_(p_user int, w int) returns text language sql as $f$
  select pg_temp.as_(p_user, format('select (x ->> ''days_left'') || coalesce('' '' || (x -> ''stopped'' ->> ''job''), '''') from public.workspace_day_run_v1(%L) x', pg_temp.u(100 + w))) $f$;
create function pg_temp.local_(w int) returns text language sql as $f$ select to_char(public.business_now(pg_temp.u(100 + w)) at time zone 'Europe/Paris', 'YYYY-MM-DD HH24:MI') $f$;

-- ── nobody has a date: exactly the server's time, and a memory of nothing ──
select is(public.business_now(pg_temp.u(101)), now(), 'without a chosen date a business has the time of the server');
select is(current_setting('deskilo.clock', true), '-', 'and that nobody has one is remembered');
select is(provolatile::text, 's', 'the time of a business is asked in a stable function') from pg_proc where proname = 'business_now';
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prosrc ~* 'set_config\s*\(\s*[^''\s]'), 0, 'no function of the app writes a setting whose name a caller gives');
select is((select string_agg(proname, ' ' order by proname collate "C") from pg_proc p where p.pronamespace = 'public'::regnamespace and prosrc like '%set_config(''deskilo.clock''%'
             and has_function_privilege('authenticated', p.oid, 'execute')), 'reset_workspace_clock_v1 set_workspace_clock_v1', 'of what a person may call only the two that change the date touch the memory, to empty it');
select ok(not has_function_privilege('authenticated', 'public.business_clock_remember(uuid, timestamptz)', 'execute')
      and not has_function_privilege('anon', 'public.business_now(uuid)', 'execute'), 'nobody can write into it, and without a sign-in nobody asks');

-- ── who may, and what is refused ──
select is(pg_temp.set_(3, 1, '2027-01-31T16:30'), 'ERR DKN01', 'a co-owner chooses no date');
select is(pg_temp.set_(4, 1, '2027-01-31T16:30'), 'ERR DKN01', 'an administrator neither');
select is(pg_temp.set_(6, 1, '2027-01-31T16:30'), 'ERR DKN01', 'nor a stranger');
select is(pg_temp.set_(1, 3, '2027-01-31T16:30'), 'ERR DKT02 real', 'a real business has none, for its owner');
select is(pg_temp.set_(5, 3, '2027-01-31T16:30'), 'ERR DKT02 real', 'and for the platform owner');
select is(pg_temp.as_(0, format('insert into public.workspace_clocks (workspace_id, chosen_at, stands_at) values (%L, now(), now()) returning ''in''', pg_temp.u(103))), 'ERR DKT02 real', 'a direct write of the server is stopped too');
select is(pg_temp.as_(0, format('insert into public.workspace_clocks (workspace_id, chosen_at, stands_at) values (%L, now(), now()) returning ''in''', pg_temp.u(101))), 'ERR DKN01', 'also for a test business, when nobody stands behind it');
update public.workspaces set environment = 'dev' where id = pg_temp.u(103);
select is(pg_temp.set_(1, 3, '2027-01-31T16:30'), 'ERR DKT02 was_real', 'once real and now a test: refused');
update public.workspaces set feature_flags = feature_flags || '{"systemDate": false}' where id = pg_temp.u(104);
select is(pg_temp.set_(1, 4, '2027-01-31T16:30'), 'ERR DKT02 switched_off', 'without the function no date');
select is(pg_temp.as_(1, format('select 1 from public.set_workspace_clock_v1(%L, ''2027-01-31T16:30'', 7)', pg_temp.u(101))), 'ERR DKT03', 'a change that saw another date is refused');

-- ── the clocks change ──
select is(pg_temp.set_(1, 1, '2027-03-28T02:30'), 'ERR DKT04 missing', 'half past two of the night in March does not exist');
select is(pg_temp.set_(1, 1, '2027-10-31T02:30'), 'ERR DKT04 twice', 'half past two of the night in October comes twice');
select is(public.workspace_local_moment(pg_temp.u(101), '2027-10-31T02:30', 'second') - public.workspace_local_moment(pg_temp.u(101), '2027-10-31T02:30', 'first'), interval '1 hour', 'and the two are an hour apart');
select is(pg_temp.set_(1, 1, 'infinity'), 'ERR DKT04 no_date', 'without an end is no date');

-- ── three businesses in one transaction; the days before the chosen one ──
create function pg_temp.today_(w int) returns date language sql as $f$ select public.workspace_today(pg_temp.u(100 + w)) $f$;
select is(pg_temp.set_(1, 1, '2026-06-01T09:00'), 'ok', 'the owner goes back: no day is run');
select is(pg_temp.local_(1), '2026-06-01 09:00', 'and stands there at once');
select is((select count(*)::int from public.workspace_clock_days), 0, 'nothing ran again');
select is(pg_temp.set_(5, 1, '2026-06-03T16:30'), 'ok', 'the platform owner goes on by two days');
select is(pg_temp.local_(1), '2026-06-01 09:00', 'the business waits where it was');
select is(pg_temp.run_(1, 1) || ' ' || pg_temp.local_(1), '1 2026-06-02 16:30', 'one call is one day');
select is(pg_temp.run_(5, 1) || ' ' || pg_temp.local_(1), '0 2026-06-03 16:30', 'the last call arrives, for the platform owner too');
select is(pg_temp.run_(1, 1) || ' ' || (select count(*) from public.workspace_clock_days), '0 8', 'one more does nothing: four jobs for each of two days');
select is((select string_agg(job, ' ' order by place) from public.workspace_clock_days where day = '2026-06-02'), 'deskilo-payment-reminders deskilo-expense-schedules deskilo-member-terms deskilo-billing-invoices', 'in the order of the scheduler');
select is((select array[public.workspace_today(pg_temp.u(101)), public.workspace_today(pg_temp.u(102)), public.workspace_today(pg_temp.u(104))]),
  array['2026-06-03'::date, (now() at time zone 'Europe/Paris')::date, (now() at time zone 'Europe/Paris')::date], 'one transaction, three businesses: only the one has its day');
select is(public.business_now(pg_temp.u(102)), now(), 'the others have the time of the server to the last digit');
select is(count(distinct public.business_now(pg_temp.u(101)))::int, 1, 'ten thousand rows of one query have one time') from generate_series(1, 10000);
select is(pg_temp.as_(2, format('select public.workspace_clock_v1(%L) ->> ''may_change''', pg_temp.u(101))), 'false', 'a member reads the clock and may not change it');
select is(pg_temp.as_(6, format('select public.workspace_clock_v1(%L)', pg_temp.u(101))), 'ERR DKN01', 'a stranger does not read it');
select is(pg_temp.as_(4, format('select public.workspace_clock_days_v1(%L)', pg_temp.u(101))), 'ERR DKN01', 'the days are for the owner');

-- ── a month begins: one invoice, one expense, each once; it stops, and goes on ──
insert into public.billing_runs (workspace_id, looked_through, started_on, advance_days) values (pg_temp.u(101), '2026-06-03', '2026-06-03', 0)
  on conflict (workspace_id) do update set looked_through = excluded.looked_through;
select is(pg_temp.set_(1, 1, '2026-06-28T10:00') || pg_temp.set_(1, 1, '2026-06-03T10:00'), 'okok', 'a wish is changed before it is reached');
do $$ begin perform pg_temp.set_(1, 1, '2027-01-28T10:00'); perform pg_temp.as_(1, format('select public.reset_workspace_clock_v1(%L, %s)', pg_temp.u(101), pg_temp.rev(1))); end $$;
select is(public.business_now(pg_temp.u(101)), now(), 'real time is back at once');
select is(pg_temp.set_(1, 1, '2026-05-28T16:30'), 'ok', 'back to the end of May');
insert into public.expense_schedules (id, workspace_id, member_id, title, description, amount_cents, unit, every, starts_on, anchor_on, next_due, status)
values (pg_temp.u(301), pg_temp.u(101), pg_temp.u(211), 'Synthetic rent', '', 5000, 'month', 1, '2026-06-01', '2026-06-01', '2026-06-01', 'active');
create function pg_temp.made() returns text language sql as $f$
  select (select count(*) from public.invoices where member_id = pg_temp.u(212) and kind = 'subscription') || '/' || (select count(*) from public.expense_occurrences where schedule_id = pg_temp.u(301)) $f$;
select is(pg_temp.set_(1, 1, '2026-06-02T16:30'), 'ok', 'five days on');
select is(pg_temp.run_(1, 1) || pg_temp.run_(1, 1) || pg_temp.run_(1, 1) || ' ' || pg_temp.made(), '432 0/0', 'three days: nothing is due yet');
create function pg_temp.breaks() returns trigger language plpgsql as $f$ begin raise exception 'synthetic' using errcode = 'DKX99'; end $f$;
create trigger synthetic_breaks before insert or update on public.billing_runs for each row execute function pg_temp.breaks();
select is(pg_temp.run_(1, 1) || ' ' || pg_temp.made() || ' ' || pg_temp.local_(1), '2 deskilo-billing-invoices 0/0 2026-05-31 16:30', 'the job that breaks stops the day: it stays before, with nothing of it');
select is((select string_agg(outcome || coalesce(' ' || code, ''), ', ' order by place) from public.workspace_clock_days where day = '2026-06-01'), 'taken_back, taken_back, taken_back, failed DKX99', 'and the record says which and why');
drop trigger synthetic_breaks on public.billing_runs;
select is(pg_temp.run_(1, 1) || ' ' || pg_temp.made(), '1 1/1', 'repaired, the same call makes the day: one invoice, one expense');
select is((select max(tries) || ' ' || count(*) from public.workspace_clock_days where day = '2026-06-01' and outcome = 'done'), '2 4', 'tried twice, done once');
select is(pg_temp.run_(1, 1) || ' ' || pg_temp.made(), '0 1/1', 'the next day adds nothing');
select is(pg_temp.set_(1, 1, '2026-05-28T16:30') || pg_temp.set_(1, 1, '2026-06-02T16:30') || pg_temp.run_(1, 1) || pg_temp.run_(1, 1) || pg_temp.run_(1, 1) || pg_temp.run_(1, 1) || pg_temp.run_(1, 1) || ' ' || pg_temp.made(),
  'okok43210 1/1', 'the same days again: nothing comes twice');
select is((select r.looked_through::text from public.billing_runs r where r.workspace_id = pg_temp.u(101)), '2026-06-02', 'the invoices looked again up to the day reached');

-- ── the numbers, and a closed month ──
delete from public.number_sequences where workspace_id = pg_temp.u(101) and journal = 'invoice';
insert into public.number_sequences (workspace_id, journal, prefix, date_part, reset, period_key, next_value) values (pg_temp.u(101), 'invoice', 'I-', 'year', 'yearly', '2027', 12);
select is(public.next_document_number(pg_temp.u(101), 'invoice'), 'I-2027-0012', 'after 2027 a number of 2026 goes on in 2027: it is free');
insert into public.number_sequences (workspace_id, journal, prefix, date_part, reset, period_key, next_value) values (pg_temp.u(102), 'invoice', 'I-', 'year', 'yearly', '2999', 12)
  on conflict (workspace_id, journal) do update set prefix = 'I-', date_part = 'year', reset = 'yearly', period_key = '2999', next_value = 12;
select is(public.next_document_number(pg_temp.u(102), 'invoice'), 'I-' || to_char(now() at time zone 'Europe/Paris', 'YYYY') || '-0012', 'a business that never had a date counts as before');
insert into public.book_periods (workspace_id, period_from, period_to, reason, closed_by_member_id)
select pg_temp.u(100 + w), date_trunc('month', pg_temp.today_(w))::date, (date_trunc('month', pg_temp.today_(w)) + interval '1 month - 1 day')::date, 'owner', pg_temp.u(201 + 10 * w) from generate_series(1, 2) w;
create function pg_temp.book_(w int) returns text language sql as $f$
  select pg_temp.as_(0, format('insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status) values (%L, ''payment'', ''created'', %L, %L, jsonb_build_object(''paid_on'', %L, ''amount_cents'', 100), ''pending'') returning ''in''', pg_temp.u(100 + w), pg_temp.u(201 + 10 * w), pg_temp.u(201 + 10 * w), pg_temp.today_(w))) $f$;
select is(pg_temp.book_(1), 'ERR DKB08', 'a closed month stays closed for the chosen today');
select is(pg_temp.book_(2), 'in', 'and open to today for a business that never had a date');

-- ── nothing leaves the house ──
select is(pg_temp.as_(0, format('insert into public.counter_tse_connections (workspace_id, tss_id, environment) values (%L, gen_random_uuid(), ''live'') returning ''in''', pg_temp.u(101))), 'ERR DKT05 live_tse', 'no live signing unit with a chosen date');
insert into public.counter_tse_connections (workspace_id, tss_id, environment) values (pg_temp.u(102), gen_random_uuid(), 'live');
select is(pg_temp.set_(1, 2, '2027-01-31T16:30'), 'ERR DKT02 live_tse', 'and no date with a live signing unit');
select throws_ok(format('select public.refuse_outside_with_chosen_date(%L, ''accounting'')', pg_temp.u(101)), 'DKT05', null, 'nothing goes to accounting');
select is((select count(*)::int from pg_proc where pronamespace = 'public'::regnamespace and proname in ('record_accounting_delivery', 'claim_hmrc_submission_v2', 'counter_tse_connect_v1') and prosrc like '%refuse_outside_with_chosen_date%'), 3, 'the three ways out ask');

-- ── the header of the app only refuses ──
create function pg_temp.header_(p_user int, p_header text, p_method text default 'POST', p_path text default '/rpc/x') returns text language sql as $f$
  select set_config('request.headers', p_header, true), set_config('request.method', p_method, true), set_config('request.path', p_path, true);
  select pg_temp.as_(p_user, 'select coalesce(public.mcp_pre_request()::text, '''') || ''through''') $f$;
create function pg_temp.saw(p_revision bigint) returns text language sql as $f$ select jsonb_build_object('x-deskilo-clock', pg_temp.u(101) || ':' || p_revision)::text $f$;
select is(pg_temp.header_(2, '{}'), 'through', 'an app that says nothing goes through');
select is(pg_temp.header_(2, pg_temp.saw(pg_temp.rev(1))), 'through', 'who saw the date of now goes through');
select is(pg_temp.header_(2, pg_temp.saw(pg_temp.rev(1) - 1)), 'ERR PGRST', 'who saw an older one is refused');
select is(pg_temp.header_(2, pg_temp.saw(1), 'GET'), 'through', 'reading goes on');
select is(pg_temp.header_(2, pg_temp.saw(1), 'POST', '/rpc/workspace_clock_v1'), 'through', 'and asking for the date');

-- ── a clock that runs on ──
do $$ begin perform pg_temp.header_(0, '{}'); end $$;
select is(pg_temp.set_(1, 1, '2026-08-10T23:50', ', true'), 'ok', 'it is to run on from ten to midnight');
do $$ begin for i in 1 .. 80 loop exit when pg_temp.run_(1, 1) like '0%'; end loop; end $$;
select is(pg_temp.local_(1), '2026-08-10 23:50', 'it arrived');
create function pg_temp.passes(p_time interval) returns void language sql as $f$
  update public.workspace_clocks set moved_at = moved_at - p_time where workspace_id = pg_temp.u(101); select set_config('deskilo.clock', '', true); $f$;
do $$ begin perform pg_temp.passes('5 minutes'); end $$;
select is(pg_temp.local_(1), '2026-08-10 23:55', 'five real minutes are five of its own');
do $$ begin perform pg_temp.passes('12 minutes'); end $$;
select is(pg_temp.local_(1), '2026-08-10 23:59', 'it does not enter a day whose jobs have not run');
select is(public.workspace_clock_days_tick(), 1, 'the run of every minute takes it over midnight');
select is(pg_temp.local_(1) || ' ' || (select count(*) from public.workspace_clock_days where day = '2026-08-11' and outcome = 'done'), '2026-08-11 00:07 4', 'to where a clock would stand, with the jobs of the new day');
select is(public.workspace_clock_days_tick(), 0, 'and then rests');

-- ── who may go back, and who may no longer ──
create function pg_temp.reset_(p_user int, w int, p_more jsonb default '{}') returns text language sql as $f$
  select pg_temp.as_(p_user, format('select ''ok'' from public.reset_workspace_clock_v1(%L, %s) x where x is not null', pg_temp.u(100 + w), pg_temp.rev(w)), p_more) $f$;
select is(pg_temp.reset_(n, 1), 'ERR DKN01', who || ' does not go back to real time') from (values (3, 'a co-owner'), (4, 'an administrator'), (2, 'a member'), (6, 'a stranger')) v(n, who);
insert into public.members (id, workspace_id, user_id, co_owner, status, joined_at) values (pg_temp.u(233), pg_temp.u(103), pg_temp.u(3), 'active', 'active', '2020-01-01');
select ok(pg_temp.set_(3, 3, '2027-01-31T16:30') like 'ERR DK%', 'a co-owner of a business that was real gets no date');
update public.workspaces set environment = 'prod' where id = pg_temp.u(104);
insert into public.members (id, workspace_id, user_id, co_owner, status, joined_at) values (pg_temp.u(243), pg_temp.u(104), pg_temp.u(3), 'active', 'active', '2020-01-01');
select ok(pg_temp.set_(3, 4, '2027-01-31T16:30') like 'ERR DK%', 'nor one of a real business');
-- an assistant acts with the sign-in of the owner or the platform owner, and its token says so
select ok(pg_temp.as_(n, format('select ''ok'' from public.set_workspace_clock_v1(%L, ''2027-01-31T16:30'', %s) x', pg_temp.u(100 + w), pg_temp.rev(w)), '{"client_id": "synthetic"}') like 'ERR DK%', 'an assistant of person ' || n || ' chooses no date in business ' || w)
  from (values (1), (5)) p(n), (values (1), (4)) b(w);
select is(pg_temp.reset_(n, 1, '{"client_id": "synthetic"}'), 'ERR DKN01', 'nor does the one of person ' || n || ' go back') from (values (1), (5)) p(n);
savepoint lost;
update public.members set co_owner = 'none', is_owner = true where id = pg_temp.u(213);
update public.members set is_owner = false where id = pg_temp.u(211);
select is(pg_temp.reset_(1, 1) || ' ' || pg_temp.set_(1, 1, '2026-08-12T10:00'), 'ERR DKN01 ERR DKN01', 'who is no longer the owner is refused at the very next call');
delete from public.platform_admins where user_id = pg_temp.u(5);
select is(pg_temp.reset_(5, 1) || ' ' || pg_temp.set_(5, 1, '2026-08-12T10:00'), 'ERR DKN01 ERR DKN01', 'and so is who no longer is the platform owner');
select is(pg_temp.reset_(3, 1), 'ok', 'the new owner goes back');
rollback to savepoint lost;

-- ── back to real time, a test for good, and the record of it ──
select is(pg_temp.as_(1, format('select x ->> ''stays_test'' from public.reset_workspace_clock_v1(%L, %s) x', pg_temp.u(101), pg_temp.rev(1))), 'true', 'real time again, and the mark stays');
select is(public.business_now(pg_temp.u(101)), now(), 'the time of the server');
select is(pg_temp.as_(0, format('update public.workspaces set environment = ''prod'' where id = %L returning ''real''', pg_temp.u(101))), 'ERR DKT02 stays_test', 'it never becomes real, whoever writes it');
select is(pg_temp.as_(0, format('delete from public.workspace_clocks where workspace_id = %L returning ''gone''', pg_temp.u(101))), 'ERR DKT02 mark_stays', 'nobody takes the mark away');
select is(pg_temp.as_(0, 'update public.workspace_clock_changes set changed_at = now() returning ''changed'''), 'ERR DKT02 history_stays', 'nor rewrites who chose what');
select ok((select count(*) from public.workspace_clock_changes where workspace_id = pg_temp.u(101) and changed_by is not null and changed_at >= now()) >= 8, 'every choice is written down, with its person and the real time');
insert into public.workspaces (id, name, environment, country_code, currency_code, timezone, created_by) values (pg_temp.u(105), 'Clock 5', 'dev', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1));
insert into public.workspace_clocks (workspace_id) values (pg_temp.u(105));
insert into public.workspace_clock_changes (workspace_id, revision) values (pg_temp.u(105), 1);
select is(pg_temp.as_(0, format('delete from public.workspaces where id = %L returning ''gone''', pg_temp.u(105))), 'gone', 'a business with the mark and its record can still be deleted whole');
select * from finish();
rollback;
