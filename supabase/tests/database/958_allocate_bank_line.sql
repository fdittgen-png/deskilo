-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- A receipt is split over several invoices in one command (allocate_bank_line_v1) and each part is undone alone
-- (unallocate_bank_line_v1). 150.00 pay A (100.00) and B (50.00) in one step, or B from the credit an earlier match of
-- 100.00 left; two invoices in full; a rest that stays credit and is used later; a part paid from the receipt and from a
-- credit made from it. One receipt is one ledger credit. The same request answers its first answer and writes nothing.
-- Undoing B keeps A and writes one record; the line then names an invoice it still pays, or none, and the undoing of the
-- whole line goes on from there. Each refusal writes nothing: an amount due that changed (DK409), another customer,
-- another currency, more than is left (a credit of another transfer is not counted), more than is due, an invoice twice,
-- no part, a part of zero or less (DKB02), a request id used for something else (DKG30), a match or a credit that awaits
-- its approval, a line set aside (DKB01), a credit note's match and a declared part (DKB04), a plain member and a reader
-- (42501). With a rule for payments the parts await their approval. The helpers are nobody's.
begin;
select plan(80);

create or replace function pg_temp.seed() returns void language plpgsql as $seed$
declare
  u_o uuid := '00000000-0000-4000-8000-0000095800a1';
  u_b uuid := '00000000-0000-4000-8000-0000095800a2';
  u_r uuid := '00000000-0000-4000-8000-0000095800a3';
  u_p uuid := '00000000-0000-4000-8000-0000095800a4';
  u_q uuid := '00000000-0000-4000-8000-0000095800a5';
  ws uuid; m_o uuid; m_p uuid; m_q uuid; r uuid; st uuid; k record;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password,
                          email_confirmed_at, created_at, updated_at)
  select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
         'bank-split-' || u || '@deskilo.test', '', now(), now(), now()
    from unnest(array[u_o, u_b, u_r, u_p, u_q]) u;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Bank split', 'FR', 'EUR', 'Europe/Paris', u_o,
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
  -- The invoices, without a month: no credit is deducted on them. The last one is another customer's.
  for k in select * from (values
      ('A', 10000), ('B', 5000), ('C', 10000), ('D', 5000), ('E', 8000), ('F', 9000), ('G', 5000), ('H', 6000), ('K', 9000),
      ('L', 5000), ('S', 10000), ('W1', 10000), ('W2', 3000), ('W3', 2000), ('X', 4000), ('Y', 6000), ('D1', 7000),
      ('D2', 5000), ('OTHER', 5000)) x(number, cents)
  loop
    insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                                 member_name, workspace_name, issuer_name, signature, period, kind, source,
                                 service_date, due_on)
    values (ws, case when k.number = 'OTHER' then m_q else m_p end, m_o, k.number, k.number, '[]'::jsonb, k.cents, 'EUR', 'Payer', 'Bank split', 'Owner', 'sig',
            null, 'full', 'standalone', '2026-10-01', '2026-10-31')
    returning id into r;
    perform set_config('bs.' || k.number, r::text, false);
  end loop;
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (ws, 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('b', 64), '2026-10-01', '2026-10-31')
  returning id into st;
  for k in select * from (values
      (1, 'split', 15000), (2, 'matched', 15000), (3, 'rest', 20000), (4, 'mixed', 15000), (5, 'small', 3000),
      (6, 'stale', 10000), (7, 'wait', 15000), (8, 'rule', 10000), (9, 'out', -5000), (10, 'aside', 5000),
      (11, 'twin', 5000), (12, 'usd', 5000), (13, 'declared', 12000), (14, 'refused', 9000)) x(n, key, cents)
  loop
    insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date,
                                             amount_cents, currency, transaction_id, reference, line_hash)
    values (st, ws, 'FR7630006000011234567890189', k.n, '2026-10-21', '2026-10-21', k.cents, case k.key when 'usd' then 'USD' else 'EUR' end, 'BS' || k.n,
            'RF' || k.n, lpad(k.n::text, 64, '7'))
    returning id into r;
    perform set_config('bs.line_' || k.key, r::text, false);
  end loop;
  perform set_config('bs.ws', ws::text, false);
  perform set_config('bs.st', st::text, false);
  perform set_config('bs.m_o', m_o::text, false);
  perform set_config('bs.m_p', m_p::text, false);
  perform set_config('bs.m_q', m_q::text, false);
  perform set_config('bs.owner', u_o::text, false);
  perform set_config('bs.biller', u_b::text, false);
  perform set_config('bs.reader', u_r::text, false);
  perform set_config('bs.payer', u_p::text, false);
