-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Three businesses that work together live through whole months on the real functions of the server, each step signed in as the
-- person who does it. The figures they must reach are worked out by hand and stand here before anything is run.
--
-- THE CLOCK. Many functions know only today: an invoice carries the day it is made, a movement of goods the moment it is booked.
-- So that a month can pass within one transaction, the test brings a clock of its own and leaves the code of the app as it is:
--   * the schema clock holds one moment; clock.now() and its three sisters answer it, and only the test moves it, always forward.
--   * a function that asks the time finds these first, because clock comes first in its search_path; its body is not touched.
--   * a column that is filled with the time by itself takes it from the clock.
--   * current_date is a word of the language and no search_path reaches it, and the time given as the default of an argument is
--     bound when the function is made. Those functions are restated from their own definition with this one word replaced, and the
--     test compares the definition before and after. No body of a function stands in this file.
-- The months are fixed (September, October and November 2026, each closed in the first days of the month after) and are not "the
-- last three": the figures are worked out by hand, and tax rules have dates.
-- What keeps the REAL day: policies, views, checks, the conditions of indexes and of triggers are bound to the time itself. The test
-- lists them; today that is one check, that nobody is born after today. For the months it means that nobody here has a birthday
-- entered. The tables of the platform (sign-in, files, secrets) keep the real time as well; no figure is read from them.
-- Everything here is undone at the end; three_businesses_undone.sql proves it.
-- utc-date-file: the word current_date is only looked for and replaced here; every day of the test is fixed or comes from the clock
--
-- THE CAST
-- Halle aux Bureaux (A), Pézenas: a coworking space, registered for VAT, monthly returns. Members Ana (a full membership) and Ben (a half one).
-- Atelier Souffle (B), Pézenas: a studio under the French scheme for small businesses (CGI art. 293 B): it charges no VAT and deducts none.
--   Customers Dora, Emil and Fay. Teachers: Jonas, who is C and sends invoices, and Gil, who sends none and has no VAT number.
-- Jonas Kern Bewegung (C), Freiburg: a freelancer in Germany, registered for VAT. Rents the room of A and teaches for B.
-- A and B are linked as supplier and customer, A and C as well, and C and B.
--
-- THE FIGURES OF SEPTEMBER 2026, worked out by hand and written down before the first run. EUR.
-- Prices with VAT are divided (net = gross / 1.2 or 1.055, rounded to the cent, VAT = the rest), prices without VAT are multiplied.
--
-- A sells                                                         net     VAT   gross   rate
--   A1 membership of Ana, 240.00 with VAT                       200.00   40.00  240.00   20 %
--   A2 membership of Ben, 130.00 with VAT (108.333)             108.33   21.67  130.00   20 %
--   A3 coffee to Ana, 2 bags at 7.90 with VAT (14.976)           14.98    0.82   15.80  5.5 %
--   A4 the room to C, 3 h and 2 h at 33.00 with VAT             137.50   27.50  165.00   20 %   (82.50 + 16.50, 55.00 + 11.00)
--   A5 coffee to B, 12 bags at 6.35 without VAT (VAT 4.191)      76.20    4.19   80.39  5.5 %
--   in all                                                      537.01   94.18  631.19
--   Why these rates. Memberships and room: the normal rate. A4: letting a room by the hour is a service connected with a building,
--     and its place is where the building stands (Directive 2006/112 art. 47, Regulation 282/2011 art. 31a; CGI art. 259 A 2). So the
--     German business pays French VAT and there is NO reverse charge. The app holds the same rule: a supply is of the kind "property"
--     unless it is said to be general, and property is taxed at home whoever the buyer is. A3 and A5: coffee beans to take home are
--     food, 5.5 % (CGI art. 278-0 bis). A5 stays within France, so it is an ordinary sale, although B charges no VAT itself.
-- A buys: 40 bags of coffee at 4.25 without VAT                 170.00    9.35  179.35  5.5 %   (deductible in full)
-- A's return for September: 20 %: 445.83 net, 89.17 VAT. 5.5 %: 91.18 net, 5.01 VAT. Output 94.18, input 9.35, to pay 84.83.
--   French VAT on services falls due when they are paid, on goods when they are delivered (CGI art. 269). Every service of this month
--   is paid within it, so both ways of counting give the same figures.
-- A's money: in 240.00 (Ana, transfer) + 130.00 (Ben, online) + 165.00 (C) + 50.00 (B, a part) = 585.00; out 179.35 (coffee) and the
--   fee of the provider 2.15 (1.5 % + 0.20), so the provider pays out 127.85. The fee is a payment service without VAT (CGI art. 261 C).
-- A is owed: Ana 15.80 (A3), B 30.39 (80.39 - 50.00), Ben and C nothing: 46.19 = 631.19 - 585.00. A owes nothing.
-- A's stock of coffee, each lot at its own cost: opening 10 at 4.10 = 41.00, bought 40 at 4.25 = 170.00. Ana's 2 leave the opening lot,
--   B's 12 the new one. Left 8 at 4.10 = 32.80 and 28 at 4.25 = 119.00: 36 bags, 151.80. (An average would give 151.92, first in first
--   out 153.00: a mix-up shows.)
--
-- B sells, all without VAT (art. 293 B, category E)
--   B1 Dora, a pass of 4 places     62.00     B2 Emil, a pass of 10 places   140.00     B3 Fay, one place   18.00     in all 220.00
-- B buys
--   A5 coffee from A   80.39 with VAT, none of it deductible: the VAT is part of the cost
--   C1 one class taught by C   85.00 without VAT. General service between two businesses, the place is where the customer is (Directive
--      art. 44, CGI art. 259 1°): reverse charge. That holds for B although it charges no VAT itself: it owes 17.00 of French VAT on it
--      and may not deduct it (CGI art. 283-2, 293 B). C1 says so and carries 0.00 of VAT; the 17.00 are B's and stand on no invoice.
--   G1 one class taught by Gil   41.50, no VAT, a bill made from the fee statement
-- B's return: no turnover. The 17.00 are for a return that a business without VAT does not make in the app: named here, not asserted.
-- B's money: in 62.00 (Dora) + 100.00 (Emil, a part) + 18.00 (Fay) = 180.00; out 50.00 (A) + 85.00 (C) + 41.50 (Gil) = 176.50.
-- B is owed: Emil 40.00. B owes: A 30.39, the same as A is owed by B. The teachers nothing.
-- B's stock of coffee: 12 bags, 80.39: VAT that cannot be deducted belongs to the cost of goods (PCG art. 213-31).
-- Fee statements of B for September: C one class 85.00, answered by the invoice C1; Gil one class 41.50, his bill G1.
-- Classes: 15 September with C: Dora, Emil and Fay came. 17 September with Gil: Dora came, Emil did not and his place is used up.
--   Left on the passes: Dora 2 of 4, Emil 8 of 10.
--
-- C sells: C1, 85.00 net, 0.00 VAT, reverse charge (§ 13b, § 3a Abs. 2 UStG). C's return: no German VAT, 85.00 of services to another
--   country of the Union, input tax 0.00.
-- C buys: A4, 165.00. The 27.50 are FRENCH VAT: not deductible in a German return, only by the refund of Directive 2008/9. All of it is cost.
-- C's money: in 85.00, out 165.00. C is owed nothing and owes nothing.
--
-- THE DAYS: 1 prices, items, opening stock. 2 memberships invoiced (A1, A2). 3 passes and the place sold and invoiced (B1, B2, B3), Dora and
-- Fay pay, Emil pays a part. 4 Ana pays by transfer. 5 Ben pays online. 7 the coffee ordered on the 3rd arrives at A, 8 its bill, approved,
-- 9 paid. The provider pays out. 10 coffee to Ana (A3). 11 B orders coffee from A, 14 A delivers and invoices (A5), 15 B receives it and
-- takes the invoice over, 16 pays a part. 15 and 22 C has the room, 24 A4, 25 paid. 15 and 17 the classes. 30 fee statements, G1, C1, both
-- paid. 3 to 5 October: checks, A's return, the three months closed.
begin;
select plan(9);

