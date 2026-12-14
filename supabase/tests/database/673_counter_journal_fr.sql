-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4371 (CS9): France, under a register obligation: a till's records are journalled, each chained to the one before in
-- its stream; the journal, the keys and the perpetual totals are kept as every role (no change, no delete, no truncate;
-- a signature written once); the totals only grow; a month is closed once, after it ended, with every entry signed;
-- its archive holds the chain. Without the journal a French sale under the obligation is refused. Rolled back.
begin;
select plan(35);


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
create or replace function pg_temp.sqlstate_of(p_sql text) returns text language plpgsql as $f$
begin execute p_sql; return 'none'; exception when others then return sqlstate; end
$f$;
create or replace function pg_temp.till(p_user int, p_req int, p_till uuid, p_name text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_till_save_v1(%L, %L, %L, %L, null, true)::text', pg_temp.u(101), pg_temp.u(p_req), p_till, p_name))
$f$;
create or replace function pg_temp.sopen(p_user int, p_req int, p_till uuid, p_float bigint, p_den text default null) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_session_open_v1(%L, %L, %L, %s, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), p_till, p_float, p_den))
$f$;
create or replace function pg_temp.entry(p_user int, p_req int, p_session uuid, p_kind text, p_amount bigint, p_reason text, p_doc uuid default null) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_cash_entry_v1(%L, %L, %L, %L, %s, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req), p_session, p_kind, p_amount, p_reason, p_doc))
$f$;
create or replace function pg_temp.sexp(p_user int, p_session uuid, p_delegated boolean default false) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_session_expected_v1(%L, %L)::text', pg_temp.u(101), p_session), p_delegated)
$f$;
create or replace function pg_temp.sclose(p_user int, p_req int, p_session uuid, p_counted bigint, p_reason text default null, p_banked bigint default 0, p_den text default null) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_session_close_v1(%L, %L, %L, %s, %L::jsonb, %L, %s)::text', pg_temp.u(101), pg_temp.u(p_req), p_session, p_counted, p_den, p_reason, p_banked))
$f$;
create or replace function pg_temp.dayclose(p_user int, p_req int, p_date date, p_delegated boolean default false) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_day_close_v1(%L, %L, null, %L)::text', pg_temp.u(101), pg_temp.u(p_req), p_date), p_delegated)
$f$;
create or replace function pg_temp.draft(p_user int, p_req int, p_till uuid, p_body text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_receipt_draft_v1(%L, %L, null, null, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req),
    (p_body::jsonb || jsonb_build_object('till_id', p_till))::text))
$f$;
create or replace function pg_temp.fin(p_user int, p_req int, p_receipt uuid, p_rev int, p_tenders text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_receipt_finalize_v1(%L, %L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(p_req), p_receipt, p_rev, p_tenders))
$f$;
create or replace function pg_temp.sale(p_user int, p_req int, p_till uuid, p_ref text, p_price text, p_cents bigint) returns text language sql as $f$
  select pg_temp.fin(p_user, p_req + 1, pg_temp.f(pg_temp.draft(p_user, p_req, p_till, format('{"source_ref": "%s", "lines": [{"description": "Item", "quantity": "1", "unit_price": "%s", "supply": "general", "unit": {"code": "unit", "label": "unit", "un_ece_code": "C62"}}]}', p_ref, p_price)), 'receipt_id')::uuid, 1, format('[{"kind": "cash", "amount_minor": %s}]', p_cents))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;
create or replace function pg_temp.copy(p_user int, p_req int, p_receipt uuid) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_receipt_copy_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req), p_receipt))
$f$;
create or replace function pg_temp.pclose(p_user int, p_req int, p_kind text, p_period text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.counter_period_close_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req), p_kind, p_period))
$f$;
-- Every link of every stream of a business: the hash is the hash of what the entry states, on the one before.
create or replace function pg_temp.chain_faults(p_ws uuid) returns bigint language sql as $f$
  select count(*) from (
    select e.hash, e.previous_hash, e.position, e.kind, e.body,
           lag(e.hash) over (partition by e.stream order by e.position) prev,
           lag(e.position) over (partition by e.stream order by e.position) prev_pos
      from public.counter_journal_entries e where e.workspace_id = p_ws) x
   where x.hash <> public.counter_journal_hash(x.position, x.previous_hash, x.kind, x.body)
      or x.previous_hash <> coalesce(x.prev, repeat('0', 64))
      or x.position <> coalesce(x.prev_pos, 0) + 1
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'cjour-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Journal FR', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true, "counterIscaFr": true}',
   '{"member": ["issueInvoices"], "admin": ["issueInvoices", "viewFinances", "recordOutgoingPayments"]}'),
  (pg_temp.u(105), 'Journal off', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(4), 'vat_registered',
   '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "counterTillSessions": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active'),
  (pg_temp.u(205), pg_temp.u(105), pg_temp.u(4), true, true, 'active');
