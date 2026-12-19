-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- #5136 checkpoint 4b -- the last two ends of a bank line and their undo (rows L6, L8 and L9 of "What a line can
-- become").
-- L6: money in is the arrival of a provider's payout (link_bank_line_payout_v1), by whoever matches (issueInvoices);
-- a payer of bills, a reader of the finances, an assistant's token are refused (42501), the space whose flag is off
-- for its own owner (0A000), an unknown line (DKN01). No request id, a payout of another amount, of another currency,
-- one that failed, a payout of another space, money out, a line to review are refused (DKB02); a request id used for
-- another line (DKG30); a payout that arrived by another line, a line no longer open (DKB01). The line reads 'payout'
-- and names it, no ledger entry and no posting is written, the same request answers the same, the statement's count
-- leaves it out, a match or a payment of it is refused (DKB01), and the candidates of a line are the payouts of its
-- amount and currency that arrived by no line, for whoever may say so.
-- L8: a line is set aside with a kind and a note (set_aside_bank_line_v1), by the right of its direction: money in by
-- the biller, money out by the payer (each refused the other way, 42501). An unknown kind, "other" without a note,
-- a duplicate are refused (DKB02). It reads 'set_aside' with its kind and note, nothing is booked.
-- L9: either is reopened with a reason (reopen_bank_line_v1): no reason (DKB02), a line not closed (DKB01); the line
-- is open again, the record stays, the same request answers the same, and the payout may arrive by another line.
-- The commands are not anon's.
begin;
select plan(45);