-- ---------------------------------------------------------------------------------------------------------------- the clock
create schema clock;
create table clock.at (t timestamptz not null);
insert into clock.at values ('2026-09-01 08:00+02');
-- the moment it is in the test
create function clock.now() returns timestamptz language sql stable security definer set search_path = pg_catalog as $f$ select t from clock.at $f$;
create function clock.clock_timestamp() returns timestamptz language sql stable security definer set search_path = pg_catalog as $f$ select t from clock.at $f$;
create function clock.statement_timestamp() returns timestamptz language sql stable security definer set search_path = pg_catalog as $f$ select t from clock.at $f$;
create function clock.transaction_timestamp() returns timestamptz language sql stable security definer set search_path = pg_catalog as $f$ select t from clock.at $f$;
grant usage on schema clock to public;
grant execute on all functions in schema clock to public;
-- moves the clock to a later moment; a step back is a mistake of the test
create function clock.move(p_to timestamptz) returns void language plpgsql as $f$
begin
  if p_to < (select t from clock.at) then raise exception 'the clock goes forward only: % is before %', p_to, (select t from clock.at); end if;
  update clock.at set t = p_to;
end $f$;
-- one minute later, so that what follows is younger than what was before
create function clock.tick() returns void language sql as $f$ update clock.at set t = t + interval '1 minute' $f$;
revoke execute on function clock.move(timestamptz), clock.tick() from public;

