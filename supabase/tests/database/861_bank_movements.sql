-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- #5206 PR 1 -- what entered and left each bank account, and what is still unexplained, by the bank's booking day
-- (kpi_bank_movements). One account in March: +500.00 matched, +120.00 open, -80.00 reconciled, -12.00 open and a
-- duplicate of -80.00 answer in 620.00, out 92.00, unexplained in 120.00 and out 12.00. In April the same account
-- has a line to review (unexplained, counted), a recorded customer payment (reported apart) and a set-aside fee
-- (reported apart). A second account in EUR and a third in CHF are answered each on its own, never added; each
-- account says the first and last day its statements cover. Refused: a member without the bank right, a reader of
-- the bank without the figures' rights (DKO08), a stranger and an assistant's token (42501), the space whose
-- flag is off (0A000), months that are not months (DKB02). anon may not call it. The registry names the three
-- figures.
begin;
select plan(27);

create or replace function pg_temp.seed() returns void language plpgsql as $seed$
declare
  u_o uuid := '00000000-0000-4000-8000-0000086100a1';
  u_a uuid := '00000000-0000-4000-8000-0000086100a2';
  u_b uuid := '00000000-0000-4000-8000-0000086100a3';
  u_c uuid := '00000000-0000-4000-8000-0000086100a4';
  u_x uuid := '00000000-0000-4000-8000-0000086100a5';
  ws uuid; ws2 uuid; m_o uuid; m_a uuid; m_b uuid; m_c uuid; r uuid;
  st_mar uuid; st_apr uuid; st_de uuid; st_ch uuid;
  inv uuid; credit uuid; led_matched uuid; led_recorded uuid; closure uuid;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password,
                          email_confirmed_at, created_at, updated_at)
  select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
         'bank-figures-' || u || '@deskilo.test', '', now(), now(), now()
    from unnest(array[u_o, u_a, u_b, u_c, u_x]) u;
  -- The flag and every parent on (moneyTab > invoicing > bankImport).
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Bank figures', 'FR', 'EUR', 'Europe/Paris', u_o,
          '{"moneyTab": true, "invoicing": true, "bankImport": true, "customRoles": true}'::jsonb)
  returning id into ws;
  -- Another space, the flag off.
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Paper figures', 'FR', 'EUR', 'Europe/Paris', u_x,
          '{"moneyTab": true, "invoicing": true, "bankImport": false}'::jsonb)
  returning id into ws2;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (ws, u_o, true, true, 'active', '2026-01-01'), (ws, u_a, false, false, 'active', '2026-01-01'),
         (ws, u_b, false, false, 'active', '2026-01-01'), (ws, u_c, false, false, 'active', '2026-01-01'),
         (ws2, u_x, true, true, 'active', '2026-01-01');
  select id into m_o from public.members where workspace_id = ws and user_id = u_o;
  select id into m_a from public.members where workspace_id = ws and user_id = u_a;
  select id into m_b from public.members where workspace_id = ws and user_id = u_b;
  select id into m_c from public.members where workspace_id = ws and user_id = u_c;
  -- An analyst who may not read the bank, and a biller who reads the bank but not the figures.
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (ws, 'analyst', array['viewAnalytics']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (ws, r, m_a);
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (ws, 'biller', array['issueInvoices']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (ws, r, m_b);

  -- The customer's invoice, its 500.00 payment matched in full, a 40.00 payment recorded with no invoice yet, and a
  -- credit note of 80.00 paid back.
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents,
                               currency, member_name, workspace_name, issuer_name, signature)
  values (ws, m_c, m_o, 'BF-1', 'Invoice 1', '[]'::jsonb, 50000, 'EUR', 'Customer', 'Bank figures', 'Owner', 'sig')
  returning id into inv;
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents,
                               currency, member_name, workspace_name, issuer_name, signature)
  values (ws, m_c, m_o, 'BF-CN-1', 'Credit 1', '[]'::jsonb, -8000, 'EUR', 'Customer', 'Bank figures', 'Owner', 'sig')
  returning id into credit;
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution)
  values (ws, inv, 50000, 'exact');
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period,
                                     occurred_on)
  values (ws, m_c, 'credit', 'payment', 50000, 'transfer', '2026-03', '2026-03-05') returning id into led_matched;
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period,
                                     occurred_on)
  values (ws, m_c, 'credit', 'payment', 4000, 'transfer', '2026-04', '2026-04-08') returning id into led_recorded;
  insert into public.invoice_match_payments (workspace_id, invoice_id, payment_ledger_id, amount_cents, resolution)
  values (ws, inv, led_matched, 50000, 'exact');

  -- The account's statements of March and April; a second account in EUR and a third in CHF, March only.
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (ws, 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('a', 64), '2026-03-01', '2026-03-31')
  returning id into st_mar;
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (ws, 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('b', 64), '2026-04-01', '2026-04-30')
  returning id into st_apr;
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (ws, 'camt053', 'DE89370400440532013000', 'EUR', repeat('c', 64), '2026-03-01', '2026-03-31')
  returning id into st_de;
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (ws, 'camt053', 'CH9300762011623852957', 'CHF', repeat('d', 64), '2026-03-10', '2026-03-31')
  returning id into st_ch;

  -- March: 1 +500.00 (matched), 2 +120.00 (open), 3 -80.00 (the credit note paid back), 4 -12.00 (open),
  -- 5 -80.00 (a duplicate).
  insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date,
                                           amount_cents, currency, transaction_id, line_hash)
  select st_mar, ws, 'FR7630006000011234567890189', n, ('2026-03-1' || n)::date, ('2026-03-1' || n)::date,
         case n when 1 then 50000 when 2 then 12000 when 3 then -8000 when 4 then -1200 else -8000 end,
         'EUR', 'TM' || n, lpad(n::text, 64, '1')
    from generate_series(1, 5) n;
  update public.bank_statement_lines set payment_ledger_id = led_matched where statement_id = st_mar and position = 1;
  update public.bank_statement_lines set invoice_id = credit where statement_id = st_mar and position = 3;
  update public.bank_statement_lines set state = 'duplicate' where statement_id = st_mar and position = 5;
  -- April: 1 +30.00 to review, 2 +40.00 recorded with no invoice, 3 -5.00 a bank fee set aside.
  insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date,
                                           amount_cents, currency, transaction_id, line_hash)
  select st_apr, ws, 'FR7630006000011234567890189', n, ('2026-04-0' || n)::date, ('2026-04-0' || n)::date,
         case n when 1 then 3000 when 2 then 4000 else -500 end, 'EUR', 'TA' || n, lpad(n::text, 64, '2')
    from generate_series(1, 3) n;
  update public.bank_statement_lines
     set state = 'review',
         resembles_line_id = (select id from public.bank_statement_lines where statement_id = st_mar and position = 2)
   where statement_id = st_apr and position = 1;
  update public.bank_statement_lines set payment_ledger_id = led_recorded where statement_id = st_apr and position = 2;
  insert into public.bank_line_closures (workspace_id, line_id, ending, kind, note, request_id, actor_member_id)
  select ws, l.id, 'set_aside', 'bank_fee', '', gen_random_uuid(), m_o
    from public.bank_statement_lines l where l.statement_id = st_apr and l.position = 3
  returning id into closure;
  update public.bank_statement_lines set state = 'set_aside', closure_id = closure
   where statement_id = st_apr and position = 3;
  -- The other accounts: +100.00 EUR and +200.00 CHF, both open.
  insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date,
                                           amount_cents, currency, transaction_id, line_hash)
  values (st_de, ws, 'DE89370400440532013000', 1, '2026-03-20', '2026-03-20', 10000, 'EUR', 'TD1', repeat('3', 64)),
         (st_ch, ws, 'CH9300762011623852957', 1, '2026-03-20', '2026-03-20', 20000, 'CHF', 'TC1', repeat('4', 64));

  perform set_config('bf.ws', ws::text, false);
  perform set_config('bf.ws2', ws2::text, false);
  perform set_config('bf.owner', u_o::text, false);
  perform set_config('bf.analyst', u_a::text, false);
  perform set_config('bf.biller', u_b::text, false);
  perform set_config('bf.stranger', u_x::text, false);
