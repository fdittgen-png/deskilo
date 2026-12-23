-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- #5202 -- one debit pays several bills. A debit of 120.00 pays a bill of 80.00 (it reads open with 40.00 left and
-- carries one payment), then a bill of 40.00 (it reads reconciled, nothing left, two payments, the second kept in
-- bank_line_payments); a third bill is refused (DKB01). Each payment carries the line's value day for the books
-- (bank_line_out_facts). The undo without a payment named is refused on a line with several (DKB02); naming the
-- first one leaves 80.00 to map and the second takes its place; the undo with the bill reverses the payment named.
-- A debit of 50.00 pays 50.00 of a bill of 80.00 (the least of what is left and what remains); a payment larger
-- than what is left is refused (DKB02).
-- #5201 -- a bill recorded from a debit names it: the line reads the bill and its state; a second bill from the same
-- line is refused (DKB01), money in and another space's line too (DKB02); a cancelled bill frees the line. The
-- purchase reads the line it came from and the lines that paid it, for who reads the bank statements only.
begin;
select plan(46);

create or replace function pg_temp.seed() returns void language plpgsql as $seed$
declare
  u_o uuid := '00000000-0000-4000-8000-0000085900a1';
  u_m uuid := '00000000-0000-4000-8000-0000085900a2';
  u_x uuid := '00000000-0000-4000-8000-0000085900a3';
  u_b uuid := '00000000-0000-4000-8000-0000085900a4';
  u_p uuid := '00000000-0000-4000-8000-0000085900a5';
  ws uuid; ws2 uuid; m_o uuid; st uuid; st2 uuid; su uuid; i int; r uuid;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password,
                          email_confirmed_at, created_at, updated_at)
  select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
         'bank-bills-' || u || '@deskilo.test', '', now(), now(), now()
    from unnest(array[u_o, u_m, u_x, u_b, u_p]) u;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Bank bills', 'FR', 'EUR', 'Europe/Paris', u_o,
          '{"moneyTab": true, "invoicing": true, "bankImport": true, "purchases": true, "customRoles": true}'::jsonb)
  returning id into ws;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Other bills', 'FR', 'EUR', 'Europe/Paris', u_x,
          '{"moneyTab": true, "invoicing": true, "bankImport": true, "purchases": true}'::jsonb)
  returning id into ws2;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (ws, u_o, true, true, 'active', '2026-01-01'), (ws, u_m, false, false, 'active', '2026-01-01'),
         (ws2, u_x, true, true, 'active', '2026-01-01'), (ws, u_b, false, false, 'active', '2026-01-01'),
         (ws, u_p, false, false, 'active', '2026-01-01');
  -- A biller reads the bank statements and neither the payments made nor the bills; a buyer manages purchases and
  -- does not read the bank.
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (ws, 'biller', array['issueInvoices']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id)
  values (ws, r, (select id from public.members where workspace_id = ws and user_id = u_b));
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (ws, 'buyer', array['managePurchases']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id)
  values (ws, r, (select id from public.members where workspace_id = ws and user_id = u_p));
  select id into m_o from public.members where workspace_id = ws and user_id = u_o;
  su := '00000000-0000-4000-8000-0000085900b1';
  insert into public.suppliers (id, workspace_id, supplier_number, name) values (su, ws, '1', 'Telecom Nord');
  -- Approved bills of 80.00, 40.00, 10.00 and 80.00, open.
  for i in 1..4 loop
    insert into public.purchase_documents (id, workspace_id, kind, state, currency, supplier_id, submitter_member_id,
                                           payer_kind, decided_by_member_id, original_reference)
    values (('00000000-0000-4000-8000-0000085900c' || i)::uuid, ws, 'bill', 'approved', 'EUR', su, m_o, 'unpaid',
            m_o, 'TN-' || i);
    insert into public.purchase_obligations (id, workspace_id, purchase_id, creditor_kind, creditor_supplier_id,
                                             amount_cents, currency, state)
    values (('00000000-0000-4000-8000-0000085900d' || i)::uuid, ws, ('00000000-0000-4000-8000-0000085900c' || i)::uuid,
            'supplier', su, case i when 1 then 8000 when 2 then 4000 when 3 then 1000 else 8000 end, 'EUR', 'open');
  end loop;
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (ws, 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('c', 64), '2026-11-01', '2026-11-30')
  returning id into st;
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (ws2, 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('d', 64), '2026-11-01', '2026-11-30')
  returning id into st2;
  -- L1 -120.00, L2 -50.00, L3 -30.00, L4 -49.90, L5 +49.90.
  insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date,
                                           amount_cents, currency, transaction_id, reference, line_hash)
  select st, ws, 'FR7630006000011234567890189', n, '2026-11-20', '2026-11-21',
         case n when 1 then -12000 when 2 then -5000 when 3 then -3000 when 4 then -4990 else 4990 end,
         'EUR', 'TB' || n, 'RF' || n, lpad(n::text, 64, '5')
    from generate_series(1, 5) n;
  insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date,
                                           amount_cents, currency, transaction_id, reference, line_hash)
  values (st2, ws2, 'FR7630006000011234567890189', 1, '2026-11-20', '2026-11-21', -4990, 'EUR', 'TX1', '',
          repeat('4', 64));
  perform set_config('bk.ws', ws::text, false);
  perform set_config('bk.st', st::text, false);
  perform set_config('bk.su', su::text, false);
  for i in 1..5 loop
    perform set_config('bk.l' || i, (select id from public.bank_statement_lines where statement_id = st and position = i)::text, false);
  end loop;
  perform set_config('bk.lx', (select id from public.bank_statement_lines where statement_id = st2)::text, false);
  perform set_config('bk.owner', u_o::text, false);
  perform set_config('bk.member', u_m::text, false);
  perform set_config('bk.biller', u_b::text, false);
  perform set_config('bk.buyer', u_p::text, false);
