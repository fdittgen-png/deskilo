-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1539: the same eight days of bookings and classes in two test businesses, as 1530 does it with money: the first on a server that really
-- is on those days and whose jobs run as the scheduler starts them, the second on a chosen date with days that are run through. In the
-- end every table of the two is compared, and each step must have written its rows. Rolled back.
begin;
select no_plan();
-- The notices need an address to be handed over to; this one is nobody's, and the test is rolled back.
insert into public.push_config (id, functions_url, anon_key) values (true, 'https://functions.example.test', 'public-test-key')
  on conflict (id) do update set functions_url = excluded.functions_url, anon_key = excluded.anon_key;
create function pg_temp.u(n int) returns uuid language sql immutable as $f$ select ('15370000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $f$;
-- what a person gets from a call, or the code of its refusal; 0 is the server itself
create function pg_temp.as_(p_user int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', case when p_user > 0 then jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2')::text else '' end, true);
  if p_user > 0 then execute 'set local role authenticated'; end if;
  begin execute p_sql into v;
  exception when others then get stacked diagnostics d = pg_exception_detail; v := 'ERR ' || sqlstate || ' ' || left(sqlerrm, 90) || coalesce(' ' || (case when d like '{%' then d::jsonb ->> 'reason' end), ''); end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'class-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
insert into public.workspaces (id, name, environment, country_code, currency_code, timezone, created_by, street, city, postal_code, vat_regime, vat_id, legal_id, vat_regime_confirmed_at, feature_flags, role_permissions, booking_rules)
select pg_temp.u(100 + n), 'Same', 'dev', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '1 Synthetic Street', 'Capital', '1000', 'vat_registered', 'FR40303265045', '30326504500014', now(),
  '{"systemDate": true, "invoicing": true, "standaloneInvoicing": true, "onlinePayments": true, "invoiceCreditNotes": true, "services": true, "sessions": true, "sessionPasses": true, "sessionNotices": true, "sessionAppointments": true, "sessionRequests": true, "autoCheckInOut": true, "stockManagement": true, "stockCounts": true, "stockCycleCounts": true, "workspaceOverview": true, "workspaceStatus": true, "capacityKpi": true, "multiSite": true, "purchases": true, "purchaseAnalytics": true, "expenses": true, "moneyTab": true, "accountingBook": true, "bankImport": true, "stockReorder": true, "customerQuotes": true, "salesOrders": true, "counterReceipts": true, "counterTillSessions": true, "projects": true}',
  '{"member": ["makeReservations"]}', '{"granularity": "minutes_30", "open_weekdays": [1, 2, 3, 4, 5, 6, 7], "work_start_minutes": 0, "work_end_minutes": 1440}' from generate_series(1, 2) n;
update public.workspaces set vat_regime_confirmed_at = now() where id in (pg_temp.u(101), pg_temp.u(102));
delete from public.validation_policies where workspace_id in (pg_temp.u(101), pg_temp.u(102));
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) select pg_temp.u(600 + w), pg_temp.u(100 + w), 'Synthetic standard', 20, 'S', true, true, '2000-01-01' from generate_series(1, 2) w on conflict do nothing;
update public.profiles set first_name = 'Synthetic', last_name = 'Person ' || right(id::text, 2), country_code = 'FR', street = '2 Synthetic Street', city = 'Capital', postal_code = '1000' where id in (select pg_temp.u(n) from generate_series(1, 4) n);
insert into public.sites (id, workspace_id, name, legal_id, country_code, is_default) select pg_temp.u(500 + w), pg_temp.u(100 + w), 'Synthetic site', 'REG-FR', 'FR', true from generate_series(1, 2) w;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + 10 * w + n), pg_temp.u(100 + w), pg_temp.u(n), n = 1, n = 1, 'active', '2026-01-01' from generate_series(1, 2) w, generate_series(1, 4) n;
-- a room with one seat; three classes and a treatment with a deposit
insert into public.levels (id, workspace_id, name, sort_order) select pg_temp.u(700 + w), pg_temp.u(100 + w), 'Ground', 0 from generate_series(1, 2) w;
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) select pg_temp.u(710 + w), pg_temp.u(100 + w), pg_temp.u(700 + w), 'Room', 0, 0, 100, 100 from generate_series(1, 2) w;
insert into public.desks (id, workspace_id, office_id, x, y, w, h) select pg_temp.u(720 + w), pg_temp.u(100 + w), pg_temp.u(710 + w), 0, 0, 50, 50 from generate_series(1, 2) w;
insert into public.seats (id, workspace_id, desk_id, x, y) select pg_temp.u(730 + w), pg_temp.u(100 + w), pg_temp.u(720 + w), 0, 0 from generate_series(1, 2) w;
insert into public.services (id, workspace_id, name, price_cents, vat_rate_id, duration_minutes, offered_as, usual_capacity, room_kind, delivery, session_min_participants, session_deposit_percent)
select pg_temp.u(300 + 10 * w + s.n), pg_temp.u(100 + w), s.name, s.price, pg_temp.u(600 + w), 60, s.kind, 1, null, 'on_site', s.least_, s.deposit
  from generate_series(1, 2) w, (values (1, 'Yoga', 0, 'class', 0, null::int), (2, 'Group', 0, 'class', 3, null), (3, 'Massage', 6000, 'appointment', null, 25)) s(n, name, price, kind, least_, deposit);
