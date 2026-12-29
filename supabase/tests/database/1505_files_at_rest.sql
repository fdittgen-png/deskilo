-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The files of a business at rest: whoever may write them otherwise can put, replace, move and remove none, reading goes on, and the
-- files of every other business and of every person are as before. Rolled back.
begin;
select plan(27);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8505-%s', lpad(n::text, 12, '0'))::uuid
$f$;
-- a statement as person n: the rows it touched, or the code and the reason of its refusal
create or replace function pg_temp.does(n int, p_sql text) returns text language plpgsql as $f$
declare v bigint; d text; r text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql;
    get diagnostics v = row_count;
    r := v::text;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    r := sqlstate || coalesce(' ' || case when d like '{%' then d::jsonb ->> 'reason' end, '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return r;
end $f$;
-- what person n is told by a question with one answer
create or replace function pg_temp.hears(n int, p_sql text) returns text language plpgsql as $f$
declare r text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin execute p_sql into r; exception when others then r := sqlstate; end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return r;
end $f$;
create or replace function pg_temp.shop(p_name text) returns uuid language sql stable as $f$
  select id from public.workspaces where name = p_name and environment = 'dev'
$f$;
create or replace function pg_temp.puts(n int, p_shop text, p_file text, p_bucket text default 'floor-plans') returns text language sql as $f$
  select pg_temp.does(n, format('insert into storage.objects (bucket_id, name) values (%L, %L)', p_bucket, pg_temp.shop(p_shop) || '/' || p_file))
$f$;
-- person 1 owns the business that rests, 2 another one
do $$
declare r text;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'files-' || n || '@test.example', '', now(), now(), now()
    from generate_series(1, 2) n;
  r := pg_temp.does(1, format('select public.create_workspace_once(%L, ''Resting shop'', ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', false, ''{}'')', pg_temp.u(11)));
  if r <> '1' then raise exception 'fixture: %', r; end if;
  r := pg_temp.does(2, format('select public.create_workspace_once(%L, ''Open shop'', ''FR'', ''EUR'', ''Europe/Paris'', ''dev'', false, ''{}'')', pg_temp.u(12)));
  if r <> '1' then raise exception 'fixture: %', r; end if;
end $$;

select is(pg_temp.puts(1, 'Resting shop', 'plan'), '1', 'before the rest its owner puts a file');
select is(pg_temp.puts(2, 'Open shop', 'plan'), '1', 'and so does the owner of the other business');
insert into public.businesses_at_rest (workspace_id, reason) values (pg_temp.shop('Resting shop'), 'other');

select is(pg_temp.puts(1, 'Resting shop', 'second'), 'DKR24 at_rest', 'at rest a new file gets the answer every change gets');
select is(pg_temp.puts(1, 'Resting shop', 'report/logo.png'), 'DKR24 at_rest', 'a picture of the documents as well');
select is(pg_temp.does(1, format('select public.file_change_allowed(''bank-statements'', %L, null)', pg_temp.shop('Resting shop') || '/' || repeat('a', 64))),
  'DKR24 at_rest', 'and a bank statement');
select is(pg_temp.does(1, format('select public.file_change_allowed(''invoice-originals'', %L, null)', pg_temp.shop('Resting shop') || '/' || pg_temp.u(9) || '/a.pdf')),
  'DKR24 at_rest', 'and an invoice');
select is(pg_temp.does(1, format('update storage.objects set metadata = ''{"size": 1}'' where name = %L', pg_temp.shop('Resting shop') || '/plan')),
  'DKR24 at_rest', 'a file is not replaced');
select is(pg_temp.does(1, format('update storage.objects set bucket_id = ''avatars'', name = %L where name = %L', pg_temp.u(1) || '/away', pg_temp.shop('Resting shop') || '/plan')),
  'DKR24 at_rest', 'and not moved out of the business');
select is(pg_temp.does(1, format('select 1 from storage.objects where name = %L', pg_temp.shop('Resting shop') || '/plan')), '1', 'it is read as before');
select set_config('storage.allow_delete_query', 'true', true);
select is(pg_temp.does(1, format('delete from storage.objects where name = %L', pg_temp.shop('Resting shop') || '/plan')), '0', 'a removal takes nothing away');
select is(pg_temp.puts(2, 'Resting shop', 'foreign'), '42501', 'somebody else is not told that it rests');
select is(pg_temp.puts(2, 'Open shop', 'second'), '1', 'the other business puts files');
select is(pg_temp.does(2, 'delete from storage.objects where bucket_id = ''floor-plans'''), '2', 'and removes its own, with a file of the resting one in the same bucket');
select is(pg_temp.does(1, format('insert into storage.objects (bucket_id, name) values (''avatars'', %L)', pg_temp.u(1) || '/face')), '1',
  'the picture of a person does not rest');
insert into storage.objects (bucket_id, name) values ('floor-plans', pg_temp.shop('Resting shop') || '/of-the-tool');
select is((select count(*)::int from storage.objects where name like pg_temp.shop('Resting shop') || '/%'), 2, 'the server itself writes: the tool brings files to a business that rests');
-- the first folder is read as the rules that allow a write read it: they take an id in every form the database takes
create temp table spelled as
select form, pg_temp.shop('Resting shop') as shop, case form
    when 'without hyphens' then replace(pg_temp.shop('Resting shop')::text, '-', '')
    when 'in braces' then '{' || pg_temp.shop('Resting shop') || '}'
    else 'A' || substr(upper(pg_temp.shop('Resting shop')::text), 2) end as folder
  from unnest(array['without hyphens', 'in braces']) form;
grant select on spelled to authenticated;
select is(pg_temp.does(1, format('insert into storage.objects (bucket_id, name) values (''floor-plans'', %L)', folder || '/plan')), '42501',
  'a folder written ' || form || ' is no way in') from spelled order by form;
select is(pg_temp.does(1, format('insert into storage.objects (bucket_id, name) values (''floor-plans'', %L)', upper(pg_temp.shop('Resting shop')::text) || '/plan'))
  = any (case when upper(pg_temp.shop('Resting shop')::text) = pg_temp.shop('Resting shop')::text then array['DKR24 at_rest'] else array['42501'] end), true,
  'nor one in capitals');
insert into storage.objects (bucket_id, name) select 'floor-plans', folder || '/old' from spelled;
select is(pg_temp.does(1, format('delete from storage.objects where name = %L', folder || '/old')), '0', 'a file that lies in a folder written ' || form || ' stays')
  from spelled order by form;
-- who does not belong to a business hears the same whether it rests or not
select is(pg_temp.hears(2, format('select public.file_change_allowed(''floor-plans'', %L, null)::text || public.file_at_rest(''floor-plans'', %L)::text',
    pg_temp.shop('Resting shop') || '/x', pg_temp.shop('Resting shop') || '/x')),
  pg_temp.hears(1, format('select public.file_change_allowed(''floor-plans'', %L, null)::text || public.file_at_rest(''floor-plans'', %L)::text',
    pg_temp.shop('Open shop') || '/x', pg_temp.shop('Open shop') || '/x')), 'somebody else hears the same of a business that rests and of one that does not');
select is(pg_temp.hears(1, format('select public.file_at_rest(''floor-plans'', %L)::text', pg_temp.shop('Resting shop') || '/x')), 'true', 'its own people hear it');
select is_empty($$select p.proname from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('file_business', 'file_change_allowed', 'file_at_rest', 'file_business_rests')
  and has_function_privilege('anon', p.oid, 'execute')$$, 'nobody asks without a sign-in');
select results_eq($$select p.proname::text collate "default" from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('file_change_allowed', 'file_at_rest') and p.provolatile = 'v' order by 1$$,
  array['file_at_rest', 'file_change_allowed'], 'both look afresh, not at the moment the statement began');
delete from public.businesses_at_rest where workspace_id = pg_temp.shop('Resting shop');
select is(pg_temp.puts(1, 'Resting shop', 'later'), '1', 'after waking everything is as before');
select is(pg_temp.does(1, format('insert into storage.objects (bucket_id, name) values (''floor-plans'', %L)', folder || '/plan')), '42501',
  'and a business has one folder, not a second one written ' || form) from spelled order by form;
select * from finish();
rollback;