-- whether a text calls for the time by a name that a search_path can lead to the clock
create function clock.calls(p_text text) returns boolean language sql immutable as $f$
  select coalesce(regexp_replace(p_text, 'clock\.\w+\(\)', '', 'g') ~* '\m(now|clock_timestamp|statement_timestamp|transaction_timestamp|timeofday)\s*\(\s*\)', false)
$f$;
-- whether a text asks for the time by a word of the language, or by a literal, that nothing can lead elsewhere
create function clock.words(p_text text) returns boolean language sql immutable as $f$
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
-- what the app has that is bound to the time itself and keeps the real day, one line of text; the platform's own tables are not asked
create function clock.real_day() returns text language sql as $f$
  select coalesce(string_agg(x, '; ' order by x collate "C"), '') from (
    select 'policy ' || schemaname || '.' || tablename || ' ' || policyname, concat_ws(' ', qual, with_check) from pg_policies where schemaname in ('public', 'storage')
    union all select 'view ' || schemaname || '.' || viewname, definition from pg_views where schemaname = 'public'
    union all select 'view ' || schemaname || '.' || matviewname, definition from pg_matviews where schemaname = 'public'
    union all select 'check ' || coalesce((select relname from pg_class where oid = conrelid), (select typname from pg_type where oid = contypid)) || ' ' || conname,
      pg_get_constraintdef(oid) from pg_constraint where contype = 'c' and connamespace = 'public'::regnamespace
    union all select 'index ' || schemaname || '.' || indexname, indexdef from pg_indexes where schemaname = 'public'
    union all select 'trigger ' || c.relname || ' ' || t.tgname, pg_get_triggerdef(t.oid) from pg_trigger t join pg_class c on c.oid = t.tgrelid
      where not t.tgisinternal and c.relnamespace in ('public'::regnamespace, 'auth'::regnamespace)
  ) m(x, body) where clock.calls(body) or clock.words(body)
$f$;