insert into public.session_rooms (id, workspace_id, name, kind, capacity) select pg_temp.u(400 + 10 * w + n), pg_temp.u(100 + w), 'Studio ' || n, 'yoga', 12 from generate_series(1, 2) w, generate_series(1, 2) n;
insert into public.session_practitioners (id, workspace_id, display_name) select pg_temp.u(800 + 10 * w + n), pg_temp.u(100 + w), 'Teacher ' || n from generate_series(1, 2) w, generate_series(1, 2) n;
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) select pg_temp.u(100 + w), pg_temp.u(800 + 10 * w + p), pg_temp.u(300 + 10 * w + s) from generate_series(1, 2) w, generate_series(1, 2) p, generate_series(1, 3) s;
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, on_date, starts, ends, available) select pg_temp.u(100 + w), pg_temp.u(802 + 10 * w), d, null, '09:00', '13:00', true from generate_series(1, 2) w, generate_series(1, 5) d;
-- 1 a class with one place; 2 one for two; 3 one that is cancelled late; 4 one that asks for three people; 5 one after the pass has ended
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state, offered_price_minor, currency)
select pg_temp.u(900 + 10 * w + s.n), pg_temp.u(100 + w), pg_temp.u(300 + 10 * w + s.v), pg_temp.u(801 + 10 * w), pg_temp.u(401 + 10 * w), s.at at time zone 'Europe/Paris', (s.at + interval '1 hour') at time zone 'Europe/Paris', s.cap, 'single', 'scheduled', case when s.n in (1, 5) then 1500 end, case when s.n in (1, 5) then 'EUR' end
  from generate_series(1, 2) w, (values (1, 1, timestamp '2031-03-06 18:00', 1), (2, 1, '2031-03-04 17:00', 2), (3, 1, '2031-03-07 10:00', 4), (4, 2, '2031-03-08 11:00', 6), (5, 1, '2031-03-12 10:00', 4)) s(n, v, at, cap);
-- a class of every week from the timetable, a request to join that nobody answers, and a count of the stock every three days
insert into public.session_timetable_entries (id, workspace_id, service_id, practitioner_id, room_id, weekday, starts_local, duration_minutes, capacity, valid_from)
select pg_temp.u(970 + w), pg_temp.u(100 + w), pg_temp.u(301 + 10 * w), pg_temp.u(801 + 10 * w), pg_temp.u(402 + 10 * w), 3, '08:00', 60, 8, '2031-03-03' from generate_series(1, 2) w;
insert into public.session_join_requests (id, workspace_id, session_id, member_id, requested_by, lapses_at)
select pg_temp.u(980 + w), pg_temp.u(100 + w), pg_temp.u(903 + 10 * w), pg_temp.u(202 + 10 * w), pg_temp.u(202 + 10 * w), '2031-03-05 12:00+01' from generate_series(1, 2) w;
insert into public.stock_count_plans (id, workspace_id, name, scope_kind, interval_days, next_due_on) select pg_temp.u(990 + w), pg_temp.u(100 + w), 'Often', 'high_value', 3, '2031-03-04' from generate_series(1, 2) w;
-- a pass that ends on the tenth
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, quota_period, quota, validity_days, category_ids, price_minor, currency)
select pg_temp.u(950 + w), pg_temp.u(100 + w), 'session_pass', 'Ten classes', 10, null, null, 180, '{}', 12000, 'EUR' from generate_series(1, 2) w;
insert into public.session_entitlements (id, workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until, state, source_kind, granted_by_member_id, grant_reason)
select pg_temp.u(960 + w), pg_temp.u(100 + w), pg_temp.u(202 + 10 * w), pg_temp.u(950 + w), '{"kind": "session_pass", "name": "Ten classes", "sessions": 10, "validity_days": 180, "category_ids": []}', 10, '2031-01-01', '2031-03-10', 'active', 'grant', pg_temp.u(201 + 10 * w), 'welcome' from generate_series(1, 2) w;

-- each business alone in a group, and one project in each
insert into public.organisations (id, name, head_workspace_id) select pg_temp.u(1000 + w), 'Synthetic group', pg_temp.u(100 + w) from generate_series(1, 2) w;
update public.workspaces w set organisation_id = o.id from public.organisations o where o.head_workspace_id = w.id and w.id in (pg_temp.u(101), pg_temp.u(102));
insert into public.freelance_projects (id, workspace_id, customer, title, starts) select pg_temp.u(1010 + w), pg_temp.u(100 + w), pg_temp.u(202 + 10 * w), 'Synthetic project', '2031-03-01' from generate_series(1, 2) w;

