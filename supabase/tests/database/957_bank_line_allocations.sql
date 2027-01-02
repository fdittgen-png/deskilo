-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- A bank statement line says where its money went (bank_statement_lines_v1: allocations, credit_left_cents).
-- 150.00 matched on A (100.00) with a credit note, 50.00 then applied to B: the line answers A 100, B 50, credit 0.
-- Then: no payment yet, money out, a customer's payment with no invoice, one moved to another customer, one applied in
-- part, a match undone, a credit whose part made another credit, a credit moved away, a credit a later invoice of its
-- month deducted, a voided invoice, a part awaiting approval and its rejection, a declared payment. The readers of a
-- statement read the keys, nobody else does, and the helpers are nobody's.
begin;
select plan(34);

create or replace function pg_temp.seed() returns void language plpgsql as $seed$
declare
  u_o uuid := '00000000-0000-4000-8000-0000095700a1';
  u_b uuid := '00000000-0000-4000-8000-0000095700a2';
  u_r uuid := '00000000-0000-4000-8000-0000095700a3';
  u_p uuid := '00000000-0000-4000-8000-0000095700a4';
  u_q uuid := '00000000-0000-4000-8000-0000095700a5';
  ws uuid; m_o uuid; m_p uuid; m_q uuid; r uuid; st uuid; k record;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password,
                          email_confirmed_at, created_at, updated_at)
  select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
         'bank-allocations-' || u || '@deskilo.test', '', now(), now(), now()
    from unnest(array[u_o, u_b, u_r, u_p, u_q]) u;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Bank allocations', 'FR', 'EUR', 'Europe/Paris', u_o,
          '{"moneyTab": true, "invoicing": true, "bankImport": true, "customRoles": true,
            "standaloneInvoicing": true}'::jsonb)
  returning id into ws;
  -- No validation rule: a match stands at once, until the case that adds one.
  delete from public.validation_policies where workspace_id = ws;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (ws, u_o, true, true, 'active', '2026-01-01'), (ws, u_b, false, false, 'active', '2026-01-01'),
         (ws, u_r, false, false, 'active', '2026-01-01'), (ws, u_p, false, false, 'active', '2026-01-01'),
         (ws, u_q, false, false, 'active', '2026-01-01');
  select id into m_o from public.members where workspace_id = ws and user_id = u_o;
  select id into m_p from public.members where workspace_id = ws and user_id = u_p;
  select id into m_q from public.members where workspace_id = ws and user_id = u_q;
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (ws, 'biller', array['issueInvoices']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id)
  select ws, r, id from public.members where workspace_id = ws and user_id = u_b;
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (ws, 'reader', array['viewFinances']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id)
  select ws, r, id from public.members where workspace_id = ws and user_id = u_r;
  -- The invoices, without a month: no credit is deducted on them.
  for k in select * from (values
      ('A', 10000), ('B', 5000), ('UNDONE', 10000), ('CHAIN1', 10000), ('CHAIN2', 3000), ('VOID', 10000),
      ('WAIT', 10000), ('PART', 9000), ('MOVED', 10000), ('MONTH', 10000), ('D1', 7000), ('D2', 5000)) x(number, cents)
  loop
    insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                                 member_name, workspace_name, issuer_name, signature, period, kind, source,
                                 service_date, due_on)
    values (ws, m_p, m_o, k.number, k.number, '[]'::jsonb, k.cents, 'EUR', 'Payer', 'Bank allocations', 'Owner', 'sig',
            null, 'full', 'standalone', '2026-10-01', '2026-10-31')
    returning id into r;
    perform set_config('ba.' || k.number, r::text, false);
  end loop;
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (ws, 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('b', 64), '2026-10-01', '2026-10-31')
  returning id into st;
  for k in select * from (values
      (1, 'owner_case', 15000), (2, 'open', 10000), (3, 'out', -5000), (4, 'customer', 10000), (5, 'undone', 10000),
      (6, 'chain', 15000), (7, 'void', 10000), (8, 'wait', 10000), (9, 'part', 10000), (10, 'moved', 15000),
      (11, 'month', 15000), (12, 'declared', 12000)) x(n, key, cents)
  loop
    insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date,
                                             amount_cents, currency, transaction_id, reference, line_hash)
    values (st, ws, 'FR7630006000011234567890189', k.n, '2026-10-21', '2026-10-21', k.cents, 'EUR', 'BA' || k.n,
            'RF' || k.n, lpad(k.n::text, 64, '7'))
    returning id into r;
    perform set_config('ba.line_' || k.key, r::text, false);
  end loop;
  perform set_config('ba.ws', ws::text, false);
  perform set_config('ba.st', st::text, false);
  perform set_config('ba.m_o', m_o::text, false);
  perform set_config('ba.m_p', m_p::text, false);
  perform set_config('ba.m_q', m_q::text, false);
  perform set_config('ba.owner', u_o::text, false);
  perform set_config('ba.biller', u_b::text, false);
  perform set_config('ba.reader', u_r::text, false);
  perform set_config('ba.payer', u_p::text, false);