end
$seed$;
grant execute on all functions in schema pg_temp to authenticated, anon;

create or replace function pg_temp.v(p_key text) returns text language sql as $v$
  select current_setting('bk.' || p_key)
$v$;
create or replace function pg_temp.ob(p_i int) returns text language sql as $v$
  select '00000000-0000-4000-8000-0000085900d' || p_i
$v$;
create or replace function pg_temp.pd(p_i int) returns text language sql as $v$
  select '00000000-0000-4000-8000-0000085900c' || p_i
$v$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- p_sql's jsonb answer as p_who, or {"refused": sqlstate}.
create or replace function pg_temp.as_json(p_who text, p_sql text) returns jsonb language plpgsql as $j$
declare v jsonb;
begin
  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', current_setting('bk.' || p_who), 'role', 'authenticated')::text, true);
  execute p_sql into v;
  return v;
exception when others then
  return jsonb_build_object('refused', sqlstate, 'message', sqlerrm);
end
$j$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- A table read under row security, as the person.
create or replace function pg_temp.rows_as(p_who text, p_sql text) returns int language plpgsql as $j$
declare v int;
begin
  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', current_setting('bk.' || p_who), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  reset role;
  return v;
exception when others then
  reset role;
  return -1;
end
$j$;
grant execute on all functions in schema pg_temp to authenticated, anon;

create or replace function pg_temp.pay(p_line text, p_bill int, p_request text) returns jsonb
language sql as $t$
  select pg_temp.as_json('owner', format('select public.pay_bill_from_bank_line_v1(%L, %L, %s, %L)',
    p_line, pg_temp.ob(p_bill),
    (select revision from public.purchase_obligations where id = pg_temp.ob(p_bill)::uuid), p_request))
$t$;
create or replace function pg_temp.line(p_line text, p_who text default 'owner') returns jsonb
language sql as $t$
  select x from jsonb_array_elements(pg_temp.as_json(p_who, format('select public.bank_statement_lines_v1(%L)',
    current_setting('bk.st')))) x where x ->> 'id' = p_line
$t$;
-- The payment out a bill's payment of request p_request reported.
create or replace function pg_temp.payment(p_request text) returns text
language sql as $t$
  select id::text from public.outgoing_payments where request_id = p_request::uuid