-- ── the server on those days ──
create schema clock;
create table clock.at (t timestamptz not null);
insert into clock.at values ('2031-03-03 09:59:30+01');
-- the moment it is in the test
create function clock.now() returns timestamptz language sql stable security definer set search_path = pg_catalog as $f$ select t from clock.at $f$;
create function clock.clock_timestamp() returns timestamptz language sql stable security definer set search_path = pg_catalog as $f$ select t from clock.at $f$;
create function clock.statement_timestamp() returns timestamptz language sql stable security definer set search_path = pg_catalog as $f$ select t from clock.at $f$;
create function clock.transaction_timestamp() returns timestamptz language sql stable security definer set search_path = pg_catalog as $f$ select t from clock.at $f$;
grant usage on schema clock to public;
grant execute on all functions in schema clock to public;
create function clock.move(p_to timestamptz) returns void language plpgsql as $f$
begin
  if p_to < (select t from clock.at) then raise exception 'the clock goes forward only: % is before %', p_to, (select t from clock.at); end if;
  update clock.at set t = p_to;
end $f$;

-- whether a text calls for the time by a name that a search_path can lead to the clock
create function clock.calls(p_text text) returns boolean language sql immutable as $f$
  select coalesce(regexp_replace(p_text, 'clock\.\w+\(\)', '', 'g') ~* '\m(now|clock_timestamp|statement_timestamp|transaction_timestamp|timeofday)\s*\(\s*\)', false)
$f$;
-- whether a text asks for the time by a word of the language, or by a literal, that nothing can lead elsewhere
create function clock.words(p_text text) returns boolean language sql immutable as $f$
  -- utc-date: the word that is looked for, put to the clock
  select coalesce(p_text ~* '\m(current_date|current_timestamp|current_time|localtimestamp|localtime)\M|''(now|today|tomorrow|yesterday)''\s*::|pg_catalog\s*\.\s*(now|\w+_timestamp)\s*\(', false)
$f$;
-- a text with every question for the time put to the clock
create function clock.told(p_text text) returns text language sql immutable as $f$
  select regexp_replace(regexp_replace(p_text, '\m(now|clock_timestamp|statement_timestamp|transaction_timestamp)\(\)', 'clock.\1()', 'gi'),
    '\mcurrent_date\M', '(clock.now())::date', 'gi')
$f$;

-- the functions of the app: all of them stand in public; a second schema would show in the first assertion below
create view clock.functions as
  select p.oid, p.oid::regprocedure::text as sig, p.prosrc, pg_get_expr(p.proargdefaults, 0) as arguments, pg_get_function_sqlbody(p.oid) as parsed,
    (select substr(c, length('search_path=') + 1) from unnest(p.proconfig) c where c like 'search_path=%') as path
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind in ('f', 'p')
    and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass and d.objid = p.oid and d.deptype = 'e');

-- what asks for the time and does not get it from the clock: functions and the defaults of columns, one line of text
create function clock.missed() returns text language sql as $f$
  select coalesce(string_agg(x, '; ' order by x collate "C"), '') from (
    select 'function ' || sig from clock.functions
     where clock.words(prosrc) or clock.calls(arguments) or clock.words(arguments) or clock.calls(parsed) or clock.words(parsed)
        or (clock.calls(prosrc) and path is distinct from 'clock' and coalesce(path, '') not like 'clock,%')
    union all
    select 'default ' || d.adrelid::regclass || '.' || a.attname from pg_attrdef d join pg_class c on c.oid = d.adrelid
      join pg_attribute a on a.attrelid = d.adrelid and a.attnum = d.adnum
     where c.relnamespace = 'public'::regnamespace and (clock.calls(pg_get_expr(d.adbin, d.adrelid)) or clock.words(pg_get_expr(d.adbin, d.adrelid)))) m(x)
$f$;
create function pg_temp.the_server_gets_the_clock() returns void language plpgsql as $f$
declare f record; d record; v_new text;
begin
  for f in select * from clock.functions where clock.words(prosrc) or clock.calls(arguments) or clock.words(arguments) loop
    v_new := regexp_replace(replace(pg_get_functiondef(f.oid), 'DEFAULT now()', 'DEFAULT clock.now()'), '\mcurrent_date\M', '(clock.now())::date', 'gi');
        execute v_new;
  end loop;
  for f in select * from clock.functions where clock.calls(prosrc) loop
    execute format('alter function %s set search_path to clock, pg_catalog%s', f.sig,
      case when f.path is null then ', public' when f.path in ('', '""') then '' else ', ' || f.path end);
  end loop;
  for d in select x.adrelid::regclass as tab, string_agg(format('alter column %I set default %s', a.attname, clock.told(pg_get_expr(x.adbin, x.adrelid))), ', ') as todo
      from pg_attrdef x join pg_class c on c.oid = x.adrelid join pg_attribute a on a.attrelid = x.adrelid and a.attnum = x.adnum
      where c.relnamespace = 'public'::regnamespace and a.attgenerated = ''
        and (clock.calls(pg_get_expr(x.adbin, x.adrelid)) or clock.words(pg_get_expr(x.adbin, x.adrelid))) group by 1 loop
    execute format('alter table %s %s', d.tab, d.todo);
  end loop;
