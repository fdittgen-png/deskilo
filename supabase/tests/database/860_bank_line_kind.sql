-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5205 PR 0 (1211): a bank line keeps its kind. A movement the app sends as a fee is stored as a fee and read back
-- as one by bank_statement_lines_v1; a movement without a kind reads null; a kind of another shape is stored as none
-- and refuses nothing; import_bank_statement_v1 passes it through. The kind is in neither hash: the same file twice
-- adds nothing, and the same movements in another file, with or without their kind, are known. A member who imports
-- nothing stores nothing (42501). Rolled back.
begin;
select plan(13);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.err(p_user uuid, p_sql text)
returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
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
end
$f$;
-- a movement as the app sends it, with its kind when given
create or replace function pg_temp.mv(p_day int, p_cents int, p_tx text, p_kind text default null) returns jsonb
language sql as $f$
  select jsonb_build_object('booking_date', format('2026-11-%s', lpad(p_day::text, 2, '0')),
    'value_date', format('2026-11-%s', lpad(p_day::text, 2, '0')),
    'amount_cents', p_cents, 'currency', 'EUR', 'transaction_id', p_tx, 'counterparty_name', 'Bank',
    'counterparty_iban', '', 'reference', '', 'end_to_end_id', '', 'remittance', 'movement')
    || case when p_kind is null then '{}'::jsonb else jsonb_build_object('kind', p_kind) end
$f$;
create or replace function pg_temp.stmt(p_sha text) returns jsonb language sql as $f$
  select jsonb_build_object('format', 'cfonb120', 'account', '', 'currency', 'EUR', 'statement_ref', '',
    'source_sha256', repeat(p_sha, 64), 'file_name', 'bank.txt')
$f$;
create or replace function pg_temp.v2(p_user int, p_sha text, p_lines jsonb) returns text language sql as $f$
  select pg_temp.err(pg_temp.u(p_user), format('select public.import_bank_statement_v2(%L, %L, %L, %L)::text',
    pg_temp.u(8601), current_setting('t.acc'), pg_temp.stmt(p_sha), p_lines))
$f$;
create or replace function pg_temp.kind_of(p_tx text) returns text language sql as $f$
  select kind from public.bank_statement_lines where workspace_id = pg_temp.u(8601) and transaction_id = p_tx
$f$;
-- the line p_tx as bank_statement_lines_v1 returns it to the owner
create or replace function pg_temp.read(p_tx text) returns jsonb language sql as $f$
  select e from jsonb_array_elements(pg_temp.err(pg_temp.u(1), format('select public.bank_statement_lines_v1(%L)::text',
    (select statement_id from public.bank_statement_lines
      where workspace_id = pg_temp.u(8601) and transaction_id = p_tx)))::jsonb) e
   where e ->> 'transaction_id' = p_tx
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $seed$
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
         'tbankkind-' || n || '@deskilo.test', '', now(), now(), now()
    from generate_series(1, 2) n;
  insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
    (pg_temp.u(8601), 'Bank kinds FR', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
     '{"moneyTab": true, "invoicing": true, "bankImport": true}');
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
    (pg_temp.u(8611), pg_temp.u(8601), pg_temp.u(1), true, true, 'active'),
    (pg_temp.u(8612), pg_temp.u(8601), pg_temp.u(2), false, false, 'active');
  insert into public.bank_accounts (workspace_id, name, currency) values (pg_temp.u(8601), 'CURRENT', 'EUR');
  perform set_config('t.acc', (select id from public.bank_accounts where workspace_id = pg_temp.u(8601))::text, false);
end
$seed$;

-- the first import: a fee, a movement without a kind, a kind of another shape
select set_config('t.a', pg_temp.v2(1, 'a', jsonb_build_array(
  pg_temp.mv(1, -1250, 'K1', 'fee'), pg_temp.mv(2, 20000, 'K2'), pg_temp.mv(3, 30000, 'K3', 'drop table x'))), false);
select is(current_setting('t.a')::jsonb ->> 'created', '3', 'the statement imports its three movements');
select is(pg_temp.kind_of('K1'), 'fee', 'a movement sent as a fee is stored as a fee');
select is(pg_temp.kind_of('K2'), null, 'a movement without a kind is stored without one');
select is(pg_temp.kind_of('K3'), null, 'a kind of another shape is stored as none, and refuses nothing');
select is(pg_temp.read('K1') ->> 'kind', 'fee', 'the line reads back as a fee');
select ok(pg_temp.read('K2') ? 'kind' and pg_temp.read('K2') ->> 'kind' is null, 'a line without a kind reads null');

-- neither hash includes it
select is(pg_temp.v2(1, 'a', jsonb_build_array(pg_temp.mv(1, -1250, 'K1', 'fee')))::jsonb ->> 'repeated', 'true',
  'the same file twice adds nothing');
select set_config('t.b', pg_temp.v2(1, 'b', jsonb_build_array(
  pg_temp.mv(1, -1250, 'K1'), pg_temp.mv(2, 20000, 'K2', 'transfer'))), false);
select is(current_setting('t.b')::jsonb ->> 'known', '2', 'the same movements in another file, their kinds changed, are known');
select is(current_setting('t.b')::jsonb ->> 'created', '0', 'and nothing is added');
select is(pg_temp.kind_of('K2'), null, 'the stored line keeps what its import said');

-- the first import passes it through
select is(pg_temp.err(pg_temp.u(1), format('select public.import_bank_statement_v1(%L, %L, %L)::text', pg_temp.u(8601),
  pg_temp.stmt('c') || '{"account": "CURRENT"}', jsonb_build_array(pg_temp.mv(4, 4000, 'K4', 'returnedDirectDebit'))))::jsonb ->> 'created',
  '1', 'import_bank_statement_v1 imports a movement with its kind');
select is(pg_temp.kind_of('K4'), 'returnedDirectDebit', 'and stores the kind');

-- refused: who imports nothing stores nothing
select is(pg_temp.v2(2, 'd', jsonb_build_array(pg_temp.mv(5, 500, 'K5', 'card'))), 'ERR 42501',
  'a member who imports nothing stores no line and no kind');

select * from finish();
rollback;
