-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- What the open movements of a statement could be is found in one read for the whole statement. Here it is compared with the
-- answer found movement by movement, over a business that has every kind of candidate, several of each with the same amount
-- and the same day: the same lists, in the same order, for each person. The questions of one movement kept below are the
-- ones the page asked before. Rolled back.
begin;
select plan(9);

-- ── the questions asked movement by movement ──
create function pg_temp.status_before(l public.bank_statement_lines) returns text language sql stable set search_path = public as $before$
  select case
    when l.outgoing_payment_id is not null
      or (l.amount_cents < 0 and exists (select 1 from public.bank_line_entries_of(l.id))) then
      case when public.bank_line_left_cents(l) > 0 then l.state else 'reconciled' end
    -- Money out that paid back a refunded credit note names it.
    when l.amount_cents < 0 and l.invoice_id is not null then 'reconciled'
    when l.amount_cents > 0 and public.bank_line_refunded_cents(l.id) >= l.amount_cents then 'matched'
    -- Money in counts the parts of every customer, and the entries, against the whole movement.
    when l.payment_ledger_id is not null then
      (select case when bool_or(e.status = 'pending') then 'pending'
                   when sum(imp.amount_cents) >= l.amount_cents - public.bank_line_booked_cents(l) then 'matched'
                   else 'recorded' end
         from public.bank_line_receipts_of(l) r
         join public.invoice_match_payments imp on imp.payment_ledger_id = r.ledger_id
         left join public.events e on e.id = imp.event_id)
    when l.amount_cents > 0 and l.state = 'open' and public.bank_line_left_cents(l) <= 0 then 'matched'
    else l.state end;
$before$;
create function pg_temp.returnable_before(l public.bank_statement_lines) returns boolean language sql stable set search_path = public as $before$
  select l.amount_cents < 0 and l.bank_account_id is not null and l.state = 'open'
     and l.paired_line_id is null and l.invoice_id is null and l.closure_id is null
     and not exists (select 1 from public.bank_line_entries_of(l.id));
$before$;
create function pg_temp.offers_before(p_workspace_id uuid, p_currency text, p_amount_cents bigint)
returns table (invoice_id uuid, refund_id uuid, paid_at timestamptz) language sql stable set search_path = public as $before$
  with notes as (
    select i.id, x.matched_at,
           x.paid_cents - coalesce((select sum(r.amount_cents) from public.credit_note_refunds r
                                     where r.invoice_id = i.id and r.status = 'confirmed'), 0) as unrecorded,
           exists (select 1 from public.bank_statement_lines o
                    where o.invoice_id = i.id and o.amount_cents < 0 and o.refund_id is null) as held
      from public.invoices i
      join public.invoice_matches x on x.invoice_id = i.id
     where i.workspace_id = p_workspace_id and i.total_cents < 0 and i.voided_at is null
       and i.currency = p_currency and x.resolution = 'refunded' and x.status = 'confirmed'
  )
  select n.id, r.id, r.paid_at
    from notes n
    join public.credit_note_refunds r on r.invoice_id = n.id
   where r.status = 'confirmed' and r.way is distinct from 'credit' and r.amount_cents = p_amount_cents
     and not (n.held and n.unrecorded = 0)
     and not exists (select 1 from public.bank_statement_lines o where o.refund_id = r.id)
  union all
  select n.id, null::uuid, n.matched_at
    from notes n
   where n.unrecorded = p_amount_cents and n.unrecorded > 0 and not n.held;
$before$;
-- The page with the four lists found for each movement: the page of today with these questions in the place of the one read.
do $page$
declare
  v_def text := pg_get_functiondef('public.bank_statement_lines_v1(uuid)'::regprocedure);
  v_old text;
  r record;
