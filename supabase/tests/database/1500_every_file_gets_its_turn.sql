-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The sweep of the files without an original gets round to every file. 450 files of one and the same moment, ten at the front that are never
-- removed. Reporting, each is named once in three nights and the fourth begins again. Removing, all but the ten are gone after three nights.
-- A run that broke off is taken up from the old place, and one that finishes after its lease was taken over moves nothing.
begin;
select plan(16);

create function pg_temp.obj(n int) returns text language sql immutable as $$
  select '00000000-0000-4000-8000-000056240001/00000000-0000-4000-8000-000056240002/' || lpad(to_hex(n), 64, '0') || '.pdf';
$$;
create temp table named (night int, name text);
create temp table lease (who text primary key, token uuid, names text[]);
-- one run takes its lease and its files
create function pg_temp.claim(p_who text) returns int language plpgsql as $f$
declare c record;
begin
  delete from pg_temp.lease l where l.who = p_who;
  select * into c from public.invoice_originals_sweep_claim_v1(900);
  if c.lease_token is null then return null; end if;
  insert into pg_temp.lease select p_who, c.lease_token, array(select e ->> 'name' from jsonb_array_elements(c.candidates) with ordinality t(e, n) order by n);
  return jsonb_array_length(c.candidates);
end $f$;
-- it removes the files it was given from one number to another, all but the ten at the front, as the storage does
create function pg_temp.remove(p_who text, p_from int, p_to int) returns void language plpgsql as $f$
begin
  perform set_config('storage.allow_delete_query', 'true', true);
  delete from storage.objects o using pg_temp.lease l
   where l.who = p_who and o.bucket_id = 'invoice-originals' and o.name = any (l.names[p_from:p_to]) and o.name > pg_temp.obj(10);
end $f$;
create function pg_temp.finish(p_who text) returns boolean language sql as $f$
  select public.maintenance_finish_v1('invoice-originals-sweep', l.token, now(), '{"candidates": 1, "removed": 0}', '[]') from pg_temp.lease l where l.who = p_who;
$f$;
-- a whole night that reports
create function pg_temp.night(p_n int) returns int language plpgsql as $f$
declare v int;
begin
  v := pg_temp.claim('night');
  insert into pg_temp.named select p_n, unnest(l.names) from pg_temp.lease l where l.who = 'night';
  perform pg_temp.finish('night');
  return v;
end $f$;
create function pg_temp.left_over() returns int language sql as $f$ select count(*)::int from storage.objects o where o.bucket_id = 'invoice-originals' $f$;

do $$ begin
  perform set_config('storage.allow_delete_query', 'true', true);
  delete from storage.objects where bucket_id = 'invoice-originals';
  delete from public.maintenance_state where job = 'invoice-originals-sweep';
  insert into storage.objects (bucket_id, name, created_at) select 'invoice-originals', pg_temp.obj(n), date_trunc('second', now()) - interval '3 days' from generate_series(1, 450) n;
end $$;

-- ── reporting ──
select is(pg_temp.night(1) || ' ' || pg_temp.night(2) || ' ' || pg_temp.night(3), '200 200 50', 'three nights take 450 files');
select is((select count(distinct name) || ' of ' || count(*) from named), '450 of 450', 'each is named once');
select is(pg_temp.night(4), 200, 'the fourth night begins again');
select is((select min(name) || ' ' || max(name) from named where night = 4), pg_temp.obj(1) || ' ' || pg_temp.obj(200), 'with the oldest');
-- the end reached exactly
do $$ begin
  delete from storage.objects where bucket_id = 'invoice-originals' and name > pg_temp.obj(400);
  perform pg_temp.night(5);
end $$;
select is(pg_temp.night(6), 200, 'when a run ended exactly at the end, the next loses no night');
select is((select min(name) from named where night = 6), pg_temp.obj(1), 'it begins with the oldest');

-- ── removing ──
do $$ begin
  insert into public.setting_values (scope, key, value) values ('platform', 'records.invoice_originals_sweep', '"remove"');
  delete from public.maintenance_state where job = 'invoice-originals-sweep';
  insert into storage.objects (bucket_id, name, created_at) select 'invoice-originals', pg_temp.obj(n), date_trunc('second', now()) - interval '3 days' from generate_series(401, 450) n;
end $$;
do $$ begin
  for n in 1 .. 3 loop
    perform pg_temp.claim('w');
    perform pg_temp.remove('w', 1, 200);
    perform pg_temp.finish('w');
  end loop;
end $$;
select is(pg_temp.left_over(), 10, 'after three nights only the ten are left');
select is(pg_temp.claim('w'), 10, 'and they are looked at again');

-- ── a run that broke off ──
do $$ begin
  perform pg_temp.finish('w');
  delete from storage.objects where bucket_id = 'invoice-originals';
  delete from public.maintenance_state where job = 'invoice-originals-sweep';
  insert into storage.objects (bucket_id, name, created_at) select 'invoice-originals', pg_temp.obj(n), date_trunc('second', now()) - interval '3 days' from generate_series(1, 450) n;
  -- a first night through, so that there is a place to come back to: 11 to 200 are gone
  perform pg_temp.claim('w');
  perform pg_temp.remove('w', 1, 200);
  perform pg_temp.finish('w');
  -- the second breaks off after its first hundred, 201 to 300
  perform pg_temp.claim('first');
  perform pg_temp.remove('first', 1, 100);
end $$;
select is(pg_temp.claim('second'), null, 'while its lease lasts nobody else begins');
-- its lease runs out; a file it was given has become a file in use
do $$ begin
  update public.maintenance_state set lease_until = now() - interval '1 second' where job = 'invoice-originals-sweep';
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  values ('00000000-0000-4000-8000-000056240009', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'place5624@example.test', '', now(), now(), now());
  update public.profiles set avatar_path = pg_temp.obj(350) where id = '00000000-0000-4000-8000-000056240009';
end $$;
select is(pg_temp.claim('second'), 149, 'the second takes up what is left behind the old place, without the file now in use');
select is((select names[1] from lease where who = 'second'), pg_temp.obj(301), 'from the first file that is still there');
select is(pg_temp.finish('first'), false, 'the first finishes late, and its record is not taken');
select is((select place_name || ' ' || (handed_name is null) from public.maintenance_state where job = 'invoice-originals-sweep'), pg_temp.obj(200) || ' true',
          'it moves neither the place nor what the second was given');
do $$ begin perform pg_temp.remove('second', 1, 200); end $$;
select is(pg_temp.finish('second'), true, 'the second finishes');
select is((select string_agg(ltrim(split_part(split_part(o.name, '/', 3), '.', 1), '0'), ' ' order by o.name) from storage.objects o where o.bucket_id = 'invoice-originals'),
          '1 2 3 4 5 6 7 8 9 a 15e', 'nothing is left out: the ten, and the file in use, 350');
select is((select count(*)::int from public.maintenance_state where job = 'invoice-originals-sweep' and place_name is null and lease_token is null), 1, 'and the next night begins with the oldest');

select * from finish();
rollback;
