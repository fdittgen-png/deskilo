-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- #5285 (1217) -- the two lines of a transfer between own accounts close each other (pair_bank_lines_v1).
-- 2,000.00 leaves account A on 31 Dec and reaches account B on 2 Jan: each is proposed to the other, the bank's
-- transfer first, for the person who may decide both sides; paired, both read set aside as a transfer between own
-- accounts and name each other, and nothing is booked. A third line of 2,000.00 can take neither; two lines of one
-- account, lines further apart than the matching window, two lines of one direction are refused (DKB02). The undo
-- (reopen_bank_line_v1) of either frees both and asks the right of both. The same request answers the same; a request
-- id used for another pair is refused (DKG30). Each right is refused (42501): the biller alone, the payer alone, an
-- assistant's token; the space whose flag is off refuses its own owner (0A000); an unknown line or one of another
-- space reads as unknown (DKN01). A line already set aside as a transfer is paired and keeps its own record; one set
-- aside as anything else is not (DKB01). The command is not anon's. Rolled back.
begin;
select plan(34);

create or replace function pg_temp.seed() returns void language plpgsql as $seed$
declare
  u_o uuid := '00000000-0000-4000-8000-0000086300a1';
  u_b uuid := '00000000-0000-4000-8000-0000086300a2';
  u_p uuid := '00000000-0000-4000-8000-0000086300a3';
  u_x uuid := '00000000-0000-4000-8000-0000086300a6';
  ws uuid; ws2 uuid; m_b uuid; m_p uuid; r uuid;
  acc_a uuid; acc_b uuid; acc_c uuid; acc_x uuid;
  st_a uuid; st_b uuid; st_c uuid; st_x uuid;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password,
                          email_confirmed_at, created_at, updated_at)
  select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
         'bank-pair-' || u || '@deskilo.test', '', now(), now(), now()
    from unnest(array[u_o, u_b, u_p, u_x]) u;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Bank pairs', 'FR', 'EUR', 'Europe/Paris', u_o,
          '{"moneyTab": true, "invoicing": true, "bankImport": true, "customRoles": true}'::jsonb)
  returning id into ws;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Paper pairs', 'FR', 'EUR', 'Europe/Paris', u_x,
          '{"moneyTab": true, "invoicing": true, "bankImport": false}'::jsonb)
  returning id into ws2;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (ws, u_o, true, true, 'active', '2026-01-01'), (ws, u_b, false, false, 'active', '2026-01-01'),
         (ws, u_p, false, false, 'active', '2026-01-01'), (ws2, u_x, true, true, 'active', '2026-01-01');
  select id into m_b from public.members where workspace_id = ws and user_id = u_b;
  select id into m_p from public.members where workspace_id = ws and user_id = u_p;
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (ws, 'biller', array['issueInvoices', 'viewFinances']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (ws, r, m_b);
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (ws, 'payer', array['recordOutgoingPayments', 'viewFinances']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (ws, r, m_p);
  -- The business's current account A, its savings account B and a third account C; the other space's account.
  insert into public.bank_accounts (workspace_id, name, currency) values (ws, 'Current', 'EUR') returning id into acc_a;
  insert into public.bank_accounts (workspace_id, name, currency) values (ws, 'Savings', 'EUR') returning id into acc_b;
  insert into public.bank_accounts (workspace_id, name, currency) values (ws, 'Reserve', 'EUR') returning id into acc_c;
  insert into public.bank_accounts (workspace_id, name, currency) values (ws2, 'Current', 'EUR') returning id into acc_x;
  insert into public.bank_statements (workspace_id, bank_account_id, format, account, currency, source_sha256,
                                      period_from, period_to)
  values (ws, acc_a, 'camt053', 'Current', 'EUR', repeat('a', 64), '2026-12-01', '2026-12-31')
  returning id into st_a;
  insert into public.bank_statements (workspace_id, bank_account_id, format, account, currency, source_sha256,
                                      period_from, period_to)
  values (ws, acc_b, 'camt053', 'Savings', 'EUR', repeat('b', 64), '2027-01-01', '2027-06-30')
  returning id into st_b;
  insert into public.bank_statements (workspace_id, bank_account_id, format, account, currency, source_sha256,
                                      period_from, period_to)
  values (ws, acc_c, 'camt053', 'Reserve', 'EUR', repeat('c', 64), '2027-01-01', '2027-01-31')
  returning id into st_c;
  insert into public.bank_statements (workspace_id, bank_account_id, format, account, currency, source_sha256,
                                      period_from, period_to)
  values (ws2, acc_x, 'camt053', 'Current', 'EUR', repeat('d', 64), '2026-12-01', '2026-12-31')
  returning id into st_x;
  -- a1 -2,000.00 leaves A on 31 Dec (a transfer); a2 +2,000.00 reaches A the same day; a3 -9.50 a fee of A.
  -- b1 +2,000.00 reaches B on 2 Jan (a transfer); b2 +2,000.00 reaches B on 30 Jun, out of the window.
  -- c1 +2,000.00 and c2 -2,000.00 of C on 2 Jan. x1 -2,000.00 of the other space.
  insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date,
                                           amount_cents, currency, transaction_id, reference, line_hash, kind)
  values (st_a, ws, 'Current', 1, '2026-12-31'::date, '2026-12-31'::date, -200000, 'EUR', 'TA1', '', repeat('1', 64), 'transfer'),
         (st_a, ws, 'Current', 2, '2026-12-31'::date, '2026-12-31'::date, 200000, 'EUR', 'TA2', '', repeat('2', 64), null),
         (st_a, ws, 'Current', 3, '2026-12-31'::date, '2026-12-31'::date, -950, 'EUR', 'TA3', '', repeat('3', 64), 'fee'),
         (st_b, ws, 'Savings', 1, '2027-01-02'::date, '2027-01-02'::date, 200000, 'EUR', 'TB1', '', repeat('4', 64), 'transfer'),
         (st_b, ws, 'Savings', 2, '2027-06-30'::date, '2027-06-30'::date, 200000, 'EUR', 'TB2', '', repeat('5', 64), 'transfer'),
         (st_c, ws, 'Reserve', 1, '2027-01-02'::date, '2027-01-02'::date, 200000, 'EUR', 'TC1', '', repeat('6', 64), null),
         (st_c, ws, 'Reserve', 2, '2027-01-02'::date, '2027-01-02'::date, -200000, 'EUR', 'TC2', '', repeat('7', 64), null),
         (st_x, ws2, 'Current', 1, '2026-12-31'::date, '2026-12-31'::date, -200000, 'EUR', 'TX1', '', repeat('8', 64), null);
  perform set_config('bp.ws', ws::text, false);
  perform set_config('bp.st_a', st_a::text, false);
  perform set_config('bp.st_b', st_b::text, false);
  perform set_config('bp.st_c', st_c::text, false);
  perform set_config('bp.a1', (select id from public.bank_statement_lines where transaction_id = 'TA1')::text, false);
  perform set_config('bp.a2', (select id from public.bank_statement_lines where transaction_id = 'TA2')::text, false);
  perform set_config('bp.a3', (select id from public.bank_statement_lines where transaction_id = 'TA3')::text, false);
  perform set_config('bp.b1', (select id from public.bank_statement_lines where transaction_id = 'TB1')::text, false);
  perform set_config('bp.b2', (select id from public.bank_statement_lines where transaction_id = 'TB2')::text, false);
  perform set_config('bp.c1', (select id from public.bank_statement_lines where transaction_id = 'TC1')::text, false);
  perform set_config('bp.c2', (select id from public.bank_statement_lines where transaction_id = 'TC2')::text, false);
  perform set_config('bp.x1', (select id from public.bank_statement_lines where transaction_id = 'TX1')::text, false);
  perform set_config('bp.owner', u_o::text, false);
  perform set_config('bp.biller', u_b::text, false);
  perform set_config('bp.payer', u_p::text, false);
  perform set_config('bp.stranger', u_x::text, false);
end
$seed$;

create or replace function pg_temp.v(p_key text) returns text language sql as $v$
  select current_setting('bp.' || p_key)
$v$;

-- p_sql's jsonb answer as p_who, signed in as an authenticated client, or {"refused": sqlstate}.
create or replace function pg_temp.as_json(p_who text, p_sql text, p_delegated boolean default false)
returns jsonb language plpgsql as $j$
declare v jsonb;
begin
  perform set_config('request.jwt.claims',
    (jsonb_build_object('sub', current_setting('bp.' || p_who), 'role', 'authenticated')
     || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    v := jsonb_build_object('refused', sqlstate, 'message', sqlerrm);
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$j$;

create or replace function pg_temp.pair(p_who text, p_line text, p_other text, p_request text,
                                        p_delegated boolean default false) returns jsonb
language sql as $t$
  select pg_temp.as_json(p_who, format('select public.pair_bank_lines_v1(%L, %L, %L)', p_line, p_other, p_request),
    p_delegated)
$t$;
create or replace function pg_temp.reopen(p_who text, p_line text, p_reason text, p_request text) returns jsonb
language sql as $t$
  select pg_temp.as_json(p_who, format('select public.reopen_bank_line_v1(%L, %L, %L)', p_line, p_reason, p_request))
$t$;
create or replace function pg_temp.aside(p_who text, p_line text, p_kind text, p_request text) returns jsonb
language sql as $t$
  select pg_temp.as_json(p_who, format('select public.set_aside_bank_line_v1(%L, %L, %L, %L)',
    p_line, p_kind, '', p_request))
$t$;
-- One line as bank_statement_lines_v1 returns it to p_who, read from its statement p_statement.
create or replace function pg_temp.line(p_who text, p_statement text, p_line text) returns jsonb
language sql as $t$
  select x from jsonb_array_elements(pg_temp.as_json(p_who, format('select public.bank_statement_lines_v1(%L)',
    pg_temp.v(p_statement)))) x where x ->> 'id' = pg_temp.v(p_line)
$t$;
-- The state and the other side of a line as stored.
create or replace function pg_temp.stored(p_line text) returns text language sql as $t$
  select state || ':' || coalesce(paired_line_id::text, '-') from public.bank_statement_lines
   where id = pg_temp.v(p_line)::uuid
$t$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $s$ begin perform pg_temp.seed(); end $s$;

-- ── the proposal ────────────────────────────────────────────────────────────
select is(pg_temp.line('owner', 'st_a', 'a1') #>> '{pair_candidates,0,id}', pg_temp.v('b1'),
          'the transfer that reaches B two days later is proposed first');
select is((select string_agg(x ->> 'account', ',' order by ord)
             from jsonb_array_elements(pg_temp.line('owner', 'st_a', 'a1') -> 'pair_candidates') with ordinality e(x, ord)),
          'Savings,Reserve',
          'then the credit of C: not the credit of the same account, not the one out of the window');
select is(jsonb_array_length(pg_temp.line('biller', 'st_a', 'a1') -> 'pair_candidates'), 0,
          'the biller, who may not decide money out, is proposed nothing');
select is(jsonb_array_length(pg_temp.line('payer', 'st_b', 'b1') -> 'pair_candidates'), 0,
          'nor is the payer, who may not decide money in');

-- ── the refusals ────────────────────────────────────────────────────────────
select is(pg_temp.pair('biller', pg_temp.v('a1'), pg_temp.v('b1'), '00000000-0000-4000-8000-0000086301a1') ->> 'refused',
          '42501', 'the biller alone may not pair money out');
select is(pg_temp.pair('payer', pg_temp.v('a1'), pg_temp.v('b1'), '00000000-0000-4000-8000-0000086301a1') ->> 'refused',
          '42501', 'the payer alone may not pair money in');
select is(pg_temp.pair('owner', pg_temp.v('a1'), pg_temp.v('b1'), '00000000-0000-4000-8000-0000086301a1', true) ->> 'refused',
          '42501', 'an assistant''s token is refused');
select is(pg_temp.pair('stranger', pg_temp.v('x1'), pg_temp.v('x1'), '00000000-0000-4000-8000-0000086301a1') ->> 'refused',
          '0A000', 'the space whose flag is off refuses its own owner');
select is(pg_temp.pair('owner', '00000000-0000-4000-8000-000008639999', pg_temp.v('b1'), '00000000-0000-4000-8000-0000086301a1') ->> 'refused',
          'DKN01', 'an unknown line is refused');
select is(pg_temp.pair('owner', pg_temp.v('b1'), pg_temp.v('x1'), '00000000-0000-4000-8000-0000086301a1') ->> 'refused',
          'DKN01', 'a line of another space reads as unknown');
select is(pg_temp.as_json('owner', format('select public.pair_bank_lines_v1(%L, %L, null)',
            pg_temp.v('a1'), pg_temp.v('b1'))) ->> 'refused', 'DKB02', 'a request id is required');
select is(pg_temp.pair('owner', pg_temp.v('a1'), pg_temp.v('a2'), '00000000-0000-4000-8000-0000086301a2') ->> 'refused',
          'DKB02', 'two lines of one account are refused');
select is(pg_temp.pair('owner', pg_temp.v('a1'), pg_temp.v('b2'), '00000000-0000-4000-8000-0000086301a3') ->> 'refused',
          'DKB02', 'two lines further apart than the matching window are refused');
select is(pg_temp.pair('owner', pg_temp.v('b1'), pg_temp.v('c1'), '00000000-0000-4000-8000-0000086301a4') ->> 'refused',
          'DKB02', 'two movements in are refused');

-- ── the pair ────────────────────────────────────────────────────────────────
select is(pg_temp.pair('owner', pg_temp.v('a1'), pg_temp.v('b1'), '00000000-0000-4000-8000-0000086301a5') ->> 'status',
          'set_aside', '2,000.00 out of A on 31 Dec and in to B on 2 Jan are paired');
select is(pg_temp.stored('a1') || ' ' || pg_temp.stored('b1'),
          'set_aside:' || pg_temp.v('b1') || ' set_aside:' || pg_temp.v('a1'), 'both are set aside and name each other');
select is(pg_temp.line('owner', 'st_b', 'b1') -> 'set_aside' ->> 'kind', 'own_transfer',
          'each reads as a transfer between own accounts');
select is(pg_temp.line('biller', 'st_b', 'b1') #>> '{paired_line,account}', 'Current',
          'and names the account of the other side');
select is((select count(*)::int from public.bank_line_pairs where workspace_id = pg_temp.v('ws')::uuid), 1,
          'the pair is recorded once');
select is((select count(*)::int from public.ledger_entries where workspace_id = pg_temp.v('ws')::uuid), 0,
          'nothing is booked');
select is(pg_temp.pair('owner', pg_temp.v('a1'), pg_temp.v('b1'), '00000000-0000-4000-8000-0000086301a5') ->> 'replayed',
          'true', 'the same request answers the same');
select is(pg_temp.pair('owner', pg_temp.v('a1'), pg_temp.v('c1'), '00000000-0000-4000-8000-0000086301a5') ->> 'refused',
          'DKG30', 'a request id used for another pair is refused');
select is(pg_temp.pair('owner', pg_temp.v('c1'), pg_temp.v('a1'), '00000000-0000-4000-8000-0000086301a6') ->> 'refused',
          'DKB01', 'a third line of 2,000.00 does not take the debit');
select is(pg_temp.pair('owner', pg_temp.v('c2'), pg_temp.v('b1'), '00000000-0000-4000-8000-0000086301a7') ->> 'refused',
          'DKB01', 'nor the credit');
select is(jsonb_array_length(pg_temp.line('owner', 'st_c', 'c1') -> 'pair_candidates'), 0,
          'and neither is proposed to it any more');

-- ── the undo ────────────────────────────────────────────────────────────────
select is(pg_temp.reopen('payer', pg_temp.v('a1'), 'not a transfer', '00000000-0000-4000-8000-0000086302a1') ->> 'refused',
          '42501', 'the undo asks the right of both sides');
select is(pg_temp.reopen('owner', pg_temp.v('b1'), 'not a transfer', '00000000-0000-4000-8000-0000086302a2') ->> 'status',
          'open', 'reopening the credit opens it');
select is(pg_temp.stored('a1') || ' ' || pg_temp.stored('b1'), 'open:- open:-', 'and frees the debit too');
select is((select count(*)::int from public.bank_line_reopenings
            where line_id in (pg_temp.v('a1')::uuid, pg_temp.v('b1')::uuid) and reason = 'not a transfer'), 2,
          'each closing record keeps its reopening, with the reason');

-- ── a side already set aside as a transfer ──────────────────────────────────
select is(pg_temp.aside('owner', pg_temp.v('b1'), 'own_transfer', '00000000-0000-4000-8000-0000086303a1') ->> 'status',
          'set_aside', 'the credit is set aside alone as a transfer, its debit not there yet');
select is(pg_temp.pair('owner', pg_temp.v('b1'), pg_temp.v('a1'), '00000000-0000-4000-8000-0000086303a2') ->> 'status',
          'set_aside', 'the debit arrives and the two are paired');
select is((select c.request_id::text from public.bank_line_closures c
             join public.bank_statement_lines l on l.closure_id = c.id where l.id = pg_temp.v('b1')::uuid),
          '00000000-0000-4000-8000-0000086303a1', 'the side already set aside keeps its own record');
select is(pg_temp.pair('owner', pg_temp.v('a3'), pg_temp.v('c1'), '00000000-0000-4000-8000-0000086303a3') ->> 'refused',
          'DKB02', 'a fee of 9.50 is no side of a transfer of 2,000.00');
select ok(not has_function_privilege('anon', 'public.pair_bank_lines_v1(uuid, uuid, uuid)', 'execute'),
          'the command is not anon''s');

select * from finish();
rollback;