end
$seed$;

create or replace function pg_temp.v(p_key text) returns text language sql as $v$
  select current_setting('ba.' || p_key)
$v$;
create or replace function pg_temp.act(p_who text) returns void language plpgsql as $a$
begin
  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', current_setting('ba.' || p_who), 'role', 'authenticated')::text, true);
end
$a$;
-- p_sql's jsonb answer as p_who, or {"refused": sqlstate}.
create or replace function pg_temp.as_json(p_who text, p_sql text) returns jsonb language plpgsql as $j$
declare v jsonb;
begin
  perform pg_temp.act(p_who);
  execute p_sql into v;
  return v;
exception when others then
  return jsonb_build_object('refused', sqlstate, 'message', sqlerrm);
end
$j$;
-- Line p_line as p_who reads it.
create or replace function pg_temp.line(p_who text, p_line text) returns jsonb language sql as $t$
  select x from jsonb_array_elements(pg_temp.as_json(p_who, format('select public.bank_statement_lines_v1(%L)',
    pg_temp.v('st')))) x where x ->> 'id' = pg_temp.v('line_' || p_line)
$t$;
-- Where the money of p_line went, in one text: "number amount/still due" per part in order, then the credit left.
create or replace function pg_temp.says(p_line text, p_who text default 'biller') returns text language sql as $t$
  select coalesce((select string_agg((a.e ->> 'number') || ' ' || (a.e ->> 'amount_cents') || '/' || (a.e ->> 'still_due_cents')
                            || case when (a.e ->> 'pending')::boolean then ' pending' else '' end, ', ' order by a.n)
                     from jsonb_array_elements(x.l -> 'allocations') with ordinality a(e, n)), 'nothing')
         || ' | ' || coalesce(x.l ->> 'credit_left_cents', 'null')
    from (select pg_temp.line(p_who, p_line) as l) x
$t$;
-- The credit the match of invoice p_invoice made.
create or replace function pg_temp.credit_of(p_invoice text) returns uuid language sql as $t$
  select credit_ledger_id from public.invoice_match_payments
   where invoice_id = pg_temp.v(p_invoice)::uuid and credit_ledger_id is not null
$t$;
-- The biller matches p_line to p_invoice.
create or replace function pg_temp.match(p_line text, p_invoice text, p_resolution text default 'exact') returns text
language sql as $m$
  select coalesce(a ->> 'refused', a ->> 'status')
    from pg_temp.as_json('biller', format('select public.match_bank_line_v1(%L, %L, %L, %L)',
      pg_temp.v('line_' || p_line), pg_temp.v(p_invoice), p_resolution, 'note')) a