-- #4932 (1183): this business's tills are commissioned outside this test: an owner's exemption stands for the evidence
insert into public.counter_exemptions (workspace_id, country_code, basis, expires_at, granted_by_member_id)
select w.id, w.country_code, 'fixture: the commissioning is proved in 777', now() + make_interval(days => 1), pg_temp.u(201)
  from public.workspaces w where w.id = pg_temp.u(101);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key) values
  (pg_temp.u(801), pg_temp.u(101), 'Standard', 20, 'S', true, 'standard'),
  (pg_temp.u(805), pg_temp.u(105), 'Standard', 20, 'S', true, 'standard');

-- ── the till's life is journalled, each entry on the one before ──
select set_config('t.till', pg_temp.f(pg_temp.till(1, 7001, null, 'Till 1'), 'till_id'), false);
select set_config('t.stream', 'till:' || current_setting('t.till'), false);
select set_config('t.s', pg_temp.f(pg_temp.sopen(2, 7002, current_setting('t.till')::uuid, 15000), 'session_id'), false);
select pg_temp.entry(2, 7003, current_setting('t.s')::uuid, 'paid_in', 500, 'change');
select set_config('t.r1', pg_temp.sale(1, 7004, current_setting('t.till')::uuid, 'R1', '12.50', 1250), false);
select set_config('t.r2', pg_temp.sale(1, 7006, current_setting('t.till')::uuid, 'R2', '3.00', 300), false);
select pg_temp.copy(1, 7008, pg_temp.f(current_setting('t.r1'), 'receipt_id')::uuid);
select pg_temp.run_as(pg_temp.u(1), format('select public.counter_receipt_correct_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(7009),
  pg_temp.f(current_setting('t.r2'), 'receipt_id'), format('{"reason": "not sold", "lines": [{"corrects_line_id": "%s", "quantity": "1"}]}',
  (select l.id from public.counter_receipt_lines l where l.receipt_id = pg_temp.f(current_setting('t.r2'), 'receipt_id')::uuid))));
select is(string_agg(e.kind, ',' order by e.position), 'parameter_changed,till_opened,cash_entry,receipt,receipt,duplicata,correction',
          'the till saved, opened, a paid-in, two sales, a reprint and a correction are its stream, in order')
  from public.counter_journal_entries e where e.workspace_id = pg_temp.u(101) and e.stream = current_setting('t.stream');
select is(pg_temp.chain_faults(pg_temp.u(101)), 0::bigint, 'each entry hashes what it states and chains on the one before');
select is((select e.body::jsonb ->> 'copy_no' from public.counter_journal_entries e where e.workspace_id = pg_temp.u(101) and e.kind = 'duplicata'),
          '1', 'a reprint is a duplicata with its copy number');
select is((select (g.sales_minor, g.receipts)::text from public.counter_grand_totals g where g.workspace_id = pg_temp.u(101) and g.stream = current_setting('t.stream')),
          '(1550,3)', 'the perpetual total holds both sales; the correction is counted with them');
select is((select (g.corrections_minor, g.receipts)::text from public.counter_grand_totals g where g.workspace_id = pg_temp.u(101) and g.stream = current_setting('t.stream')),
          '(300,3)', 'a correction, written final at once, is journalled and totalled apart, in absolute value');
select is((select e.body::jsonb ->> 'total_minor' from public.counter_journal_entries e where e.workspace_id = pg_temp.u(101) and e.kind = 'receipt' and e.position = 4),
          '1250', 'a receipt entry states its total');

