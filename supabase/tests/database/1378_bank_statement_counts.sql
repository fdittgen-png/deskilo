-- SPDX-License-Identifier: AGPL-3.0-or-later
-- How many movements a statement holds and how many are still to do (bank_statement_counts, read by bank_statements_v1). The
-- list works it out from sums; bank_line_status and bank_line_left_cents work it out for one movement. Here every way a
-- movement is settled is taken and taken back by the functions the apps call, and after each step both answers are compared
-- for every statement of the business. A step says where its movement stands, what is left of it and how many movements are
-- to do in all. A way that only one of the two knows turns the first step of that way red, with both counts beside it.
begin;
select plan(55);

create temp table kept (k text primary key, v uuid not null);
grant select on kept to authenticated;
-- The id kept under the name p_key.
create function pg_temp.v(p_key text) returns uuid language sql stable as $v$ select v from kept where k = p_key $v$;

create function pg_temp.seed() returns void language plpgsql as $seed$
declare
  u uuid[] := array(select ('00000000-0000-4000-8000-0000137810a' || n)::uuid from generate_series(1, 5) n);
  ws uuid; other_ws uuid; owner_id uuid; ada uuid; ben uuid; su uuid; st uuid; r uuid; d uuid; current_id uuid; savings uuid; k record;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select x, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'counts-' || x || '@example.test', '', now(), now(), now()
    from unnest(u) x;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Counts', 'FR', 'EUR', 'Europe/Paris', u[1], '{"moneyTab": true, "invoicing": true, "bankImport": true, "purchases": true, "standaloneInvoicing": true}')
  returning id into ws;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Next door', 'FR', 'EUR', 'Europe/Paris', u[5], '{"moneyTab": true, "invoicing": true, "bankImport": true}') returning id into other_ws;
  delete from public.validation_policies where workspace_id in (ws, other_ws);
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  select ws, u[n], n = 1, n = 1, 'active', '2026-01-01' from generate_series(1, 3) n;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at) values (other_ws, u[5], true, true, 'active', '2026-01-01');
  select id into owner_id from public.members where workspace_id = ws and user_id = u[1];
  select id into ada from public.members where workspace_id = ws and user_id = u[2];
  select id into ben from public.members where workspace_id = ws and user_id = u[3];
  insert into kept values ('ws', ws), ('owner', u[1]), ('ada', u[2]), ('m_ada', ada), ('m_ben', ben);
  insert into public.sites (workspace_id, name, legal_id, country_code, is_default) values (ws, 'Main', '98765432100011', 'FR', true);
  insert into kept select 'cat', id from public.expense_categories where workspace_id = ws and code = 'bank_charges';
  insert into public.bank_accounts (workspace_id, name, currency) values (ws, 'Current', 'EUR') returning id into current_id;
  insert into public.bank_accounts (workspace_id, name, currency) values (ws, 'Savings', 'EUR') returning id into savings;
  -- the invoices of Ada and of Ben, and a credit note of Ada that was paid back
  for k in select * from (values ('A1', 10000), ('A2', 6000), ('B2', 4000), ('B3', 2500), ('A3', 9700), ('A6', 300), ('A4', 3000), ('B4', 2000), ('A5', 7000), ('CN', -6000)) x(number, cents) loop
    insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                                 workspace_name, issuer_name, signature, period, kind, source, service_date, due_on)
    values (ws, case when k.number like 'B%' then ben else ada end, owner_id, k.number, k.number, '[]', k.cents, 'EUR', 'Customer', 'Counts', 'Owner',
            'sig', null, 'full', 'standalone', '2026-10-01', '2026-10-31') returning id into r;
    insert into kept values (k.number, r);
  end loop;
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, note, status, by_name)
  values (ws, pg_temp.v('CN'), 6000, 'refunded', '', 'confirmed', 'Owner');
  -- three bills, a payment made, and a credit of the supplier
  insert into public.suppliers (workspace_id, supplier_number, name) values (ws, '1', 'Telecom Nord') returning id into su;
  for k in select * from (values ('bill1', 8000), ('bill2', 4000), ('bill3', 5000)) x(key, cents) loop
    insert into public.purchase_documents (workspace_id, kind, state, currency, supplier_id, submitter_member_id, payer_kind, decided_by_member_id, original_reference)
    values (ws, 'bill', 'approved', 'EUR', su, owner_id, 'unpaid', owner_id, k.key) returning id into d;
    insert into public.purchase_obligations (workspace_id, purchase_id, creditor_kind, creditor_supplier_id, amount_cents, currency, state)
    values (ws, d, 'supplier', su, k.cents, 'EUR', 'open') returning id into r;
    insert into kept values (k.key, r);
  end loop;
  insert into public.outgoing_payments (workspace_id, payee_kind, payee_supplier_id, currency, amount_cents, method, reported_paid_on, state, actor_member_id, request_id)
  values (ws, 'supplier', su, 'EUR', 3000, 'bank_transfer', '2026-10-20', 'reported', owner_id, gen_random_uuid()) returning id into r;
  insert into kept values ('payment', r);
  insert into public.purchase_documents (workspace_id, kind, state, currency, supplier_id, submitter_member_id, payer_kind, decided_by_member_id, original_reference, original_date)
  values (ws, 'credit_note', 'approved', 'EUR', su, owner_id, 'unpaid', owner_id, 'credit', '2026-10-01') returning id into d;
  insert into public.purchase_supplier_credits (workspace_id, credit_document_id, supplier_id, currency, amount_cents)
  values (ws, d, su, 'EUR', 7000) returning id into r;
  insert into kept values ('credit', r);
  insert into public.provider_payouts (workspace_id, provider, payout_id, amount_cents, currency, arrival_date, status)
  values (ws, 'stripe', 'po_counts', 9800, 'EUR', '2026-10-21', 'paid') returning id into r;
  insert into kept values ('po', r);
  -- a statement of money in, one of money out, one without movements
  for k in select * from (values ('in', 1), ('out', 2), ('empty', 3)) x(key, n) loop
    insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
    values (ws, 'camt053', 'FR7630006000011234567890189', 'EUR', repeat(k.n::text, 64), '2026-10-01', '2026-10-31') returning id into r;
    insert into kept values ('st_' || k.key, r);
  end loop;
  for k in select row_number() over () as n, * from (values
      ('matched', 10000, 'open'), ('several', 10000, 'open'), ('declared', 7000, 'open'), ('refund', 5000, 'open'), ('payout', 9800, 'open'),
      ('pair_in', 2000, 'open'), ('returned', 5000, 'open'), ('interest', 1240, 'open'), ('fee', 9700, 'open'), ('waits', 5000, 'open'),
      ('whole', 2500, 'open'), ('bill', -5000, 'open'), ('bills', -12500, 'open'), ('cost', -1890, 'open'), ('note', -6000, 'open'),
      ('aside', -700, 'open'), ('pair_out', -2000, 'open'), ('made', -3000, 'open'), ('kept', -900, 'review'), ('double', -900, 'review')) x(key, cents, state) loop
    insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date, amount_cents, currency,
                                             transaction_id, reference, line_hash, state, bank_account_id, resembles_line_id)
    values (pg_temp.v(case when k.cents > 0 then 'st_in' else 'st_out' end), ws, 'FR7630006000011234567890189', k.n, '2026-10-21', '2026-10-21', k.cents, 'EUR',
            'CT' || k.n, '', lpad(k.n::text, 64, '7'), k.state, case when k.key = 'pair_in' then savings else current_id end, case when k.state = 'review' then pg_temp.v('cost') end) returning id into r;
    insert into kept values (k.key, r);
  end loop;
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (other_ws, 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('9', 64), '2026-10-01', '2026-10-31') returning id into st;
  insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date, amount_cents, currency, transaction_id, reference, line_hash)
  values (st, other_ws, 'FR7630006000011234567890189', 1, '2026-10-21', '2026-10-21', -100, 'EUR', 'CT', '', repeat('8', 64));
