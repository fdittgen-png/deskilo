-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- #5136 checkpoint 4a -- two more ends of a bank line and their undo (rows L3 and L5 of "What a line can become").
-- L3: money in becomes a customer's payment with no invoice yet (take_bank_line_payment_v1), by whoever matches
-- (issueInvoices); a plain member, a reader of the finances, an assistant's token are refused (42501), the space
-- whose flag is off for its own owner (0A000); no request id, a request id used for another line, an unknown member
-- are refused (22023); a line already a payment (DKB01), a duplicate, money out and a movement in another currency
-- than the business's (DKB02). The line reads
-- 'recorded', one credit is booked on the member, the same request answers the same and books nothing more, and the
-- statement's count leaves the line out (decision 7). Its undo (unmatch_bank_line_in_v1 on a line that names no
-- invoice) needs a reason, reverses the credit by a correcting refund, keeps the record, reopens the line and answers
-- the same request the same; the credit is explicit, so the bill of its month does not deduct it; a reversed credit
-- pays no invoice and is not moved; a credit assigned to an invoice since is refused
-- (DKB04), one dated in a closed period of the books too (DKB06).
-- L5: money out pays an approved supplier's bill (pay_bill_from_bank_line_v1), by whoever records payments out
-- (recordOutgoingPayments; a biller is refused, 42501): the payment is reported with the line's value day and
-- reconciled in one act, the bill is paid, the same request answers the same. Refused: another currency and money in
-- (DKB02), a line already reconciled (DKB01), a request id used for another line (22023). The candidates of a
-- movement out are the open bills of its currency with something to pay (#5202), for the person who may pay them.
-- The undo with the bill (reverse_bank_line_bill_payment_v1) needs a reason, unlinks the line and reverses the
-- payment: the bill is open again; the undo of the link alone (unreconcile_bank_line_out_v1) leaves the bill paid.
-- The commands are not anon's and the records are written by nobody.
begin;
select plan(58);

create or replace function pg_temp.seed() returns void language plpgsql as $seed$
declare
  u_o uuid := '00000000-0000-4000-8000-0000085300a1';
  u_b uuid := '00000000-0000-4000-8000-0000085300a2';
  u_p uuid := '00000000-0000-4000-8000-0000085300a3';
  u_r uuid := '00000000-0000-4000-8000-0000085300a4';
  u_c uuid := '00000000-0000-4000-8000-0000085300a5';
  u_x uuid := '00000000-0000-4000-8000-0000085300a6';
  ws uuid; ws2 uuid; m_o uuid; m_b uuid; m_p uuid; m_r uuid; m_c uuid;
  r uuid; st uuid; st2 uuid; su uuid; pd uuid; i int;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password,
                          email_confirmed_at, created_at, updated_at)
  select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
         'bank-ends-' || u || '@deskilo.test', '', now(), now(), now()
    from unnest(array[u_o, u_b, u_p, u_r, u_c, u_x]) u;
  -- The flag and every parent on (moneyTab > invoicing > bankImport).
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Bank ends', 'FR', 'EUR', 'Europe/Paris', u_o,
          '{"moneyTab": true, "invoicing": true, "bankImport": true, "customRoles": true}'::jsonb)
  returning id into ws;
  -- Another space, the flag off.
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Paper ends', 'FR', 'EUR', 'Europe/Paris', u_x,
          '{"moneyTab": true, "invoicing": true, "bankImport": false}'::jsonb)
  returning id into ws2;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (ws, u_o, true, true, 'active', '2026-01-01'), (ws, u_b, false, false, 'active', '2026-01-01'),
         (ws, u_p, false, false, 'active', '2026-01-01'), (ws, u_r, false, false, 'active', '2026-01-01'),
         (ws, u_c, false, false, 'active', '2026-01-01'), (ws2, u_x, true, true, 'active', '2026-01-01');
  select id into m_o from public.members where workspace_id = ws and user_id = u_o;
  select id into m_b from public.members where workspace_id = ws and user_id = u_b;
  select id into m_p from public.members where workspace_id = ws and user_id = u_p;
  select id into m_r from public.members where workspace_id = ws and user_id = u_r;
  select id into m_c from public.members where workspace_id = ws and user_id = u_c;
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (ws, 'biller', array['issueInvoices']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (ws, r, m_b);
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (ws, 'payer', array['recordOutgoingPayments', 'viewFinances']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (ws, r, m_p);
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (ws, 'reader', array['viewFinances']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (ws, r, m_r);
  -- One invoice of the customer, 100.00.
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines,
                               total_cents, currency, member_name, workspace_name, issuer_name, signature)
  values (ws, m_c, m_o, 'BK-1', 'Invoice 1', '[]'::jsonb, 10000, 'EUR', 'Customer', 'Bank ends', 'Owner', 'sig');
  -- One approved bill of a supplier, 120.00, open.
  su := '00000000-0000-4000-8000-0000085300b1';
  pd := '00000000-0000-4000-8000-0000085300b2';
  insert into public.suppliers (id, workspace_id, supplier_number, name) values (su, ws, '1', 'Imprimerie Nord');
  insert into public.purchase_documents (id, workspace_id, kind, state, currency, supplier_id, submitter_member_id,
                                         payer_kind, decided_by_member_id, original_reference)
  values (pd, ws, 'bill', 'approved', 'EUR', su, m_o, 'unpaid', m_o, 'INV-77');
  insert into public.purchase_obligations (id, workspace_id, purchase_id, creditor_kind, creditor_supplier_id,
                                           amount_cents, currency, state)
  values ('00000000-0000-4000-8000-0000085300b3', ws, pd, 'supplier', su, 12000, 'EUR', 'open');
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (ws, 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('a', 64), '2026-10-01', '2026-10-31')
  returning id into st;
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (ws2, 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('b', 64), '2026-10-01', '2026-10-31')
  returning id into st2;
  -- L1 +250.00, L2 a duplicate, L3 -120.00, L4 -120.00 in dollars, L5 -200.00, L6 +100.00.
  insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date,
                                           amount_cents, currency, transaction_id, reference, line_hash)
  select st, ws, 'FR7630006000011234567890189', n, '2026-10-20', '2026-10-21',
         case n when 1 then 25000 when 2 then 5000 when 3 then -12000 when 4 then -12000 when 5 then -20000
                else 10000 end,
         case n when 4 then 'USD' else 'EUR' end,
         'TB' || n, 'RF' || n, lpad(n::text, 64, '7')
    from generate_series(1, 6) n;
  update public.bank_statement_lines set state = 'duplicate' where statement_id = st and position = 2;
  -- L7 +50.00 in dollars.
  insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date,
                                           amount_cents, currency, transaction_id, reference, line_hash)
  values (st, ws, 'FR7630006000011234567890189', 7, '2026-10-20', '2026-10-21', 5000, 'USD', 'TB7', 'RF7',
          lpad('7', 64, '6'));
  insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date,
                                           amount_cents, currency, transaction_id, reference, line_hash)
  values (st2, ws2, 'FR7630006000011234567890189', 1, '2026-10-20', '2026-10-21', 10000, 'EUR', 'TX1', '',
          repeat('8', 64));
  perform set_config('bk.ws', ws::text, false);
  perform set_config('bk.st', st::text, false);
  perform set_config('bk.m_c', m_c::text, false);
  perform set_config('bk.m_r', m_r::text, false);
  perform set_config('bk.ob', '00000000-0000-4000-8000-0000085300b3', false);
  perform set_config('bk.inv', (select id from public.invoices where workspace_id = ws and number = 'BK-1')::text, false);
  for i in 1..7 loop
    perform set_config('bk.l' || i, (select id from public.bank_statement_lines where statement_id = st and position = i)::text, false);
  end loop;
  perform set_config('bk.lx', (select id from public.bank_statement_lines where statement_id = st2)::text, false);
  perform set_config('bk.owner', u_o::text, false);
  perform set_config('bk.biller', u_b::text, false);
  perform set_config('bk.payer', u_p::text, false);
  perform set_config('bk.reader', u_r::text, false);
  perform set_config('bk.customer', u_c::text, false);
  perform set_config('bk.stranger', u_x::text, false);
