-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The sweep of the transactions marked for their closing at the security device gets past those that cannot be closed. A sweep takes
-- 20; 20 that cannot be closed stand at the front and one that can behind them: the first sweep closes none, the second the one
-- behind, and the others come round again. How many wait is counted as before, and trying changes nothing else of a transaction.
begin;
select plan(17);

create function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select ('00000000-0000-4000-8000-00015735' || lpad(n::text, 4, '0'))::uuid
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
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'stuck-closing@example.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags) values
  (pg_temp.u(101), 'Kasse', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active');
do $$ begin
  perform set_config('t.till', pg_temp.run_as(format('select public.counter_till_save_v1(%L, %L, null, ''Kasse 1'', null, true) ->> ''till_id''', pg_temp.u(101), pg_temp.u(901))), true);
  perform pg_temp.run_as(format('select public.counter_tse_connect_v1(%L, %L, ''test'', %L::jsonb)::text', pg_temp.u(101), pg_temp.u(902),
    '{"api_key": "key-1", "api_secret": "secret-1", "admin_pin": "123456"}'));
end $$;
-- 21 transactions to close, a minute apart, one still open and one signed; the numbers are those of pg_temp.u
insert into public.counter_tse_transactions (id, workspace_id, transfer_request_id, transfer_kind, draft_revision, till_id, tx_id, signed_data, close_reason)
select pg_temp.u(1000 + n), pg_temp.u(101), pg_temp.u(2000 + n), 'paid_in', 1, current_setting('t.till')::uuid, pg_temp.u(3000 + n), '{}', case when n <= 21 then 'cancelled' end
  from generate_series(1, 23) n;
do $$ begin
  perform public.counter_tse_record_v1(pg_temp.u(101), pg_temp.u(3023), 'signed', '{"number": 1, "time_start": 1764770000, "time_end": 1764770002,
    "signature": {"value": "c2ln", "algorithm": "ecdsa-plain-SHA256", "counter": 1, "public_key": "cHVi"}, "tss_serial_number": "s", "client_serial_number": "c", "qr_code_data": "V0"}');
end $$;
-- the system stamps the time of a transaction: these are older
set local session_replication_role = replica;
update public.counter_tse_transactions set created_datetime = now() - interval '1 hour' + make_interval(mins => right(id::text, 2)::int);
set local session_replication_role = origin;

create function pg_temp.listed() returns jsonb language sql as $f$
  select pg_temp.run_as(format('select public.counter_tse_sweep_v1(%L, 20)::text', pg_temp.u(101)))::jsonb
$f$;
-- a sweep as counter-tse-de makes it: it closes each listed transaction but the first p_stuck of all. Answers: closed, waiting
create function pg_temp.sweep(p_stuck int) returns text language plpgsql as $f$
declare v jsonb := pg_temp.listed(); t jsonb; v_closed int := 0;
begin
  for t in select * from jsonb_array_elements(v -> 'pending') loop
    continue when right(t ->> 'tx_id', 3)::int <= p_stuck;
    perform public.counter_tse_record_v1(pg_temp.u(101), (t ->> 'tx_id')::uuid, 'cancelled', '{"never_started": true}');
    v_closed := v_closed + 1;
  end loop;
  return v_closed || ' closed, ' || jsonb_array_length(v -> 'pending') - v_closed + (v ->> 'remaining')::int || ' wait';
end $f$;
create function pg_temp.closing() returns text language sql as $f$
  select pg_temp.run_as(format('select public.counter_tse_status_v1(%L) ->> ''closing_transactions''', pg_temp.u(101)))
$f$;
-- everything the transactions say but when their closing was tried
create function pg_temp.content() returns text language sql as $f$
  select md5(string_agg((to_jsonb(t) - 'close_tried_at' - public.system_column_names())::text, '' order by t.id)) from public.counter_tse_transactions t
$f$;
do $$ begin perform set_config('t.content', pg_temp.content(), true); end $$;

-- ── 20 that cannot be closed and one behind them ──
select is(pg_temp.sweep(20), '0 closed, 21 wait', 'a sweep full of transactions that cannot be closed');
select is(pg_temp.content(), current_setting('t.content'), 'trying has changed nothing else of any transaction');
select is(pg_temp.closing(), '21', 'and the status counts them as before');
select is(pg_temp.sweep(20), '1 closed, 20 wait', 'the next sweep closes the one behind them');
select is(pg_temp.closing(), '20', 'counted once');
select is(pg_temp.sweep(19), '1 closed, 19 wait', 'one that can be closed later is closed later');
select is(pg_temp.sweep(0), '19 closed, 0 wait', 'then all of them');
select is(pg_temp.listed(), '{"pending": [], "remaining": 0}'::jsonb, 'none twice');
select is((select string_agg(state || ' ' || n, ', ' order by state) from (select state, count(*) n from public.counter_tse_transactions group by state) x),
          'cancelled 21, requested 1, signed 1', 'each has its one outcome, the open and the signed one are as they were');

-- ── what is listed, and what stays behind it ──
insert into public.counter_tse_transactions (id, workspace_id, transfer_request_id, transfer_kind, draft_revision, till_id, tx_id, signed_data, close_reason)
select pg_temp.u(1000 + n), pg_temp.u(101), pg_temp.u(2000 + n), 'paid_in', 1, current_setting('t.till')::uuid, pg_temp.u(3000 + n), '{}', 'cancelled' from generate_series(31, 75) n;
select is((select jsonb_array_length(v -> 'pending') || ' ' || (v ->> 'remaining') from pg_temp.listed() v), '20 25', 'of 45 a sweep lists 20 and says that 25 remain');
select is((select string_agg(distinct k, ' ' order by k) from pg_temp.listed() v, jsonb_array_elements(v -> 'pending') t, jsonb_object_keys(t) k),
          (select string_agg(k, ' ' order by k) from public.counter_tse_transactions t, jsonb_object_keys(public.counter_tse_tx_brief(t)) k where t.id = pg_temp.u(1031)),
          'what is handed over of a transaction is what was handed over before');
select is((select count(*)::int from public.counter_tse_transactions t where t.id in (pg_temp.u(1022), pg_temp.u(1023)) and to_jsonb(t) ->> 'close_tried_at' is not null), 0, 'an open transaction and a signed one are neither listed nor marked');

-- ── a business at rest ──
do $$ begin
  update public.counter_tse_transactions set close_reason = 'cancelled' where id = pg_temp.u(1022);
  insert into public.businesses_at_rest (workspace_id, reason) values (pg_temp.u(101), 'moving_away');
  perform set_config('deskilo.at_rest', '', true);
end $$;
create temp table marks as select id, to_jsonb(t) as was from public.counter_tse_transactions t;
select is(pg_temp.listed(), '{"pending": [], "remaining": 46}'::jsonb, 'a business at rest has nothing closed: all of them wait');
select is((select count(*)::int from marks m join public.counter_tse_transactions t on t.id = m.id where to_jsonb(t) <> m.was), 0, 'and none is marked');
do $$ begin delete from public.businesses_at_rest; perform set_config('deskilo.at_rest', '', true); end $$;
select is(pg_temp.sweep(0) || '; ' || pg_temp.sweep(0) || '; ' || pg_temp.sweep(0), '20 closed, 26 wait; 20 closed, 6 wait; 6 closed, 0 wait', 'once it goes on they are closed');

-- ── two at once ──
select is(pg_get_functiondef('public.counter_tse_sweep_v1(uuid, integer)'::regprocedure) ~ 'for update skip locked', true,
          'a second sweep at the same moment takes those the first left (scripts/counter_tse_sweep_race.sh runs the two)');
select is((select a.privilege_type from information_schema.column_privileges a where a.table_name = 'counter_tse_transactions' and a.column_name = 'close_tried_at' and a.grantee = 'authenticated'), 'SELECT',
          'whoever reads a transaction reads when its closing was tried, and writes nothing');

select * from finish();
rollback;