end
$seed$;

-- The movements to do of the whole business as the list counts them; with both counts of a statement where they differ from
-- the ones worked out movement by movement.
create function pg_temp.todo() returns text language sql as $t$
  with listed as (
    select (x ->> 'id')::uuid as id, x ->> 'lines' as lines, x ->> 'open' as open from jsonb_array_elements(public.bank_statements_v1(pg_temp.v('ws'))) x
  ), asked as (
    select s.id, count(l.id)::text as lines, (count(l.id) filter (where public.bank_line_status(l) in ('open', 'review')
             or (l.payment_ledger_id is not null and public.bank_line_left_cents(l) > 0)))::text as open
      from public.bank_statements s left join public.bank_statement_lines l on l.statement_id = s.id
     where s.workspace_id = pg_temp.v('ws') group by s.id
  )
  select sum(l.open::int) || coalesce(string_agg(' DIFFERS ' || (select k from kept where v = coalesce(a.id, l.id)) || ': listed '
                                                 || concat_ws('/', l.lines, l.open) || ', asked ' || concat_ws('/', a.lines, a.open), '')
                                       filter (where row(l.lines, l.open) is distinct from row(a.lines, a.open)), '')
    from asked a full join listed l on l.id = a.id
$t$;
-- Does p_sql as p_who, with {name} for the id kept under it and {new} for a new request. Answers where the movement p_line
-- stands, what is left of it, and what is to do in all; or the refusal.
create function pg_temp.step(p_line text, p_sql text, p_who text default 'owner') returns text language plpgsql as $s$
declare
  v_sql text := replace(p_sql, '{new}', quote_literal(gen_random_uuid()));
  v_said text;
  m record;