begin
  for r in select * from (values
    ('FUNCTION public.bank_statement_lines_v1', 'FUNCTION pg_temp.page_before'),
    ('public.bank_line_status(l)', 'pg_temp.status_before(l)'),
    ('      left join public.bank_statement_candidates(p_statement_id, v_takes_payouts, v_pays_bills) k on k.line_id = l.id
', ''),
    ($new$      'declared_candidates', coalesce(k.declared, '[]'::jsonb),
$new$, $old$      'declared_candidates', case
        when l.amount_cents > 0 and l.state = 'open' and l.payment_ledger_id is null and v_takes_payouts
             and l.currency = (select upper(w.currency_code) from public.workspaces w where w.id = l.workspace_id) then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', le.id, 'member_id', le.member_id, 'amount_cents', le.amount_cents,
                     'payer', coalesce(nullif(m.managed_name, ''),
                                       (select public.profile_full_name(pr) from public.profiles pr where pr.id = m.user_id), ''),
                     'paid_on', coalesce(le.occurred_on, public.book_local_day(le.workspace_id, le.created_at)),
                     'invoice_numbers', coalesce((select jsonb_agg(i.number order by i.issued_at nulls last, i.number)
                                                    from public.invoice_match_payments imp
                                                    join public.invoices i on i.id = imp.invoice_id
                                                   where imp.payment_ledger_id = le.id), '[]'::jsonb))
                     order by abs(coalesce(le.occurred_on, l.value_date) - l.value_date), le.id)
             from public.ledger_entries le
             join public.members m on m.id = le.member_id
            where le.workspace_id = l.workspace_id and le.kind = 'credit' and le.category = 'payment'
              and le.event_id is not null and le.amount_cents = l.amount_cents
              and not exists (select 1 from public.bank_statement_lines o where o.payment_ledger_id = le.id)
              and not exists (select 1 from public.ledger_credit_moves mv
                               where mv.from_credit_id = le.id or mv.reversal_ledger_id = le.id)), '[]'::jsonb)
        else '[]'::jsonb end,
$old$),
    ($new$      'refund_candidates', coalesce(k.refunds, '[]'::jsonb),
$new$, $old$      'refund_candidates', case
        when l.amount_cents < 0 and l.state = 'open' and l.outgoing_payment_id is null and l.invoice_id is null
             and v_pays_bills then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', i.id, 'number', i.number, 'customer', i.member_name, 'amount_cents', -l.amount_cents,
                     'refunded_on', public.book_local_day(i.workspace_id, x.paid_at))
                     || case when x.refund_id is null then '{}'::jsonb
                             else jsonb_build_object('refund_id', x.refund_id,
                                                     'left_cents', public.credit_note_refund_due_cents(i.id)) end
                     order by abs(public.book_local_day(i.workspace_id, x.paid_at) - l.value_date), i.number,
                              x.paid_at, x.refund_id)
             from pg_temp.offers_before(l.workspace_id, l.currency, -l.amount_cents::bigint) x
             join public.invoices i on i.id = x.invoice_id), '[]'::jsonb)
        else '[]'::jsonb end,
$old$),
    ($new$      'pair_candidates', coalesce(k.pairs, '[]'::jsonb),
$new$, $old$      'pair_candidates', case
        when v_takes_payouts and v_pays_bills and public.bank_line_pairable(l) then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', o.id, 'statement_id', o.statement_id, 'value_date', o.value_date,
                     'amount_cents', o.amount_cents, 'counterparty_name', o.counterparty_name, 'kind', o.kind,
                     'account', coalesce((select a.name from public.bank_accounts a where a.id = o.bank_account_id),
                                         o.account))
                     order by (o.kind in ('transfer', 'instantTransfer')) is not true,
                              abs(o.value_date - l.value_date), o.id)
             from public.bank_statement_lines o
            where o.workspace_id = l.workspace_id and o.bank_account_id <> l.bank_account_id
              and o.amount_cents = -l.amount_cents and o.currency = l.currency
              and abs(o.value_date - l.value_date)
                  <= (public.setting_value(l.workspace_id, 'bank.match_window_days') #>> '{}')::int
              and public.bank_line_pairable(o)), '[]'::jsonb)
        else '[]'::jsonb end,
$old$),
    ($new$      'return_candidates', coalesce(k.returns, '[]'::jsonb),
$new$, $old$      'return_candidates', case
        when l.amount_cents > 0 and l.state = 'open' and v_pays_bills and public.bank_line_pairable(l) then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', o.id, 'statement_id', o.statement_id, 'value_date', o.value_date,
                     'amount_cents', o.amount_cents, 'counterparty_name', o.counterparty_name,
                     'reconciled', o.outgoing_payment_id is not null)
                     order by l.value_date - o.value_date, o.id)
             from public.bank_statement_lines o
            where o.workspace_id = l.workspace_id and o.bank_account_id = l.bank_account_id
              and o.amount_cents = -l.amount_cents and o.currency = l.currency and o.value_date <= l.value_date
              and pg_temp.returnable_before(o)), '[]'::jsonb)
        else '[]'::jsonb end,