$t$;
create or replace function pg_temp.bill(p_who text, p_line text, p_request text) returns jsonb
language sql as $t$
  select pg_temp.as_json(p_who, format('select public.save_purchase_draft_v1(%L, %L, 0, %L::jsonb)',
    current_setting('bk.ws'), p_request,
    jsonb_build_object('kind', 'bill', 'original_date', public.workspace_today(current_setting('bk.ws')::uuid), 'supplier_id', current_setting('bk.su'), 'source_bank_line_id', p_line,
                       'lines', jsonb_build_array(jsonb_build_object('gross_cents', 4990, 'description', 'Internet')))))
$t$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $s$ begin perform pg_temp.seed(); end $s$;

-- ── #5202: one debit, two bills ─────────────────────────────────────────────
select is((select string_agg(x ->> 'id', ',' order by x ->> 'id') from jsonb_array_elements(pg_temp.line(pg_temp.v('l1')) -> 'bill_candidates') x),
          pg_temp.ob(1) || ',' || pg_temp.ob(2) || ',' || pg_temp.ob(3) || ',' || pg_temp.ob(4),
          'every open bill with something to pay is a candidate of the debit, the smaller ones too');
select is(pg_temp.line(pg_temp.v('l1')) ->> 'remaining_cents', '12000', 'nothing of the debit is mapped yet');
select is(pg_temp.pay(pg_temp.v('l1'), 1, '00000000-0000-4000-8000-0000085901a1') ->> 'status', 'open',
          'the bill of 80.00 is paid: the debit reads open');
select is(pg_temp.line(pg_temp.v('l1')) ->> 'remaining_cents', '4000', 'with 40.00 left');
select is((select amount_cents::int from public.outgoing_payments where id = pg_temp.payment('00000000-0000-4000-8000-0000085901a1')::uuid),
          8000, 'the bill is paid exactly');
select is(jsonb_array_length(pg_temp.line(pg_temp.v('l1')) -> 'payments'), 1, 'the debit carries one payment');
select is(pg_temp.line(pg_temp.v('l1'), 'biller') -> 'payments', '[]'::jsonb,
          'a bank reader who does not read the payments made sees none of them');
select ok(pg_temp.line(pg_temp.v('l1'), 'biller') -> 'remaining_cents' = 'null'::jsonb,
          'nor what is left of the movement');
-- A debit partly paid reads open: no other end takes it.
select is(pg_temp.as_json('owner', format('select public.set_aside_bank_line_v1(%L, %L, %L, %L)', pg_temp.v('l1'),
            'bank_fee', '', '00000000-0000-4000-8000-0000085904a1')) ->> 'refused', 'DKB01',
          'a debit partly paid is not set aside');
select is(pg_temp.as_json('owner', format('select public.reconcile_bank_line_refund_v1(%L, %L, %L)', pg_temp.v('l1'),
            gen_random_uuid(), '00000000-0000-4000-8000-0000085904a2')) ->> 'refused', 'DKB01',
          'nor is it a refund''s movement');
select ok(pg_temp.as_json('owner', format('select public.link_bank_line_payout_v1(%L, %L, %L)', pg_temp.v('l1'),
            gen_random_uuid(), '00000000-0000-4000-8000-0000085904a3')) ? 'refused',
          'nor a payout''s arrival');
select is(pg_temp.pay(pg_temp.v('l1'), 2, '00000000-0000-4000-8000-0000085901a2') ->> 'status', 'reconciled',
          'the bill of 40.00 is paid: the debit reads reconciled');
select is(pg_temp.line(pg_temp.v('l1')) ->> 'remaining_cents', '0', 'nothing is left');
select is((select count(*)::int from public.bank_line_payments where line_id = pg_temp.v('l1')::uuid), 1,
          'the second payment is carried in the table, the first in the line');