end
$seed$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- The figure of p_ws as p_who, or {"refused": sqlstate}.
create or replace function pg_temp.kpi(p_who text, p_from text, p_to text, p_ws text default 'ws',
                                       p_delegated boolean default false)
returns jsonb language plpgsql as $j$
declare v jsonb;
begin
  perform set_config('request.jwt.claims',
    (jsonb_build_object('sub', current_setting('bf.' || p_who), 'role', 'authenticated')
     || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text, true);
  execute format('select public.kpi_bank_movements(%L, %L, %L)', current_setting('bf.' || p_ws), p_from, p_to)
    into v;
  return v;
exception when others then
  return jsonb_build_object('refused', sqlstate, 'message', sqlerrm);
end
$j$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- One account's whole-period answer.
create or replace function pg_temp.acct(p_answer jsonb, p_account text) returns jsonb language sql as $a$
  select a from jsonb_array_elements(p_answer -> 'accounts') a where a ->> 'account' = p_account
$a$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $do$ begin perform pg_temp.seed(); end $do$;

set local role authenticated;
select set_config('t.mar', pg_temp.kpi('owner', '2026-03', '2026-03')::text, true);
select set_config('t.apr', pg_temp.kpi('owner', '2026-04', '2026-04')::text, true);
select set_config('t.both', pg_temp.kpi('owner', '2026-03', '2026-04')::text, true);
select set_config('t.fr', pg_temp.acct(current_setting('t.mar')::jsonb, 'FR7630006000011234567890189')::text, true);
select set_config('t.fr_apr', pg_temp.acct(current_setting('t.apr')::jsonb, 'FR7630006000011234567890189')::text, true);

-- March: the issue's fixture.
select is(current_setting('t.fr')::jsonb ->> 'in_minor', '62000', 'in: 500.00 matched and 120.00 open');
select is(current_setting('t.fr')::jsonb ->> 'out_minor', '9200', 'out: 80.00 reconciled and 12.00 open, the duplicate not');
select is(current_setting('t.fr')::jsonb ->> 'unexplained_in_minor', '12000', 'unexplained in: the open 120.00');
select is(current_setting('t.fr')::jsonb ->> 'unexplained_out_minor', '1200', 'unexplained out: the open 12.00');
select is((current_setting('t.fr')::jsonb ->> 'lines')::int, 4, 'four lines counted, the duplicate left out');
select is(current_setting('t.fr')::jsonb ->> 'currency', 'EUR', 'in the account''s currency');

-- April: a line to review, a recorded payment, a set-aside fee.
select is(current_setting('t.fr_apr')::jsonb ->> 'in_minor', '7000', 'in: 30.00 to review and 40.00 recorded');
select is(current_setting('t.fr_apr')::jsonb ->> 'unexplained_in_minor', '3000', 'a line to review is unexplained and counted');
select is(current_setting('t.fr_apr')::jsonb ->> 'recorded_in_minor', '4000', 'a recorded payment is reported apart');
select is(current_setting('t.fr_apr')::jsonb ->> 'out_minor', '500', 'out: the fee');
select is(current_setting('t.fr_apr')::jsonb ->> 'set_aside_out_minor', '500', 'a set-aside line is reported apart');
select is(current_setting('t.fr_apr')::jsonb ->> 'unexplained_out_minor', '0', 'a set-aside line is not unexplained');

-- Two accounts and two currencies are never added; the months of one account are.
select is(jsonb_array_length(current_setting('t.mar')::jsonb -> 'accounts'), 3, 'March: three accounts, each on its own');
select is(pg_temp.acct(current_setting('t.mar')::jsonb, 'DE89370400440532013000') ->> 'in_minor', '10000',
  'the second EUR account keeps its own 100.00');
select is((pg_temp.acct(current_setting('t.mar')::jsonb, 'CH9300762011623852957') ->> 'currency',
           pg_temp.acct(current_setting('t.mar')::jsonb, 'CH9300762011623852957') ->> 'in_minor'),
  ('CHF'::text, '20000'::text), 'the CHF account keeps its own currency and amount');
select ok(not (current_setting('t.mar')::jsonb ? 'in_minor'), 'no total across accounts or currencies');
select is(jsonb_array_length(current_setting('t.apr')::jsonb -> 'accounts'), 1,
  'April: only the account whose statements reach into it');
select is(pg_temp.acct(current_setting('t.both')::jsonb, 'FR7630006000011234567890189') ->> 'in_minor', '69000',
  'March and April of one account are summed');
select is(jsonb_array_length(current_setting('t.both')::jsonb -> 'months'), 4,
  'by month of booking: two months of the first account, one of each other');

-- What the statements cover.
select is((current_setting('t.fr')::jsonb ->> 'first_day', current_setting('t.fr')::jsonb ->> 'last_day'),
  ('2026-03-01'::text, '2026-04-30'::text), 'the first and last day the account''s statements cover');

-- Refusals.
select is(pg_temp.kpi('analyst', '2026-03', '2026-03') ->> 'refused', '42501', 'a member without the bank right');
select is(pg_temp.kpi('biller', '2026-03', '2026-03') ->> 'refused', 'DKO08', 'a reader of the bank without the figures'' rights');
select is(pg_temp.kpi('stranger', '2026-03', '2026-03') ->> 'refused', '42501', 'a stranger');
select is(pg_temp.kpi('owner', '2026-03', '2026-03', 'ws', true) ->> 'refused', '42501', 'an assistant''s token');
select is(pg_temp.kpi('stranger', '2026-03', '2026-03', 'ws2') ->> 'refused', '0A000', 'the space whose flag is off');
select is(pg_temp.kpi('owner', '2026-13', '2026-03') ->> 'refused', 'DKB02', 'months that are not months');
reset role;

select ok(not has_function_privilege('anon', 'public.kpi_bank_movements(uuid, text, text)', 'execute')
          and public.kpi_registry() ?& array['cash.bank_inflows', 'cash.bank_outflows', 'cash.bank_unallocated'],
  'anon may not call it, and the registry names the three figures');

select * from finish();
rollback;
