-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- #5286 (1221) -- a payment out that came back names its original and opens the bill again
-- (return_bank_line_out_v1). A bill of 300.00 is paid by a debit on 20 Nov; a credit of 300.00 of the same account
-- comes back on 25 Nov, the bank's returned direct debit: it is proposed the debit. Confirmed, the payable is open with
-- 300.00 due, the payment is reversed, one undo record exists, and both lines name each other. The same request
-- answers the same. A credit of 299.00 is refused (DKB02); the right (a biller, 42501), the flag (a space whose
-- bankImport is off, 0A000) and an assistant's token (42501) are refused. A debit that reconciles nothing is paired
-- alone. Rolled back.
begin;
select plan(14);

create or replace function pg_temp.seed() returns void language plpgsql as $seed$
declare
  u_o uuid := '00000000-0000-4000-8000-0000086400a1';
  u_b uuid := '00000000-0000-4000-8000-0000086400a2';
  u_x uuid := '00000000-0000-4000-8000-0000086400a3';
  ws uuid; ws2 uuid; m_o uuid; m_b uuid; r uuid; su uuid;
  acc uuid; acc_x uuid; st uuid; st_x uuid;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password,
                          email_confirmed_at, created_at, updated_at)
  select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
         'bank-return-' || u || '@deskilo.test', '', now(), now(), now()
    from unnest(array[u_o, u_b, u_x]) u;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Bank returns', 'FR', 'EUR', 'Europe/Paris', u_o,
          '{"moneyTab": true, "invoicing": true, "bankImport": true, "purchases": true, "customRoles": true}'::jsonb)
  returning id into ws;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Paper returns', 'FR', 'EUR', 'Europe/Paris', u_x,
          '{"moneyTab": true, "invoicing": true, "bankImport": false}'::jsonb)
  returning id into ws2;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (ws, u_o, true, true, 'active', '2026-01-01'), (ws, u_b, false, false, 'active', '2026-01-01'),
         (ws2, u_x, true, true, 'active', '2026-01-01');
  select id into m_o from public.members where workspace_id = ws and user_id = u_o;
  select id into m_b from public.members where workspace_id = ws and user_id = u_b;
  -- A biller reads the bank statements and may not undo a payment out.
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (ws, 'biller', array['issueInvoices', 'viewFinances']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (ws, r, m_b);
  -- An approved bill of 300.00 of a supplier, open.
  su := '00000000-0000-4000-8000-0000086400b1';
  insert into public.suppliers (id, workspace_id, supplier_number, name) values (su, ws, '1', 'Imprimerie Nord');
  insert into public.purchase_documents (id, workspace_id, kind, state, currency, supplier_id, submitter_member_id,
                                         payer_kind, decided_by_member_id, original_reference)
  values ('00000000-0000-4000-8000-0000086400c1', ws, 'bill', 'approved', 'EUR', su, m_o, 'unpaid', m_o, 'IN-300');
  insert into public.purchase_obligations (id, workspace_id, purchase_id, creditor_kind, creditor_supplier_id,
                                           amount_cents, currency, state)
  values ('00000000-0000-4000-8000-0000086400d1', ws, '00000000-0000-4000-8000-0000086400c1', 'supplier', su, 30000,
          'EUR', 'open');
  insert into public.bank_accounts (workspace_id, name, currency) values (ws, 'Current', 'EUR') returning id into acc;
  insert into public.bank_accounts (workspace_id, name, currency) values (ws2, 'Current', 'EUR') returning id into acc_x;
  insert into public.bank_statements (workspace_id, bank_account_id, format, account, currency, source_sha256,
                                      period_from, period_to)
  values (ws, acc, 'camt053', 'Current', 'EUR', repeat('a', 64), '2026-11-01', '2026-11-30')
  returning id into st;
  insert into public.bank_statements (workspace_id, bank_account_id, format, account, currency, source_sha256,
                                      period_from, period_to)
  values (ws2, acc_x, 'camt053', 'Current', 'EUR', repeat('b', 64), '2026-11-01', '2026-11-30')
  returning id into st_x;
  -- d1 -300.00 on 20 Nov pays the bill; r1 +300.00 on 25 Nov is its return; r2 +299.00 the same day.
  -- d2 -45.00 on 10 Nov reconciles nothing; r3 +45.00 on 12 Nov is its return. x1 and x2 of the other space.
  insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date,
                                           amount_cents, currency, transaction_id, reference, line_hash, kind)
  values (st, ws, 'Current', 1, '2026-11-20'::date, '2026-11-20'::date, -30000, 'EUR', 'TD1', 'IN-300', repeat('1', 64), 'transfer'),
         (st, ws, 'Current', 2, '2026-11-25'::date, '2026-11-25'::date, 30000, 'EUR', 'TR1', 'IN-300', repeat('2', 64), 'returnedDirectDebit'),
         (st, ws, 'Current', 3, '2026-11-25'::date, '2026-11-25'::date, 29900, 'EUR', 'TR2', '', repeat('3', 64), null),
         (st, ws, 'Current', 4, '2026-11-10'::date, '2026-11-10'::date, -4500, 'EUR', 'TD2', '', repeat('4', 64), null),
         (st, ws, 'Current', 5, '2026-11-12'::date, '2026-11-12'::date, 4500, 'EUR', 'TR3', '', repeat('5', 64), null),
         (st_x, ws2, 'Current', 1, '2026-11-20'::date, '2026-11-20'::date, -30000, 'EUR', 'TX1', '', repeat('6', 64), null),
         (st_x, ws2, 'Current', 2, '2026-11-25'::date, '2026-11-25'::date, 30000, 'EUR', 'TX2', '', repeat('7', 64), null);
  perform set_config('br.ws', ws::text, false);
  perform set_config('br.st', st::text, false);
  perform set_config('br.ob', '00000000-0000-4000-8000-0000086400d1', false);
  perform set_config('br.d1', (select id from public.bank_statement_lines where transaction_id = 'TD1')::text, false);
  perform set_config('br.r1', (select id from public.bank_statement_lines where transaction_id = 'TR1')::text, false);
  perform set_config('br.r2', (select id from public.bank_statement_lines where transaction_id = 'TR2')::text, false);
  perform set_config('br.d2', (select id from public.bank_statement_lines where transaction_id = 'TD2')::text, false);
  perform set_config('br.r3', (select id from public.bank_statement_lines where transaction_id = 'TR3')::text, false);
  perform set_config('br.x1', (select id from public.bank_statement_lines where transaction_id = 'TX1')::text, false);
  perform set_config('br.x2', (select id from public.bank_statement_lines where transaction_id = 'TX2')::text, false);
  perform set_config('br.owner', u_o::text, false);
  perform set_config('br.biller', u_b::text, false);
  perform set_config('br.stranger', u_x::text, false);