end
$seed$;
grant execute on all functions in schema pg_temp to authenticated, anon;

create or replace function pg_temp.v(p_key text) returns text language sql as $v$
  select current_setting('bk.' || p_key)
$v$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- p_sql's jsonb answer as p_who, or {"refused": sqlstate}.
create or replace function pg_temp.as_json(p_who text, p_sql text, p_delegated boolean default false)
returns jsonb language plpgsql as $j$
declare v jsonb;
begin
  perform set_config('request.jwt.claims',
    (jsonb_build_object('sub', current_setting('bk.' || p_who), 'role', 'authenticated')
     || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text, true);
  execute p_sql into v;
  return v;
exception when others then
  return jsonb_build_object('refused', sqlstate, 'message', sqlerrm);
end
$j$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- p_sql's first value as p_who under the authenticated role (grants, RLS).
create or replace function pg_temp.as_role(p_who text, p_sql text) returns text
language plpgsql as $j$
declare v text;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', current_setting('bk.' || p_who), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  reset role;
  return v;
exception when others then
  reset role;
  return sqlstate;
end
$j$;
grant execute on all functions in schema pg_temp to authenticated, anon;

create or replace function pg_temp.take(p_who text, p_line text, p_member text, p_request text,
                                        p_delegated boolean default false) returns jsonb
language sql as $t$
  select pg_temp.as_json(p_who, format('select public.take_bank_line_payment_v1(%L, %L, %L)',
    p_line, p_member, p_request), p_delegated)
$t$;
create or replace function pg_temp.undo_in(p_who text, p_line text, p_reason text, p_request text) returns jsonb
language sql as $t$
  select pg_temp.as_json(p_who, format('select public.unmatch_bank_line_in_v1(%L, %L, %L)', p_line, p_reason, p_request))
$t$;
create or replace function pg_temp.pay(p_who text, p_line text, p_revision int, p_request text) returns jsonb
language sql as $t$
  select pg_temp.as_json(p_who, format('select public.pay_bill_from_bank_line_v1(%L, %L, %s, %L)',
    p_line, current_setting('bk.ob'), p_revision, p_request))
$t$;
create or replace function pg_temp.reverse(p_who text, p_line text, p_reason text, p_request text) returns jsonb
language sql as $t$
  select pg_temp.as_json(p_who, format('select public.reverse_bank_line_bill_payment_v1(%L, %L, %L)',
    p_line, p_reason, p_request))
$t$;
-- One line of the statement as the reader returns it, read as p_who.
create or replace function pg_temp.line(p_who text, p_line text) returns jsonb
language sql as $t$
  select x from jsonb_array_elements(pg_temp.as_json(p_who, format('select public.bank_statement_lines_v1(%L)',
    current_setting('bk.st')))) x where x ->> 'id' = p_line
$t$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $s$ begin perform pg_temp.seed(); end $s$;

-- ── L3: a customer's payment with no invoice yet ────────────────────────────
select is(pg_temp.take('customer', pg_temp.v('l1'), pg_temp.v('m_c'), '00000000-0000-4000-8000-0000085301a1') ->> 'refused',
          '42501', 'a plain member is refused');
select is(pg_temp.take('reader', pg_temp.v('l1'), pg_temp.v('m_c'), '00000000-0000-4000-8000-0000085301a1') ->> 'refused',
          '42501', 'a reader of the finances is refused');
select is(pg_temp.take('owner', pg_temp.v('l1'), pg_temp.v('m_c'), '00000000-0000-4000-8000-0000085301a1', true) ->> 'refused',
          '42501', 'an assistant''s token is refused');
select is(pg_temp.take('stranger', pg_temp.v('lx'), pg_temp.v('m_c'), '00000000-0000-4000-8000-0000085301a1') ->> 'refused',
          '0A000', 'the space whose flag is off refuses its own owner');
select is(pg_temp.as_json('biller', format('select public.take_bank_line_payment_v1(%L, %L, null)',
            pg_temp.v('l1'), pg_temp.v('m_c'))) ->> 'refused', 'DKB02', 'a request id is required');
select is(pg_temp.take('biller', pg_temp.v('l1'), '00000000-0000-4000-8000-0000085399ff', '00000000-0000-4000-8000-0000085301a1') ->> 'refused',
          'DKB02', 'an unknown member is refused');
select is(pg_temp.take('biller', pg_temp.v('l1'), pg_temp.v('m_c'), '00000000-0000-4000-8000-0000085301a1') ->> 'status',
          'recorded', 'the biller takes L1 as the customer''s payment: it reads recorded');
select is((select count(*)::int from public.ledger_entries
            where member_id = pg_temp.v('m_c')::uuid and kind = 'credit' and category = 'payment'
              and amount_cents = 25000 and occurred_on = date '2026-10-21'), 1,
          'one credit of 250.00 on the customer, on the value day');
select is(pg_temp.take('biller', pg_temp.v('l1'), pg_temp.v('m_c'), '00000000-0000-4000-8000-0000085301a1') ->> 'replayed',
          'true', 'the same request answers the same');
select is((select count(*)::int from public.ledger_entries
            where member_id = pg_temp.v('m_c')::uuid and kind = 'credit' and category = 'payment'), 1,
          'and books nothing more');
select is((select allocation_mode from public.ledger_entries
            where member_id = pg_temp.v('m_c')::uuid and kind = 'credit' and category = 'payment'), 'explicit',
          'the credit is spent only by an assignment');
select is((select count(*)::int from jsonb_array_elements(pg_temp.as_json('owner',
            format('select public.invoice_lines_for(%L, %L)', pg_temp.v('m_c'), '2026-10'))) x
            where (x ->> 'amount_cents')::int = -25000), 0,
          'the bill of its month does not deduct it');
select is(pg_temp.take('biller', pg_temp.v('l6'), pg_temp.v('m_c'), '00000000-0000-4000-8000-0000085301a1') ->> 'refused',
          'DKG30', 'a request id used for another line is refused');
select is(pg_temp.take('biller', pg_temp.v('l1'), pg_temp.v('m_c'), '00000000-0000-4000-8000-0000085301a2') ->> 'refused',
          'DKB01', 'a line already a payment is refused as decided meanwhile');
select is(pg_temp.take('biller', pg_temp.v('l2'), pg_temp.v('m_c'), '00000000-0000-4000-8000-0000085301a3') ->> 'refused',
          'DKB02', 'a duplicate is nobody''s payment');
select is(pg_temp.take('biller', pg_temp.v('l3'), pg_temp.v('m_c'), '00000000-0000-4000-8000-0000085301a4') ->> 'refused',
          'DKB02', 'money out is no customer''s payment');
select is(pg_temp.take('biller', pg_temp.v('l7'), pg_temp.v('m_c'), '00000000-0000-4000-8000-0000085301a7') ->> 'refused',
          'DKB02', 'a movement in another currency than the business is no payment on a member''s account');
select is(pg_temp.line('reader', pg_temp.v('l1')) ->> 'payment_member_id', pg_temp.v('m_c'),
          'the reader names whose payment the line is');
select is((select x ->> 'open' from jsonb_array_elements(pg_temp.as_json('reader',
            format('select public.bank_statements_v1(%L)', pg_temp.v('ws')))) x), '5',
          'decision 7: the statement counts open and review lines, not the customer''s payment');
select is(pg_temp.as_role('reader', 'select count(*) from public.bank_line_customer_payments'), '1',
          'a reader of the statements reads the record');
select is(pg_temp.as_role('customer', 'select count(*) from public.bank_line_customer_payments'), '0',
          'the customer does not');

-- ── L3 undo ─────────────────────────────────────────────────────────────────
select is(pg_temp.undo_in('biller', pg_temp.v('l1'), '  ', '00000000-0000-4000-8000-0000085302a1') ->> 'refused',
          'DKB02', 'the undo needs a reason');
select is(pg_temp.undo_in('biller', pg_temp.v('l1'), 'not this customer', '00000000-0000-4000-8000-0000085302a1') ->> 'status',
          'open', 'the payment is taken back: the line is open again');
select is((select count(*)::int from public.ledger_entries
            where member_id = pg_temp.v('m_c')::uuid and kind = 'charge' and category = 'refund'
              and amount_cents = 25000), 1, 'a correcting refund of the same amount reverses the credit');
select is((select reason from public.bank_line_payment_reversals where line_id = pg_temp.v('l1')::uuid),
          'not this customer', 'the record keeps the reason');
select ok((select payment_ledger_id is null from public.bank_statement_lines where id = pg_temp.v('l1')::uuid),
          'the line names no payment');
select is(pg_temp.undo_in('biller', pg_temp.v('l1'), 'not this customer', '00000000-0000-4000-8000-0000085302a1') ->> 'reversal_id',
          (select id::text from public.bank_line_payment_reversals where line_id = pg_temp.v('l1')::uuid),
          'the same undo answers the same');
select is((select count(*)::int from public.ledger_entries
            where member_id = pg_temp.v('m_c')::uuid and kind = 'charge' and category = 'refund'), 1,
          'and books nothing more');
select is(pg_temp.as_json('owner', format('select public.apply_payment_to_invoices(%L, %L, %L::jsonb)',
            pg_temp.v('ws'), (select payment_ledger_id from public.bank_line_payment_reversals
                               where line_id = pg_temp.v('l1')::uuid),
            jsonb_build_array(jsonb_build_object('invoice_id', pg_temp.v('inv'), 'amount_cents', 10000))))
          ->> 'refused', 'P0001', 'a payment taken back pays no invoice: it counts as used whole');
select is(pg_temp.as_json('biller', format('select public.move_payment_credit_v1(%L, %L, %L, %L)',
            (select payment_ledger_id from public.bank_line_payment_reversals where line_id = pg_temp.v('l1')::uuid),
            pg_temp.v('m_r'), 'elsewhere', '00000000-0000-4000-8000-0000085302a9')) ->> 'refused',
          'DKB01', 'nor is it moved to another customer');
select is(pg_temp.take('biller', pg_temp.v('l1'), pg_temp.v('m_c'), '00000000-0000-4000-8000-0000085301a5') ->> 'status',
          'recorded', 'the line is taken again, with a new credit');
-- A payment assigned to an invoice in "To do" is undone there first.
select is(pg_temp.take('biller', pg_temp.v('l6'), pg_temp.v('m_c'), '00000000-0000-4000-8000-0000085301a6') ->> 'status',
          'recorded', 'L6 is taken as the customer''s payment');
select is(pg_temp.as_json('owner', format('select public.apply_payment_to_invoices(%L, %L, %L::jsonb)',
            pg_temp.v('ws'), (select payment_ledger_id from public.bank_statement_lines where id = pg_temp.v('l6')::uuid),
            jsonb_build_array(jsonb_build_object('invoice_id', pg_temp.v('inv'), 'amount_cents', 10000))))
          ->> 'invoices', '1', 'it is assigned to the invoice in To do');
select is(pg_temp.line('reader', pg_temp.v('l6')) ->> 'status', 'matched', 'and the line reads matched');
select is(pg_temp.undo_in('biller', pg_temp.v('l6'), 'wrong', '00000000-0000-4000-8000-0000085302a2') ->> 'refused',
          'DKB04', 'a payment assigned to an invoice is refused here');

-- ── L5: money out pays a supplier's bill ────────────────────────────────────
select is(pg_temp.pay('biller', pg_temp.v('l3'), 1, '00000000-0000-4000-8000-0000085303a1') ->> 'refused',
          '42501', 'a biller does not pay bills');
select is(pg_temp.pay('payer', pg_temp.v('l4'), 1, '00000000-0000-4000-8000-0000085303a1') ->> 'refused',
          'DKB02', 'a movement in another currency is refused');
select is(pg_temp.pay('payer', pg_temp.v('l6'), 1, '00000000-0000-4000-8000-0000085303a1') ->> 'refused',
          'DKB02', 'money in pays no bill');
select is(pg_temp.line('payer', pg_temp.v('l3')) #>> '{bill_candidates,0,id}', pg_temp.v('ob'),
          'the open bill is a candidate of the movement of its amount');
select is(pg_temp.line('payer', pg_temp.v('l3')) #>> '{bill_candidates,0,reference}', 'INV-77',
          'with the bill''s reference');
select is(jsonb_array_length(pg_temp.line('reader', pg_temp.v('l3')) -> 'bill_candidates'), 0,
          'a reader who may not pay sees no bill to pay');
select is(pg_temp.line('payer', pg_temp.v('l5')) #>> '{bill_candidates,0,id}', pg_temp.v('ob'),
          '#5202: a movement larger than what remains of the bill is offered it too, to pay it exactly');
select is(pg_temp.pay('payer', pg_temp.v('l3'), 1, '00000000-0000-4000-8000-0000085303a1') ->> 'status',
          'reconciled', 'the payer pays the bill from L3: the line is reconciled');
select is((select state || '/' || reported_paid_on || '/' || amount_cents || '/' || payee_kind
             from public.outgoing_payments where request_id = '00000000-0000-4000-8000-0000085303a1'),
          'reconciled/2026-10-21/12000/supplier', 'the payment is reported on the value day and reconciled');
select is((select count(*)::int from public.purchase_settlement_allocations
            where obligation_id = pg_temp.v('ob')::uuid and kind = 'payment' and amount_cents = 12000), 1,
          'the bill is paid');
select is(pg_temp.pay('payer', pg_temp.v('l3'), 1, '00000000-0000-4000-8000-0000085303a1') ->> 'replayed',
          'true', 'the same request answers the same');
select is(pg_temp.pay('payer', pg_temp.v('l5'), 2, '00000000-0000-4000-8000-0000085303a1') ->> 'refused',
          'DKG30', 'a request id used for another line is refused');
select is(pg_temp.line('payer', pg_temp.v('l3')) ->> 'bill_payment', 'true', 'the line says its payment pays a bill');

-- ── L5 undo: the bill too, or the link alone ────────────────────────────────
select is(pg_temp.reverse('payer', pg_temp.v('l3'), '', '00000000-0000-4000-8000-0000085304a1') ->> 'refused',
          'DKB02', 'the undo needs a reason');
select is(pg_temp.reverse('biller', pg_temp.v('l3'), 'wrong bill', '00000000-0000-4000-8000-0000085304a1') ->> 'refused',
          '42501', 'a biller does not undo a payment out');
select is(pg_temp.reverse('payer', pg_temp.v('l3'), 'wrong bill', '00000000-0000-4000-8000-0000085304a1') ->> 'status',
          'open', 'the payer undoes the payment of the bill: the line is open again');
select is((select o.state || '/' || (public.purchase_obligation_json(o) ->> 'remaining_cents')
             from public.purchase_obligations o where o.id = pg_temp.v('ob')::uuid)
          || '/' || (select state from public.outgoing_payments where request_id = '00000000-0000-4000-8000-0000085303a1'),
          'open/12000/reversed', 'the payment is reversed and the bill is open again');
select is(pg_temp.reverse('payer', pg_temp.v('l3'), 'wrong bill', '00000000-0000-4000-8000-0000085304a1') ->> 'replayed',
          'true', 'the same undo answers the same');
select is(pg_temp.pay('payer', pg_temp.v('l3'), 3, '00000000-0000-4000-8000-0000085303a2') ->> 'status',
          'reconciled', 'L3 pays the bill again');
select is(pg_temp.as_json('payer', format('select public.unreconcile_bank_line_out_v1(%L, %L, %L)',
            pg_temp.v('l3'), 'other line', '00000000-0000-4000-8000-0000085304a2')) ->> 'status',
          'open', 'the undo of the link alone opens the line');
select is((select state from public.outgoing_payments where request_id = '00000000-0000-4000-8000-0000085303a2')
          || '/' || (select public.purchase_obligation_json(o) ->> 'remaining_cents'
                       from public.purchase_obligations o where o.id = pg_temp.v('ob')::uuid),
          'reported/0', 'and leaves the bill paid by a payment reported as made');

-- ── a closed period, the grants ─────────────────────────────────────────────
insert into public.book_periods (workspace_id, period_from, period_to, reason)
values (pg_temp.v('ws')::uuid, '2026-10-01', '2026-10-31', 'owner');
select is(pg_temp.undo_in('biller', pg_temp.v('l1'), 'too late', '00000000-0000-4000-8000-0000085302a3') ->> 'refused',
          'DKB06', 'a payment dated in a closed period of the books is not taken back');
select ok(not has_function_privilege('anon', 'public.take_bank_line_payment_v1(uuid, uuid, uuid)', 'execute')
          and not has_function_privilege('anon', 'public.pay_bill_from_bank_line_v1(uuid, uuid, int, uuid)', 'execute')
          and not has_function_privilege('anon', 'public.reverse_bank_line_bill_payment_v1(uuid, text, uuid, uuid)', 'execute'),
          'the commands are not anon''s');

select * from finish();
rollback;