$old$)) x(now, before) loop
    v_old := replace(v_def, r.now, r.before);
    if v_old = v_def then raise exception 'the page no longer holds: %', r.now using errcode = 'P0001'; end if;
    v_def := v_old;
  end loop;
  execute v_def;
end;
$page$;

-- ── a business with every kind of candidate ──
create function pg_temp.i(what text, n int default 0) returns uuid language sql immutable as $$ select md5('candidates ' || what || n)::uuid $$;
create function pg_temp.seed() returns void language plpgsql as $seed$
declare
  ws uuid := pg_temp.i('ws');
  m uuid := pg_temp.i('member', 1);
  t text;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.i('user', n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'candidates' || n || '@deskilo.test',
         '', now(), now(), now() from generate_series(1, 3) n;
  insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
  values (ws, 'Candidates', 'FR', 'EUR', 'Europe/Paris', pg_temp.i('user', 1), '{"moneyTab": true, "invoicing": true, "bankImport": true,
          "customRoles": true, "purchases": true, "scheduledExpenses": true, "premisesLease": true}');
  -- 1 the owner, 2 a person who takes payouts and pays no bill, 3 one who pays bills and takes no payout
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
  select pg_temp.i('member', n), ws, pg_temp.i('user', n), n = 1, n = 1, 'active' from generate_series(1, 3) n;
  insert into public.workspace_roles (id, workspace_id, key, permissions)
  values (pg_temp.i('role', 2), ws, 'biller', array['issueInvoices', 'viewFinances']),
         (pg_temp.i('role', 3), ws, 'payer', array['viewFinances', 'recordOutgoingPayments']);
  insert into public.workspace_role_members (workspace_id, role_id, member_id)
  select ws, pg_temp.i('role', n), pg_temp.i('member', n) from generate_series(2, 3) n;
  insert into public.bank_accounts (id, workspace_id, name, currency)
  values (pg_temp.i('account', 1), ws, 'Current', 'EUR'), (pg_temp.i('account', 2), ws, 'Savings', 'EUR');
  insert into public.suppliers (id, workspace_id, supplier_number, name)
  values (pg_temp.i('supplier', 1), ws, '1', 'Imprimerie Nord'), (pg_temp.i('supplier', 2), ws, '2', 'Bailleur Sud');
  -- The rows go in without their row triggers, except the stamp: each kind of row is wanted in every state.
  foreach t in array array['bank_statements', 'bank_statement_lines', 'bank_line_closures', 'bank_line_entries', 'provider_payouts', 'ledger_entries',
      'ledger_credit_moves', 'invoices', 'invoice_matches', 'invoice_match_payments', 'credit_note_refunds', 'outgoing_payments', 'events',
      'purchase_documents', 'purchase_obligations', 'purchase_supplier_credits', 'expense_schedules', 'expense_occurrences'] loop
    execute format('alter table public.%I enable always trigger zz_system_columns_stamp', t);
  end loop;
  set local session_replication_role = replica;
  -- four statements: an earlier one and this one of the first account, one of the second, one of no account
  insert into public.bank_statements (id, workspace_id, bank_account_id, format, account, currency, source_sha256, period_from, period_to)
  select pg_temp.i('statement', s), ws, case s when 4 then null when 3 then pg_temp.i('account', 2) else pg_temp.i('account', 1) end,
         'camt053', 'Account ' || s, 'EUR', repeat(md5('statement' || s), 2), '2026-11-01', '2026-11-30' from generate_series(1, 4) s;
  -- Five amounts in and out, nine days. Of each thirteen: a transfer set aside, a private one, one with its payment, one with
  -- an entry, one whose entry was undone, one that names a credit note or a payout, one of another currency, six untouched.
  create temp table moved as
  select s, n, pg_temp.i('line' || s, n) as id, n % 13 as k, case when n % 2 = 0 then -1 else 1 end * 1000 * (1 + n / 2 % 5) as cents,
         date '2026-11-10' + n * 7 % 9 - case when s = 1 then 20 else 0 end as day
    from generate_series(1, 4) s cross join generate_series(1, 130) n;
  insert into public.bank_statement_lines (id, statement_id, workspace_id, bank_account_id, account, position, booking_date, value_date,
      amount_cents, currency, transaction_id, reference, line_hash, movement_hash, kind, counterparty_name, counterparty_iban,
      state, closure_id, payout_id, payment_ledger_id, outgoing_payment_id, invoice_id, refund_id)
  select id, pg_temp.i('statement', s), ws, case s when 4 then null when 3 then pg_temp.i('account', 2) else pg_temp.i('account', 1) end,
         'Account ' || s, n, day, day, cents, case when k = 6 then 'USD' else 'EUR' end, 'T' || s || '-' || n, '', repeat(md5(id::text), 2),
         repeat(md5(id::text), 2), case when n % 3 = 0 then 'transfer' when n % 7 = 0 then 'instantTransfer' end,
         case when n % 4 < 2 then 'IMPRIMERIE nord' when n % 4 = 2 then 'Bailleur Sud' else 'Somebody' end, '',
         case when k in (0, 1) then 'set_aside' when k = 5 and cents > 0 then 'payout' else 'open' end,
         case when k in (0, 1) or k = 5 and cents > 0 then pg_temp.i('closure' || s, n) end,
         case when k = 5 and cents > 0 then pg_temp.i('payout', s * 100 + n) end,
         case when k = 2 and cents > 0 then pg_temp.i('held' || s, n) end,
         case when k = 2 and cents < 0 then pg_temp.i('paid' || s, n) end,
         case when k = 5 and cents < 0 and s < 3 then pg_temp.i('note', n % 40) end,
         case when k = 5 and cents < 0 and s = 2 then pg_temp.i('part', n % 40) end
    from moved;
  insert into public.bank_line_closures (id, workspace_id, line_id, ending, payout_id, kind, request_id, actor_member_id)
  select pg_temp.i('closure' || s, n), ws, id, case when k = 5 then 'payout' else 'set_aside' end,
         case when k = 5 then pg_temp.i('payout', s * 100 + n) end, case k when 0 then 'own_transfer' when 1 then 'private' end, id, m
    from moved where k in (0, 1) or k = 5 and cents > 0;
  insert into public.bank_line_entries (id, workspace_id, line_id, direction, amount_cents, category_id, category, net_cents, entry_day, request_id, actor_member_id)
  select pg_temp.i('entry' || s, n), ws, id, case when cents > 0 then 'income' else 'cost' end, abs(cents), case when cents < 0 then m end, 'T', abs(cents), day, id, m
    from moved where k in (3, 4);
  insert into public.bank_line_entries (workspace_id, line_id, direction, amount_cents, category_id, category, net_cents, entry_day, request_id, actor_member_id, undoes_entry_id, reason)
  select ws, id, case when cents > 0 then 'income' else 'cost' end, abs(cents), case when cents < 0 then m end, 'T', abs(cents), day, pg_temp.i('undo' || s, n), m, pg_temp.i('entry' || s, n), 'T'
    from moved where k = 4;
  -- payouts and payments declared, of the same five amounts: some used, failed, moved, without a day or of another currency
  insert into public.provider_payouts (id, workspace_id, provider, payout_id, amount_cents, currency, arrival_date, status)
  select pg_temp.i('payout', n), ws, 'stripe', 'po_' || n, 1000 * (1 + n % 5), case when n % 9 = 0 then 'USD' else 'EUR' end,
         case when n % 4 > 0 then date '2026-11-08' + n % 11 end, case when n % 8 = 0 then 'failed' else 'paid' end from generate_series(1, 60) n
  union all
  select pg_temp.i('payout', s * 100 + n), ws, 'stripe', 'used_' || s || '_' || n, cents, 'EUR', day, 'paid' from moved where k = 5 and cents > 0;
  insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, event_id)
  select pg_temp.i('declared', n), ws, pg_temp.i('member', 1 + n % 3), 'credit', 'payment', 1000 * (1 + n % 5), 'T', '2026-11',
         case when n % 6 > 0 then date '2026-11-08' + n % 11 end, case when n % 7 > 0 then pg_temp.i('event', n) end from generate_series(1, 60) n
  union all
  select pg_temp.i('held' || s, n), ws, m, 'credit', 'payment', cents, 'T', '2026-11', day, pg_temp.i('event', s * 1000 + n) from moved where k = 2 and cents > 0;
  insert into public.ledger_credit_moves (workspace_id, from_credit_id, reversal_ledger_id, to_credit_id, from_member_id, to_member_id, amount_cents, reason, request_id, actor_member_id)
  select ws, pg_temp.i('declared', n), pg_temp.i('declared', n + 1), pg_temp.i('declared', n + 2), m, pg_temp.i('member', 2), 1000, 'T', pg_temp.i('move', n), m
    from unnest(array[10, 30]) n;
  -- credit notes: paid back whole, in a part with a rest, in a part alone, voided, of another currency
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name,
                               issuer_name, signature, period, kind, source, service_date, due_on, voided_at)
  select pg_temp.i('note', n), ws, m, m, 'N-' || n, 'T', '[]', case when n < 40 then -9000 else 9000 end, case when n % 9 = 0 then 'USD' else 'EUR' end, 'Customer ' || n,
         'T', 'T', 'sig', null, 'full', 'standalone', '2026-10-01', '2026-10-31', case when n = 11 then now() end from generate_series(0, 45) n;
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, note, status, by_name, matched_at)
  select ws, pg_temp.i('note', n), 1000 * (1 + n % 5) + case when n % 4 = 1 then 2000 else 0 end, 'refunded', '', 'confirmed', 'T', timestamptz '2026-11-08 10:00+01' + n % 11 * interval '1 day'
    from generate_series(0, 39) n;
  insert into public.credit_note_refunds (id, workspace_id, invoice_id, member_id, amount_cents, paid_at, way, status, by_name)
  select pg_temp.i('part', n), ws, pg_temp.i('note', n), m, case when n % 4 = 1 then 2000 else 1000 * (1 + n % 5) end,
         timestamptz '2026-11-09 10:00+01' + n % 7 * interval '1 day', case when n % 10 = 2 then 'credit' else 'transfer' end, 'confirmed', 'T'
    from generate_series(0, 39) n where n % 4 in (1, 2);
  insert into public.invoice_match_payments (workspace_id, invoice_id, payment_ledger_id, amount_cents, resolution, note, by_name)
  select ws, pg_temp.i('note', 40 + n % 6), pg_temp.i('declared', n), 500, 'exact', '', 'T' from generate_series(1, 12) n;
  -- payments made, bills, a contract's costs, supplier credits and bills that wait
  insert into public.outgoing_payments (id, workspace_id, payee_kind, payee_supplier_id, currency, amount_cents, method, reported_paid_on, state, actor_member_id, request_id)
  select pg_temp.i('made', n), ws, 'supplier', pg_temp.i('supplier', 1 + n % 2), 'EUR', 1000 * (1 + n % 5), 'bank_transfer', date '2026-11-01' + n, 'reported', m, pg_temp.i('made', n)
    from generate_series(1, 12) n
  union all
  select pg_temp.i('paid' || s, n), ws, 'supplier', pg_temp.i('supplier', 1), 'EUR', -cents, 'bank_transfer', day, 'reconciled', m, id from moved where k = 2 and cents < 0;
  insert into public.purchase_documents (id, workspace_id, kind, state, currency, supplier_id, submitter_member_id, decided_by_member_id,
                                         payer_kind, original_reference, original_date)
  select pg_temp.i('bill', n), ws, case when n > 30 then 'credit_note' else 'bill' end, 'approved', 'EUR', pg_temp.i('supplier', 1 + n % 2), m, m, 'unpaid', 'B' || n, '2026-10-20'
    from generate_series(1, 36) n;
  insert into public.purchase_obligations (id, workspace_id, purchase_id, creditor_kind, creditor_supplier_id, amount_cents, currency, state, due_on)
  select pg_temp.i('due', n), ws, pg_temp.i('bill', n), 'supplier', pg_temp.i('supplier', 1 + n % 2), 1000 * (1 + n % 5), 'EUR', case when n > 10 then 'held' else 'open' end, date '2026-11-01' + n
    from generate_series(1, 30) n;
  insert into public.purchase_supplier_credits (id, workspace_id, supplier_id, credit_document_id, currency, amount_cents)
  select pg_temp.i('credit', n), ws, pg_temp.i('supplier', 1 + n % 2), pg_temp.i('bill', n), 'EUR', 1000 * (1 + n % 5) from generate_series(31, 36) n;
  insert into public.expense_schedules (id, workspace_id, member_id, title, amount_cents, starts_on, unit, origin, supplier_id)
  select pg_temp.i('contract', n), ws, m, 'Contract ' || n, 1000 * n, '2026-01-01', 'month', 'workspace_contract', pg_temp.i('supplier', 1 + n % 2) from generate_series(1, 4) n;
  insert into public.expense_occurrences (id, schedule_id, workspace_id, member_id, due_on, amount_cents, status)
  select pg_temp.i('cost' || n, d), pg_temp.i('contract', n), ws, m, date '2026-11-10' + d, 1000 * n, 'added' from generate_series(1, 4) n cross join generate_series(1, 4) d;
  set local session_replication_role = origin;