end
$seed$;

create or replace function pg_temp.v(p_key text) returns text language sql as $v$
  select current_setting('br.' || p_key)
$v$;

-- p_sql's jsonb answer as p_who, signed in as an authenticated client, or {"refused": sqlstate}.
create or replace function pg_temp.as_json(p_who text, p_sql text, p_delegated boolean default false)
returns jsonb language plpgsql as $j$
declare v jsonb;
begin
  perform set_config('request.jwt.claims',
    (jsonb_build_object('sub', current_setting('br.' || p_who), 'role', 'authenticated')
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

create or replace function pg_temp.ret(p_who text, p_line text, p_back text, p_request text,
                                       p_delegated boolean default false) returns jsonb
language sql as $t$
  select pg_temp.as_json(p_who, format('select public.return_bank_line_out_v1(%L, %L, %L, %L)',
    p_line, p_back, 'the supplier''s bank sent it back', p_request), p_delegated)
$t$;
-- One line as bank_statement_lines_v1 returns it to the owner.
create or replace function pg_temp.line(p_line text) returns jsonb language sql as $t$
  select x from jsonb_array_elements(pg_temp.as_json('owner', format('select public.bank_statement_lines_v1(%L)',
    pg_temp.v('st')))) x where x ->> 'id' = pg_temp.v(p_line)
$t$;
-- The state and the other side of a line as stored.
create or replace function pg_temp.stored(p_line text) returns text language sql as $t$
  select state || ':' || coalesce(paired_line_id::text, '-') from public.bank_statement_lines
   where id = pg_temp.v(p_line)::uuid
$t$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $s$ begin perform pg_temp.seed(); end $s$;

select is(pg_temp.as_json('owner', format('select public.pay_bill_from_bank_line_v1(%L, %L, 0, %L)',
            pg_temp.v('d1'), pg_temp.v('ob'), '00000000-0000-4000-8000-0000086401a1')) ->> 'status',
          'reconciled', 'the debit of 300.00 pays the bill');

-- ── the proposal ────────────────────────────────────────────────────────────
select is(pg_temp.line('r1') #>> '{return_candidates,0,id}', pg_temp.v('d1'),
          'the credit of 300.00 five days later is proposed the debit it brings back');

-- ── the refusals ────────────────────────────────────────────────────────────
select is(pg_temp.ret('owner', pg_temp.v('d1'), pg_temp.v('r2'), '00000000-0000-4000-8000-0000086402a1') ->> 'refused',
          'DKB02', 'a credit of 299.00 is refused');
select is(pg_temp.ret('biller', pg_temp.v('d1'), pg_temp.v('r1'), '00000000-0000-4000-8000-0000086402a2') ->> 'refused',
          '42501', 'a member without the right is refused');
select is(pg_temp.ret('stranger', pg_temp.v('x1'), pg_temp.v('x2'), '00000000-0000-4000-8000-0000086402a3') ->> 'refused',
          '0A000', 'the space whose flag is off refuses its own owner');
select is(pg_temp.ret('owner', pg_temp.v('d1'), pg_temp.v('r1'), '00000000-0000-4000-8000-0000086402a4', true) ->> 'refused',
          '42501', 'an assistant''s token is refused');

-- ── the return ──────────────────────────────────────────────────────────────
select is(pg_temp.ret('owner', pg_temp.v('d1'), pg_temp.v('r1'), '00000000-0000-4000-8000-0000086403a1') ->> 'status',
          'set_aside', 'the return of the debit is confirmed');
select is((select o.state || ':' || (o.amount_cents - coalesce(sum(a.amount_cents), 0)::bigint)
             from public.purchase_obligations o
             left join public.purchase_settlement_allocations a on a.obligation_id = o.id
            where o.id = pg_temp.v('ob')::uuid group by o.state, o.amount_cents),
          'open:30000', 'the payable is open with 300.00 due');
select is((select p.state from public.outgoing_payments p
            where p.workspace_id = pg_temp.v('ws')::uuid and p.request_id = '00000000-0000-4000-8000-0000086401a1'::uuid),
          'reversed', 'the payment is reversed');
select is((select count(*)::int from public.bank_line_unreconciliations where line_id = pg_temp.v('d1')::uuid), 1,
          'one undo record exists');
select is(pg_temp.stored('d1') || ' ' || pg_temp.stored('r1'),
          'set_aside:' || pg_temp.v('r1') || ' set_aside:' || pg_temp.v('d1'), 'both lines name each other');
select is(pg_temp.ret('owner', pg_temp.v('d1'), pg_temp.v('r1'), '00000000-0000-4000-8000-0000086403a1') ->> 'replayed',
          'true', 'the same request again answers the same');

-- ── a debit that reconciles nothing ─────────────────────────────────────────
select is(pg_temp.ret('owner', pg_temp.v('d2'), pg_temp.v('r3'), '00000000-0000-4000-8000-0000086404a1') ->> 'status',
          'set_aside', 'a debit that reconciles nothing is paired alone');
select is(pg_temp.line('d2') -> 'set_aside' ->> 'kind', 'returned', 'and reads as a payment that came back');

select * from finish();
rollback;