-- the clock is set: what was restated, with its definition before and after, stays to be compared
create temp table restated (sig text, before text, after text);
do $do$
declare f record; d record; v_new text;
begin
  for f in select * from clock.functions where clock.words(prosrc) or clock.calls(arguments) or clock.words(arguments) loop
    v_new := regexp_replace(replace(pg_get_functiondef(f.oid), 'DEFAULT now()', 'DEFAULT clock.now()'), '\mcurrent_date\M', '(clock.now())::date', 'gi');
    insert into restated values (f.sig, pg_get_functiondef(f.oid), null);
    execute v_new;
    update restated set after = pg_get_functiondef(f.oid) where sig = f.sig;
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
end $do$;

select is((select coalesce(string_agg(distinct s.nspname, ' '), '') from pg_proc p join pg_namespace s on s.oid = p.pronamespace
  where s.nspname not in ('public', 'pg_catalog', 'information_schema', 'extensions', 'clock',
      'auth', 'cron', 'graphql', 'graphql_public', 'net', 'pgbouncer', 'pgmq', 'pgsodium', 'realtime', 'storage', 'supabase_functions', 'supabase_migrations', 'vault')
    and s.nspname not like 'pg\_%' and s.nspname not like '\_%' and (clock.calls(p.prosrc) or clock.words(p.prosrc))), '',
  'the functions of the app that ask the time all stand in one schema, which the clock reaches');
select is(clock.missed(), '', 'no function and no column of the app asks the time without getting it from the clock');
select is(clock.real_day(), 'check profile_birthdays profile_birthdays_plausible',
  'one check keeps the real day, and no policy, view, index or trigger does');
select ok((select count(*) > 0 from restated where before ~* '\mcurrent_date\M'), 'there are functions with the word current_date, so the comparison below compares something');
select is((select coalesce(string_agg(sig, '; ' order by sig collate "C"), '') from restated
  where replace(replace(after, '(clock.now())::date', 'current_date'), 'DEFAULT clock.now()', 'DEFAULT now()')
    is distinct from regexp_replace(before, '\mcurrent_date\M', 'current_date', 'gi')), '',
  'a restated function is its present definition but for that word');

-- one of each kind, made after the clock was set, as a later migration might: the clock names it
create function public.clock_planted() returns timestamptz language sql stable as $f$ select now() $f$;
create function public.clock_planted_day(p_day date default current_date) returns date language sql stable as $f$ select p_day $f$;
create table public.clock_planted_rows (at timestamptz default now(), constraint clock_planted_check check (at <= now()));
select is(clock.missed(), 'default clock_planted_rows.at; function clock_planted(); function clock_planted_day(date)',
  'a function or a column that comes later and asks the time by itself is named');
select is(clock.real_day(), 'check clock_planted_rows clock_planted_check; check profile_birthdays profile_birthdays_plausible', 'and so is a check');
drop table public.clock_planted_rows;
drop function public.clock_planted(), public.clock_planted_day(date);

-- ---------------------------------------------------------------------------------------------------------------- the people
-- person or business n
create function pg_temp.u(n int) returns uuid language sql immutable as $f$ select format('00000000-0000-4000-8567-%s', lpad((n + 567100000)::text, 12, '0'))::uuid $f$;
insert into auth.users (id, email) values (pg_temp.u(1), 'halle@three.test');
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by)
values (pg_temp.u(101), 'Halle aux Bureaux', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1));
select is((select format('%s %s', public.workspace_today(id), to_char(created_at at time zone timezone, 'YYYY-MM-DD HH24:MI')) from public.workspaces where id = pg_temp.u(101)),
  '2026-09-01 2026-09-01 08:00', 'the business was made on the first of September, and that is its today');
select clock.move('2026-09-01 23:30+02');
select clock.move('2026-09-02 00:30+02');
select is((select public.workspace_today(id)::text from public.workspaces where id = pg_temp.u(101)), '2026-09-02',
  'half an hour after midnight it is the second of September there, though not yet in universal time');

select * from finish();
rollback;