end $f$;

-- ── the same steps for both: 1 on the days of the server, 2 on a chosen date ──
-- one start of a job as the scheduler does it
create function pg_temp.starts(p_job text) returns void language plpgsql as $f$
begin execute (select s.command from public.scheduled_jobs() s where s.job = p_job); end $f$;
-- Takes a business to a later moment. The server lives through the time: each job at its minutes, those of every minute at each quarter
-- of an hour and the two minutes after it, which is where everything of this test falls due. A person acts in the middle of a minute, and
-- no job starts twice at the same part of a second.
create function pg_temp.to_(w int, p_local timestamp) returns void language plpgsql as $f$
declare v jsonb; x record; v_to timestamptz := p_local at time zone 'Europe/Paris' + interval '30 seconds'; v_from timestamptz;
begin
  if w = 1 then
    v_from := clock.now();
    for x in
      select t.at, j.job, j.daily from (
          select s.job, s.schedule like '% * * *' and s.schedule !~ '^\S+ \*' as daily, split_part(s.schedule, ' ', 1) as m, split_part(s.schedule, ' ', 2) as h, o.place from public.scheduled_jobs() s
            join unnest(array['deskilo-payment-reminders', 'deskilo-expense-schedules', 'deskilo-member-terms', 'deskilo-billing-invoices', 'deskilo-sessions-ahead', 'deskilo-stock-cycle-counts', 'deskilo-session-room-hire',
                              'deskilo-session-attendance', 'deskilo-session-deposit-holds', 'deskilo-class-purchase-holds', 'deskilo-session-offers', 'deskilo-session-join-requests', 'deskilo-session-notices']) with ordinality o(job, place) on o.job = s.job) j,
        lateral (select g + j.place * interval '1 millisecond' - extract(epoch from g - date_trunc('day', g)) / 86400 * interval '1 millisecond' as at from generate_series(date_trunc('hour', v_from), v_to, '1 minute') g
                  where case when j.daily then extract(minute from g at time zone 'UTC') = j.m::int and extract(hour from g at time zone 'UTC') = j.h::int
                             when j.m = '*' then extract(minute from g)::int % 15 < 3 when j.m like '*/%' then extract(minute from g)::int % 5 = 0 else extract(minute from g) = j.m::int end) t
       where t.at > v_from and t.at < v_to order by 1
    loop
      perform clock.move(x.at);
      if x.daily then perform public.workspace_day_job(pg_temp.u(101), x.job); else perform pg_temp.starts(x.job); end if;
    end loop;
    perform clock.move(v_to);
    return;
  end if;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  if not public.workspace_was_dated(pg_temp.u(102)) then
    insert into public.workspace_clocks (workspace_id, chosen_at, stands_at, set_by) values (pg_temp.u(102), p_local at time zone 'Europe/Paris', p_local at time zone 'Europe/Paris', pg_temp.u(1));
    perform set_config('deskilo.clock', '', true);
  else
    v := public.set_workspace_clock_v1(pg_temp.u(102), p_local, (select revision from public.workspace_clocks where workspace_id = pg_temp.u(102)));
    while (v ->> 'days_left')::int > 0 loop
      v := public.workspace_day_run_v1(pg_temp.u(102));
      if v ->> 'stopped' is not null then raise exception 'the days stopped: %', v; end if;
    end loop;
  end if;
  perform set_config('request.jwt.claims', '', true);
  -- the minute of the real scheduler, all of it
  perform pg_temp.starts('deskilo-clock-days');
  perform pg_temp.starts(j) from unnest(array['deskilo-session-attendance', 'deskilo-session-offers', 'deskilo-session-notices', 'deskilo-session-deposit-holds']) j;
end $f$;
create temp table answers (w int, step int generated always as identity, what text, answer text);
create function pg_temp.does(w int, p_user int, p_what text, p_sql text) returns void language sql as $f$
  insert into answers (w, what, answer) select w, p_what, case when v like 'ERR%' then v else 'done' end from pg_temp.as_(p_user, p_sql) v $f$;
-- a person books a class, or cancels their place in it
create function pg_temp.books(w int, p_user int, p_class int) returns void language sql as $f$
  select pg_temp.does(w, p_user, format('person %s books class %s', p_user, p_class), format('select public.book_session_once(%L, %L, %L, %L)::text', pg_temp.u(100 + w), gen_random_uuid(), pg_temp.u(900 + 10 * w + p_class), pg_temp.u(200 + 10 * w + p_user))) $f$;
create function pg_temp.place(w int, p_user int, p_class int) returns uuid language sql as $f$
  select b.id from public.session_bookings b where b.session_id = pg_temp.u(900 + 10 * w + p_class) and b.member_id = pg_temp.u(200 + 10 * w + p_user) and b.state <> 'cancelled' $f$;
