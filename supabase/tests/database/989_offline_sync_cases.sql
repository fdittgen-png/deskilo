-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4967: the sending of offline cash sales when an answer is lost, a session closes in between, or an id comes back with other
-- contents. The cases stand in test/fixtures/offline_sync_cases.json, copied below word for word; the pretend server of the app's
-- tests runs the same ones, so it cannot answer what this server would not. test/features/money/offline_sync_cases_test.dart
-- compares the copy with the file. Rolled back.
begin;
select plan(15);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text, p_delegated boolean default false)
returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims',
    (jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')
     || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || d, '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
create or replace function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
create or replace function pg_temp.till(p_user int, p_req int, p_till uuid, p_name text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_till_save_v1(%L, %L, %L, %L, null, true)::text', pg_temp.u(101), pg_temp.u(p_req), p_till, p_name))
$f$;
create or replace function pg_temp.sopen(p_user int, p_req int, p_till uuid, p_float bigint, p_den text default null) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_session_open_v1(%L, %L, %L, %s, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), p_till, p_float, p_den))
$f$;
create or replace function pg_temp.sclose(p_user int, p_req int, p_session uuid, p_counted bigint, p_reason text default null, p_banked bigint default 0, p_den text default null) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_session_close_v1(%L, %L, %L, %s, %L::jsonb, %L, %s)::text', pg_temp.u(101), pg_temp.u(p_req), p_session, p_counted, p_den, p_reason, p_banked))
$f$;
create or replace function pg_temp.sync(p_user int, p_session uuid, p_since timestamptz, p_sales text, p_delegated boolean default false, p_ws int default 101) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_offline_sync_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(p_ws), p_session, p_since, p_sales), p_delegated)
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'offline-cases@deskilo.test', '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Offline cases', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterOfflineCash": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key)
values (pg_temp.u(801), pg_temp.u(101), 'Standard', 20, 'S', true, 'standard');
insert into public.setting_values (scope, workspace_id, key, value)
values ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"'::jsonb);

create temporary table offline_cases as select $cases${
 "_about": "What counter_offline_sync_v1 answers when an answer is lost, a session closes or an id comes back with other contents. The pretend server of the app's tests (test/helpers/offline_sync_server.dart) and the real function (supabase/tests/database/989_offline_sync_cases.sql) both run every case. The pgTAP file holds this text; test/features/money/offline_sync_cases_test.dart compares the two.",
 "price_minor": 120,
 "sales": {
  "A": {
   "id": 1,
   "seq": 1,
   "quantity": "1",
   "unit_minor": 120,
   "cash_given_minor": 200,
   "change_minor": 80
  },
  "A_changed": {
   "id": 1,
   "seq": 1,
   "quantity": "2",
   "unit_minor": 120,
   "cash_given_minor": 240,
   "change_minor": 0
  },
  "B": {
   "id": 2,
   "seq": 2,
   "quantity": "2",
   "unit_minor": 120,
   "cash_given_minor": 240,
   "change_minor": 0
  },
  "C_other_price": {
   "id": 3,
   "seq": 3,
   "quantity": "1",
   "unit_minor": 150,
   "cash_given_minor": 150,
   "change_minor": 0
  }
 },
 "cases": [
  {
   "name": "the answer to A is lost and the session closes: A sent again has its first receipt",
   "steps": [
    {
     "sync": ["A"],
     "answer": ["A accepted"]
    },
    {
     "close": true
    },
    {
     "sync": ["A"],
     "answer": ["A accepted replayed"]
    }
   ],
   "receipts": 1,
   "cash_minor": 120,
   "sold": 1
  },
  {
   "name": "the same with B, which the server never saw: the whole call is refused, and A alone is answered",
   "steps": [
    {
     "sync": ["A"],
     "answer": ["A accepted"]
    },
    {
     "close": true
    },
    {
     "sync": ["A", "B"],
     "refused": "DKL12"
    },
    {
     "sync": ["A"],
     "answer": ["A accepted replayed"]
    }
   ],
   "receipts": 1,
   "cash_minor": 120,
   "sold": 1
  },
  {
   "name": "one sale refused in an open session is named, and the others are kept",
   "steps": [
    {
     "sync": ["A", "B", "C_other_price"],
     "answer": ["A accepted", "B accepted", "C_other_price refused price"]
    },
    {
     "sync": ["C_other_price"],
     "answer": ["C_other_price refused price replayed"]
    }
   ],
   "receipts": 2,
   "cash_minor": 360,
   "sold": 3
  },
  {
   "name": "a known id with other contents is not a repeat",
   "steps": [
    {
     "sync": ["A"],
     "answer": ["A accepted"]
    },
    {
     "sync": ["A_changed"],
     "refused": "DKL16"
    },
    {
     "sync": ["B", "A_changed"],
     "refused": "DKL16"
    },
    {
     "sync": ["A"],
     "answer": ["A accepted replayed"]
    }
   ],
   "receipts": 1,
   "cash_minor": 120,
   "sold": 1
  }
 ]
}
$cases$::jsonb as j;
insert into public.services (id, workspace_id, name, price_cents, active)
select pg_temp.u(901), pg_temp.u(101), 'Baguette', (j ->> 'price_minor')::int, true from offline_cases;

