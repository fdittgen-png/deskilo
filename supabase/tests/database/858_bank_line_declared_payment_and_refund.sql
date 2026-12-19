-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- BK1 of #5136 -- two more ends of a bank line and their undo.
-- #5213: a customer declares 1,250.00 for three invoices of 1,000.00, 150.00 and 100.00 and the declaration is
-- accepted; a line of 1,250.00 is attached to that payment (attach_bank_line_payment_v1) by whoever matches
-- (issueInvoices): the line reads 'matched', the customer still has one credit, the three allocations are unchanged.
-- A payer of bills, a reader, an assistant's token are refused (42501), an unknown line (DKN01); no request id, a line
-- of 1,240.00, a line to review are refused (DKB02); a request id used for another line (DKG30); a second line on the
-- same payment (DKB01). The candidates of an open line are the declared payments of its amount, for whoever may
-- attach them. The undo (unmatch_bank_line_in_v1) needs a reason, detaches the line and leaves the invoices settled.
-- #5204: a credit note of 80.00 settled as refunded and a line of -80.00 are reconciled
-- (reconcile_bank_line_refund_v1) by the payer of bills (recordOutgoingPayments): the line reads 'reconciled', no
-- payment out is written, and the refund's bank facts carry the line's value date. A line of -79.00, a second line
-- for the same credit note, a refund still pending validation, money in are refused. The undo
-- (unreconcile_bank_line_refund_v1) needs a reason and reopens the line. The commands are not anon's.
begin;
select plan(48);

create or replace function pg_temp.seed() returns void language plpgsql as $seed$
declare
  u_o uuid := '00000000-0000-4000-8000-0000085800a1';
  u_b uuid := '00000000-0000-4000-8000-0000085800a2';
  u_p uuid := '00000000-0000-4000-8000-0000085800a3';
  u_r uuid := '00000000-0000-4000-8000-0000085800a4';
  u_c uuid := '00000000-0000-4000-8000-0000085800a5';
  ws uuid; m_o uuid; m_b uuid; m_p uuid; m_r uuid; m_c uuid;
  r uuid; st uuid; i int; d date;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password,
                          email_confirmed_at, created_at, updated_at)
  select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
         'bank-links-' || u || '@deskilo.test', '', now(), now(), now()
    from unnest(array[u_o, u_b, u_p, u_r, u_c]) u;
  -- The flag and every parent on (moneyTab > invoicing > bankImport); invoices without a month.
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Bank links', 'FR', 'EUR', 'Europe/Paris', u_o,
          '{"moneyTab": true, "invoicing": true, "bankImport": true, "customRoles": true,
            "standaloneInvoicing": true}'::jsonb)
  returning id into ws;
  -- No validation rule: the owner's acceptance confirms the declaration.
  delete from public.validation_policies where workspace_id = ws;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (ws, u_o, true, true, 'active', '2026-01-01'), (ws, u_b, false, false, 'active', '2026-01-01'),
         (ws, u_p, false, false, 'active', '2026-01-01'), (ws, u_r, false, false, 'active', '2026-01-01'),
         (ws, u_c, false, false, 'active', '2026-01-01');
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
  d := public.workspace_today(ws);
  -- The customer's three invoices without a month, and two credit notes.
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                               member_name, workspace_name, issuer_name, signature, period, issued_at, kind,
                               source, service_date, due_on)
  values (ws, m_c, m_o, 'DP-1', 'D1', '[]'::jsonb, 100000, 'EUR', 'Customer', 'Bank links', 'Owner', 'sig', null, d - 30, 'full', 'standalone', d - 30, d + 10),
         (ws, m_c, m_o, 'DP-2', 'D2', '[]'::jsonb, 15000, 'EUR', 'Customer', 'Bank links', 'Owner', 'sig', null, d - 20, 'full', 'standalone', d - 20, d + 10),
         (ws, m_c, m_o, 'DP-3', 'D3', '[]'::jsonb, 10000, 'EUR', 'Customer', 'Bank links', 'Owner', 'sig', null, d - 10, 'full', 'standalone', d - 10, d + 10);
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                               member_name, workspace_name, issuer_name, signature)
  values (ws, m_c, m_o, 'CN-1', 'Credit 1', '[]'::jsonb, -8000, 'EUR', 'Customer', 'Bank links', 'Owner', 'sig'),
         (ws, m_c, m_o, 'CN-2', 'Credit 2', '[]'::jsonb, -5000, 'EUR', 'Customer', 'Bank links', 'Owner', 'sig');
  -- CN-1 refunded and confirmed; CN-2 refunded and still awaiting its validation.
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status, matched_at)
  select ws, i2.id, -i2.total_cents, 'refunded', case i2.number when 'CN-1' then 'confirmed' else 'pending' end,
         '2026-10-15 10:00+00'
    from public.invoices i2 where i2.workspace_id = ws and i2.number in ('CN-1', 'CN-2');
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (ws, 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('e', 64), '2026-10-01', '2026-10-31')
  returning id into st;
  -- L1, L2 +1,250.00, L3 +1,240.00, L4 +1,250.00 to review, L5 -80.00, L6 -79.00, L7 -80.00, L8 -50.00.
  insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date,
                                           amount_cents, currency, transaction_id, reference, line_hash)
  select st, ws, 'FR7630006000011234567890189', n, '2026-10-21', '2026-10-21',
         case n when 1 then 125000 when 2 then 125000 when 3 then 124000 when 4 then 125000
                when 5 then -8000 when 6 then -7900 when 7 then -8000 else -5000 end,
         'EUR', 'TL' || n, 'RF' || n, lpad(n::text, 64, '8')
    from generate_series(1, 8) n;
  update public.bank_statement_lines
     set state = 'review',
         resembles_line_id = (select id from public.bank_statement_lines where statement_id = st and position = 3)
   where statement_id = st and position = 4;
  perform set_config('bl.ws', ws::text, false);
  perform set_config('bl.st', st::text, false);
  perform set_config('bl.m_c', m_c::text, false);
  for i in 1..8 loop
    perform set_config('bl.l' || i, (select id from public.bank_statement_lines where statement_id = st and position = i)::text, false);
  end loop;
  perform set_config('bl.cn1', (select id from public.invoices where workspace_id = ws and number = 'CN-1')::text, false);
  perform set_config('bl.cn2', (select id from public.invoices where workspace_id = ws and number = 'CN-2')::text, false);
  perform set_config('bl.owner', u_o::text, false);
  perform set_config('bl.biller', u_b::text, false);
  perform set_config('bl.payer', u_p::text, false);
  perform set_config('bl.reader', u_r::text, false);
  perform set_config('bl.customer', u_c::text, false);