-- ── a counter setting changed is a parameter of the business ──
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"register_required"'::jsonb);
select is((select count(*) from public.counter_journal_entries e where e.workspace_id = pg_temp.u(101) and e.stream = 'business' and e.kind = 'parameter_changed'),
          1::bigint, 'a counter setting changed is journalled on the business stream');

-- ── the close of the till and of the day ──
select pg_temp.sclose(1, 7010, current_setting('t.s')::uuid, 17050);
select is((select e.kind from public.counter_journal_entries e where e.workspace_id = pg_temp.u(101) and e.stream = current_setting('t.stream') order by e.position desc limit 1),
          'till_closed', 'the till closed is journalled');
select pg_temp.dayclose(1, 7011, public.workspace_today(pg_temp.u(101)));
select is((select (e.body::jsonb -> 'grand_totals' -> 0 ->> 'sales_minor') from public.counter_journal_entries e where e.workspace_id = pg_temp.u(101) and e.kind = 'day_close'),
          '1550', 'the day close states the perpetual totals');
select is(pg_temp.chain_faults(pg_temp.u(101)), 0::bigint, 'the business stream chains too');

-- ── kept as every role ──
select is(pg_temp.run_as(pg_temp.u(1), format('update public.counter_journal_entries set body = %L where workspace_id = %L returning 1', '{}', pg_temp.u(101))),
          'ERR 42501 ', 'the owner changes nothing: no member may write the journal');
select is(pg_temp.run_as(pg_temp.u(1), format('delete from public.counter_journal_entries where workspace_id = %L returning 1', pg_temp.u(101))),
          'ERR 42501 ', 'the owner deletes nothing');
select is((select count(*) from public.counter_journal_entries e where e.workspace_id = pg_temp.u(101)), 10::bigint, 'and every entry is still there');
select is(pg_temp.sqlstate_of(format('update public.counter_journal_entries set body = %L where workspace_id = %L', '{}', pg_temp.u(101))), 'DKL17',
          'the database owner cannot change an entry');
select is(pg_temp.sqlstate_of(format('delete from public.counter_journal_entries where workspace_id = %L', pg_temp.u(101))), 'DKL17',
          'nor delete one');
select is(pg_temp.sqlstate_of('truncate public.counter_journal_entries'), 'DKL17', 'nor empty the journal');
set local role service_role;
select is(pg_temp.sqlstate_of(format('update public.counter_journal_entries set position = position + 100 where workspace_id = %L', pg_temp.u(101))), 'DKL17',
          'nor the service role');
reset role;
select is(pg_temp.sqlstate_of(format('update public.counter_grand_totals set sales_minor = 0 where workspace_id = %L', pg_temp.u(101))), 'DKL17',
          'a perpetual total never goes down');

-- ── a signature, once ──
select set_config('t.key', public.counter_journal_key_store_v1(pg_temp.u(101),
  'BC3LUNTLpzOrGzdbLxfR6f4eGMDzPx8F+86jSAJfn4p6ZluKzoHbep1nkyMP+ySGpSRttF7Au0al4Jg4QFGjTiU=', 'private-key-pkcs8')::text, false);
select is(public.counter_journal_private_key_v1(pg_temp.u(101)), 'private-key-pkcs8', 'the private key is kept in Vault');
select is((select count(*) from public.counter_journal_unsigned_v1(1000) u where u.workspace_id = pg_temp.u(101)), 10::bigint, 'every entry waits for its signature');
select public.counter_journal_sign_v1(u.entry_id, repeat('A', 86) || '==') from public.counter_journal_unsigned_v1(1000) u where u.workspace_id = pg_temp.u(101);
select is((select count(*) from public.counter_journal_entries e where e.workspace_id = pg_temp.u(101) and e.signature <> '' and e.key_id = current_setting('t.key')::uuid),
          10::bigint, 'the signer signs each entry with the active key');
select is(pg_temp.sqlstate_of(format('update public.counter_journal_entries set signature = %L where workspace_id = %L', repeat('B', 86) || '==', pg_temp.u(101))), 'DKL17',
          'a signature is written once');
select is(pg_temp.run_as(pg_temp.u(2), 'select count(*)::text from public.counter_journal_entries'), '0', 'a member without the finance right reads no journal');
select is(pg_temp.run_as(pg_temp.u(2), 'select count(*)::text from public.counter_journal_keys'), '1', 'but reads the public key');