$m$;
-- The biller applies p_cents of ledger credit p_ledger to p_invoice; what is left of it.
create or replace function pg_temp.apply(p_ledger uuid, p_invoice text, p_cents int) returns text language sql as $m$
  select coalesce(a ->> 'refused', a ->> 'left_cents')
    from pg_temp.as_json('biller', format('select public.apply_payment_to_invoices(%L, %L, %L::jsonb, %L)', pg_temp.v('ws'),
      p_ledger, jsonb_build_array(jsonb_build_object('invoice_id', pg_temp.v(p_invoice), 'amount_cents', p_cents)), 'note')) a
$m$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $s$ begin perform pg_temp.seed(); end $s$;

-- ── 150.00 on A (100.00) with a credit note, then 50.00 on B ────────────────
select is(pg_temp.match('owner_case', 'A', 'over_credit_note'), 'matched', '150.00 are matched on A with a credit note');
select is(pg_temp.says('owner_case'), 'A 10000/0 | 5000', 'the line answers A 100.00 and 50.00 of credit');
select is(pg_temp.apply(pg_temp.credit_of('A'), 'B', 5000), '0', '50.00 of that credit are applied to B');
select is(pg_temp.says('owner_case'), 'A 10000/0, B 5000/0 | 0', 'the line answers A 100.00, B 50.00, credit 0');
select is(pg_temp.line('biller', 'owner_case') ->> 'invoice_number', 'A', 'the one invoice older apps read stays');
select is(pg_temp.line('biller', 'owner_case') #>> '{allocations,1,day}',
          public.workspace_today(pg_temp.v('ws')::uuid)::text, 'a part carries the day it was made');
select is(pg_temp.line('biller', 'owner_case') #>> '{allocations,1,invoice_id}', pg_temp.v('B'),
          'and the invoice it paid');

-- ── no payment, and money out ───────────────────────────────────────────────
select is(pg_temp.says('open'), 'nothing | 0', 'a line with no payment has no part and no credit');
select is(pg_temp.line('biller', 'open') -> 'allocations', '[]'::jsonb, 'its parts are an empty list');
select ok(pg_temp.line('biller', 'out') @> '{"allocations": null, "credit_left_cents": null}'::jsonb,
          'money out answers both keys as null');

-- ── a customer's payment: with no invoice, then moved ───────────────────────
select is(pg_temp.as_json('biller', format('select public.take_bank_line_payment_v1(%L, %L, %L)', pg_temp.v('line_customer'),
            pg_temp.v('m_p'), '00000000-0000-4000-8000-0000095701a1')) ->> 'status', 'recorded',
          'a line is taken as a customer''s payment');
select is(pg_temp.says('customer'), 'nothing | 10000', 'it is credit whole');
select ok(pg_temp.as_json('biller', format('select public.move_payment_credit_v1(%L, %L, %L, %L)',
            (select payment_ledger_id from public.bank_statement_lines where id = pg_temp.v('line_customer')::uuid),
            pg_temp.v('m_q'), 'wrong customer', '00000000-0000-4000-8000-0000095701a2')) ? 'credit_id',
          'the payment is moved to the customer who made it');
select is(pg_temp.says('customer'), 'nothing | 10000', 'the line follows the money: it is that customer''s credit, once');

-- ── a payment applied in part ───────────────────────────────────────────────
do $s$
begin
  perform pg_temp.as_json('biller', format('select public.take_bank_line_payment_v1(%L, %L, %L)', pg_temp.v('line_part'),
    pg_temp.v('m_p'), '00000000-0000-4000-8000-0000095701a3'));
  perform pg_temp.apply((select payment_ledger_id from public.bank_statement_lines
                          where id = pg_temp.v('line_part')::uuid), 'PART', 4000);
end
$s$;
select is(pg_temp.says('part'), 'PART 4000/5000 | 6000', '40.00 of 90.00 paid: 50.00 still due, 60.00 left');