-- the sale named [p_name] as the app sends it; its request id belongs to the case, so the cases do not meet
create or replace function pg_temp.case_sale(p_case int, p_name text) returns jsonb language sql as $f$
  select jsonb_build_object('seq', s -> 'seq', 'request_id', pg_temp.u(10000 + p_case * 100 + (s ->> 'id')::int),
    'occurred_at', now() - interval '60 minutes' + make_interval(mins => (s ->> 'seq')::int),
    'cash_given_minor', s -> 'cash_given_minor', 'change_minor', s -> 'change_minor',
    'body', jsonb_build_object('lines', jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(901), 'quantity', s ->> 'quantity',
      'unit_price', to_char((s ->> 'unit_minor')::numeric / 100, 'FM999990.00')))))
    from (select j #> array['sales', p_name] as s from offline_cases) x
$f$;

-- runs one case on a till and a session of its own: a check for each sending, then what the server holds in the end
create or replace function pg_temp.run_case(p_case int) returns setof text language plpgsql as $f$
declare
  c jsonb := (select j #> array['cases', p_case::text] from offline_cases);
  st jsonb;
  n int := 0;
  v_session uuid;
  v_answer text;
  v_said text;
  v_first jsonb := '{}';
begin
  v_session := pg_temp.f(pg_temp.sopen(1, 20002 + p_case * 100,
    pg_temp.f(pg_temp.till(1, 20001 + p_case * 100, null, 'Till ' || p_case), 'till_id')::uuid, 0), 'session_id')::uuid;
  update public.counter_till_sessions set opened_at = now() - interval '2 hours' where id = v_session;
  for st in select value from jsonb_array_elements(c -> 'steps') loop
    n := n + 1;
    if st ? 'close' then
      perform pg_temp.sclose(1, 20010 + p_case * 100 + n, v_session, 0, 'counting_error');
      continue;
    end if;
    v_answer := pg_temp.sync(1, v_session, now() - interval '60 minutes',
      (select jsonb_agg(pg_temp.case_sale(p_case, x.v) order by x.o)::text from jsonb_array_elements_text(st -> 'sync') with ordinality x(v, o)));
    if st ? 'refused' then
      return next is(substr(v_answer, 1, 9), 'ERR ' || (st ->> 'refused'), format('%s: sending %s', c ->> 'name', n));
      continue;
    end if;
    -- "replayed" is said only for the very receipt of the first answer
    select string_agg(x.v || ' ' || (r.v ->> 'state') || coalesce(' ' || (r.v ->> 'reason'), '')
             || case when (r.v ->> 'replayed')::boolean and (v_first -> (r.v ->> 'request_id')) is not distinct from (r.v - 'replayed')
                     then ' replayed' else '' end, ', ' order by x.o)
      into v_said
      from jsonb_array_elements_text(st -> 'sync') with ordinality x(v, o)
      join jsonb_array_elements(pg_temp.f(v_answer, 'results')::jsonb) with ordinality r(v, o) on r.o = x.o;
    select v_first || coalesce(jsonb_object_agg(r ->> 'request_id', r - 'replayed'), '{}') into v_first
      from jsonb_array_elements(pg_temp.f(v_answer, 'results')::jsonb) r where not v_first ? (r ->> 'request_id');
    return next is(v_said, (select string_agg(value, ', ' order by ordinality) from jsonb_array_elements_text(st -> 'answer') with ordinality),
      format('%s: sending %s', c ->> 'name', n));
  end loop;
  return next is(
    (select count(distinct r.id) || ' receipts, ' || coalesce((select sum(t.amount_minor) from public.counter_tenders t
        join public.counter_receipts q on q.id = t.receipt_id where q.till_session_id = v_session), 0) || ' cash, ' || trim_scale(coalesce(sum(l.quantity), 0)) || ' sold'
       from public.counter_receipts r join public.counter_receipt_lines l on l.receipt_id = r.id
      where r.till_session_id = v_session and r.state = 'finalized'),
    format('%s receipts, %s cash, %s sold', c ->> 'receipts', c ->> 'cash_minor', c ->> 'sold'), (c ->> 'name') || ': what the server holds');
end
$f$;

select pg_temp.run_case(g) from offline_cases, generate_series(0, jsonb_array_length(j -> 'cases') - 1) g;

select * from finish();
rollback;
