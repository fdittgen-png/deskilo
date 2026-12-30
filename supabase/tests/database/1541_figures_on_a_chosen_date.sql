-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1541: what the figures, the overviews and the waiting lists say for a business on a chosen date, beside one in real time. That each
-- figure is the one of a business that lived through those days is compared in 1530 and 1539; here stands what those cannot show: two
-- dates in one answer, a date that goes back, and a day that stopped and is run again. Rolled back.
begin;
select no_plan();
create function pg_temp.u(n int) returns uuid language sql immutable as $f$ select ('15410000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $f$;
-- one call as the owner of both
create function pg_temp.says(p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  begin execute p_sql into v; exception when others then v := 'ERR ' || sqlstate || ' ' || sqlerrm; end;
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'figures-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 2) n;
-- 1 stands on a chosen date, 2 has real time
insert into public.workspaces (id, name, environment, country_code, currency_code, timezone, created_by, booking_rules, feature_flags)
select pg_temp.u(100 + n), 'Figures ' || n, 'dev', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"open_weekdays": [1, 2, 3, 4, 5]}',
  '{"systemDate": true, "setupGuide": true, "workspaceOverview": true, "workspaceStatus": true, "invoicing": true, "moneyTab": true, "expenses": true, "scheduledExpenses": true, "sessions": true, "services": true, "subscriptionInvoices": true, "accountingBook": true, "purchases": true, "stockManagement": true, "standaloneInvoicing": true}' from generate_series(1, 2) n;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) select pg_temp.u(200 + 10 * w + n), pg_temp.u(100 + w), pg_temp.u(n), n = 1, n = 1, 'active' from generate_series(1, 2) w, generate_series(1, 2) n;
insert into public.levels (id, workspace_id, name, sort_order) select pg_temp.u(300 + w), pg_temp.u(100 + w), 'Ground', 0 from generate_series(1, 2) w;
insert into public.offices (id, workspace_id, level_id, name, color, x, y, w, h) select pg_temp.u(310 + w), pg_temp.u(100 + w), pg_temp.u(300 + w), 'Room', 1, 0, 0, 10, 10 from generate_series(1, 2) w;
insert into public.desks (id, workspace_id, office_id, name, x, y, w, h) select pg_temp.u(320 + w), pg_temp.u(100 + w), pg_temp.u(310 + w), 'Table', 1, 1, 4, 2 from generate_series(1, 2) w;
insert into public.seats (id, workspace_id, desk_id, name, x, y, orientation, chair, amenities) select pg_temp.u(330 + w), pg_temp.u(100 + w), pg_temp.u(320 + w), 'S1', 1, 1, 'n', '', '{}' from generate_series(1, 2) w;
create function pg_temp.stands(p_at timestamptz) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  insert into public.workspace_clocks as c (workspace_id, chosen_at, stands_at, set_by) values (pg_temp.u(101), p_at, p_at, pg_temp.u(1))
    on conflict (workspace_id) do update set chosen_at = excluded.chosen_at, stands_at = excluded.stands_at, set_at = clock_timestamp();
  perform set_config('deskilo.clock', '', true), set_config('request.jwt.claims', '', true);
end $f$;
select pg_temp.stands('2031-03-10 09:00+01');

-- ── two dates in one answer ──
select is(pg_temp.says(format('select string_agg(distinct x ->> ''day'', '' '' order by x ->> ''day'' desc) from jsonb_path_query(public.my_businesses_summary_v1(), ''$.** ? (@.workspace_id != null)'') x where x ->> ''workspace_id'' in (%L, %L)', pg_temp.u(101), pg_temp.u(102))),
  '2031-03-10 ' || (now() at time zone 'Europe/Paris')::date, 'in the overview of a person each business has its own day');
select is(pg_temp.says(format('select (public.kpi_overdue_receivables(%L, ''2031-03'', ''2031-03'') ->> ''computed_at'')::timestamptz::date || '' '' || ((public.kpi_overdue_receivables(%L, ''2031-03'', ''2031-03'') ->> ''computed_at'')::timestamptz = now())', pg_temp.u(101), pg_temp.u(102))),
  '2031-03-10 true', 'a figure says as of when it is, by the date of its business');