select is(pg_temp.line(pg_temp.v('l1')) #>> '{payments,1,bill_payment}', 'true', 'each payment says it pays a bill');
select is(pg_temp.pay(pg_temp.v('l1'), 3, '00000000-0000-4000-8000-0000085901a3') ->> 'refused', 'DKB01',
          'a third bill is refused: nothing is left');
select is(pg_temp.pay(pg_temp.v('l1'), 2, '00000000-0000-4000-8000-0000085901a2') ->> 'replayed', 'true',
          'the same request answers the same');
select is(pg_temp.as_json('owner', format('select public.bank_line_out_facts(%L, %L)', pg_temp.v('ws'),
            pg_temp.payment('00000000-0000-4000-8000-0000085901a2'))) ->> 'value_date', '2026-11-21',
          'the further payment carries the line''s value day for the books');
select is(pg_temp.as_json('owner', format('select public.bank_line_out_facts(%L, %L)', pg_temp.v('ws'),
            pg_temp.payment('00000000-0000-4000-8000-0000085901a1'))) ->> 'value_date', '2026-11-21',
          'the first one too');

-- ── #5201: the purchase reads the lines that paid it ────────────────────────
select is(pg_temp.as_json('owner', format('select public.purchase_bank_lines_v1(%L, %L)', pg_temp.v('ws'), pg_temp.pd(2)))
            #>> '{paid_by,0,id}', pg_temp.v('l1'), 'the bill of 40.00 reads the debit that paid it');
select is(pg_temp.as_json('member', format('select public.purchase_bank_lines_v1(%L, %L)', pg_temp.v('ws'), pg_temp.pd(2)))
            -> 'paid_by', '[]'::jsonb, 'a member who does not read the bank statements reads no line');
select is(pg_temp.as_json('biller', format('select public.purchase_bank_lines_v1(%L, %L)', pg_temp.v('ws'), pg_temp.pd(2))),
          '{"from": null, "paid_by": []}'::jsonb,
          'a bank reader who neither reads the payments, pays bills nor manages purchases reads the empty shape');
select is(pg_temp.rows_as('owner', 'select count(*)::int from public.bank_line_payments'), 1,
          'the owner reads the further payment of the debit');
select is(pg_temp.rows_as('biller', 'select count(*)::int from public.bank_line_payments'), 0,
          'an invoice issuer reads no payment made');

-- ── #5202: the undo names the payment ───────────────────────────────────────
select is(pg_temp.as_json('owner', format('select public.unreconcile_bank_line_out_v1(%L, %L, %L)',
            pg_temp.v('l1'), 'wrong', '00000000-0000-4000-8000-0000085902a1')) ->> 'refused', 'DKB02',
          'without a payment named, a debit carrying several is refused');
select is(pg_temp.as_json('owner', format('select public.unreconcile_bank_line_out_v1(%L, %L, %L, %L)',
            pg_temp.v('l1'), 'wrong', '00000000-0000-4000-8000-0000085902a2',
            pg_temp.payment('00000000-0000-4000-8000-0000085901a1'))) ->> 'remaining_cents', '8000',
          'unlinking the first payment leaves 80.00 to map');
select is((select outgoing_payment_id::text from public.bank_statement_lines where id = pg_temp.v('l1')::uuid),
          pg_temp.payment('00000000-0000-4000-8000-0000085901a2'), 'the second payment takes the first place');
select is((select state from public.outgoing_payments where id = pg_temp.payment('00000000-0000-4000-8000-0000085901a1')::uuid),
          'reported', 'the payment let go is reported again');
select is(pg_temp.as_json('owner', format('select public.reverse_bank_line_bill_payment_v1(%L, %L, %L, %L)',
            pg_temp.v('l1'), 'wrong bill', '00000000-0000-4000-8000-0000085902a3',
            pg_temp.payment('00000000-0000-4000-8000-0000085901a2'))) ->> 'status', 'open',
          'the undo with the bill of the payment named opens the debit');
select is((select public.purchase_obligation_json(o) ->> 'remaining_cents' from public.purchase_obligations o
            where o.id = pg_temp.ob(2)::uuid), '4000', 'and the bill of 40.00 is open again');

-- ── #5202: a bill larger than what is left, a payment larger than it ────────
select is(pg_temp.pay(pg_temp.v('l2'), 4, '00000000-0000-4000-8000-0000085901a4') ->> 'status', 'reconciled',
          'a debit of 50.00 pays a bill of 80.00 for what it is');
select is((select public.purchase_obligation_json(o) ->> 'remaining_cents' from public.purchase_obligations o
            where o.id = pg_temp.ob(4)::uuid), '3000', 'and 30.00 remains of the bill');
select is(pg_temp.as_json('owner', format('select public.unreconcile_bank_line_out_v1(%L, %L, %L)',
            pg_temp.v('l2'), 'other line', '00000000-0000-4000-8000-0000085902a4')) ->> 'status', 'open',
          'a debit with one payment is undone as before');
select is(pg_temp.as_json('owner', format('select public.reconcile_bank_line_out_v1(%L, %L)', pg_temp.v('l3'),
            pg_temp.payment('00000000-0000-4000-8000-0000085901a4'))) ->> 'refused', 'DKB02',
          'a payment of 50.00 is refused on a debit of 30.00');

-- ── #5201: a bill recorded from a debit ─────────────────────────────────────
select is(pg_temp.bill('owner', pg_temp.v('l4'), '00000000-0000-4000-8000-0000085903a1') ->> 'state', 'draft',
          'a bill is recorded from the debit');
select is(pg_temp.line(pg_temp.v('l4')) #>> '{line_bill,state}', 'draft', 'the debit reads the bill and its state');
select ok(pg_temp.line(pg_temp.v('l4'), 'biller') -> 'line_bill' = 'null'::jsonb,
          'a bank reader who neither reads the payments, pays bills nor manages purchases does not see it');
select is(pg_temp.bill('buyer', pg_temp.v('l4'), '00000000-0000-4000-8000-0000085903a6') ->> 'refused', '42501',
          'who does not read the bank statements records no bill from a line');
update public.workspaces set feature_flags = feature_flags || '{"bankImport": false}'::jsonb where id = pg_temp.v('ws')::uuid;
select is(pg_temp.bill('owner', pg_temp.v('l4'), '00000000-0000-4000-8000-0000085903a7') ->> 'refused', '42501',
          'with the bank import off, no bill is recorded from a line');
update public.workspaces set feature_flags = feature_flags || '{"bankImport": true}'::jsonb where id = pg_temp.v('ws')::uuid;
select is(pg_temp.bill('owner', pg_temp.v('l4'), '00000000-0000-4000-8000-0000085903a2') ->> 'refused', 'DKB01',
          'a second bill from the same debit is refused');
select is(pg_temp.bill('owner', pg_temp.v('l5'), '00000000-0000-4000-8000-0000085903a3') ->> 'refused', 'DKB02',
          'money in is no bill''s debit');
select is(pg_temp.bill('owner', pg_temp.v('lx'), '00000000-0000-4000-8000-0000085903a4') ->> 'refused', 'DKB02',
          'nor is another space''s line');
update public.purchase_documents set state = 'cancelled' where source_bank_line_id = pg_temp.v('l4')::uuid;
select is(pg_temp.bill('owner', pg_temp.v('l4'), '00000000-0000-4000-8000-0000085903a5') ->> 'state', 'draft',
          'a cancelled bill frees the debit');
select is(pg_temp.as_json('owner', format('select public.purchase_bank_lines_v1(%L, %L)', pg_temp.v('ws'),
            (select id from public.purchase_documents where source_bank_line_id = pg_temp.v('l4')::uuid
                and state = 'draft'))) #>> '{from,id}', pg_temp.v('l4'),
          'the purchase reads the debit it was recorded from');
select ok(not has_function_privilege('authenticated', 'public.bank_line_status(public.bank_statement_lines)', 'execute')
          and not has_function_privilege('authenticated', 'public.bank_line_left_cents(public.bank_statement_lines)', 'execute'),
          'a signed-in person runs neither where a line stands nor what is left of it');
select ok(not has_function_privilege('anon', 'public.purchase_bank_lines_v1(uuid, uuid)', 'execute')
          and not has_function_privilege('anon', 'public.unreconcile_bank_line_out_v1(uuid, text, uuid, uuid)', 'execute')
          and not has_function_privilege('authenticated', 'public.bank_line_left_cents(public.bank_statement_lines)', 'execute'),
          'the reader and the undo are not anon''s, the helper nobody''s');

select * from finish();
rollback;