begin
  for m in select distinct x[1] as k from regexp_matches(v_sql, '\{([a-zA-Z0-9_]+)\}', 'g') x loop
    v_sql := replace(v_sql, '{' || m.k || '}', quote_literal(pg_temp.v(m.k)));
  end loop;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.v(p_who), 'role', 'authenticated')::text, true);
  begin
    execute v_sql;
  exception when others then
    return 'refused ' || sqlstate || ' ' || sqlerrm;
  end;
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.v('owner'), 'role', 'authenticated')::text, true);
  select public.bank_line_status(l) || ' ' || public.bank_line_left_cents(l) || ', ' || pg_temp.todo() into v_said
    from public.bank_statement_lines l where l.id = pg_temp.v(p_line);
  return v_said;
end
$s$;
-- Gives p_line to the invoices p_parts, "number:cents" each.
create function pg_temp.give(p_line text, p_parts text) returns text language sql as $g$
  select pg_temp.step(p_line, format('select public.allocate_bank_line_v1({%s}, %L, %L, {new})', p_line,
    (select jsonb_agg(jsonb_build_object('invoice_id', pg_temp.v(split_part(x, ':', 1)), 'amount_cents', split_part(x, ':', 2)::bigint,
              'due_cents', public.invoice_still_due_cents(pg_temp.v(split_part(x, ':', 1))))) from regexp_split_to_table(p_parts, ',') x), 'ok'))
$g$;
-- Answers what waits for the invoice p_invoice.
create function pg_temp.decide(p_line text, p_invoice text, p_yes boolean) returns text language sql as $d$
  select pg_temp.step(p_line, format('select public.respond_to_event(%L, %L)',
    (select event_id from public.invoice_match_payments where invoice_id = pg_temp.v(p_invoice)), p_yes))
$d$;
do $s$ begin perform pg_temp.seed(); end $s$;

-- ── nothing settled ──
select is(pg_temp.step('matched', 'select 1'), 'open 10000, 20', 'twenty movements, all to do');
select is((select string_agg(x ->> 'lines' || '/' || (x ->> 'open'), ' ' order by x ->> 'source_sha256') from jsonb_array_elements(public.bank_statements_v1(pg_temp.v('ws'))) x),
  '11/11 9/9 0/0', 'a statement without movements counts none, and the business next door is not in the list');

-- ── money in ──
select is(pg_temp.step('matched', 'select public.match_bank_line_v1({matched}, {A1}, ''exact'')'), 'matched 0, 19', 'matched with an invoice');
select is(pg_temp.step('matched', 'select public.unmatch_bank_line_in_v1({matched}, ''wrong'', {new})'), 'recorded 0, 19', 'the match is undone, the customer''s payment stands');
select is(pg_temp.step('matched', 'select public.unmatch_bank_line_in_v1({matched}, ''wrong'', {new})'), 'open 10000, 20', 'that payment is taken back too');
select is(pg_temp.give('several', 'A2:6000,B2:4000'), 'matched 0, 19', 'given to two customers');
select is(pg_temp.step('several', 'select public.unallocate_bank_line_v1({several}, {B2}, ''wrong'', {new})'), 'recorded 4000, 20', 'the second is undone: 40.00 are to do again');
select is(pg_temp.give('several', 'B2:1500'), 'recorded 2500, 20', 'a part of it is given, the rest is to do');
select is(pg_temp.give('several', 'B3:2500'), 'matched 0, 19', 'and then the rest, to another invoice');
select is(pg_temp.step('whole', 'select public.take_bank_line_payment_v1({whole}, {m_ada}, {new})'), 'recorded 0, 18', 'a payment without an invoice');
select is(pg_temp.step('whole', 'select public.unmatch_bank_line_in_v1({whole}, ''wrong'', {new})'), 'open 2500, 19', 'taken back');
select is(pg_temp.step('declared', 'select public.record_standalone_payment_v1({ws}, {m_ada}, 7000, ''transfer'', ''bank_transfer'', ''2026-10-20'', array[{A5}]::uuid[], ''00000000-0000-4000-8000-0000137810d1'')', 'ada'),
  'open 7000, 19', 'the customer declares a transfer: the movement is still to do');