-- ── a match undone ──────────────────────────────────────────────────────────
select is(pg_temp.match('undone', 'UNDONE'), 'matched', 'a line is matched');
select is(pg_temp.as_json('biller', format('select public.unmatch_bank_line_in_v1(%L, %L, %L)', pg_temp.v('line_undone'),
            'wrong invoice', '00000000-0000-4000-8000-0000095701a4')) ->> 'status', 'recorded', 'and undone');
select is(pg_temp.says('undone'), 'nothing | 10000', 'no part is left and the whole payment is credit');

-- ── a credit whose part made another credit ─────────────────────────────────
do $s$
begin
  perform pg_temp.match('chain', 'CHAIN1', 'over_credit_note');
  perform pg_temp.act('biller');
  perform public.match_invoice(pg_temp.v('CHAIN2')::uuid, pg_temp.credit_of('CHAIN1'), 'over_credit_note', 'note');
end
$s$;
select is(pg_temp.says('chain'), 'CHAIN1 10000/0, CHAIN2 3000/0 | 2000',
          'each part counts without the credit it made, and the last credit is what is left');

-- ── a credit moved away, and one a later invoice of its month deducted ───────
select is(pg_temp.match('moved', 'MOVED', 'over_credit_note'), 'matched', 'a line leaves a credit of 50.00');
-- The command moves a payment, never the credit of a credit note: the row is written as the move would.
do $s$
declare
  v_credit public.ledger_entries;
  v_back uuid;
  v_new uuid;
begin
  select * into v_credit from public.ledger_entries where id = pg_temp.credit_of('MOVED');
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period)
  values (v_credit.workspace_id, v_credit.member_id, 'charge', 'adjustment', 5000, 'moved', v_credit.period)
  returning id into v_back;
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period)
  values (v_credit.workspace_id, pg_temp.v('m_q')::uuid, 'credit', 'payment', 5000, 'moved', v_credit.period)
  returning id into v_new;
  insert into public.ledger_credit_moves (workspace_id, from_credit_id, reversal_ledger_id, to_credit_id, from_member_id,
                                          to_member_id, amount_cents, reason, request_id, actor_member_id)
  values (v_credit.workspace_id, v_credit.id, v_back, v_new, v_credit.member_id, pg_temp.v('m_q')::uuid, 5000, 'moved',
          '00000000-0000-4000-8000-0000095701a5', pg_temp.v('m_o')::uuid);
end
$s$;
select is(pg_temp.says('moved'), 'MOVED 10000/0 | 0', 'a credit moved to another customer is not left');

-- ── a voided invoice ────────────────────────────────────────────────────────
do $s$ begin perform pg_temp.match('void', 'VOID', 'exact'); end $s$;
select is(pg_temp.as_json('biller', format('select to_jsonb(1) from public.void_invoice(%L)', pg_temp.v('VOID')))
            ->> 'refused', 'DKI04', 'an invoice a payment settles is not voided');
-- Written past that rule: the money stays where the match put it, and nothing is owed.
update public.invoices set voided_at = now(), voided_by_name = 'test' where id = pg_temp.v('VOID')::uuid;
select is(pg_temp.says('void'), 'VOID 10000/0 | 0', 'a part on a voided invoice stays listed, with nothing still due');

-- ── a declared payment ──────────────────────────────────────────────────────
do $s$
begin
  perform pg_temp.act('payer');
  perform public.record_standalone_payment_v1(pg_temp.v('ws')::uuid, pg_temp.v('m_p')::uuid, 12000, 'one transfer',
    'bank_transfer', public.workspace_today(pg_temp.v('ws')::uuid) - 2,
    array[pg_temp.v('D1')::uuid, pg_temp.v('D2')::uuid], '00000000-0000-4000-8000-0000095701d1');
  perform pg_temp.act('owner');
  perform public.respond_to_event((select id from public.events
                                    where payload ->> 'request_id' = '00000000-0000-4000-8000-0000095701d1'), true);
