-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The till journal is signed past entries that cannot be signed. A run takes 200; 200 that cannot be signed stand at the front and
-- one that can behind them: the first run signs none, the second the one behind, and the others come round again. The journal, its
-- chain, the close of its month and its archive are the same whichever entry was signed first. Rolled back.
begin;
select plan(24);

create function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select ('00000000-0000-4000-8000-00005735' || lpad(n::text, 4, '0'))::uuid
$f$;
create function pg_temp.run_as(p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'stuck-entry@example.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags)
select pg_temp.u(100 + n), 'Caisse ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
       '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterIscaFr": true}'
  from generate_series(1, 2) n;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
select pg_temp.u(200 + n), pg_temp.u(100 + n), pg_temp.u(1), true, true, 'active' from generate_series(1, 2) n;

-- 201 entries of the first business on one till, a minute apart in the month before this one, and one of the second, the newest of all
do $$ begin
  perform public.counter_journal_key_store_v1(pg_temp.u(100 + n), repeat('A', 87) || '=', 'private-' || n) from generate_series(1, 2) n;
  -- what the settings of the new businesses wrote is signed first
  perform public.counter_journal_sign_v1(e.id, repeat('A', 86) || '==') from public.counter_journal_entries e where e.signature = '';
  for i in 1..201 loop
    perform public.counter_journal_append(pg_temp.u(101), 'till:' || pg_temp.u(301), 'receipt', null, jsonb_build_object('currency', 'EUR', 'total_minor', i));
  end loop;
  perform public.counter_journal_append(pg_temp.u(102), 'till:' || pg_temp.u(302), 'receipt', null, '{"currency": "EUR", "total_minor": 1}');
end $$;
-- the system stamps the time of an entry: these are older
set local session_replication_role = replica;
update public.counter_journal_entries set created_datetime = date_trunc('month', now(), 'Europe/Paris') - interval '10 days' + make_interval(mins => position::int),
       occurred_at = date_trunc('month', now(), 'Europe/Paris') - interval '10 days' + make_interval(mins => position::int) where stream <> 'business';
update public.counter_journal_entries set created_datetime = now() - interval '1 minute' where workspace_id = pg_temp.u(102) and stream <> 'business';
set local session_replication_role = origin;

-- the entries from the first of these positions to the second cannot be signed
create function pg_temp.fault() returns trigger language plpgsql as $f$
begin
  if new.workspace_id = pg_temp.u(101) and new.stream <> 'business' and new.position between current_setting('t.from')::int and current_setting('t.to')::int then
    raise exception 'this entry cannot be signed' using errcode = '23514';
  end if;
  return new;
end $f$;
create trigger zz_fault before update on public.counter_journal_entries for each row execute function pg_temp.fault();
create function pg_temp.stuck(p_from int, p_to int) returns void language sql as $f$
  select set_config('t.from', p_from::text, true), set_config('t.to', p_to::text, true)
$f$;
-- a run as counter-journal-sign makes it: 200 at a time, a business of which one failed is left out of the rest of the run, and each
-- entry that failed is marked. Answers how many it signed
create function pg_temp.run() returns int language plpgsql as $f$
declare w record; v_skip uuid[] := '{}'; v_signed int := 0; v_met boolean;
begin
  loop
    v_met := false;
    for w in select * from public.counter_journal_unsigned_v1(200, v_skip) loop
      v_met := true;
      begin
        perform public.counter_journal_sign_v1(w.entry_id, repeat('A', 86) || '==');
        v_signed := v_signed + 1;
      exception when others then
        v_skip := v_skip || w.workspace_id;
        if to_regprocedure('public.counter_journal_tried_v1(uuid)') is not null then
          execute 'select public.counter_journal_tried_v1($1)' using w.entry_id;
        end if;
      end;
    end loop;
    exit when not v_met;
  end loop;
  return v_signed;
end $f$;
-- the positions of the first business that wait for a signature, the first, the last and how many
create function pg_temp.waits() returns text language sql as $f$
  select coalesce(min(position) || '-' || max(position), 'none') || ' ' || count(*) from public.counter_journal_entries
   where workspace_id = pg_temp.u(101) and stream <> 'business' and signature = ''
$f$;
create function pg_temp.marks() returns int language plpgsql as $f$
declare n int;
begin
  if to_regclass('public.counter_journal_tries') is null then return -1; end if;
  execute 'select count(*)::int from public.counter_journal_tries' into n;
  return n;
end $f$;
-- everything the journal says but the signatures
create function pg_temp.journal() returns text language sql as $f$
  select md5(string_agg((to_jsonb(e) - array['signature', 'signature_algo', 'key_id', 'signed_at'] - public.system_column_names())::text, '' order by e.workspace_id, e.stream, e.position))
    from public.counter_journal_entries e where e.stream <> 'business'
$f$;
do $$ begin perform set_config('t.journal', pg_temp.journal(), true); end $$;

-- ── 200 that cannot be signed and one behind them ──
do $$ begin perform pg_temp.stuck(1, 200); end $$;
select is(pg_temp.run() || ', waits ' || pg_temp.waits(), '1, waits 1-201 201', 'a run full of entries that cannot be signed signs the one of the other business alone');
select is(pg_temp.run() || ', waits ' || pg_temp.waits(), '1, waits 1-200 200', 'the next run signs the entry behind them');
select is(pg_temp.marks(), 200, 'each that failed says when it was tried');
select is((select array_agg(e.position order by u.n) = array_agg(e.position order by e.position)
             from public.counter_journal_unsigned_v1(1000) with ordinality u(entry_id, workspace_id, hash, n) join public.counter_journal_entries e on e.id = u.entry_id),
          true, 'they come round again in their own order');
select is(pg_temp.run_as(format('select public.counter_period_close_v1(%L, %L, ''month'', %L)::text', pg_temp.u(101), pg_temp.u(901), to_char(now() at time zone 'Europe/Paris' - interval '1 month', 'YYYY-MM'))),
          'ERR DKL14 {"reason": "unsigned", "entries": 200}', 'the month waits for every entry, as before');

-- ── one is signed later ──
do $$ begin perform pg_temp.stuck(1, 199); end $$;
select is(pg_temp.run() || ', waits ' || pg_temp.waits(), '1, waits 1-199 199', 'one that can be signed later is signed later');
select is(pg_temp.marks(), 199, 'and loses its mark');
do $$ begin perform pg_temp.stuck(0, 0); end $$;
select is(pg_temp.run() || ', waits ' || pg_temp.waits(), '199, waits none 0', 'then all of them');
select is(pg_temp.marks(), 0, 'and no mark is left');
select is(pg_temp.run(), 0, 'none is signed twice');

-- ── the journal is what it was ──
select is(pg_temp.journal(), current_setting('t.journal'), 'nothing in the journal has changed but the signatures');
do $$ begin perform set_config('t.close', pg_temp.run_as(format('select public.counter_period_close_v1(%L, %L, ''month'', %L)::text', pg_temp.u(101), pg_temp.u(902),
  to_char(now() at time zone 'Europe/Paris' - interval '1 month', 'YYYY-MM'))), true); end $$;
select is(current_setting('t.close')::jsonb #>> '{body,period_totals,0,sales_minor}', (201 * 202 / 2)::text, 'the month closes with the total of its receipts');
do $$ begin perform set_config('t.arch', pg_temp.run_as(format('select public.counter_journal_archive_v1(%L, %L)::text', pg_temp.u(101), current_setting('t.close')::jsonb ->> 'entry_id')), true); end $$;
select is((select count(*) || ' ' || bool_and(x.hash = public.counter_journal_hash(x.position, x.previous_hash, x.kind, x.body) and x.previous_hash = coalesce(x.before, repeat('0', 64)))
             from (select r.*, lag(r.hash) over (order by r.position) as before from jsonb_to_recordset(current_setting('t.arch')::jsonb -> 'entries')
                          as r(stream text, position bigint, kind text, body text, previous_hash text, hash text) where r.stream <> 'business') x),
          '201 true', 'its archive holds a whole chain, the entry signed first in its place');

-- ── what is no failure of an entry ──
do $$ begin
  perform public.counter_journal_append(pg_temp.u(101), 'till:' || pg_temp.u(301), 'receipt', null, '{"currency": "EUR", "total_minor": 7}');
  if to_regprocedure('public.counter_journal_tried_v1(uuid)') is not null then
    execute 'select public.counter_journal_tried_v1(e.id) from public.counter_journal_entries e where e.signature <> '''' limit 1';
  end if;
end $$;
select is(pg_temp.marks(), 0, 'a signed entry gets no mark');
do $$ begin
  insert into public.businesses_at_rest (workspace_id, reason) values (pg_temp.u(101), 'moving_away');
  perform set_config('deskilo.at_rest', '', true);
  perform public.counter_journal_append(pg_temp.u(102), 'till:' || pg_temp.u(302), 'receipt', null, '{"currency": "EUR", "total_minor": 2}');
end $$;
select is(pg_temp.run() || ', waits ' || pg_temp.waits(), '1, waits 202-202 1', 'a business at rest is passed by, the one beside it is signed');
select lives_ok(format('select public.counter_journal_tried_v1(%L)', (select e.id from public.counter_journal_entries e where e.workspace_id = pg_temp.u(101) and e.signature = '' limit 1)),
          'a mark for a business put to rest meanwhile is left out quietly');
select is(pg_temp.marks(), 0, 'and is not there');
do $$ begin delete from public.businesses_at_rest; perform set_config('deskilo.at_rest', '', true); end $$;
select is(pg_temp.run() || ', waits ' || pg_temp.waits(), '2, waits none 0', 'once it goes on it is signed, and the close of its month with it');

-- ── who may do what ──
select is((select string_agg(r, ' ' order by r) from unnest(array['anon', 'authenticated', 'service_role']) r
            where has_function_privilege(r, 'public.counter_journal_tried_v1(uuid)', 'execute')), 'service_role', 'only the signer marks an entry');
select is((select string_agg(privilege_type, ' ') from information_schema.table_privileges where table_name = 'counter_journal_tries' and grantee in ('anon', 'authenticated')), 'SELECT',
          'nobody signed in writes the marks');
select is((select pg_get_function_result('public.counter_journal_unsigned_v1(integer, uuid[])'::regprocedure)), 'TABLE(entry_id uuid, workspace_id uuid, hash text)', 'the signer is handed what it was handed before');
do $$ begin
  perform public.counter_journal_append(pg_temp.u(101), 'till:' || pg_temp.u(301), 'receipt', null, '{"currency": "EUR", "total_minor": 8}');
  execute 'select public.counter_journal_tried_v1(e.id) from public.counter_journal_entries e where e.signature = ''''';
end $$;
select is(pg_temp.marks(), 1, 'an entry that waits is marked');
select is(pg_temp.run_as('select count(*)::text from public.counter_journal_tries'), '1', 'who sees the finances reads the mark');
do $$ begin execute 'select public.counter_journal_tried_v1(e.id) from public.counter_journal_entries e where e.signature = '''''; end $$;
select is(pg_temp.marks(), 1, 'tried again, it is one mark still');

select * from finish();
rollback;