create or replace function pg_temp.seed() returns void language plpgsql as $seed$
declare
  u_o uuid := '00000000-0000-4000-8000-0000085700a1';
  u_b uuid := '00000000-0000-4000-8000-0000085700a2';
  u_p uuid := '00000000-0000-4000-8000-0000085700a3';
  u_r uuid := '00000000-0000-4000-8000-0000085700a4';
  u_x uuid := '00000000-0000-4000-8000-0000085700a6';
  ws uuid; ws2 uuid; m_b uuid; m_p uuid; m_r uuid;
  r uuid; st uuid; st2 uuid; i int;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password,
                          email_confirmed_at, created_at, updated_at)
  select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
         'bank-closes-' || u || '@deskilo.test', '', now(), now(), now()
    from unnest(array[u_o, u_b, u_p, u_r, u_x]) u;
  -- The flag and every parent on (moneyTab > invoicing > bankImport).
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Bank closes', 'FR', 'EUR', 'Europe/Paris', u_o,
          '{"moneyTab": true, "invoicing": true, "bankImport": true, "customRoles": true}'::jsonb)
  returning id into ws;
  -- Another space, the flag off.
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Paper closes', 'FR', 'EUR', 'Europe/Paris', u_x,
          '{"moneyTab": true, "invoicing": true, "bankImport": false}'::jsonb)
  returning id into ws2;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (ws, u_o, true, true, 'active', '2026-01-01'), (ws, u_b, false, false, 'active', '2026-01-01'),
         (ws, u_p, false, false, 'active', '2026-01-01'), (ws, u_r, false, false, 'active', '2026-01-01'),
         (ws2, u_x, true, true, 'active', '2026-01-01');
  select id into m_b from public.members where workspace_id = ws and user_id = u_b;
  select id into m_p from public.members where workspace_id = ws and user_id = u_p;
  select id into m_r from public.members where workspace_id = ws and user_id = u_r;
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (ws, 'biller', array['issueInvoices']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (ws, r, m_b);
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (ws, 'payer', array['recordOutgoingPayments', 'viewFinances']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (ws, r, m_p);
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (ws, 'reader', array['viewFinances']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (ws, r, m_r);
  -- The provider's payouts: P1 980.00 EUR paid, P2 980.00 EUR failed, P3 980.00 USD, P4 500.00 EUR, P5 in the
  -- other space.
  insert into public.provider_payouts (workspace_id, provider, payout_id, amount_cents, currency, arrival_date, status)
  values (ws, 'stripe', 'po_857_1', 98000, 'EUR', '2026-10-20', 'paid'),
         (ws, 'stripe', 'po_857_2', 98000, 'EUR', '2026-10-20', 'failed'),
         (ws, 'stripe', 'po_857_3', 98000, 'USD', '2026-10-20', 'paid'),
         (ws, 'mollie', 'po_857_4', 50000, 'EUR', '2026-10-19', 'paid'),
         (ws2, 'stripe', 'po_857_5', 98000, 'EUR', '2026-10-20', 'paid');
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (ws, 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('c', 64), '2026-10-01', '2026-10-31')
  returning id into st;
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (ws2, 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('d', 64), '2026-10-01', '2026-10-31')
  returning id into st2;
  -- L1 +980.00, L2 +980.00, L3 -12.50 (a bank fee), L4 a duplicate, L5 +40.00, L6 +500.00 to review.
  insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date,
                                           amount_cents, currency, transaction_id, reference, line_hash)
  select st, ws, 'FR7630006000011234567890189', n, '2026-10-21', '2026-10-21',
         case n when 1 then 98000 when 2 then 98000 when 3 then -1250 when 4 then 3000 when 5 then 4000
                else 50000 end,
         'EUR', 'TC' || n, 'RF' || n, lpad(n::text, 64, '5')
    from generate_series(1, 6) n;
  update public.bank_statement_lines set state = 'duplicate' where statement_id = st and position = 4;
  update public.bank_statement_lines
     set state = 'review',
         resembles_line_id = (select id from public.bank_statement_lines where statement_id = st and position = 5)
   where statement_id = st and position = 6;
  insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date,
                                           amount_cents, currency, transaction_id, reference, line_hash)
  values (st2, ws2, 'FR7630006000011234567890189', 1, '2026-10-21', '2026-10-21', 98000, 'EUR', 'TD1', '',
          repeat('4', 64));
  perform set_config('bc.ws', ws::text, false);
  perform set_config('bc.st', st::text, false);
  for i in 1..5 loop
    perform set_config('bc.p' || i, (select id from public.provider_payouts where payout_id = 'po_857_' || i)::text, false);
  end loop;
  for i in 1..6 loop
    perform set_config('bc.l' || i, (select id from public.bank_statement_lines where statement_id = st and position = i)::text, false);
  end loop;
  perform set_config('bc.lx', (select id from public.bank_statement_lines where statement_id = st2)::text, false);
  perform set_config('bc.owner', u_o::text, false);
  perform set_config('bc.biller', u_b::text, false);
  perform set_config('bc.payer', u_p::text, false);
  perform set_config('bc.reader', u_r::text, false);
  perform set_config('bc.stranger', u_x::text, false);
end
$seed$;
grant execute on all functions in schema pg_temp to authenticated, anon;

create or replace function pg_temp.v(p_key text) returns text language sql as $v$
  select current_setting('bc.' || p_key)
$v$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- p_sql's jsonb answer as p_who, or {"refused": sqlstate}.
create or replace function pg_temp.as_json(p_who text, p_sql text, p_delegated boolean default false)
returns jsonb language plpgsql as $j$
declare v jsonb;
begin
  perform set_config('request.jwt.claims',
    (jsonb_build_object('sub', current_setting('bc.' || p_who), 'role', 'authenticated')
     || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text, true);
  execute p_sql into v;
  return v;
exception when others then
  return jsonb_build_object('refused', sqlstate, 'message', sqlerrm);
end
$j$;
grant execute on all functions in schema pg_temp to authenticated, anon;

create or replace function pg_temp.link(p_who text, p_line text, p_payout text, p_request text,
                                        p_delegated boolean default false) returns jsonb
language sql as $t$
  select pg_temp.as_json(p_who, format('select public.link_bank_line_payout_v1(%L, %L, %L)',
    p_line, p_payout, p_request), p_delegated)
$t$;
create or replace function pg_temp.aside(p_who text, p_line text, p_kind text, p_note text, p_request text)
returns jsonb language sql as $t$
  select pg_temp.as_json(p_who, format('select public.set_aside_bank_line_v1(%L, %L, %L, %L)',
    p_line, p_kind, p_note, p_request))
$t$;
create or replace function pg_temp.reopen(p_who text, p_line text, p_reason text, p_request text) returns jsonb
language sql as $t$
  select pg_temp.as_json(p_who, format('select public.reopen_bank_line_v1(%L, %L, %L)', p_line, p_reason, p_request))
$t$;
-- One line of the statement as the reader returns it, read as p_who.
create or replace function pg_temp.line(p_who text, p_line text) returns jsonb
language sql as $t$
  select x from jsonb_array_elements(pg_temp.as_json(p_who, format('select public.bank_statement_lines_v1(%L)',
    current_setting('bc.st')))) x where x ->> 'id' = p_line
$t$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $s$ begin perform pg_temp.seed(); end $s$;

-- ── L6: the arrival of a provider's payout ──────────────────────────────────
select is(pg_temp.link('payer', pg_temp.v('l1'), pg_temp.v('p1'), '00000000-0000-4000-8000-0000085701a1') ->> 'refused',
          '42501', 'a payer of bills does not say a payout arrived');
select is(pg_temp.link('reader', pg_temp.v('l1'), pg_temp.v('p1'), '00000000-0000-4000-8000-0000085701a1') ->> 'refused',
          '42501', 'nor does a reader of the finances');
select is(pg_temp.link('owner', pg_temp.v('l1'), pg_temp.v('p1'), '00000000-0000-4000-8000-0000085701a1', true) ->> 'refused',
          '42501', 'an assistant''s token is refused');
select is(pg_temp.link('stranger', pg_temp.v('lx'), pg_temp.v('p5'), '00000000-0000-4000-8000-0000085701a1') ->> 'refused',
          '0A000', 'the space whose flag is off refuses its own owner');
select is(pg_temp.link('biller', '00000000-0000-4000-8000-000008579999', pg_temp.v('p1'), '00000000-0000-4000-8000-0000085701a1') ->> 'refused',
          'DKN01', 'an unknown line is refused');
select is(pg_temp.as_json('biller', format('select public.link_bank_line_payout_v1(%L, %L, null)',
            pg_temp.v('l1'), pg_temp.v('p1'))) ->> 'refused', 'DKB02', 'a request id is required');
select is(pg_temp.link('biller', pg_temp.v('l1'), pg_temp.v('p4'), '00000000-0000-4000-8000-0000085701a2') ->> 'refused',
          'DKB02', 'a payout of another amount is refused');
select is(pg_temp.link('biller', pg_temp.v('l1'), pg_temp.v('p3'), '00000000-0000-4000-8000-0000085701a3') ->> 'refused',
          'DKB02', 'a payout in another currency is refused');
select is(pg_temp.link('biller', pg_temp.v('l1'), pg_temp.v('p2'), '00000000-0000-4000-8000-0000085701a4') ->> 'refused',
          'DKB02', 'a payout that failed is refused');
select is(pg_temp.link('biller', pg_temp.v('l1'), pg_temp.v('p5'), '00000000-0000-4000-8000-0000085701a5') ->> 'refused',
          'DKB02', 'a payout of another space is unknown');
select is(pg_temp.link('biller', pg_temp.v('l3'), pg_temp.v('p1'), '00000000-0000-4000-8000-0000085701a6') ->> 'refused',
          'DKB02', 'money out is no payout''s arrival');
select is(pg_temp.link('biller', pg_temp.v('l6'), pg_temp.v('p4'), '00000000-0000-4000-8000-0000085701a7') ->> 'refused',
          'DKB02', 'a line to review is reviewed first');
select is(pg_temp.line('biller', pg_temp.v('l1')) #>> '{payout_candidates,0,id}', pg_temp.v('p1'),
          'the paid payout of the line''s amount and currency is its candidate');
select is(jsonb_array_length(pg_temp.line('biller', pg_temp.v('l1')) -> 'payout_candidates'), 1,
          'and the only one: not the failed one, not the dollars');
select is(jsonb_array_length(pg_temp.line('reader', pg_temp.v('l1')) -> 'payout_candidates'), 0,
          'a reader who may not say so sees no payout to link');
select is(pg_temp.link('biller', pg_temp.v('l1'), pg_temp.v('p1'), '00000000-0000-4000-8000-0000085701a8') ->> 'status',
          'payout', 'the biller says L1 is the payout''s arrival: it reads payout');
select is(pg_temp.line('reader', pg_temp.v('l1')) #>> '{payout,reference}', 'po_857_1', 'the line names the payout');
select is((select count(*)::int from public.ledger_entries where workspace_id = pg_temp.v('ws')::uuid), 0,
          'nothing is booked on anyone''s account');
select is((select status from public.provider_payouts where id = pg_temp.v('p1')::uuid), 'paid',
          'the provider''s payout is left as the provider reported it, so its posting is unchanged');
select is(pg_temp.link('biller', pg_temp.v('l1'), pg_temp.v('p1'), '00000000-0000-4000-8000-0000085701a8') ->> 'replayed',
          'true', 'the same request answers the same');
select is(pg_temp.link('biller', pg_temp.v('l2'), pg_temp.v('p1'), '00000000-0000-4000-8000-0000085701a8') ->> 'refused',
          'DKG30', 'a request id used for another line is refused');
select is(pg_temp.link('biller', pg_temp.v('l2'), pg_temp.v('p1'), '00000000-0000-4000-8000-0000085701a9') ->> 'refused',
          'DKB01', 'a payout that arrived by another line is refused');
select is(jsonb_array_length(pg_temp.line('biller', pg_temp.v('l2')) -> 'payout_candidates'), 0,
          'and is no candidate of another line');
select is(pg_temp.as_json('biller', format('select public.match_bank_line_v1(%L, %L, %L, %L)',
            pg_temp.v('l1'), '00000000-0000-4000-8000-000008579998', 'exact', '')) ->> 'refused',
          'DKB01', 'a payout''s arrival settles no invoice until it is reopened');
select is((select x ->> 'open' from jsonb_array_elements(pg_temp.as_json('reader',
            format('select public.bank_statements_v1(%L)', pg_temp.v('ws')))) x), '4',
          'the statement''s count leaves the payout''s arrival out');

-- ── L8: set aside ───────────────────────────────────────────────────────────
select is(pg_temp.aside('biller', pg_temp.v('l3'), 'bank_fee', '', '00000000-0000-4000-8000-0000085702a1') ->> 'refused',
          '42501', 'money out is not the biller''s to set aside');
select is(pg_temp.aside('payer', pg_temp.v('l5'), 'private', '', '00000000-0000-4000-8000-0000085702a1') ->> 'refused',
          '42501', 'money in is not the payer''s to set aside');
select is(pg_temp.aside('payer', pg_temp.v('l3'), 'salary', '', '00000000-0000-4000-8000-0000085702a1') ->> 'refused',
          'DKB02', 'an unknown kind is refused');
select is(pg_temp.aside('payer', pg_temp.v('l3'), 'other', '  ', '00000000-0000-4000-8000-0000085702a1') ->> 'refused',
          'DKB02', '"other" needs a note');
select is(pg_temp.aside('biller', pg_temp.v('l4'), 'other', 'twice', '00000000-0000-4000-8000-0000085702a2') ->> 'refused',
          'DKB02', 'a duplicate is already decided');
select is(pg_temp.aside('payer', pg_temp.v('l3'), 'bank_fee', 'October fee', '00000000-0000-4000-8000-0000085702a3') ->> 'status',
          'set_aside', 'the payer sets the bank fee aside: it reads set aside');
select is(pg_temp.line('reader', pg_temp.v('l3')) -> 'set_aside', '{"kind": "bank_fee", "note": "October fee"}'::jsonb,
          'with its kind and its note');
select is(pg_temp.aside('payer', pg_temp.v('l3'), 'bank_fee', 'October fee', '00000000-0000-4000-8000-0000085702a3') ->> 'replayed',
          'true', 'the same request answers the same');
select is(pg_temp.aside('biller', pg_temp.v('l5'), 'private', '', '00000000-0000-4000-8000-0000085702a4') ->> 'status',
          'set_aside', 'the biller sets money in aside');
select is(pg_temp.as_json('biller', format('select public.take_bank_line_payment_v1(%L, %L, %L)',
            pg_temp.v('l5'), '00000000-0000-4000-8000-000008579997', '00000000-0000-4000-8000-0000085702a5')) ->> 'refused',
          'DKB01', 'a line set aside is nobody''s payment until it is reopened');
select is(pg_temp.aside('biller', pg_temp.v('l5'), 'tax', '', '00000000-0000-4000-8000-0000085702a6') ->> 'refused',
          'DKB01', 'a line set aside is not set aside again');

-- ── L9: reopened with a reason ──────────────────────────────────────────────
select is(pg_temp.reopen('biller', pg_temp.v('l1'), ' ', '00000000-0000-4000-8000-0000085703a1') ->> 'refused',
          'DKB02', 'reopening needs a reason');
select is(pg_temp.reopen('biller', pg_temp.v('l2'), 'why', '00000000-0000-4000-8000-0000085703a1') ->> 'refused',
          'DKB01', 'a line that is not closed is not reopened');
select is(pg_temp.reopen('biller', pg_temp.v('l1'), 'another payout', '00000000-0000-4000-8000-0000085703a2') ->> 'status',
          'open', 'the payout''s arrival is undone: the line is open again');
select is((select reason from public.bank_line_reopenings where line_id = pg_temp.v('l1')::uuid), 'another payout',
          'the reason stays on record');
select is(pg_temp.reopen('biller', pg_temp.v('l1'), 'another payout', '00000000-0000-4000-8000-0000085703a2') ->> 'replayed',
          'true', 'the same request answers the same');
select is(pg_temp.link('biller', pg_temp.v('l2'), pg_temp.v('p1'), '00000000-0000-4000-8000-0000085701b1') ->> 'status',
          'payout', 'the payout now arrives by another line');
select is(pg_temp.reopen('biller', pg_temp.v('l3'), 'not a fee', '00000000-0000-4000-8000-0000085703a3') ->> 'refused',
          '42501', 'money out is reopened by its payer only');
select is(pg_temp.reopen('payer', pg_temp.v('l3'), 'not a fee', '00000000-0000-4000-8000-0000085703a3') ->> 'status',
          'open', 'the payer reopens the line set aside');
select ok(not has_function_privilege('anon', 'public.link_bank_line_payout_v1(uuid, uuid, uuid)', 'execute')
          and not has_function_privilege('anon', 'public.set_aside_bank_line_v1(uuid, text, text, uuid)', 'execute')
          and not has_function_privilege('anon', 'public.reopen_bank_line_v1(uuid, text, uuid)', 'execute'),
          'the commands are not anon''s');

select * from finish();
rollback;