-- ── a date that goes back ──
update public.seats set blocked_from = '2031-04-01' where id = pg_temp.u(331);
update public.workspaces set booking_rules = '{"open_weekdays": [1, 2, 3]}' where id = pg_temp.u(101);
select pg_temp.stands('2031-01-15 09:00+01');
select lives_ok(format('update public.seats set blocked_from = ''2031-02-01'' where id = %L', pg_temp.u(331)), 'back in January the seat can be saved');
select lives_ok(format('update public.workspaces set booking_rules = ''{"open_weekdays": [1, 2]}'' where id = %L', pg_temp.u(101)), 'and the opening hours');
select is((select string_agg(coalesce((upper(valid) at time zone 'Europe/Paris')::date::text, 'open'), ' ' order by lower(valid)) from public.seat_history where seat_id = pg_temp.u(331)), '2031-01-15 open', 'what was kept for later days has given way');
update public.seats set blocked_from = '2031-02-01' where id = pg_temp.u(332);
select ok((select bool_and(lower(valid) = now()) from public.seat_history where seat_id = pg_temp.u(332)), 'the seat of the business in real time keeps the time of the server');

-- ── examples, templates, requests and notes ──
select ok(pg_temp.says(format('select public.create_sample_data(%L, gen_random_uuid())', pg_temp.u(101))) not like 'ERR%', 'a business on a chosen date gets its examples');
select ok((select count(*) > 0 and bool_and(starts_at between '2030-11-01' and '2031-04-01') from public.reservations where workspace_id = pg_temp.u(101)), 'around the chosen day');
insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status, created_at)
select pg_temp.u(400 + w), pg_temp.u(100 + w), 'member_join', 'submitted', pg_temp.u(202 + 10 * w), pg_temp.u(202 + 10 * w), '{}', 'pending', public.business_now(pg_temp.u(100 + w)) - make_interval(days => 6) from generate_series(1, 2) w;
select pg_temp.says(format('select public.sweep_pending_events(%L)::text', pg_temp.u(100 + w))) from generate_series(1, 2) w;
select is((select string_agg(status, ' ' order by id) from public.events where id in (pg_temp.u(401), pg_temp.u(402))), 'pending pending', 'a request of six days waits in both');
select pg_temp.stands('2031-01-17 09:00+01');
select pg_temp.says(format('select public.sweep_pending_events(%L)::text', pg_temp.u(100 + w))) from generate_series(1, 2) w;
select is((select string_agg((status <> 'pending')::text, ' ' order by id) from public.events where id in (pg_temp.u(401), pg_temp.u(402))), 'true false', 'two chosen days later that of the test business is settled, the other still waits');
select ok(not exists (select 1 from information_schema.column_privileges where table_schema = 'public' and column_name = 'happened_at' and privilege_type in ('INSERT', 'UPDATE') and grantee in ('anon', 'authenticated')), 'no app writes when a row happened');

-- ── a day that stops ──
insert into public.expense_schedules (workspace_id, member_id, title, description, amount_cents, unit, every, starts_on, anchor_on, next_due, status)
values (pg_temp.u(101), pg_temp.u(211), 'Synthetic rent', '', 5000, 'month', 1, '2031-01-19', '2031-01-19', '2031-01-19', 'active');
create function pg_temp.breaks() returns trigger language plpgsql as $f$ begin raise exception 'a planned failure' using errcode = 'DKG07'; end $f$;
create trigger breaks before insert on public.expense_occurrences for each row execute function pg_temp.breaks();
-- what concerns one person is written down and tried again each night, as in a real business; here the job itself cannot go on
create trigger breaks before insert on public.billing_refusals for each row when (new.member_id is not null and new.kind = 'expense_schedule') execute function pg_temp.breaks();
select matches(pg_temp.says(format('select public.set_workspace_clock_v1(%L, ''2031-01-20T09:00'', (select revision from public.workspace_clocks where workspace_id = %1$L))::text', pg_temp.u(101))), '"days_left": 3', 'three days are to be run through');
create function pg_temp.runs() returns jsonb language plpgsql as $f$
declare v jsonb;
begin
  for i in 1 .. 5 loop
    v := pg_temp.says(format('select public.workspace_day_run_v1(%L)::text', pg_temp.u(101)))::jsonb;
    exit when v ->> 'stopped' is not null or (v ->> 'days_left')::int = 0;
  end loop;
  return v;
end $f$;
select is((select jsonb_build_object('job', r -> 'stopped' -> 'job', 'day', r -> 'stopped' -> 'day', 'own', coalesce(r -> 'stopped' ->> 'reason', r -> 'stopped' ->> 'code')) from pg_temp.runs() r),
  '{"job": "deskilo-expense-schedules", "day": "2031-01-19", "own": "DKG07"}', 'the job of the day that stopped is named with its own refusal');
drop trigger breaks on public.expense_occurrences;
drop trigger breaks on public.billing_refusals;
select is(pg_temp.runs() -> 'stopped', 'null'::jsonb, 'once the cause is gone the days run through');
select is((select string_agg(due_on::text, ' ') from public.expense_occurrences where workspace_id = pg_temp.u(101)), '2031-01-19', 'and the rent is there once');
select * from finish();
rollback;
