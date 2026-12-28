-- SPDX-License-Identifier: AGPL-3.0-or-later
-- three_businesses.sql brings a clock of its own into its transaction and undoes it at the end. This file asks whether anything of
-- it stayed behind. Its name sorts after that file, so where one database takes all files one after another, as in the nightly run,
-- it looks at the database that file has just left. In a merge run the files work side by side on copies of the database: there it
-- proves only that no migration brought the clock along.
begin;
select plan(5);

select hasnt_schema('clock', 'the schema of the clock is gone');
select is((select coalesce(string_agg(p.oid::regprocedure::text, '; ' order by p.proname collate "C"), '') from pg_proc p
  where exists (select 1 from unnest(p.proconfig) c where c ~ '^search_path=.*\mclock\M') or p.prosrc ~ '\mclock\.\w+\(\)'
    or pg_get_expr(p.proargdefaults, 0) ~ '\mclock\.\w+\(\)'), '', 'no function looks for the clock or names it');
select is((select coalesce(string_agg(d.adrelid::regclass::text, '; '), '') from pg_attrdef d where pg_get_expr(d.adbin, d.adrelid) ~ '\mclock\.\w+\(\)'), '',
  'no column is filled from it');
select ok(now() = pg_catalog.now() and abs(extract(epoch from pg_catalog.clock_timestamp() - now())) < 600, 'now() is the real time');
insert into auth.users (id, email) values ('00000000-0000-4000-8567-000567100901', 'undone@three.test');
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by)
values ('00000000-0000-4000-8567-000567100902', 'After the months', 'FR', 'EUR', 'Europe/Paris', '00000000-0000-4000-8567-000567100901');
select is((select format('%s %s', public.workspace_today(id), created_at) from public.workspaces where id = '00000000-0000-4000-8567-000567100902'),
  format('%s %s', (pg_catalog.now() at time zone 'Europe/Paris')::date, pg_catalog.now()), 'a business made now is made today');

select * from finish();
rollback;