end
$seed$;

create or replace function pg_temp.v(p_key text) returns text language sql as $v$
  select current_setting('bs.' || p_key)
$v$;
create or replace function pg_temp.act(p_who text) returns void language plpgsql as $a$
begin
  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', current_setting('bs.' || p_who), 'role', 'authenticated')::text, true);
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
-- The parts "number:amount:due, ..." as the command takes them; without a due amount the one the server answers now.
create or replace function pg_temp.parts(p_parts text) returns jsonb language sql as $t$
  select jsonb_agg(jsonb_build_object('invoice_id', i.id, 'amount_cents', split_part(x, ':', 2)::bigint,
           'due_cents', coalesce(nullif(split_part(x, ':', 3), '')::bigint, public.invoice_still_due_cents(i.id))) order by n)
    from regexp_split_to_table(p_parts, ', ') with ordinality a(x, n)
    join public.invoices i on i.id = pg_temp.v(split_part(x, ':', 1))::uuid
$t$;
-- Request id number p_n of this file.
create or replace function pg_temp.req(p_n int) returns uuid language sql as $t$
  select ('00000000-0000-4000-8000-0000095802' || lpad(p_n::text, 2, '0'))::uuid
$t$;
-- p_who splits line p_line over p_parts under request p_n: the server's answer.
create or replace function pg_temp.split(p_line text, p_parts jsonb, p_n int, p_who text default 'biller', p_note text default '')
returns jsonb language sql as $t$
  select pg_temp.as_json(p_who, format('select public.allocate_bank_line_v1(%L, %L::jsonb, %L, %L)', pg_temp.v('line_' || p_line),
    p_parts, p_note, pg_temp.req(p_n)))
$t$;
-- p_who undoes what line p_line paid on invoice p_invoice under request p_n: the server's answer.
create or replace function pg_temp.undo(p_line text, p_invoice text, p_n int, p_reason text default 'wrong invoice',
                                        p_who text default 'biller')
returns jsonb language sql as $t$
  select pg_temp.as_json(p_who, format('select public.unallocate_bank_line_v1(%L, %L, %L, %L)', pg_temp.v('line_' || p_line),
    pg_temp.v(p_invoice), p_reason, pg_temp.req(p_n)))
$t$;
-- Everything a split or an undoing may write, in one text.
create or replace function pg_temp.written() returns text language sql as $t$
  select concat_ws(' ',
    (select count(*) from public.ledger_entries where workspace_id = pg_temp.v('ws')::uuid),
    (select count(*) || ':' || coalesce(sum(paid_cents), 0) from public.invoice_matches where workspace_id = pg_temp.v('ws')::uuid),
    (select count(*) || ':' || coalesce(sum(amount_cents), 0) from public.invoice_match_payments
      where workspace_id = pg_temp.v('ws')::uuid),
    (select count(*) from public.events where workspace_id = pg_temp.v('ws')::uuid),
    (select count(*) from public.bank_line_unmatches where workspace_id = pg_temp.v('ws')::uuid),
    (select count(*) from public.purchase_requests where workspace_id = pg_temp.v('ws')::uuid),
    (select md5(string_agg(concat_ws(',', id, payment_ledger_id, invoice_id, state, matched_at), ';' order by id))
       from public.bank_statement_lines where workspace_id = pg_temp.v('ws')::uuid))