create function pg_temp.leaves(w int, p_user int, p_class int) returns void language sql as $f$
  select pg_temp.does(w, p_user, format('person %s leaves class %s', p_user, p_class), format('select public.cancel_session_booking(%L, %L, %L)::text', pg_temp.u(100 + w), gen_random_uuid(), pg_temp.place(w, p_user, p_class))) $f$;
create function pg_temp.seat(w int, p_user int, p_what text, p_from timestamp, p_to timestamp) returns void language sql as $f$
  select pg_temp.does(w, p_user, p_what, format('select public.create_reservation(%L, %L, null, %L, %L)::text', pg_temp.u(100 + w), pg_temp.u(730 + w), p_from at time zone 'Europe/Paris', p_to at time zone 'Europe/Paris')) $f$;
create function pg_temp.stay(w int, p_local timestamp) returns uuid language sql as $f$
  select r.id from public.reservations r where r.workspace_id = pg_temp.u(100 + w) and r.starts_at = p_local at time zone 'Europe/Paris' $f$;

-- What a person reads at the end: a page that shows or counts the real moment of a row differs here even where the rows are the same.
create temp table pages (w int, page text, answer jsonb);
create function pg_temp.reads(w int, p_page text, p_sql text) returns void language plpgsql as $f$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  begin execute replace(p_sql, '$1', quote_literal(pg_temp.u(100 + w))) into v;
  exception when others then v := to_jsonb('ERR ' || sqlstate || ' ' || sqlerrm); end;
  perform set_config('request.jwt.claims', '', true);
  insert into pages values (w, p_page, v);
end $f$;
-- Every figure of the business, those of a later migration too: by the months, by the days, and the lines of the overviews.
create function pg_temp.all_figures(w int, p_from date, p_until date) returns void language plpgsql as $f$
declare p record; v_when text := ' until ' || p_until;
begin
  for p in select f.proname as name, pg_get_function_identity_arguments(f.oid) as args from pg_proc f where f.pronamespace = 'public'::regnamespace
             and f.prorettype = 'jsonb'::regtype and f.pronargs - f.pronargdefaults = 3 and (f.proname like 'kpi\_%' or f.proname = 'site_figures_v1') order by 1 loop
    if p.args = 'p_workspace_id uuid, p_from text, p_to text' then
      perform pg_temp.reads(w, p.name || v_when, format('select public.%I($1, %L, %L)', p.name, to_char(p_from, 'YYYY-MM'), to_char(p_until, 'YYYY-MM')));
      perform pg_temp.reads(w, p.name || ' of the month' || v_when, format('select public.%I($1, %2$L, %2$L)', p.name, to_char(p_until, 'YYYY-MM')));
    elsif p.args like 'p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_%' then
      perform pg_temp.reads(w, p.name || v_when, format('select public.%I($1, %L, %L)', p.name, p_from::timestamp at time zone 'Europe/Paris', (p_until + 1)::timestamp at time zone 'Europe/Paris'));
    end if;
  end loop;
  perform pg_temp.reads(w, 'line of the overview' || v_when, 'select x from jsonb_path_query(public.my_businesses_summary_v1(), ''$.** ? (@.workspace_id == $w)'', jsonb_build_object(''w'', $1)) x limit 1');
  perform pg_temp.reads(w, 'what waits for a person' || v_when, 'select jsonb_path_query_array(to_jsonb(public.my_waiting_v1()), ''$.** ? (@.workspace_id == $w)'', jsonb_build_object(''w'', $1))');
  perform pg_temp.reads(w, 'overview of the group' || v_when, format('select to_jsonb(public.organisation_overview_v1(%L, %L, %L))', pg_temp.u(1000 + w), to_char(p_from, 'YYYY-MM'), to_char(p_until, 'YYYY-MM')));
  perform pg_temp.reads(w, 'overview of the project' || v_when, format('select to_jsonb(public.project_overview($1, %L))', pg_temp.u(1010 + w)));
  perform pg_temp.reads(w, 'what waits' || v_when, 'select public.workspace_waiting_v1($1)');
  perform pg_temp.reads(w, 'first run' || v_when, 'select to_jsonb(public.business_first_run($1))');
  perform pg_temp.reads(w, 'turnover' || v_when, format('select jsonb_agg(to_jsonb(t)) from public.small_business_turnover_of($1, %s) t', extract(year from p_until)));
  perform pg_temp.reads(w, 'calendar' || v_when, format('select to_jsonb(public.calendar_items($1, %L, %L))', p_from, p_until + 30));
