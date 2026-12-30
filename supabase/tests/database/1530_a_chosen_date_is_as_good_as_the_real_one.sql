-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1530: the same three months in two test businesses, from January to the night in March in which the clocks change. The second one
-- stands on a chosen date. The first one has a server that really is on those days: the clock of three_businesses.sql answers now().
-- In the end every table of the two is compared. What still differs stands in a list with the branch that clears it, and the list
-- only becomes shorter. The year lies far ahead so that the real date never comes between. Rolled back.
begin;
select no_plan();
create function pg_temp.u(n int) returns uuid language sql immutable as $f$ select ('15240000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $f$;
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
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'same-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
insert into public.workspaces (id, name, environment, country_code, currency_code, timezone, created_by, street, city, postal_code, vat_regime, vat_id, legal_id, vat_regime_confirmed_at, billing_rules, feature_flags)
select pg_temp.u(100 + n), 'Same ' || n, 'dev', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '1 Synthetic Street', 'Capital', '1000', 'vat_registered', 'FR123456789', 'REG-FR', now(),
  '{"subscription_advance_days": 0, "usage_auto": false}',
  '{"systemDate": true, "dunning": true, "paymentReminders": true, "accountingConnectors": true, "vatManagement": true, "vatDeclarations": true, "mtdSubmission": true, "accountingBook": true, "accountingPeriods": true, "invoicing": true, "moneyTab": true, "subscriptionInvoices": true, "expenses": true, "scheduledExpenses": true, "services": true, "stockManagement": true, "stockTakeOut": true}'
  from generate_series(1, 4) n;
update public.workspaces set vat_regime_confirmed_at = now() where id in (select pg_temp.u(100 + n) from generate_series(1, 4) n);
insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from)
select pg_temp.u(100 + n), 'Synthetic standard', 20, 'S', true, true, '2000-01-01' from generate_series(1, 4) n on conflict do nothing;
delete from public.fee_bands where workspace_id in (pg_temp.u(101), pg_temp.u(102));
insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents) select pg_temp.u(100 + w), 0, 100, 4000, 1000 from generate_series(1, 2) w;
update public.profiles set first_name = 'Synthetic', last_name = 'Person ' || right(id::text, 2), country_code = 'FR', street = '2 Synthetic Street', city = 'Capital', postal_code = '1000', legal_id = 'REG-CUSTOMER'
 where id in (select pg_temp.u(n) from generate_series(1, 4) n);
-- 1 the owner, 2 a customer, 3 a co-owner, 4 an administrator; the same people in both
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, co_owner, status, subscription_pct, overage_policy, joined_at, customer_capacity)
select pg_temp.u(200 + 10 * w + n), pg_temp.u(100 + w), pg_temp.u(n), n = 1, n in (1, 4), case when n = 3 then 'active' else 'none' end, 'active', case when n = 2 then 100 else 0 end, 'blocked', '2020-01-01',
       case when n = 2 then 'business' end
  from generate_series(1, 2) w, generate_series(1, 4) n;
update public.workspaces set name = 'Same', dunning_rules = coalesce(dunning_rules, '{}') || '{"automatic": true, "levels": 3, "between_days": 14}' where id in (pg_temp.u(101), pg_temp.u(102));
insert into public.billing_runs (workspace_id, looked_through, started_on, advance_days) select pg_temp.u(100 + w), '2031-01-05', '2031-01-05', 0 from generate_series(1, 2) w
  on conflict (workspace_id) do update set looked_through = excluded.looked_through, started_on = excluded.started_on;
insert into public.expense_schedules (workspace_id, member_id, title, description, amount_cents, unit, every, starts_on, anchor_on, next_due, status)
select pg_temp.u(100 + w), pg_temp.u(201 + 10 * w), 'Synthetic rent', '', 5000, 'month', 1, '2031-02-01', '2031-02-01', '2031-02-01', 'active' from generate_series(1, 2) w;
insert into public.member_term_changes (workspace_id, member_id, kind, from_status, to_status, due_on, state, source)
select pg_temp.u(100 + w), pg_temp.u(202 + 10 * w), 'status', 'active', 'paused', '2031-02-20', 'scheduled', 'scheduled' from generate_series(1, 2) w;

