-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1543: a file with customers or items is brought on the day of its business, and what it says of people is emptied after the days
-- that really passed: neither a month that is run through nor a date set back empties it at once or keeps it for ever. Rolled back.
begin;
select no_plan();
create function pg_temp.u(n int) returns uuid language sql immutable as $f$ select ('15440000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $f$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'brought@example.test', '', now(), now(), now());
-- 1 stands on a chosen date, 2 has real time
insert into public.workspaces (id, name, environment, country_code, currency_code, timezone, created_by, feature_flags)
select pg_temp.u(100 + n), 'Brought ' || n, 'dev', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"systemDate": true}' from generate_series(1, 2) n;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) select pg_temp.u(200 + w), pg_temp.u(100 + w), pg_temp.u(1), true, true, 'active' from generate_series(1, 2) w;
create function pg_temp.stands(p_at timestamptz) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  insert into public.workspace_clocks as c (workspace_id, chosen_at, stands_at, set_by) values (pg_temp.u(101), p_at, p_at, pg_temp.u(1))
    on conflict (workspace_id) do update set chosen_at = excluded.chosen_at, stands_at = excluded.stands_at, set_at = clock_timestamp();
  perform set_config('deskilo.clock', '', true), set_config('request.jwt.claims', '', true);
end $f$;
-- a file of the business w with one line about a person
create function pg_temp.brings(w int, n int) returns void language sql as $f$
  insert into public.take_on_batches (id, workspace_id, kind, file_name, sha256, state) values (pg_temp.u(300 + n), pg_temp.u(100 + w), 'customers', 'f' || n || '.csv', repeat(n::text, 64), 'applied');
  insert into public.take_on_rows (workspace_id, batch_id, line, key, data) values (pg_temp.u(100 + w), pg_temp.u(300 + n), 1, 'k', '{"name": "Synthetic"}') $f$;
create function pg_temp.day_(n int) returns text language sql stable as $f$ select to_char(brought_at at time zone 'Europe/Paris', 'YYYY-MM-DD HH24:MI') from public.take_on_batches where id = pg_temp.u(300 + n) $f$;
create function pg_temp.kept(n int) returns boolean language sql stable as $f$ select data is not null from public.take_on_rows where batch_id = pg_temp.u(300 + n) $f$;

select pg_temp.brings(1, 1); -- before a date was chosen
select pg_temp.stands('2031-01-01 00:30+01');
select pg_temp.brings(1, 2), pg_temp.brings(2, 3);
select is(pg_temp.day_(2), '2031-01-01 00:30', 'a file is brought on the day of its business');
select is(pg_temp.day_(3), to_char(now() at time zone 'Europe/Paris', 'YYYY-MM-DD HH24:MI'), 'that of a business in real time on the real one');
select pg_temp.stands('2031-03-15 10:00+01');
do $$ begin perform public.take_on_values_purge(); end $$;
select is(array[pg_temp.kept(1), pg_temp.kept(2)], '{t,t}', 'ten weeks further on the calendar of the business nothing is emptied at once');
select pg_temp.stands('2019-01-10 10:00+01');
select pg_temp.brings(1, 4);
do $$ begin perform public.take_on_values_purge(); end $$;
select is(array[pg_temp.kept(1), pg_temp.kept(2), pg_temp.kept(4)], '{t,t,t}', 'nor on a date long ago, also not what is brought then');
-- the same file once more after it was emptied: the page gets its new day, and the days that count begin anew
update public.take_on_rows set data = null where batch_id = pg_temp.u(302);
update public.take_on_batches set emptied_at = now() where id = pg_temp.u(302);
update public.take_on_batches set brought_at = public.business_now(workspace_id), emptied_at = null where id = pg_temp.u(302);
update public.take_on_rows set data = '{"name": "Synthetic"}' where batch_id = pg_temp.u(302);
select is(pg_temp.day_(2), '2019-01-10 10:00', 'brought again, it has the day of that');
select ok((select prosrc !~ 'brought_at = now\(\)' from pg_proc where oid = 'public.take_on_rows_refill'::regproc), 'as the way of a file that is brought again writes it');
-- the days that really passed count, for each of them
update public.take_on_batches set values_since = now() - interval '900 days' where id = pg_temp.u(304);
update public.take_on_batches set brought_at = now() - interval '900 days' where id = pg_temp.u(303);
do $$ begin perform public.take_on_values_purge(); end $$;
select is(array[pg_temp.kept(2), pg_temp.kept(3), pg_temp.kept(4)], '{t,f,f}', 'after the real days the lines are emptied, with a chosen date too');
select ok(not has_column_privilege('authenticated', 'public.take_on_batches', 'values_since', 'update'), 'no app writes since when the values are here');
select * from finish();
rollback;