end $f$;
create function pg_temp.eight_days(w int) returns void language plpgsql as $f$
declare b uuid := pg_temp.u(100 + w); d date;
begin
  perform pg_temp.to_(w, '2031-03-03T10:00');
  perform pg_temp.seat(w, 2, 'a seat for tomorrow', '2031-03-04T09:00', '2031-03-04T12:00');
  perform pg_temp.seat(w, 3, 'a seat nobody comes to', '2031-03-05T09:00', '2031-03-05T12:00');
  perform pg_temp.seat(w, 4, 'a seat given back', '2031-03-07T09:00', '2031-03-07T12:00');
  perform pg_temp.seat(w, 4, 'a seat for yesterday', '2031-03-02T09:00', '2031-03-02T12:00');
  perform pg_temp.does(w, 2, 'too early to check in', format('select public.check_in_reservation(%L)::text', pg_temp.stay(w, '2031-03-04T09:00')));
  perform pg_temp.books(w, 2, 1); perform pg_temp.books(w, 3, 1); perform pg_temp.books(w, 4, 1);
  perform pg_temp.books(w, 2, 2); perform pg_temp.books(w, 3, 2);
  perform pg_temp.books(w, 3, 3); perform pg_temp.books(w, 4, 4);
  perform pg_temp.does(w, 3, 'an appointment with a deposit', format('select public.book_appointment_once(%L, %L, %L, %L, %L, %L)::text', b, gen_random_uuid(), pg_temp.u(303 + 10 * w), pg_temp.u(802 + 10 * w), timestamptz '2031-03-07 09:00+01', pg_temp.u(203 + 10 * w)));
  perform pg_temp.all_figures(w, '2031-03-01', '2031-03-03');
  perform pg_temp.to_(w, '2031-03-04T09:00');
  perform pg_temp.does(w, 2, 'the check-in', format('select public.check_in_reservation(%L)::text', pg_temp.stay(w, '2031-03-04T09:00')));
  perform pg_temp.to_(w, '2031-03-04T11:30');
  perform pg_temp.does(w, 2, 'the check-out', format('select public.check_out_reservation(%L)::text', (select id from public.reservations where workspace_id = b and status = 'checked_in')));
  perform pg_temp.leaves(w, 2, 1); -- the next one of the waiting list is offered the place
  perform pg_temp.to_(w, '2031-03-04T17:00');
  perform pg_temp.does(w, 1, 'the class is attended', format('select public.session_check_in_v1(%L, %L, %L)::text', b, gen_random_uuid(), pg_temp.place(w, 2, 2)));
  perform pg_temp.all_figures(w, '2031-03-01', '2031-03-04');
  perform pg_temp.to_(w, '2031-03-05T10:00');
  perform pg_temp.all_figures(w, '2031-03-01', '2031-03-05');
  perform pg_temp.to_(w, '2031-03-06T09:00');
  perform pg_temp.does(w, 2, 'the end of the day', format('select public.sweep_day_end(%L)::text', b));
  perform pg_temp.does(w, 4, 'a seat is given back', format('select public.cancel_reservation(%L)::text', pg_temp.stay(w, '2031-03-07T09:00')));
  perform pg_temp.all_figures(w, '2031-03-01', '2031-03-06');
  perform pg_temp.to_(w, '2031-03-07T08:00');
  perform pg_temp.leaves(w, 3, 3); -- two hours before: late
  for d in select x::date from generate_series(date '2031-03-07', '2031-03-10', '1 day') x loop
    if d > '2031-03-07' then perform pg_temp.to_(w, d + time '10:00'); end if;
    perform pg_temp.all_figures(w, '2031-03-01', d);
  end loop;
  perform pg_temp.to_(w, '2031-03-11T10:00');
  perform pg_temp.books(w, 2, 5);
  perform pg_temp.does(w, 2, 'a seat now', format('select public.create_reservation(%L, %L, null, %L, %L, true)::text', b, pg_temp.u(730 + w), timestamptz '2031-03-11 10:00+01', timestamptz '2031-03-11 11:00+01'));
  perform pg_temp.all_figures(w, '2031-03-01', '2031-03-11');
end $f$;

-- While a chosen date stands still, the run of every minute starts the jobs of the minute it really is: at 17 minutes past an hour that
-- makes the classes of the timetable, which the business on the server gets at its own next 17. So the run reads a clock that stands at a
-- minute without a job of the hour, whenever this file is run.
alter function public.business_minutes_tick() set search_path to clock, pg_catalog, public;
select pg_temp.eight_days(2);
select set_config('deskilo.clock', '', true);
set constraints all immediate;
select pg_temp.the_server_gets_the_clock();
set constraints all deferred;
select is(clock.missed(), '', 'every function and column of the app now asks the clock of those days');
select pg_temp.eight_days(1);

-- ── every table of the two, without the evidence columns ──
-- (when a row happened stands beside the evidence only on a chosen date; in real time the evidence itself says it)
create temp table raw (w int, tab text, n int generated always as identity, j jsonb);
do $do$
declare t record;
begin
  for t in select c.relname as name from pg_class c join pg_attribute a on a.attrelid = c.oid and a.attname = 'workspace_id' and not a.attisdropped
            where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and c.relname not like 'workspace\_clock%' order by 1 loop
    execute format('insert into raw (w, tab, j) select case r.workspace_id when %L then 1 else 2 end, %L, to_jsonb(r) - public.system_column_names() || case when to_jsonb(r) ? ''happened_at'' then jsonb_build_object(''happened_at'', coalesce(to_jsonb(r) ->> ''happened_at'', to_jsonb(r) ->> ''created_datetime'')) else ''{}'' end from public.%I r where r.workspace_id in (%L, %L)',
      pg_temp.u(101), t.name, t.name, pg_temp.u(101), pg_temp.u(102));
  end loop;
