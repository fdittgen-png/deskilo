-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The record of the jobs: a quiet run writes nothing, the same records stuck renew one row, another set is a new one, and each failure
-- keeps the time since when it stands, also while it only meets another run. The reason is a word made from the code of the error.
begin;
select plan(12);

create function pg_temp.keep(p_at text, p_done int, p_failures jsonb default '[]') returns void language sql as $f$
  select public.maintenance_run_keep('probe', p_at::timestamptz, p_done, p_failures);
$f$;
create function pg_temp.f(p_item text, p_state text) returns jsonb language sql as $f$ select public.maintenance_failure('thing', p_item, p_state) $f$;
create function pg_temp.latest() returns text language sql as $f$
  select (select count(*) from public.maintenance_runs where job = 'probe') || ' ' || r.repeats || ' ' || (r.counts ->> 'done') || '/' || (r.counts ->> 'failed') || ' '
         || coalesce((select string_agg((x ->> 'item') || '=' || (x ->> 'reason') || '@' || to_char((x ->> 'since')::timestamptz at time zone 'UTC', 'HH24:MI'), ' '
                                        order by x ->> 'item' collate "C") from jsonb_array_elements(r.failures) x), '-')
    from public.maintenance_runs r where r.job = 'probe' order by r.finished_at desc limit 1;
$f$;

select is((select string_agg(c || '=' || public.maintenance_reason(c), ' ' order by n)
             from unnest(array['DKO02', 'P0001', '23505', '22P02', '42501', 'P0002', 'XX000', '40P01', '40001', '55P03']) with ordinality u(c, n)),
          'DKO02=refused P0001=refused 23505=broken_rule 22P02=bad_value 42501=not_allowed P0002=other XX000=other '
          || '40P01=met_another_run 40001=met_another_run 55P03=met_another_run', 'the reason is a word');
select is((select string_agg(public.maintenance_run_ends(c)::text, ' ' order by n) from unnest(array['53200', '57014', '23505', '40P01']) with ordinality u(c, n)),
          'true true false false', 'only the server itself ends a run');
do $$ begin perform pg_temp.keep('2026-12-28 01:00+00', 0); end $$;
select is(pg_temp.latest(), null, 'nothing to do and nothing stuck: no row');
do $$ begin perform pg_temp.keep('2026-12-28 01:01+00', 3); end $$;
select is(pg_temp.latest(), '1 0 3/0 -', 'a run that did something is a row');
do $$ begin perform pg_temp.keep('2026-12-28 01:02+00', 0); end $$;
select is(pg_temp.latest(), '1 0 3/0 -', 'a quiet run after it leaves it as it is');
do $$ begin perform pg_temp.keep('2026-12-28 01:03+00', 2); end $$;
select is(pg_temp.latest(), '1 1 5/0 -', 'the next that did something renews it');
do $$ begin perform pg_temp.keep('2026-12-28 01:04+00', 1, jsonb_build_array(pg_temp.f('b', '23505'), pg_temp.f('a', '22P02'))); end $$;
select is(pg_temp.latest(), '2 0 1/2 thing:a=bad_value@01:04 thing:b=broken_rule@01:04', 'something stuck is a new row');
do $$ begin perform pg_temp.keep('2026-12-28 01:05+00', 0, jsonb_build_array(pg_temp.f('a', '22P02'), pg_temp.f('b', '23505'))); end $$;
select is(pg_temp.latest(), '2 1 1/2 thing:a=bad_value@01:04 thing:b=broken_rule@01:04', 'the same stuck, in any order, renews the row');
do $$ begin perform pg_temp.keep('2026-12-28 01:06+00', 0, jsonb_build_array(pg_temp.f('a', '40P01'), pg_temp.f('b', '23505'), pg_temp.f('c', '40P01'))); end $$;
select is(pg_temp.latest(), '2 2 1/2 thing:a=bad_value@01:04 thing:b=broken_rule@01:04', 'one that met another run was not tried: it stays as it stood, and is no new failure');
do $$ begin perform pg_temp.keep('2026-12-28 01:07+00', 0, jsonb_build_array(pg_temp.f('b', 'DKO02'), pg_temp.f('d', '42501'), pg_temp.f('d', '23505'))); end $$;
select is(pg_temp.latest(), '3 0 0/2 thing:b=refused@01:04 thing:d=not_allowed@01:07', 'another set is a new row, and what stood before keeps its time');
do $$ begin perform pg_temp.keep('2026-12-28 01:08+00', 0); end $$;
select is(pg_temp.latest(), '4 0 0/0 -', 'nothing stuck any more is a new row, though the run did nothing');
do $$ begin perform pg_temp.keep('2026-12-28 01:09+00', 0, jsonb_build_array(pg_temp.f('b', '23505'))); end $$;
select is(pg_temp.latest(), '5 0 0/1 thing:b=broken_rule@01:09', 'stuck again, it stands since now');

select * from finish();
rollback;