end;
$seed$;
do $s$ begin perform pg_temp.seed(); end $s$;

-- The movements of the statements whose lists the person [p_user] does not read as before, one part after another.
create function pg_temp.differs(p_user int) returns text language plpgsql as $$
declare
  v_found text := '';
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.i('user', p_user), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  for s in 1..4 loop
    v_found := v_found || coalesce((
      select string_agg(format('%s/%s %s', s, a.pos, x.key), ', ' order by a.pos, x.key collate "C")
        from jsonb_array_elements(public.bank_statement_lines_v1(pg_temp.i('statement', s))) with ordinality a(now, pos)
        full join jsonb_array_elements(pg_temp.page_before(pg_temp.i('statement', s))) with ordinality b(before, pos) using (pos)
       cross join lateral (select key from jsonb_object_keys(coalesce(a.now, '{}') || coalesce(b.before, '{}')) key) x
       where a.now -> x.key is distinct from b.before -> x.key), '');
  end loop;
  return left(v_found, 400);
end;
$$;
-- Whether movements of the four statements have several candidates in each list, for the person [p_user]. Each statement is read
-- once and all ten lists are counted from that answer.
create function pg_temp.lists(p_user int) returns text language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.i('user', p_user), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  return (with read as materialized (
            select e.line from generate_series(1, 4) s
             cross join lateral jsonb_array_elements(public.bank_statement_lines_v1(pg_temp.i('statement', s))) e(line))
          select string_agg(k.key || case when f.n > 0 then ' yes' else ' no' end, ', ' order by k.key collate "C")
            from unnest(array['payout_candidates', 'declared_candidates', 'outgoing_candidates', 'refund_candidates', 'bill_candidates', 'expected_candidates',
                              'supplier_credit_candidates', 'waiting_bills', 'pair_candidates', 'return_candidates']) k(key)
           cross join lateral (select count(*) as n from read r where jsonb_array_length(r.line -> k.key) > 1) f);