end $do$;
insert into raw (w, tab, j) select w, 'page', jsonb_build_object(page, answer) from pages;
-- The number of a payment slip comes from one counter for all businesses.
update raw set j = j #- '{legal_snapshot,qrr}' where tab = 'invoices';
-- ── what still differs ──
create temp table known (branch int, columns text);
-- the evidence of 1530; the sending of a notice; a target as it was recorded; the order in which the whole server wrote
insert into known values
(0, 'billing_runs.ran_at invoice_issue_notices.net_request_id invoice_issue_notices.queued_at invoice_maturities.created_at provenance_envelopes.produced_at
     reservation_target_history.recorded_at session_notice_attempts.at session_notice_attempts.net_request_id session_sale_allocations.ord');
select is((select string_agg(distinct split_part(page, ' ', 1) || ': ' || (answer #>> '{}'), ', ') from pages where answer #>> '{}' like 'ERR%' and answer #>> '{}' !~ '^ERR (0A000|DKN01|42501) .*(\moff\M|not enabled)'), null, 'every figure is answered but those whose function is off');
create temp view listed as select branch, c as col from known, regexp_split_to_table(columns, '\s+') c where c <> '';

-- ── the rows of the two in one form ──
-- An id is replaced by the table it leads to and the place of its row there; a moment is cut to its minute, a hash is only one.
create temp table ids (id text primary key, name text);
insert into ids select pg_temp.u(n)::text, 'person ' || n from generate_series(1, 4) n;
insert into ids select pg_temp.u(100 + w)::text, 'business' from generate_series(1, 2) w;
insert into ids select pg_temp.u(500 + w)::text, 'site' from generate_series(1, 2) w;
insert into ids select pg_temp.u(200 + 10 * w + n)::text, 'member ' || n from generate_series(1, 2) w, generate_series(1, 4) n;
insert into ids select distinct on (j ->> 'id') j ->> 'id', tab from raw where j ->> 'id' ~ '^[0-9a-f]{8}-' order by j ->> 'id' on conflict do nothing;
create function pg_temp.plain(p text, p_moments boolean) returns text language plpgsql as $f$
declare m text;
begin
  for m in select distinct x[1] from regexp_matches(p, '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}', 'g') x loop
    p := replace(p, m, coalesce((select i.name from ids i where i.id = m), 'an id'));
  end loop;
  p := regexp_replace(p, '[0-9a-f]{32,}', 'a hash', 'g');
  return regexp_replace(p, '(\d{4}-\d\d-\d\d[T ]\d\d:\d\d):\d\d(\.\d+)?([+-]\d\d(:\d\d)?|Z)?', case when p_moments then '\1' else 'a moment' end, 'g');
end $f$;
-- The place comes from what must be the same: a counter of the whole server would sort 10 before 9 and change the places of two rows.
with placed as (select j ->> 'id' as id, tab, dense_rank() over (partition by w, tab order by pg_temp.plain((j - array(select split_part(l.col, '.', 2) from listed l where split_part(l.col, '.', 1) = tab))::text, false)) as place from raw where j ? 'id')
update ids i set name = p.tab || ' ' || p.place from placed p where p.id = i.id and i.name = p.tab;
create temp table cells as
  select r.w, r.tab, r.n, r.tab || '.' || e.key as col, pg_temp.plain(e.value::text, true) as val from raw r, jsonb_each(r.j) e;
-- a long value from a little before the place where it leaves the other one
create function pg_temp.from_where_they_part(p_value text, p_other text) returns text language plpgsql as $f$
declare same int := 0; top int := coalesce(least(length(p_value), length(p_other)), 0); mid int; first int;
begin
  while same < top loop -- how many characters are the same at the beginning, by halves
    mid := (same + top + 1) / 2;
    if left(p_value, mid) = left(p_other, mid) then same := mid; else top := mid - 1; end if;
  end loop;
  first := greatest(same - 40, 1);
  return coalesce(case when first > 1 then '... ' else '' end || substr(p_value, first, 400) || case when length(p_value) > first + 399 then ' ...' else '' end, 'nothing');
end $f$;
create temp table differs as
  select coalesce(a.col, b.col) as col, pg_temp.from_where_they_part(a.v, b.v) as server, pg_temp.from_where_they_part(b.v, a.v) as chosen
    from (select col, string_agg(val, ' ' order by val collate "C") as v from cells where w = 1 group by 1) a
    full join (select col, string_agg(val, ' ' order by val collate "C") as v from cells where w = 2 group by 1) b on b.col = a.col
   where a.v is distinct from b.v;

-- ── the two beside each other ──
select is((select coalesce(string_agg(col, ' ' order by col collate "C"), '') from differs where col not in (select l.col from listed l)), '',
  'a chosen date gives what the real one gives: a new difference is repaired with public.business_now(<business>), not listed');
-- both values of each new difference, for whoever reads the red
select diag(col || E'\n  the server:    ' || server || E'\n  a chosen date: ' || chosen) from differs where col not in (select l.col from listed l) order by col collate "C";
select is((select coalesce(string_agg(col, ' ' order by col collate "C"), '') from listed l where col not in (select d.col from differs d)
    -- a mark for open apps goes after ten minutes: without a row there is nothing its counter could differ in
    and exists (select 1 from raw r where r.tab = split_part(l.col, '.', 1))), '',
  'and what no longer differs has left the list');
create temp view whole as select w, tab, jsonb_object_agg(col, val)::text as body from cells where col not in (select l.col from listed l) group by w, tab, n;
select is((select count(*)::int from ((select tab, body, count(*) from whole where w = 1 group by 1, 2 except select tab, body, count(*) from whole where w = 2 group by 1, 2)) x), 0,
  'each row as a whole is the same but for those columns');
create temp view apart as select a.what from answers a join answers b on b.what = a.what and b.w = 2 where a.w = 1 and a.answer <> b.answer;
select is((select string_agg(what, ', ' order by what) from apart), null, 'each step has the same answer, the refusals too');

select is((select string_agg(what || ': ' || answer, ', ' order by step) from answers where w = 1 and answer like 'ERR%'), 'a seat for yesterday: ERR DKK11 the booking lies entirely in the past, too early to check in: ERR DKK17 check-in window not open yet, person 2 books class 5: ERR DKO03 the person holds nothing that pays for this session nothing_to_take',
  'on both sides nobody checks in too early, books a time that is over or uses a pass that has ended');
-- two empty tables are equal as well: what the days were for is there
select is((select string_agg((j ->> 'status') || coalesce(' ' || pg_temp.plain(j ->> 'checked_in_at', true), ''), ', ' order by j ->> 'starts_at') from raw r where r.w = x.w and r.tab = 'reservations'), 'completed 2031-03-04T08:00, completed 2031-03-05T08:00, cancelled, checked_in 2031-03-11T09:00', case x.w when 1 then 'the server: ' else 'a chosen date: ' end || 'a seat used, one the end of the day checked in by itself, one given back, one taken now') from generate_series(1, 2) x(w);
select is((select string_agg(s, ', ' order by s collate "C") from (select (j ->> 'state') || coalesce(' late' || nullif(j ->> 'cancelled_late', 'false'), '') || coalesce(' ' || pg_temp.plain(j ->> 'cancelled_at', true), '') as s from raw r where r.w = x.w and r.tab = 'session_bookings') t), 'attended, cancelled 2031-03-03T09:31, cancelled 2031-03-04T10:30, cancelled 2031-03-04T11:01, cancelled 2031-03-04T11:32, cancelled 2031-03-08T08:00, cancelled latetrue 2031-03-07T07:00, no_show', case x.w when 1 then 'the server: ' else 'a chosen date: ' end || 'attended, not come, given back in time and late, two offers and a hold that ran out, a class called off') from generate_series(1, 2) x(w);
select is((select string_agg(s, ', ' order by s collate "C") from (select (j ->> 'kind') || ' ' || (j ->> 'state') || ' ' || count(*) as s from raw r where r.w = x.w and r.tab = 'session_notices' group by j ->> 'kind', j ->> 'state') t), 'session_booked dropped 1, session_booked sent 5, session_called_off sent 1, session_pass_ending sent 1, session_place_offered sent 2, session_reminder dropped 2, session_reminder sent 4', case x.w when 1 then 'the server: ' else 'a chosen date: ' end || 'the notices, the reminders and the end of the pass are told') from generate_series(1, 2) x(w);
select is((select string_agg(s, ', ' order by s collate "C") from (select tab || ' ' || (j ->> 'state') || ' ' || count(*) || ' ' || coalesce(max(pg_temp.plain(coalesce(j ->> 'decided_at', j ->> 'completed_at'), true)), '') as s from raw r
    where r.w = x.w and tab in ('sessions', 'session_join_requests', 'stock_count_tasks') group by tab, j ->> 'state') t), 'session_join_requests lapsed 1 2031-03-05T11:00, sessions cancelled 1 , sessions completed 4 , sessions expired 1 , sessions scheduled 9 , stock_count_tasks complete 3 2031-03-09T23:07', case x.w when 1 then 'the server: ' else 'a chosen date: ' end || 'the timetable grew, the request ran out, the stock was asked for') from generate_series(1, 2) x(w);
select is((select string_agg((j ->> 'state') || ' ' || pg_temp.plain(j ->> 'lapsed_at', true), ', ') || ' ' || (select count(*) from raw i where i.w = x.w and i.tab = 'invoices') from raw r where r.w = x.w and r.tab = 'session_deposits'), 'lapsed 2031-03-03T09:31 2', case x.w when 1 then 'the server: ' else 'a chosen date: ' end || 'the deposit was held and is let go, with its invoice and the credit note') from generate_series(1, 2) x(w);
select * from finish();
rollback;