end
$s$;
select is(pg_temp.as_json('biller', format('select public.attach_bank_line_payment_v1(%L, %L, %L)', pg_temp.v('line_declared'),
            (select l.id from public.ledger_entries l join public.events e on e.id = l.event_id
              where e.payload ->> 'request_id' = '00000000-0000-4000-8000-0000095701d1'),
            '00000000-0000-4000-8000-0000095701a6')) ->> 'status', 'matched', 'a line is attached to a declared payment');
select is((select sum((a ->> 'amount_cents')::int)::int || ':' || count(*)
             from jsonb_array_elements(pg_temp.line('biller', 'declared') -> 'allocations') a), '12000:2',
          'it answers the two invoices the declared payment settled');
select is(pg_temp.line('biller', 'declared') ->> 'credit_left_cents', '0', 'and nothing is left of it');

-- ── a part awaiting approval, then rejected ─────────────────────────────────
insert into public.validation_policies (workspace_id, event_type) values (pg_temp.v('ws')::uuid, 'invoice_payment');
select is(pg_temp.match('wait', 'WAIT'), 'pending', 'with a rule for payments a match awaits approval');
select is(pg_temp.says('wait'), 'WAIT 10000/0 pending | 0', 'its part is pending and holds the money');
do $s$
begin
  perform pg_temp.act('owner');
  perform public.respond_to_event((select event_id from public.invoice_match_payments
                                    where invoice_id = pg_temp.v('WAIT')::uuid), false);
end
$s$;
select is(pg_temp.says('wait'), 'nothing | 10000', 'rejected, the part is gone and the payment is credit again');

-- ── who reads it ────────────────────────────────────────────────────────────
select is(pg_temp.says('owner_case', 'reader'), pg_temp.says('owner_case'), 'a reader of the finances reads the same');
select is(pg_temp.as_json('payer', format('select public.bank_statement_lines_v1(%L)', pg_temp.v('st'))) ->> 'refused',
          '42501', 'a plain member reads no statement');
select ok(not has_function_privilege('authenticated', 'public.payment_left_cents(uuid)', 'execute')
          and not has_function_privilege('anon', 'public.payment_left_cents(uuid)', 'execute')
          and not has_function_privilege('authenticated', 'public.bank_line_money_in(public.bank_statement_lines)', 'execute')
          and not has_function_privilege('anon', 'public.bank_line_money_in(public.bank_statement_lines)', 'execute'),
          'the helpers are nobody''s');

-- ── a credit a later invoice of its month holds, and one that it does not hold ───────
do $s$
begin
  delete from public.validation_policies where workspace_id = pg_temp.v('ws')::uuid;
  perform pg_temp.match('month', 'MONTH', 'over_credit_note');
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                               member_name, workspace_name, issuer_name, signature, period, issued_at)
  select workspace_id, member_id, pg_temp.v('m_o')::uuid, 'LATER', 'Later', '[]'::jsonb, 1000, 'EUR', 'Payer',
         'Bank allocations', 'Owner', 'sig', period, created_at + interval '1 minute'
    from public.ledger_entries where id = pg_temp.credit_of('MONTH');
end
$s$;
select is(pg_temp.says('month'), 'MONTH 10000/0 | 5000', 'a credit that is no line of the next invoice of its month is still left');
do $s$
begin
  set local session_replication_role = replica;
  update public.invoices i set lines = jsonb_build_array(jsonb_build_object('kind', 'subscription', 'label', 'Fee', 'amount_cents', 6000),
                                                         jsonb_build_object('kind', le.category, 'label', le.description, 'amount_cents', -5000))
    from public.ledger_entries le where i.number = 'LATER' and i.workspace_id = pg_temp.v('ws')::uuid and le.id = pg_temp.credit_of('MONTH');
  set local session_replication_role = origin;
end
$s$;
select is(pg_temp.says('month'), 'MONTH 10000/0 | 0', 'one the next invoice of its month holds is not left');

select * from finish();
rollback;