end;
$$;

select is(pg_temp.lists(1), 'bill_candidates yes, declared_candidates yes, expected_candidates yes, outgoing_candidates yes, pair_candidates yes, '
  'payout_candidates yes, refund_candidates yes, return_candidates yes, supplier_credit_candidates yes, waiting_bills yes',
  'the owner reads movements with several candidates of every kind');
select is(pg_temp.differs(1), '', 'each movement has the candidates found for it alone, in the same order: the owner');
select is(pg_temp.differs(2), '', 'and so for a person who takes payouts and pays no bill');
select is(pg_temp.differs(3), '', 'and so for a person who pays bills and takes no payout');
select is(pg_temp.lists(2), 'bill_candidates no, declared_candidates yes, expected_candidates no, outgoing_candidates yes, pair_candidates no, '
  'payout_candidates yes, refund_candidates no, return_candidates no, supplier_credit_candidates no, waiting_bills no',
  'who pays no bill reads no refund, no pair and no returned payment');
select is(pg_temp.lists(3), 'bill_candidates yes, declared_candidates no, expected_candidates no, outgoing_candidates yes, pair_candidates no, '
  'payout_candidates no, refund_candidates yes, return_candidates yes, supplier_credit_candidates yes, waiting_bills yes',
  'who takes no payout reads no payout, no declared payment and no pair');
select is((select string_agg(l.transaction_id, ' ') from public.bank_statement_lines l
            where l.workspace_id = pg_temp.i('ws') and public.bank_line_status(l) is distinct from pg_temp.status_before(l)), null,
  'every movement stands where it stood');
select is((select string_agg(l.transaction_id, ' ') from public.bank_statement_lines l
            where l.workspace_id = pg_temp.i('ws') and public.bank_line_returnable(l) is distinct from pg_temp.returnable_before(l)), null,
  'and may come back when it could');
select is((select string_agg(c || a, ' ') from unnest(array['EUR', 'USD']) c cross join generate_series(1000, 9000, 1000) a
            where (select array_agg(x order by x) from public.bank_refund_offers(pg_temp.i('ws'), c, a) x)
                  is distinct from (select array_agg(x order by x) from pg_temp.offers_before(pg_temp.i('ws'), c, a) x)), null,
  'the refunds of one amount are the ones the command took before');

select * from finish();
rollback;