select is(pg_temp.step('declared', 'select public.respond_to_event((select id from public.events where payload ->> ''request_id'' = ''00000000-0000-4000-8000-0000137810d1''), true)'),
  'open 7000, 19', 'the declaration is accepted: so it stays');
select is(pg_temp.step('declared', 'select public.attach_bank_line_payment_v1({declared}, (select l.id from public.ledger_entries l join public.events e on e.id = l.event_id where e.payload ->> ''request_id'' = ''00000000-0000-4000-8000-0000137810d1''), {new})'),
  'matched 0, 18', 'the movement is that payment');
select is(pg_temp.step('declared', 'select public.unmatch_bank_line_in_v1({declared}, ''wrong'', {new})'), 'open 7000, 19', 'detached');
select is(pg_temp.step('refund', 'select public.match_bank_line_supplier_credit_v1({refund}, {credit}, {new})'), 'matched 0, 18', 'a supplier paid back');
select is(pg_temp.step('refund', 'select public.unmatch_bank_line_supplier_credit_v1({refund}, ''wrong'', {new})'), 'open 5000, 19', 'undone');
select is(pg_temp.step('payout', 'select public.link_bank_line_payout_v1({payout}, {po}, {new})'), 'payout 9800, 18', 'a payout of the provider');
select is(pg_temp.step('payout', 'select public.reopen_bank_line_v1({payout}, ''wrong'', {new})'), 'open 9800, 19', 'reopened');
select is(pg_temp.step('interest', 'select public.book_bank_line_v1({interest}, null, null, '''', {new})'), 'matched 0, 18', 'booked as an income');
select is(pg_temp.step('interest', 'select public.unbook_bank_line_v1({interest}, ''wrong'', {new})'), 'open 1240, 19', 'the income is undone');
select is(pg_temp.step('fee', 'select public.book_bank_line_v1({fee}, {cat}, null, '''', {new}, 300)'), 'open 10000, 19', 'a fee the bank kept makes it 100.00 to give');
select is(pg_temp.give('fee', 'A3:9700'), 'recorded 300, 19', 'given without the fee, 3.00 are to do');
select is(pg_temp.give('fee', 'A6:300'), 'matched 0, 18', 'given with the fee');
select is(pg_temp.step('fee', 'select public.unallocate_bank_line_v1({fee}, {A6}, ''wrong'', {new})'), 'recorded 300, 19', 'the part of 3.00 is undone');
select is(pg_temp.step('fee', 'select public.unallocate_bank_line_v1({fee}, {A3}, ''wrong'', {new})'), 'open 10000, 19', 'the other too, the fee stands');
select is(pg_temp.step('fee', 'select public.unbook_bank_line_v1({fee}, ''wrong'', {new})'), 'open 9700, 19', 'and the fee too');

-- ── a match that waits for its validation ──
insert into public.validation_policies (workspace_id, event_type) values (pg_temp.v('ws'), 'invoice_payment');
select is(pg_temp.give('waits', 'A4:3000,B4:2000'), 'pending 0, 18', 'both parts wait: nothing is to do here');
select is(pg_temp.decide('waits', 'A4', true), 'pending 0, 18', 'one is approved');
select is(pg_temp.decide('waits', 'B4', false), 'recorded 2000, 19', 'the other is refused: its 20.00 are to do');
delete from public.validation_policies where workspace_id = pg_temp.v('ws');