-- ── the server on those days ──
create schema clock;
create table clock.at (t timestamptz not null);
insert into clock.at values ('2031-01-05 10:00+01');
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
-- takes a business to a later moment, with the jobs of each night on the way
create function pg_temp.to_(w int, p_local timestamp) returns void language plpgsql as $f$
declare v jsonb; d date; j record; v_zone text := 'Europe/Paris';
begin
  if w = 1 then
    for d in select x::date from generate_series((clock.now() at time zone v_zone)::date + 1, p_local::date, '1 day') x loop
      for j in select * from public.workspace_day_jobs() o order by o.place loop
        perform clock.move((d + j.at_utc) at time zone 'UTC');
        perform public.workspace_day_job(pg_temp.u(101), j.job);
      end loop;
    end loop;
    perform clock.move(p_local at time zone v_zone);
    return;
  end if;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  if not public.workspace_was_dated(pg_temp.u(102)) then
    -- where the business begins: written at the table, which asks the same, because the years until then are not part of the test
    insert into public.workspace_clocks (workspace_id, chosen_at, stands_at, set_by) values (pg_temp.u(102), p_local at time zone v_zone, p_local at time zone v_zone, pg_temp.u(1));
    perform set_config('deskilo.clock', '', true);
  else
    v := public.set_workspace_clock_v1(pg_temp.u(102), p_local, (select revision from public.workspace_clocks where workspace_id = pg_temp.u(102)));
    while (v ->> 'days_left')::int > 0 loop
      v := public.workspace_day_run_v1(pg_temp.u(102));
      if v ->> 'stopped' is not null then raise exception 'the days stopped: %', v; end if;
    end loop;
  end if;
  perform set_config('request.jwt.claims', '', true);
end $f$;
create temp table answers (w int, step int generated always as identity, what text, answer text);
create function pg_temp.does(w int, p_user int, p_what text, p_sql text) returns void language sql as $f$
  insert into answers (w, what, answer) select w, p_what, case when v like 'ERR%' then v else 'done' end from pg_temp.as_(p_user, p_sql) v $f$;