$t$;
-- The code p_sql is refused with as p_who, and whether anything was written all the same.
create or replace function pg_temp.refused(p_sql text, p_who text default 'biller') returns text language plpgsql as $t$
declare
  v_before text := pg_temp.written();
  v jsonb := pg_temp.as_json(p_who, p_sql);
begin
  return coalesce(v ->> 'refused', 'not refused') || case when pg_temp.written() = v_before then '' else ', but written' end;
end
$t$;
-- The code a split is refused with.
create or replace function pg_temp.split_refused(p_line text, p_parts jsonb, p_n int, p_who text default 'biller')
returns text language sql as $t$
  select pg_temp.refused(format('select public.allocate_bank_line_v1(%L, %L::jsonb, %L, %L)', pg_temp.v('line_' || p_line),
    p_parts, 'note', pg_temp.req(p_n)), p_who)
$t$;
-- The code an undoing is refused with.
create or replace function pg_temp.undo_refused(p_line text, p_invoice text, p_n int, p_reason text default 'wrong invoice',
                                                p_who text default 'biller')
returns text language sql as $t$
  select pg_temp.refused(format('select public.unallocate_bank_line_v1(%L, %L, %L, %L)', pg_temp.v('line_' || p_line),
    pg_temp.v(p_invoice), p_reason, pg_temp.req(p_n)), p_who)
$t$;
-- The biller matches p_line whole to p_invoice, as an app of the last release does.
create or replace function pg_temp.match(p_line text, p_invoice text, p_resolution text) returns text language sql as $t$
  select coalesce(a ->> 'refused', a ->> 'status')
    from pg_temp.as_json('biller', format('select public.match_bank_line_v1(%L, %L, %L, %L)',
      pg_temp.v('line_' || p_line), pg_temp.v(p_invoice), p_resolution, 'note')) a
$t$;
-- The number of the invoice line p_line names, for an app that reads one.
create or replace function pg_temp.named(p_line text) returns text language sql as $t$
  select i.number from public.bank_statement_lines l left join public.invoices i on i.id = l.invoice_id
   where l.id = pg_temp.v('line_' || p_line)::uuid
$t$;
-- The ledger credits the money of line p_line is, whatever paid from it.
create or replace function pg_temp.credits(p_line text) returns int language sql as $t$
  select count(*)::int from public.ledger_entries
   where workspace_id = pg_temp.v('ws')::uuid and kind = 'credit'
     and description = (select reference from public.bank_statement_lines where id = pg_temp.v('line_' || p_line)::uuid)
$t$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $s$ begin perform pg_temp.seed(); end $s$;

-- ── 150.00 over A and B in one step ─────────────────────────────────────────
create temp table first_answer as select pg_temp.split('split', pg_temp.parts('A:10000:10000, B:5000:5000'), 1) as a;
select is((select a ->> 'status' from first_answer), 'matched', '150.00 are split over A and B in one command');
select is(pg_temp.says('split'), 'A 10000/0, B 5000/0 | 0', 'the line answers A 100.00, B 50.00 and no credit');
select is(pg_temp.credits('split'), 1, 'one receipt is one ledger credit');
select is((select string_agg(distinct x ->> 'member_id', ',') from first_answer, jsonb_array_elements(a -> 'allocations') x),
          pg_temp.v('m_p'), 'the answer names the customer of each part');