end
$seed$;
grant execute on all functions in schema pg_temp to authenticated, anon;

create or replace function pg_temp.v(p_key text) returns text language sql as $v$
  select current_setting('bl.' || p_key)
$v$;
create or replace function pg_temp.act(p_who text, p_delegated boolean default false) returns void language plpgsql as $a$
begin
  perform set_config('request.jwt.claims',
    (jsonb_build_object('sub', current_setting('bl.' || p_who), 'role', 'authenticated')
     || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text, true);
end
$a$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- p_sql's jsonb answer as p_who, or {"refused": sqlstate}.
create or replace function pg_temp.as_json(p_who text, p_sql text, p_delegated boolean default false)
returns jsonb language plpgsql as $j$
declare v jsonb;
begin
  perform pg_temp.act(p_who, p_delegated);
  execute p_sql into v;
  return v;
exception when others then
  return jsonb_build_object('refused', sqlstate, 'message', sqlerrm);
end
$j$;
grant execute on all functions in schema pg_temp to authenticated, anon;

create or replace function pg_temp.attach(p_who text, p_line text, p_credit text, p_request text,
                                          p_delegated boolean default false) returns jsonb
language sql as $t$
  select pg_temp.as_json(p_who, format('select public.attach_bank_line_payment_v1(%L, %L, %L)',
    p_line, p_credit, p_request), p_delegated)
$t$;
create or replace function pg_temp.detach(p_who text, p_line text, p_reason text, p_request text) returns jsonb
language sql as $t$
  select pg_temp.as_json(p_who, format('select public.unmatch_bank_line_in_v1(%L, %L, %L)', p_line, p_reason, p_request))
$t$;
create or replace function pg_temp.refund(p_who text, p_line text, p_invoice text, p_request text) returns jsonb
language sql as $t$
  select pg_temp.as_json(p_who, format('select public.reconcile_bank_line_refund_v1(%L, %L, %L)',
    p_line, p_invoice, p_request))
$t$;
create or replace function pg_temp.unrefund(p_who text, p_line text, p_reason text, p_request text) returns jsonb
language sql as $t$
  select pg_temp.as_json(p_who, format('select public.unreconcile_bank_line_refund_v1(%L, %L, %L)',
    p_line, p_reason, p_request))
$t$;
-- One line of the statement as the reader returns it, read as p_who.
create or replace function pg_temp.line(p_who text, p_line text) returns jsonb
language sql as $t$
  select x from jsonb_array_elements(pg_temp.as_json(p_who, format('select public.bank_statement_lines_v1(%L)',
    current_setting('bl.st')))) x where x ->> 'id' = p_line
$t$;
-- The customer's declared payment, once accepted.
create or replace function pg_temp.credit() returns text language sql as $t$
  select l.id::text from public.ledger_entries l join public.events e on e.id = l.event_id
   where e.payload ->> 'request_id' = '00000000-0000-4000-8000-0000085800d1'
$t$;
-- What the three invoices still owe, and how the payment is spread: count and sum of its allocations.
create or replace function pg_temp.settled() returns text language sql as $t$
  select (select sum(public.invoice_still_due_cents(i.id)) from public.invoices i
           where i.workspace_id = current_setting('bl.ws')::uuid and i.number like 'DP-%')::text
         || ':' || (select count(*) || ':' || sum(p.amount_cents) from public.invoice_match_payments p
                     where p.payment_ledger_id = pg_temp.credit()::uuid)
$t$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $s$
begin
  perform pg_temp.seed();
  -- The customer declares one transfer for the three invoices; the owner accepts it.
  perform pg_temp.act('customer');
  perform public.record_standalone_payment_v1(current_setting('bl.ws')::uuid, current_setting('bl.m_c')::uuid,
    125000, 'one transfer', 'bank_transfer', public.workspace_today(current_setting('bl.ws')::uuid) - 2,
    array(select id from public.invoices where workspace_id = current_setting('bl.ws')::uuid and number like 'DP-%'),
    '00000000-0000-4000-8000-0000085800d1');
  perform pg_temp.act('owner');
  perform public.respond_to_event((select id from public.events
                                    where payload ->> 'request_id' = '00000000-0000-4000-8000-0000085800d1'), true);
end
$s$;

select is(pg_temp.settled(), '0:3:125000', 'the accepted declaration settles the three invoices from one credit');

-- ── #5213: a line attached to the declared payment ──────────────────────────
select is(pg_temp.attach('payer', pg_temp.v('l1'), pg_temp.credit(), '00000000-0000-4000-8000-0000085801a1') ->> 'refused',
          '42501', 'a payer of bills does not attach money in');
select is(pg_temp.attach('reader', pg_temp.v('l1'), pg_temp.credit(), '00000000-0000-4000-8000-0000085801a1') ->> 'refused',
          '42501', 'nor does a reader of the finances');
select is(pg_temp.attach('owner', pg_temp.v('l1'), pg_temp.credit(), '00000000-0000-4000-8000-0000085801a1', true) ->> 'refused',
          '42501', 'an assistant''s token is refused');
select is(pg_temp.attach('biller', '00000000-0000-4000-8000-000008589999', pg_temp.credit(), '00000000-0000-4000-8000-0000085801a1') ->> 'refused',
          'DKN01', 'an unknown line is refused');
select is(pg_temp.as_json('biller', format('select public.attach_bank_line_payment_v1(%L, %L, null)',
            pg_temp.v('l1'), pg_temp.credit())) ->> 'refused', 'DKB02', 'a request id is required');
select is(pg_temp.line('biller', pg_temp.v('l1')) #>> '{declared_candidates,0,id}', pg_temp.credit(),
          'the declared payment of the line''s amount is its candidate');
select is(pg_temp.line('biller', pg_temp.v('l1')) #> '{declared_candidates,0,invoice_numbers}',
          '["DP-1", "DP-2", "DP-3"]'::jsonb, 'with the invoices it settled, in their order');
select is(jsonb_array_length(pg_temp.line('reader', pg_temp.v('l1')) -> 'declared_candidates'), 0,
          'a reader who may not attach it sees no declared payment');
select is(jsonb_array_length(pg_temp.line('biller', pg_temp.v('l3')) -> 'declared_candidates'), 0,
          'a line of another amount has no candidate');
select is(pg_temp.attach('biller', pg_temp.v('l4'), pg_temp.credit(), '00000000-0000-4000-8000-0000085801a2') ->> 'refused',
          'DKB02', 'a line to review is reviewed first');
select is(pg_temp.attach('biller', pg_temp.v('l3'), pg_temp.credit(), '00000000-0000-4000-8000-0000085801a3') ->> 'refused',
          'DKB02', 'a line of 1,240.00 is refused');
select is(pg_temp.attach('biller', pg_temp.v('l5'), pg_temp.credit(), '00000000-0000-4000-8000-0000085801a4') ->> 'refused',
          'DKB02', 'money out is no customer''s payment');
select is(pg_temp.attach('biller', pg_temp.v('l1'), pg_temp.credit(), '00000000-0000-4000-8000-0000085801a5') ->> 'status',
          'matched', 'the biller attaches L1 to the declared payment: it reads matched');
select is((select count(*)::int from public.ledger_entries
            where member_id = pg_temp.v('m_c')::uuid and kind = 'credit'), 1, 'the customer still has one credit');
select is(pg_temp.settled(), '0:3:125000', 'and its three allocations are unchanged');
select is(pg_temp.line('reader', pg_temp.v('l1')) #>> '{declared_payment,id}', pg_temp.credit(),
          'the line names the declared payment');
select is(pg_temp.attach('biller', pg_temp.v('l1'), pg_temp.credit(), '00000000-0000-4000-8000-0000085801a5') ->> 'replayed',
          'true', 'the same request answers the same');
select is(pg_temp.attach('biller', pg_temp.v('l2'), pg_temp.credit(), '00000000-0000-4000-8000-0000085801a5') ->> 'refused',
          'DKG30', 'a request id used for another line is refused');
select is(pg_temp.attach('biller', pg_temp.v('l2'), pg_temp.credit(), '00000000-0000-4000-8000-0000085801a6') ->> 'refused',
          'DKB01', 'a second line on the same payment is refused');
select is(jsonb_array_length(pg_temp.line('biller', pg_temp.v('l2')) -> 'declared_candidates'), 0,
          'and the payment is no candidate of another line');
select is(pg_temp.as_json('biller', format('select public.match_bank_line_v1(%L, %L, %L, %L)',
            pg_temp.v('l1'), (select id from public.invoices where number = 'DP-1'), 'exact', '')) ->> 'refused',
          'DKB01', 'an attached line settles no invoice again');
select is((select x ->> 'open' from jsonb_array_elements(pg_temp.as_json('reader',
            format('select public.bank_statements_v1(%L)', pg_temp.v('ws')))) x), '7',
          'the statement''s count leaves the attached line out');

-- ── #5213: the undo, with a reason ──────────────────────────────────────────
select is(pg_temp.detach('biller', pg_temp.v('l1'), ' ', '00000000-0000-4000-8000-0000085802a1') ->> 'refused',
          'DKB02', 'detaching needs a reason');
select is(pg_temp.detach('payer', pg_temp.v('l1'), 'wrong line', '00000000-0000-4000-8000-0000085802a1') ->> 'refused',
          '42501', 'a payer of bills does not detach money in');
select is(pg_temp.detach('biller', pg_temp.v('l1'), 'wrong line', '00000000-0000-4000-8000-0000085802a2') ->> 'status',
          'open', 'the line is detached and open again');
select is(pg_temp.settled(), '0:3:125000', 'the invoices stay settled by the declared payment');
select is((select reason from public.bank_line_unlinks where line_id = pg_temp.v('l1')::uuid), 'wrong line',
          'the reason stays on record');
select is(pg_temp.detach('biller', pg_temp.v('l1'), 'wrong line', '00000000-0000-4000-8000-0000085802a2') ->> 'replayed',
          'true', 'the same request answers the same');
select is(pg_temp.attach('biller', pg_temp.v('l2'), pg_temp.credit(), '00000000-0000-4000-8000-0000085801a7') ->> 'status',
          'matched', 'the payment may now be attached to another line');

-- ── #5204: a refund paid on a credit note ───────────────────────────────────
select is(pg_temp.refund('biller', pg_temp.v('l5'), pg_temp.v('cn1'), '00000000-0000-4000-8000-0000085803a1') ->> 'refused',
          '42501', 'the biller does not reconcile money out');
select is(pg_temp.refund('reader', pg_temp.v('l5'), pg_temp.v('cn1'), '00000000-0000-4000-8000-0000085803a1') ->> 'refused',
          '42501', 'nor does a reader of the finances');
select is(pg_temp.refund('payer', pg_temp.v('l3'), pg_temp.v('cn1'), '00000000-0000-4000-8000-0000085803a2') ->> 'refused',
          'DKB02', 'money in pays back no refund');
select is(pg_temp.refund('payer', pg_temp.v('l6'), pg_temp.v('cn1'), '00000000-0000-4000-8000-0000085803a3') ->> 'refused',
          'DKB02', 'a line of -79.00 is refused');
select is(pg_temp.refund('payer', pg_temp.v('l8'), pg_temp.v('cn2'), '00000000-0000-4000-8000-0000085803a4') ->> 'refused',
          'DKB02', 'a refund still pending validation is refused');
select is(pg_temp.line('payer', pg_temp.v('l5')) -> 'refund_candidates',
          jsonb_build_array(jsonb_build_object('id', pg_temp.v('cn1'), 'number', 'CN-1', 'customer', 'Customer',
            'amount_cents', 8000, 'refunded_on', '2026-10-15')),
          'the refunded credit note of the line''s amount is its candidate, the pending one is not');
select is(jsonb_array_length(pg_temp.line('biller', pg_temp.v('l5')) -> 'refund_candidates'), 0,
          'a reader who may not reconcile money out sees no refund to reconcile');
select is(pg_temp.refund('payer', pg_temp.v('l5'), pg_temp.v('cn1'), '00000000-0000-4000-8000-0000085803a5') ->> 'status',
          'reconciled', 'the payer reconciles the refund: the line reads reconciled');
select is(pg_temp.line('reader', pg_temp.v('l5')) ->> 'invoice_number', 'CN-1', 'and names the credit note');
select is((select count(*)::int from public.outgoing_payments where workspace_id = pg_temp.v('ws')::uuid), 0,
          'no payment out is written');
select is(public.posting_bank_entry(pg_temp.v('ws')::uuid, pg_temp.v('cn1')::uuid, '[{"kind": "refund"}]'::jsonb)
            -> 0 ->> 'value_date', '2026-10-21', 'the refund''s entry carries the bank''s value date');
select is(pg_temp.refund('payer', pg_temp.v('l5'), pg_temp.v('cn1'), '00000000-0000-4000-8000-0000085803a5') ->> 'replayed',
          'true', 'the same request answers the same');
select is(pg_temp.refund('payer', pg_temp.v('l7'), pg_temp.v('cn1'), '00000000-0000-4000-8000-0000085803a6') ->> 'refused',
          'DKB01', 'a second line for the same credit note is refused');
select is(pg_temp.as_json('payer', format('select public.reconcile_bank_line_out_v1(%L, %L)',
            pg_temp.v('l5'), '00000000-0000-4000-8000-000008589998')) ->> 'refused',
          'DKB01', 'a refund''s movement reconciles no payment out as well');

-- ── #5204: the undo, with a reason ──────────────────────────────────────────
select is(pg_temp.unrefund('payer', pg_temp.v('l5'), ' ', '00000000-0000-4000-8000-0000085804a1') ->> 'refused',
          'DKB02', 'undoing needs a reason');
select is(pg_temp.unrefund('payer', pg_temp.v('l6'), 'why', '00000000-0000-4000-8000-0000085804a2') ->> 'refused',
          'DKB01', 'a line that paid back nothing is not undone');
select is(pg_temp.unrefund('payer', pg_temp.v('l5'), 'another transfer', '00000000-0000-4000-8000-0000085804a3') ->> 'status',
          'open', 'the undo reopens the line; the refund stays recorded');
select ok(not has_function_privilege('anon', 'public.attach_bank_line_payment_v1(uuid, uuid, uuid)', 'execute')
          and not has_function_privilege('anon', 'public.reconcile_bank_line_refund_v1(uuid, uuid, uuid)', 'execute')
          and not has_function_privilege('anon', 'public.unreconcile_bank_line_refund_v1(uuid, text, uuid)', 'execute')
          and not has_function_privilege('authenticated',
                'public.bank_line_unlink(uuid, uuid, uuid, text, text, uuid)', 'execute'),
          'the commands are not anon''s, and the helper is nobody''s');

select * from finish();
rollback;
