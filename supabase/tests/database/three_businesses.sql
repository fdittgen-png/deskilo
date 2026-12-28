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