-- ── the month close: after the month, every entry signed, once ──
select is(pg_temp.pclose(1, 7020, 'month', to_char(public.workspace_today(pg_temp.u(101)), 'YYYY-MM')), 'ERR DKL14 {"reason": "future"}',
          'a month is closed after it ended');
insert into public.counter_journal_entries (workspace_id, stream, position, kind, body, previous_hash, hash, occurred_at)
select pg_temp.u(101), 'till:' || pg_temp.u(990), 1, 'till_opened', '{}', repeat('0', 64), public.counter_journal_hash(1, repeat('0', 64), 'till_opened', '{}'),
       date_trunc('month', now()) - interval '10 days';
select is(pg_temp.pclose(1, 7021, 'month', to_char(date_trunc('month', now()) - interval '10 days', 'YYYY-MM')), 'ERR DKL14 {"reason": "unsigned", "entries": 1}',
          'a month with an entry still unsigned is not closed');
select public.counter_journal_sign_v1(u.entry_id, repeat('A', 86) || '==') from public.counter_journal_unsigned_v1(1000) u where u.workspace_id = pg_temp.u(101);
select set_config('t.m', pg_temp.pclose(1, 7022, 'month', to_char(date_trunc('month', now()) - interval '10 days', 'YYYY-MM')), false);
select is(pg_temp.f(current_setting('t.m'), 'replayed'), 'false', 'the month closes once every entry is signed');
select is(pg_temp.f(pg_temp.pclose(1, 7023, 'month', to_char(date_trunc('month', now()) - interval '10 days', 'YYYY-MM')), 'entry_id'),
          pg_temp.f(current_setting('t.m'), 'entry_id'), 'closed twice is closed once');
select is(pg_temp.pclose(2, 7024, 'month', '2020-01'), 'ERR DKN01 ', 'a member without the finance right closes no month');

-- ── the archive holds the period's chain ──
select is(pg_temp.run_as(pg_temp.u(1), format('select jsonb_array_length(public.counter_journal_archive_v1(%L, %L) -> %L)::text', pg_temp.u(101), pg_temp.f(current_setting('t.m'), 'entry_id'), 'entries')),
          '2', 'the archive of the month holds its entries and the close');

-- ── without the journal, a French sale under the obligation is refused ──
select set_config('t.till5', pg_temp.f(pg_temp.run_as(pg_temp.u(4), format('select public.counter_till_save_v1(%L, %L, null, %L, null, true)::text', pg_temp.u(105), pg_temp.u(7101), 'Till X')), 'till_id'), false);
select is(pg_temp.run_as(pg_temp.u(4), format('select (r ->> %L) || %L || (r -> %L -> 0 ->> %L) from public.counter_readiness_v1(%L) r', 'ready', ' ', 'operations', 'reason', pg_temp.u(105))),
          'false adapter_off', 'without the journal, a French business under a register obligation is not ready, and readiness says why');
select matches(pg_temp.run_as(pg_temp.u(4), format('select public.counter_session_open_v1(%L, %L, %L, 0, null)::text', pg_temp.u(105), pg_temp.u(7105), current_setting('t.till5'))),
  '^ERR DKL01 .*"adapter_off"', 'and its till does not open: nothing happens at it that the journal would not see');
select is((select count(*) from public.counter_journal_entries e where e.workspace_id = pg_temp.u(105)), 0::bigint, 'and a business without the journal writes none');

update public.workspaces set feature_flags = feature_flags || '{"counterIscaFr": true}'::jsonb where id = pg_temp.u(105);
select is((select e.body::jsonb ->> 'on' from public.counter_journal_entries e where e.workspace_id = pg_temp.u(105) and e.stream = 'business'),
          'true', 'turning the journal on is its first entry');
update public.workspaces set feature_flags = feature_flags || '{"counterIscaFr": false}'::jsonb where id = pg_temp.u(105);
select is((select string_agg(e.body::jsonb ->> 'on', ',' order by e.position) from public.counter_journal_entries e where e.workspace_id = pg_temp.u(105) and e.stream = 'business'),
          'true,false', 'and turning it off is journalled before it stops');

select * from finish();
rollback;