select is(pg_temp.line('biller', 'split') #>> '{allocations,1,member_id}', pg_temp.v('m_p'), 'and so does the line');
select is(pg_temp.named('split'), 'B', 'an app that reads one invoice reads the last one');

-- the same request again
create temp table before_replay as select pg_temp.written() as w;
select is(pg_temp.split('split', pg_temp.parts('A:10000:10000, B:5000:5000'), 1) - 'replayed',
          (select a - 'replayed' from first_answer), 'the same request answers its first answer');
select is(pg_temp.written(), (select w from before_replay), 'and writes nothing');
select is(pg_temp.split_refused('split', pg_temp.parts('A:9000:10000, B:5000:5000'), 1), 'DKG30',
          'the same request id with another amount is refused');
select is(pg_temp.split_refused('rest', pg_temp.parts('A:10000:10000, B:5000:5000'), 1), 'DKG30', 'and so is another line');

-- ── B undone, A stands ──────────────────────────────────────────────────────
create temp table first_undo as select pg_temp.undo('split', 'B', 2) as a;
select is((select a ->> 'status' from first_undo), 'recorded', 'B is undone: 50.00 of the receipt are free again');
select is((select (a ->> 'member_id') || ' ' || (a ->> 'amount_cents') from first_undo), pg_temp.v('m_p') || ' 5000',
          'the answer names the customer of the part and its amount');
select is(pg_temp.says('split'), 'A 10000/0 | 5000', 'the line answers A alone and 50.00 of credit');
select is((select count(*)::int from public.bank_line_unmatches where line_id = pg_temp.v('line_split')::uuid), 1,
          'one record of the undoing is kept');
select is(pg_temp.named('split'), 'A', 'an app that reads one invoice now reads A');
select is((select matched_by_member_id from public.bank_statement_lines where id = pg_temp.v('line_split')::uuid),
          (select id from public.members where user_id = pg_temp.v('biller')::uuid), 'matched by whoever matched A');
delete from before_replay;
insert into before_replay select pg_temp.written();
select is(pg_temp.undo('split', 'B', 2) - 'replayed', (select a - 'replayed' from first_undo),
          'the same undoing answers its first answer');
select is(pg_temp.written(), (select w from before_replay), 'and writes nothing');
select is(pg_temp.undo_refused('split', 'A', 2), 'DKG30', 'the same request id for another part is refused');
select is(pg_temp.undo_refused('split', 'A', 1), 'DKG30', 'and so is the request id of the split');
select is(pg_temp.undo_refused('split', 'B', 3), 'DKB01', 'a part undone is not undone again');
select is(pg_temp.undo_refused('split', 'A', 3, ' '), 'DKB02', 'an undoing says why');
select is(pg_temp.as_json('biller', format('select public.unmatch_bank_line_in_v1(%L, %L, %L)', pg_temp.v('line_split'),
            'wrong invoice', pg_temp.req(4))) ->> 'invoice_id', pg_temp.v('A'), 'the undoing of the line then undoes A');
select is(pg_temp.says('split') || coalesce(pg_temp.named('split'), ' none'), 'nothing | 15000 none',
          'the receipt is credit whole and the line names no invoice');
select is(pg_temp.undo_refused('split', 'A', 4), 'DKG30', 'its request id is not taken for a part either');

-- ── from an existing match of 100.00 ────────────────────────────────────────
select is(pg_temp.match('matched', 'C', 'over_credit_note'), 'matched', '150.00 are matched on C with a credit note of 50.00');
create temp table entries as select count(*) as n from public.ledger_entries where workspace_id = pg_temp.v('ws')::uuid;
select is(pg_temp.split('matched', pg_temp.parts('D:5000:5000'), 5) ->> 'status', 'matched', 'the 50.00 left are given to D');
select is(pg_temp.says('matched'), 'C 10000/0, D 5000/0 | 0', 'the line answers C 100.00, D 50.00 and no credit');
select is((select count(*) from public.ledger_entries where workspace_id = pg_temp.v('ws')::uuid), (select n from entries),
          'no further ledger credit is made');
select is(pg_temp.named('matched'), 'C', 'an app that reads one invoice goes on reading C');
select is(pg_temp.undo_refused('matched', 'C', 6), 'DKB04', 'a match that made a credit note is not undone here');
select is(pg_temp.undo('matched', 'D', 6) ->> 'status', 'matched', 'D is undone alone');
select is(pg_temp.says('matched') || ' ' || pg_temp.named('matched'), 'C 10000/0 | 5000 C', 'C stands and its credit is free again');

-- ── a rest that stays credit, and is used later ─────────────────────────────
select is(pg_temp.split('rest', pg_temp.parts('E:8000:8000'), 7) ->> 'status', 'recorded', 'a receipt of 200.00 pays E, 80.00');
select is(pg_temp.says('rest') || ', ' || pg_temp.credits('rest'), 'E 8000/0 | 12000, 1',
          'the rest stays on the receipt: no credit note is made');
select is(pg_temp.split('rest', pg_temp.parts('F:4000:9000'), 8) ->> 'credit_left_cents', '8000', '40.00 of it pay F in part');
select is(pg_temp.says('rest'), 'E 8000/0, F 4000/5000 | 8000', 'F still owes 50.00 and 80.00 are left');
select is((select note from public.invoice_match_payments where invoice_id = pg_temp.v('F')::uuid), 'RF3',
          'a part payment without a note carries the bank''s own reference');
select is(pg_temp.split_refused('rest', pg_temp.parts('F:1000:5000'), 9), 'DKB02', 'a receipt pays an invoice once');

-- ── one part from the receipt and from a credit made from it ────────────────
do $s$
begin
  perform pg_temp.split('mixed', pg_temp.parts('G:5000:5000'), 10);
  perform pg_temp.match('mixed', 'H', 'over_credit_note');
  perform pg_temp.undo('mixed', 'G', 11);
end
$s$;
select is(pg_temp.says('mixed'), 'H 6000/0 | 9000', '50.00 are free on the receipt and 40.00 on the credit made from it');
select is(pg_temp.split('mixed', pg_temp.parts('K:9000:9000'), 12) ->> 'status', 'matched', 'both together pay K, 90.00');
select is(pg_temp.says('mixed'), 'H 6000/0, K 5000/0, K 4000/0 | 0', 'the receipt pays first, then the credit');
select is(pg_temp.undo('mixed', 'K', 13) ->> 'amount_cents', '9000', 'undoing K undoes all this receipt paid on it');
select is(pg_temp.says('mixed') || ', ' || (select count(*) from public.bank_line_unmatches
                                             where invoice_id = pg_temp.v('K')::uuid), 'H 6000/0 | 9000, 2',
          'the money is free where it was, and each payment undone has its record');

-- ── refused, and nothing written ────────────────────────────────────────────
select is(pg_temp.split_refused('small', pg_temp.parts('L:5000:5000'), 20), 'DKB02',
          'the customer''s credit of another transfer is not counted: more than is left is refused');
select is(pg_temp.split_refused('refused', pg_temp.parts('L:5001:5000'), 20), 'DKB02', 'more than is due is refused');
select is(pg_temp.split_refused('refused', pg_temp.parts('L:5000:5000, OTHER:1000:5000'), 20), 'DKB02',
          'the invoice of another customer is refused beside the first');
select is(pg_temp.split_refused('rest', pg_temp.parts('OTHER:1000:5000'), 20), 'DKB02',
          'and on a receipt already recorded as a customer''s');
select is(pg_temp.split_refused('usd', pg_temp.parts('L:5000:5000'), 20), 'DKB02', 'another currency is refused');
select is(pg_temp.split_refused('refused', pg_temp.parts('L:1000:5000, L:2000:5000'), 20), 'DKB02', 'an invoice twice is refused');
select is(pg_temp.split_refused('refused', '[]'::jsonb, 20), 'DKB02', 'no part is refused');
select is(pg_temp.split_refused('refused', pg_temp.parts('L:0:5000'), 20), 'DKB02', 'a part of zero is refused');
select is(pg_temp.split_refused('refused', pg_temp.parts('L:-100:5000'), 20), 'DKB02', 'a part below zero is refused');
select is(pg_temp.split_refused('refused', '[{"invoice_id": "L", "amount_cents": 1, "due_cents": 1}]'::jsonb, 20), 'DKB02',
          'a part that names no invoice is refused');
select is(pg_temp.split_refused('refused', '{}'::jsonb, 20), 'DKB02', 'parts that are no list are refused');
select is(pg_temp.refused(format('select public.allocate_bank_line_v1(%L, %L::jsonb, %L, null)', pg_temp.v('line_refused'),
            pg_temp.parts('L:5000:5000'), 'note')), 'DKB02', 'a request id is required');
select is(pg_temp.refused(format('select public.unallocate_bank_line_v1(%L, %L, %L, null)', pg_temp.v('line_rest'),
            pg_temp.v('E'), 'why')), 'DKB02', 'and to undo a part too');
select is(pg_temp.split_refused('out', pg_temp.parts('L:5000:5000'), 20), 'DKB02', 'money out is refused');
select is(pg_temp.undo_refused('out', 'L', 20), 'DKB02', 'and has no part to undo');
do $s$
begin
  perform pg_temp.as_json('owner', format('select public.set_aside_bank_line_v1(%L, %L, %L, %L)', pg_temp.v('line_aside'),
    'other', 'not ours', pg_temp.req(21)));
  update public.bank_statement_lines set state = 'duplicate' where id = pg_temp.v('line_twin')::uuid;
end
$s$;
select is((select state from public.bank_statement_lines where id = pg_temp.v('line_aside')::uuid), 'set_aside', 'a line is set aside');
select is(pg_temp.split_refused('aside', pg_temp.parts('L:5000:5000'), 20), 'DKB01', 'it is reopened first');
select is(pg_temp.split_refused('twin', pg_temp.parts('L:5000:5000'), 20), 'DKB02', 'a duplicate settles nothing');

-- ── two people on one invoice ───────────────────────────────────────────────
-- Both saw 100.00 due on S; the first gives it 60.00.
select is(pg_temp.split('refused', pg_temp.parts('S:6000:10000'), 22) ->> 'status', 'recorded', 'the first of two pays S in part');
select is(pg_temp.split_refused('stale', pg_temp.parts('S:4000:10000'), 23), 'DK409',
          'the second is refused, although 40.00 would fit: the amount due is not the one that was seen');
select is(pg_temp.split('stale', pg_temp.parts('S:4000:4000'), 23) ->> 'credit_left_cents', '6000',
          'after a new look the same request id is free for the right figure');

-- ── who may ─────────────────────────────────────────────────────────────────
select is(pg_temp.split_refused('small', pg_temp.parts('L:3000:5000'), 24, 'payer'), '42501', 'a plain member splits no receipt');
select is(pg_temp.split_refused('small', pg_temp.parts('L:3000:5000'), 24, 'reader'), '42501', 'nor does a reader of the finances');
select is(pg_temp.undo_refused('rest', 'E', 24, 'why', 'payer'), '42501', 'a plain member undoes no part');
select is(pg_temp.undo_refused('rest', 'E', 24, 'why', 'reader'), '42501', 'nor does a reader of the finances');
select is(pg_temp.refused(format('select public.allocate_bank_line_v1(%L, %L::jsonb, %L, %L)', pg_temp.req(99),
            pg_temp.parts('L:3000:5000'), 'note', pg_temp.req(24))), '42501', 'an unknown line reads as one the caller may not act on');
select ok(not has_function_privilege('anon', 'public.allocate_bank_line_v1(uuid, jsonb, text, uuid)', 'execute')
          and not has_function_privilege('anon', 'public.unallocate_bank_line_v1(uuid, uuid, text, uuid)', 'execute'),
          'nobody signed out runs the commands');
select ok(not has_function_privilege('authenticated', 'public.bank_receipt_credits(uuid)', 'execute')
          and not has_function_privilege('anon', 'public.bank_receipt_credits(uuid)', 'execute')
          and not has_function_privilege('authenticated',
            'public.bank_line_unmatch_part(uuid, uuid, public.bank_statement_lines, uuid, uuid, text, uuid)', 'execute')
          and not has_function_privilege('anon',
            'public.bank_line_unmatch_part(uuid, uuid, public.bank_statement_lines, uuid, uuid, text, uuid)', 'execute'),
          'the helpers are nobody''s');

-- ── a declared payment ──────────────────────────────────────────────────────
do $s$
begin
  perform pg_temp.act('payer');
  perform public.record_standalone_payment_v1(pg_temp.v('ws')::uuid, pg_temp.v('m_p')::uuid, 12000, 'one transfer',
    'bank_transfer', public.workspace_today(pg_temp.v('ws')::uuid) - 2,
    array[pg_temp.v('D1')::uuid, pg_temp.v('D2')::uuid], pg_temp.req(30));
  perform pg_temp.act('owner');
  perform public.respond_to_event((select id from public.events
                                    where payload ->> 'request_id' = pg_temp.req(30)::text), true);
  perform pg_temp.as_json('biller', format('select public.attach_bank_line_payment_v1(%L, %L, %L)', pg_temp.v('line_declared'),
    (select l.id from public.ledger_entries l join public.events e on e.id = l.event_id
      where e.payload ->> 'request_id' = pg_temp.req(30)::text), pg_temp.req(31)));
end
$s$;
select is(pg_temp.undo_refused('declared', 'D1', 32), 'DKB04', 'a part the customer declared is not undone from the line');

-- ── with a rule for payments ────────────────────────────────────────────────
select is(pg_temp.match('wait', 'W1', 'over_credit_note'), 'matched', 'before the rule, W1 leaves a credit of 50.00');
insert into public.validation_policies (workspace_id, event_type) values (pg_temp.v('ws')::uuid, 'invoice_payment');
do $s$
begin
  perform pg_temp.act('biller');
  perform public.match_invoice(pg_temp.v('W2')::uuid, (select credit_ledger_id from public.invoice_match_payments
    where invoice_id = pg_temp.v('W1')::uuid), 'over_credit_note', 'note');
end
$s$;
select is(pg_temp.split_refused('wait', pg_temp.parts('W3:2000:2000'), 40), 'DKB01',
          'the credit of a match that awaits its approval pays nothing');
select is(pg_temp.split('rule', pg_temp.parts('X:4000:4000, Y:5000:6000'), 41) ->> 'status', 'pending',
          'with the rule a split awaits its approval');
select is(pg_temp.says('rule'), 'X 4000/0 pending, Y 5000/1000 pending | 1000', 'each part is pending and holds its money');
select is(pg_temp.undo_refused('rule', 'X', 42), 'DKB01', 'a part that awaits its approval is rejected there, not undone here');
select is(pg_temp.split_refused('rule', pg_temp.parts('W3:1000:2000'), 42), 'DKB01', 'and the line takes no further part until then');
do $s$
declare
  v uuid;
begin
  perform pg_temp.act('owner');
  for v in select event_id from public.invoice_match_payments
            where invoice_id in (pg_temp.v('X')::uuid, pg_temp.v('Y')::uuid) order by invoice_id = pg_temp.v('Y')::uuid
  loop
    perform public.respond_to_event(v, v <> (select event_id from public.invoice_match_payments
                                              where invoice_id = pg_temp.v('Y')::uuid));
  end loop;
end
$s$;
select is(pg_temp.says('rule'), 'X 4000/0 | 6000', 'X approved stands; Y rejected is gone and its money is free');

select * from finish();
rollback;