-- ── money out ──
select is(pg_temp.step('bill', 'select public.pay_bill_from_bank_line_v1({bill}, {bill3}, 1, {new})'), 'reconciled 0, 18', 'a bill is paid');
select is(pg_temp.step('bill', 'select public.reverse_bank_line_bill_payment_v1({bill}, ''wrong'', {new})'), 'open 5000, 19', 'its payment is taken back');
select is(pg_temp.step('bills', 'select public.pay_bill_from_bank_line_v1({bills}, {bill1}, 1, {new})'), 'open 4500, 19', 'one of two bills is paid, the rest is to do');
select is(pg_temp.step('bills', 'select public.pay_bill_from_bank_line_v1({bills}, {bill2}, 1, {new})'), 'open 500, 19', 'both are paid, 5.00 are left');
select is(pg_temp.step('bills', 'select public.book_bank_line_v1({bills}, {cat}, null, '''', {new})'), 'reconciled 0, 18', 'the 5.00 are booked as a cost');
select is(pg_temp.step('bills', 'select public.unbook_bank_line_v1({bills}, ''wrong'', {new})'), 'open 500, 19', 'that cost is undone');
select is(pg_temp.step('bills', 'select public.reverse_bank_line_bill_payment_v1({bills}, ''wrong'', {new}, (select outgoing_payment_id from public.bank_line_payments where line_id = {bills}))'),
  'open 4500, 19', 'the second bill is taken back');
select is(pg_temp.step('made', 'select public.reconcile_bank_line_out_v1({made}, {payment})'), 'reconciled 0, 18', 'a payment made before is this movement');
select is(pg_temp.step('made', 'select public.unreconcile_bank_line_out_v1({made}, ''wrong'', {new})'), 'open 3000, 19', 'undone');
select is(pg_temp.step('note', 'select public.reconcile_bank_line_refund_v1({note}, {CN}, {new})'), 'reconciled 6000, 18', 'a credit note was paid back');
select is(pg_temp.step('note', 'select public.unreconcile_bank_line_refund_v1({note}, ''wrong'', {new})'), 'open 6000, 19', 'undone');
select is(pg_temp.step('cost', 'select public.book_bank_line_v1({cost}, {cat}, null, '''', {new})'), 'reconciled 0, 18', 'booked as a cost');
select is(pg_temp.step('cost', 'select public.unbook_bank_line_v1({cost}, ''wrong'', {new})'), 'open 1890, 19', 'the cost is undone');

-- ── closed without a payment ──
select is(pg_temp.step('aside', 'select public.set_aside_bank_line_v1({aside}, ''to_clarify'', ''ask the bank'', {new})'), 'open 700, 19', 'to clarify stays to do');
select is(pg_temp.step('aside', 'select public.set_aside_bank_line_v1({aside}, ''private'', '''', {new})'), 'set_aside 700, 18', 'set aside');
select is(pg_temp.step('aside', 'select public.reopen_bank_line_v1({aside}, ''wrong'', {new})'), 'open 700, 19', 'reopened');
select is(pg_temp.step('pair_in', 'select public.pair_bank_lines_v1({pair_out}, {pair_in}, {new})'), 'set_aside 2000, 17', 'two movements are one transfer between own accounts');
select is(pg_temp.step('pair_in', 'select public.reopen_bank_line_v1({pair_in}, ''wrong'', {new})'), 'open 2000, 19', 'the pair is reopened');
select is(pg_temp.step('bill', 'select public.pay_bill_from_bank_line_v1({bill}, {bill3}, (select revision from public.purchase_obligations where id = {bill3}), {new})'), 'reconciled 0, 18', 'a bill is paid again');
select is(pg_temp.step('returned', 'select public.return_bank_line_out_v1({bill}, {returned}, ''account closed'', {new})'), 'set_aside 5000, 17', 'the bank gave the payment back');
select is(pg_temp.step('returned', 'select public.reopen_bank_line_v1({returned}, ''wrong'', {new})'), 'open 5000, 19', 'reopened: both are to do');
select is(pg_temp.step('kept', 'select public.review_bank_line_v1({kept}, false)'), 'open 900, 19', 'reviewed: a movement of its own, still to do');
select is(pg_temp.step('double', 'select public.review_bank_line_v1({double}, true)'), 'duplicate 900, 18', 'reviewed: a duplicate');

-- ── who may ask ──
select ok(not has_function_privilege(r, 'public.bank_statement_counts(uuid)', 'execute'), r || ' cannot ask for the counts of any business') from unnest(array['anon', 'authenticated']) r;

select * from finish();
rollback;