create function pg_temp.three_months(w int) returns void language plpgsql as $f$
declare b uuid := pg_temp.u(100 + w); m uuid := pg_temp.u(202 + 10 * w); v_lines jsonb;
begin
  perform pg_temp.to_(w, '2031-01-05T10:00');
  perform pg_temp.does(w, 1, 'an invoice of December', format('select public.create_invoice(%L, %L, ''2030-12'', null, false, ''subscription'', false)', b, m));
  update public.invoice_maturities set basis = 'document_term', due_on = '2031-01-10', terms_days = 0, evidence = 'synthetic' where workspace_id = b;
  perform pg_temp.does(w, 2, 'an expense in January', format('select public.submit_expense(%L, 1234, ''other'', ''Synthetic'')', b));
  perform pg_temp.does(w, 0, 'goods come in', format('insert into public.services (workspace_id, name, price_cents, stock) values (%L, ''Synthetic goods'', 500, 10) returning id', b));
  perform pg_temp.to_(w, '2031-02-10T10:00');
  v_lines := jsonb_build_array(jsonb_build_object('item_id', (select s.id from public.services s where s.workspace_id = b and s.name = 'Synthetic goods'),
    'from', public.stock_place(b, 'warehouse'), 'location_id', public.stock_place(b, 'warehouse'), 'quantity', '3'));
  perform pg_temp.does(w, 1, 'goods are used', format('select public.stock_consume_v1(%L, gen_random_uuid(), %L::jsonb)::text', b, v_lines));
  perform pg_temp.does(w, 1, 'goods of tomorrow', format('select public.stock_consume_v1(%L, gen_random_uuid(), %L::jsonb, ''2031-02-11 10:00+01'')::text', b, v_lines));
  perform pg_temp.does(w, 1, 'goods of the hour before', format('select public.stock_consume_v1(%L, gen_random_uuid(), %L::jsonb, ''2031-02-10 09:00+01'')::text', b, v_lines));
  perform pg_temp.does(w, 1, 'January is closed', format('select public.close_book_period_v1(%L, ''2031-01-01'', ''2031-01-31'')', b));
  perform pg_temp.does(w, 1, 'February is not over', format('select public.close_book_period_v1(%L, ''2031-02-01'', ''2031-02-28'')', b));
  perform pg_temp.does(w, 1, 'a payment into closed January', format('select public.record_payment(%L, %L, 1000, '''', ''cash'', ''2031-01-15'')', b, m));
  perform pg_temp.does(w, 1, 'a payment of tomorrow', format('select public.record_payment(%L, %L, 1000, '''', ''cash'', ''2031-02-11'')', b, m));
  perform pg_temp.does(w, 1, 'a payment today', format('select public.record_payment(%L, %L, 1000, '''', ''cash'', ''2031-02-10'')', b, m));
  perform pg_temp.to_(w, '2031-03-02T10:00');
  perform pg_temp.to_(w, '2031-03-29T23:30');
  perform pg_temp.does(w, 1, 'a payment in the evening', format('select public.record_payment(%L, %L, 700, '''', ''cash'')', b, m));
  perform pg_temp.to_(w, '2031-03-30T12:00');
  perform pg_temp.does(w, 4, 'an expense after the night of the clocks', format('select public.submit_expense(%L, 999, ''other'', ''Synthetic'')', b));
end $f$;

select pg_temp.three_months(2);
-- the clock is a change of the tables, which waits for everything that runs at the end of a transaction
select set_config('deskilo.clock', '', true);
set constraints all immediate;
select pg_temp.the_server_gets_the_clock();
set constraints all deferred;
select is(clock.missed(), '', 'every function and column of the app now asks the clock of those days');
select pg_temp.three_months(1);

-- ── every table of the two, without the evidence columns ──
create temp table raw (w int, tab text, n int generated always as identity, j jsonb);
do $do$
declare t record;
begin
  for t in select c.relname as name from pg_class c join pg_attribute a on a.attrelid = c.oid and a.attname = 'workspace_id' and not a.attisdropped
            where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and c.relname not like 'workspace\_clock%' order by 1 loop
    execute format('insert into raw (w, tab, j) select case x.workspace_id when %L then 1 else 2 end, %L, to_jsonb(x) - public.system_column_names() from public.%I x where x.workspace_id in (%L, %L)',
      pg_temp.u(101), t.name, t.name, pg_temp.u(101), pg_temp.u(102));
  end loop;
end $do$;
-- The number of a payment slip comes from one counter for all businesses.
update raw set j = j #- '{legal_snapshot,qrr}' where tab = 'invoices';
-- ── what still differs, and the branch that clears it ──
-- 0: evidence of the real moment and counters of the whole server, which stay
create temp table known (branch int, columns text);
insert into known values
(0, 'billing_runs.ran_at invoice_issue_notices.net_request_id invoice_issue_notices.queued_at invoice_maturities.created_at member_term_changes.seq provenance_envelopes.produced_at
     realtime_deletions.id reminder_attempts.at reminder_attempts.created_at reminder_attempts.net_request_id reminder_intents.created_at reminder_intents.prepared_at services.created_at');
create temp view listed as select branch, c as col from known, regexp_split_to_table(columns, '\s+') c;

-- ── the rows of the two in one form ──
-- An id is replaced by the table it leads to and the place of its row there; a moment is cut to its minute, a hash is only one.
create temp table ids (id text primary key, name text);
insert into ids select pg_temp.u(n)::text, 'person ' || n from generate_series(1, 4) n;
insert into ids select pg_temp.u(100 + w)::text, 'business' from generate_series(1, 2) w;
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
create temp table differs as
  select coalesce(a.col, b.col) as col, left(a.v, 60) as server, left(b.v, 60) as chosen
    from (select col, string_agg(val, ' ' order by val collate "C") as v from cells where w = 1 group by 1) a
    full join (select col, string_agg(val, ' ' order by val collate "C") as v from cells where w = 2 group by 1) b on b.col = a.col
   where a.v is distinct from b.v;

-- ── the two beside each other ──
select is((select coalesce(string_agg(col, ' ' order by col collate "C"), '') from differs where col not in (select l.col from listed l)), '',
  'a chosen date gives what the real one gives: a new difference is repaired with public.business_now(<business>), not listed');
select is((select coalesce(string_agg(col, ' ' order by col collate "C"), '') from listed where col not in (select d.col from differs d)), '',
  'and what no longer differs has left the list');
create temp view whole as select w, tab, jsonb_object_agg(col, val)::text as body from cells where col not in (select l.col from listed l) group by w, tab, n;
select is((select count(*)::int from ((select tab, body, count(*) from whole where w = 1 group by 1, 2 except select tab, body, count(*) from whole where w = 2 group by 1, 2)) x), 0,
  'each row as a whole is the same but for those columns');
create temp view apart as select a.what from answers a join answers b on b.what = a.what and b.w = 2 where a.w = 1 and a.answer <> b.answer;
select is((select string_agg(what, ', ' order by what) from apart), null, 'each step has the same answer, the refusals too');
select is((select string_agg(what || ': ' || answer, ', ' order by step) from answers where w = 1 and answer like 'ERR%'), 'goods of tomorrow: ERR DKG07 a command is not in the future, February is not over: ERR P0001 a period that has not ended cannot be closed, a payment into closed January: ERR DKB08 this payment is dated inside a closed period of the books: it is booked in the open period, a payment of tomorrow: ERR P0001 payment date is in the future',
  'on both sides a month that goes on is not closed, and nothing is booked into a closed one or on a day to come');
-- what the months were for: the invoices, the expenses, the reminders and the end of a term are there
select is((select concat_ws(' | ',
    (select string_agg(i.period, ', ' order by i.period) from public.invoices i where i.workspace_id = pg_temp.u(100 + w) and i.member_id = pg_temp.u(202 + 10 * w)),
    (select string_agg(o.due_on::text, ', ' order by o.due_on) from public.expense_occurrences o where o.workspace_id = pg_temp.u(100 + w)),
    (select string_agg(r.level || ' ' || (r.sent_at at time zone 'Europe/Paris')::date, ', ' order by r.sent_at) from public.invoice_reminders r where r.workspace_id = pg_temp.u(100 + w)),
    (select string_agg(state || ' ' || applied_on, ', ' order by due_on) from public.member_term_changes c where c.workspace_id = pg_temp.u(100 + w) and c.source = 'scheduled'))),
  '2030-12, 2031-02 | 2031-02-01, 2031-03-01 | 1 2031-01-11, 2 2031-01-25, 3 2031-02-08 | applied 2031-02-20',
  'an invoice of a month, the rent of two, three reminders and the end of a term' || case w when 1 then ' on the days of the server' else ' on the chosen ones' end)
  from generate_series(1, 2) w;
select is((select string_agg((occurred_at at time zone 'Europe/Paris')::date::text, ', ' order by occurred_at) from public.stock_movements where workspace_id = pg_temp.u(100 + w)),
  '2031-01-05, 2031-02-10, 2031-02-10', 'goods come in and are used' || case w when 1 then ' on the days of the server' else ' on the chosen ones' end) from generate_series(1, 2) w;
select * from finish();
rollback;
