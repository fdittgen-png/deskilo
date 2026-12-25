-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- One movement of the bank pays invoices of several customers (allocate_bank_line_v1): 245.00 of a card terminal are
-- 160.00, 75.00 and 10.00 of three customers. One request writes one credit per customer, of exactly that customer's
-- parts; the first stands on the line as ever, the others in bank_line_receipts. Undoing the 10.00 takes that credit
-- back and leaves the 10.00 on the movement, free for a fourth customer. What the parts leave over is nobody's credit.
-- More than the movement writes nothing. A request for one customer writes what it wrote before. A movement recorded
-- whole for one customer refuses another (DKB04) until that payment is taken back; then it can be spread. Closed
-- periods (DKB06), parts that await their approval and are refused, a credit moved to another customer, the bank's day
-- in the postings of every part, the counts of the statement, another business and a reader (42501).
begin;
select plan(89);

create or replace function pg_temp.seed() returns void language plpgsql as $seed$
declare
  u uuid[] := array(select ('00000000-0000-4000-8000-0000137500a' || n)::uuid from generate_series(1, 8) n);
  ws uuid; other_ws uuid; m_o uuid; r uuid; st uuid; k record;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select x, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
         'bank-spread-' || x || '@deskilo.test', '', now(), now(), now() from unnest(u) x;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Bank spread', 'FR', 'EUR', 'Europe/Paris', u[1],
          '{"moneyTab": true, "invoicing": true, "bankImport": true, "customRoles": true, "standaloneInvoicing": true}'::jsonb)
  returning id into ws;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Next door', 'FR', 'EUR', 'Europe/Paris', u[8], '{"moneyTab": true, "invoicing": true, "bankImport": true}'::jsonb)
  returning id into other_ws;
  delete from public.validation_policies where workspace_id in (ws, other_ws);
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  select ws, u[n], n = 1, n = 1, 'active', '2026-01-01' from generate_series(1, 7) n;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (other_ws, u[8], true, true, 'active', '2026-01-01');
  select id into m_o from public.members where workspace_id = ws and user_id = u[1];
  insert into public.sites (workspace_id, name, legal_id, country_code, is_default) values (ws, 'Main', '98765432100011', 'FR', true)
  returning id into r;
  perform set_config('sp.site', r::text, false);
  insert into public.workspace_roles (workspace_id, key, permissions) values (ws, 'biller', array['issueInvoices']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id)
  select ws, r, id from public.members where workspace_id = ws and user_id = u[2];
  insert into public.workspace_roles (workspace_id, key, permissions) values (ws, 'reader', array['viewFinances']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id)
  select ws, r, id from public.members where workspace_id = ws and user_id = u[3];
  -- the customers are Ada, Ben, Cem and Dia: the first letter of an invoice says whose it is
  for k in select * from (values
      ('A1', 16000), ('B1', 7500), ('C1', 1000), ('D1', 1000), ('A2', 16000), ('B2', 7500), ('A3', 16000), ('B3', 9000),
      ('A4', 16000), ('A5', 10000), ('A6', 6000), ('B6', 4000), ('A7', 2000), ('B7', 1000), ('A8', 3000), ('B8', 2000),
      ('A9', 3000), ('AA', 2000), ('B9', 4000), ('AB', 1000), ('C2', 1000), ('C3', 500), ('AC', 2000), ('BC', 1000),
      ('AD', 3000), ('BD', 2000), ('CD', 1000)) x(number, cents)
  loop
    select id into r from public.members where workspace_id = ws and user_id = u[3 + strpos('ABCD', left(k.number, 1))];
    insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                                 member_name, workspace_name, issuer_name, signature, period, kind, source, service_date, due_on)
    values (ws, r, m_o, k.number, k.number, '[]'::jsonb, k.cents, 'EUR',
            (array['Ada', 'Ben', 'Cem', 'Dia'])[strpos('ABCD', left(k.number, 1))], 'Bank spread', 'Owner', 'sig',
            null, 'full', 'standalone', '2026-10-01', '2026-10-31')
    returning id into r;
    perform set_config('sp.' || k.number, r::text, false);
  end loop;
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (ws, 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('c', 64), '2026-10-01', '2026-10-31') returning id into st;
  for k in select * from (values
      (1, 'cards', 24500), (2, 'rest', 24500), (3, 'over', 24500), (4, 'one', 24500), (5, 'whole', 10000),
      (6, 'closed', 3000), (7, 'wait', 5000), (8, 'two', 10000), (9, 'late', 3000), (10, 'kept', 6000)) x(n, key, cents)
  loop
    insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date,
                                             amount_cents, currency, transaction_id, reference, line_hash)
    values (st, ws, 'FR7630006000011234567890189', k.n, '2026-10-21', case when k.key in ('closed', 'late', 'kept') then '2026-09-15'::date else '2026-10-21' end,
            k.cents, 'EUR', 'SP' || k.n, 'RF' || k.n, lpad(k.n::text, 64, '7'))
    returning id into r;
    perform set_config('sp.line_' || k.key, r::text, false);
  end loop;
  perform set_config('sp.ws', ws::text, false);
  perform set_config('sp.st', st::text, false);
  perform set_config('sp.owner', u[1]::text, false);
  perform set_config('sp.biller', u[2]::text, false);
  perform set_config('sp.reader', u[3]::text, false);
  perform set_config('sp.payer', u[4]::text, false);
  perform set_config('sp.stranger', u[8]::text, false);
  for k in select id, user_id from public.members where workspace_id = ws and user_id = any (u[4:7]) loop
    perform set_config('sp.m_' || substr('ABCD', array_position(u, k.user_id) - 3, 1), k.id::text, false);
  end loop;
end
$seed$;

create or replace function pg_temp.v(p_key text) returns text language sql as $v$
  select current_setting('sp.' || p_key)
$v$;
create or replace function pg_temp.act(p_who text) returns void language plpgsql as $a$
begin
  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', current_setting('sp.' || p_who), 'role', 'authenticated')::text, true);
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
  select ('00000000-0000-4000-8000-0000137502' || lpad(p_n::text, 2, '0'))::uuid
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
-- The credits that carry the money of line p_line, "customer amount" each, the line's own first; a star on the line's own.
create or replace function pg_temp.receipts(p_line text) returns text language sql as $t$
  select coalesce(string_agg(x.who || ' ' || x.cents || x.star, ', ' order by x.star desc, x.cents desc), 'none') from (
    select (select k from unnest(array['A', 'B', 'C', 'D']) k where current_setting('sp.m_' || k)::uuid = le.member_id) as who,
           le.amount_cents as cents, case when le.id = l.payment_ledger_id then '*' else '' end as star
      from public.bank_statement_lines l
      join public.ledger_entries le on le.id = l.payment_ledger_id
        or le.id in (select r.payment_ledger_id from public.bank_line_receipts r where r.line_id = l.id)
     where l.id = pg_temp.v('line_' || p_line)::uuid) x
$t$;
-- What line p_line still has to give, as its reader reads it, and where the line stands.
create or replace function pg_temp.free(p_line text) returns text language sql as $t$
  select (x.l ->> 'left_on_line_cents') || ' ' || (x.l ->> 'status') from (select pg_temp.line('biller', p_line) as l) x
$t$;
-- Every row a split of line p_line wrote, without its ids: the credits, the parts and the line itself.
create or replace function pg_temp.rows_of(p_line text) returns text language sql as $t$
  select concat_ws(' | ',
    (select string_agg(concat_ws(',', le.kind, le.category, le.amount_cents, le.description, le.period, le.occurred_on, le.allocation_mode), ';')
       from public.ledger_entries le where le.id = l.payment_ledger_id),
    (select string_agg(concat_ws(',', i.number, p.amount_cents, p.resolution, p.note), ';')
       from public.invoice_match_payments p join public.invoices i on i.id = p.invoice_id where p.payment_ledger_id = l.payment_ledger_id),
    (select i.number from public.invoices i where i.id = l.invoice_id), l.state,
    (select count(*) from public.bank_line_receipts r where r.line_id = l.id))
    from public.bank_statement_lines l where l.id = pg_temp.v('line_' || p_line)::uuid
$t$;
-- p_who takes back or undoes "the" payment of line p_line, as an app that reads one invoice does.
create or replace function pg_temp.undo_line(p_line text, p_n int, p_who text default 'biller') returns jsonb language sql as $t$
  select pg_temp.as_json(p_who, format('select public.unmatch_bank_line_in_v1(%L, %L, %L)', pg_temp.v('line_' || p_line),
    'not theirs', pg_temp.req(p_n)))
$t$;
-- How many lines of the statement are still to do.
create or replace function pg_temp.to_do() returns int language sql as $t$
  select (x ->> 'open')::int from jsonb_array_elements(pg_temp.as_json('biller',
    format('select public.bank_statements_v1(%L)', pg_temp.v('ws')))) x
$t$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $s$ begin perform pg_temp.seed(); end $s$;

-- ── 245.00 over three customers in one request ──────────────────────────────
select is(pg_temp.to_do(), 10, 'ten movements are to do');
create temp table first_answer as
  select pg_temp.split('cards', pg_temp.parts('A1:16000:16000, B1:7500:7500, C1:1000:1000'), 1) as a;
select is((select a ->> 'status' from first_answer), 'matched', '245.00 are spread over three customers in one request');
select is(pg_temp.says('cards'), 'A1 16000/0, B1 7500/0, C1 1000/0 | 0', 'three invoices are paid and no credit is left');
select is(pg_temp.receipts('cards'), 'A 16000*, B 7500, C 1000', 'each customer has a payment of their own');
select is((select string_agg(distinct allocation_mode, ',') from public.ledger_entries where description = 'RF1'), 'explicit',
          'which no monthly invoice deducts by itself');
select is((select string_agg((x ->> 'number') || ' ' || (x ->> 'customer') || ' ' || (x ->> 'member_id' = pg_temp.v('m_' || left(x ->> 'number', 1))), ', '
                             order by x ->> 'number') from first_answer, jsonb_array_elements(a -> 'allocations') x),
          'A1 Ada true, B1 Ben true, C1 Cem true', 'the answer names the customer of each part');
select is(pg_temp.free('cards'), '0 matched', 'nothing is left on the movement');
select is(pg_temp.named('cards'), 'A1', 'an app that reads one invoice reads one the first payment pays');
create temp table before_replay as select pg_temp.written() as w;
select is(pg_temp.split('cards', pg_temp.parts('A1:16000:16000, B1:7500:7500, C1:1000:1000'), 1) - 'replayed',
          (select a - 'replayed' from first_answer), 'the same request answers its first answer');
select is(pg_temp.written(), (select w from before_replay), 'and writes nothing');
select is(pg_temp.split_refused('cards', pg_temp.parts('A1:16000:16000, B1:7500:7500'), 1), 'DKG30',
          'the same request id with other parts is refused');

-- the bank's day of every payment
select is((select string_agg(public.bank_line_facts(pg_temp.v('ws')::uuid, pg_temp.v(n)::uuid)::text, ' ')
             from unnest(array['A1', 'B1', 'C1']) n),
          (select string_agg('{"value_date": "2026-10-21", "bank_reference": "RF1"}', ' ') from generate_series(1, 3)),
          'each invoice names the day and the reference of the bank');
select is((select string_agg(i.number || ' ' || (r.facts ->> 'value_date') || ' ' || r.cents, ', ' order by i.number)
             from public.invoice_receipts(pg_temp.v('ws')::uuid, public.workspace_today(pg_temp.v('ws')::uuid) - 2, public.workspace_today(pg_temp.v('ws')::uuid) + 2) r
             join public.invoices i on i.id = r.invoice_id),
          'A1 2026-10-21 16000, B1 2026-10-21 7500, C1 2026-10-21 1000', 'and so does each payment the books receive');
do $s$ begin perform pg_temp.act('owner'); end $s$;
select is((select count(*)::int from jsonb_path_query(public.compute_postings(pg_temp.v('ws')::uuid, pg_temp.v('site')::uuid, public.workspace_today(pg_temp.v('ws')::uuid) - 2, public.workspace_today(pg_temp.v('ws')::uuid) + 2),
             'strict $.** ? (@.bank_reference == "RF1")')), 3, 'the postings carry it on all three');

-- ── the 10.00 undone and given to a fourth customer ─────────────────────────
create temp table first_undo as select pg_temp.undo('cards', 'C1', 2, 'not Cem') as a;
select is((select a ->> 'status' from first_undo), 'recorded', 'the 10.00 are undone');
select is((select (a ->> 'member_id' = pg_temp.v('m_C')) || ' ' || (a ->> 'amount_cents') || ' ' || (a ->> 'left_on_line_cents') from first_undo),
          'true 1000 1000', 'the answer names the customer, the amount and what is free on the movement');
select is(pg_temp.says('cards'), 'A1 16000/0, B1 7500/0 | 0', 'the other two stand and nobody has a credit');
select is(pg_temp.receipts('cards'), 'A 16000*, B 7500', 'the payment of the third is no payment of this movement any more');
select is((select string_agg((member_id::text = pg_temp.v('m_C')) || ' ' || amount_cents || ' ' || reason, ', ')
             from public.bank_line_payment_reversals where line_id = pg_temp.v('line_cards')::uuid),
          'true 1000 not Cem', 'it is taken back on record, with the reason');
select is((select sum(case kind when 'credit' then amount_cents else -amount_cents end)::int from public.ledger_entries
            where member_id = pg_temp.v('m_C')::uuid), 0, 'and the account of that customer is even');
select is(pg_temp.to_do(), 10, 'the movement is to do again');
delete from before_replay;
insert into before_replay select pg_temp.written();
select is(pg_temp.undo('cards', 'C1', 2, 'not Cem') - 'replayed', (select a - 'replayed' from first_undo), 'the same undoing answers its first answer');
select is(pg_temp.written(), (select w from before_replay), 'and writes nothing');
select is(pg_temp.split_refused('cards', pg_temp.parts('C3:500:500, D1:501:1000'), 3), 'DKB02', 'more than the 10.00 left is refused');
select is(pg_temp.split('cards', pg_temp.parts('D1:1000:1000'), 3) ->> 'status', 'matched', 'the 10.00 are given to a fourth customer');
select is(pg_temp.receipts('cards') || ' ' || pg_temp.free('cards'), 'A 16000*, B 7500, D 1000 0 matched', 'who has a payment of 10.00');
select is(pg_temp.to_do(), 9, 'and the movement is done');

-- an app that reads one invoice undoes the first payment only, and another one takes its place
select is(pg_temp.undo_line('cards', 4) ->> 'invoice_id', pg_temp.v('A1'), 'the older undoing acts on the first payment');
select is(pg_temp.receipts('cards') || ' ' || pg_temp.free('cards'), 'B 7500*, D 1000 16000 recorded', 'the next payment takes its place');
select is(pg_temp.named('cards'), 'B1', 'and the line names its invoice');
select is(pg_temp.undo('cards', 'B1', 5) ->> 'status', 'recorded', 'the second is undone');
select is(pg_temp.receipts('cards') || ' ' || pg_temp.free('cards'), 'D 1000* 23500 recorded', 'the third takes the place');
select is(pg_temp.undo('cards', 'D1', 6) ->> 'status', 'open', 'the last is undone: the movement is open');
select is(pg_temp.receipts('cards') || ' ' || pg_temp.free('cards') || coalesce(pg_temp.named('cards'), ' none'), 'none 24500 open none',
          'with its whole amount and no payment');

-- ── 235.00 of 245.00 ────────────────────────────────────────────────────────
select is(pg_temp.split('rest', pg_temp.parts('A2:16000:16000, B2:7500:7500'), 10) ->> 'status', 'recorded', '235.00 of 245.00 are spread');
select is(pg_temp.says('rest') || ' ' || pg_temp.free('rest'), 'A2 16000/0, B2 7500/0 | 0 1000 recorded', '10.00 stay on the movement, nobody''s credit');
select is(pg_temp.receipts('rest'), 'A 16000*, B 7500', 'each payment is exactly its parts');
select is(pg_temp.split('rest', pg_temp.parts('AB:1000:1000'), 11) ->> 'status', 'matched', 'a customer who is on it already takes the rest');
select is(pg_temp.receipts('rest'), 'A 16000*, B 7500, A 1000', 'as a further payment: the first is not changed');
select is(pg_temp.undo('rest', 'AB', 12) ->> 'left_on_line_cents', '1000', 'which is undone alone');

-- ── more than the movement ──────────────────────────────────────────────────
select is(pg_temp.split_refused('over', pg_temp.parts('A3:16000:16000, B3:9000:9000'), 20), 'DKB02', '250.00 of 245.00 are refused and nothing is written');
select is(pg_temp.receipts('over'), 'none', 'the movement carries no payment');
select is(pg_temp.split_refused('over', pg_temp.parts('A3:16000:16000, B3:8000:8500'), 20), 'DK409', 'an amount due that changed is refused');
select is(pg_temp.split_refused('over', pg_temp.parts('A3:16000:16000, B3:8000:9000'), 20, 'reader'), '42501', 'a reader is refused');
select is(pg_temp.split_refused('over', pg_temp.parts('A3:16000:16000, B3:8000:9000'), 20, 'stranger'), '42501', 'and another business');
select is(pg_temp.undo_refused('rest', 'B2', 21, 'mine', 'stranger'), '42501', 'which undoes nothing either');
select is(pg_temp.undo_line('rest', 21, 'stranger') ->> 'refused', '42501', 'nor by the older undoing');
select is(pg_temp.as_json('biller', format('select public.unmatch_bank_line_in_v1(%L, %L, %L)', gen_random_uuid(), 'x', pg_temp.req(21))) ->> 'refused',
          '42501', 'an unknown movement answers as one that may not be touched');

-- ── one customer: as before ─────────────────────────────────────────────────
select is(pg_temp.split('one', pg_temp.parts('A4:16000:16000'), 30) ->> 'status', 'recorded', 'one invoice of one customer');
select is(pg_temp.rows_of('one'),
          'credit,payment,24500,RF4,2026-10,2026-10-21,legacy | A4,16000,exact,RF4 | A4 | open | 0',
          'is written as it was: one credit of the whole movement and no further row');
select is(pg_temp.says('one') || ' ' || pg_temp.free('one'), 'A4 16000/0 | 8500 0 recorded', 'what is left is that customer''s credit, not the movement''s');
select is(pg_temp.undo('one', 'A4', 31) ->> 'status', 'recorded', 'its undoing');
select is(pg_temp.receipts('one') || ' ' || pg_temp.says('one'), 'A 24500* nothing | 24500', 'leaves the credit, as before');

-- ── a whole credit of A refuses B, is taken back, then the movement is spread ─
select is(pg_temp.match('whole', 'A5', 'exact'), 'matched', '100.00 are matched to A');
select is(pg_temp.split_refused('whole', pg_temp.parts('B6:4000:4000'), 40), 'DKB04', 'B is refused');
select matches(pg_temp.split('whole', pg_temp.parts('B6:4000:4000'), 40) ->> 'message', 'take it back first', 'and the words say what to do');
select is(pg_temp.undo('whole', 'A5', 41) ->> 'status', 'recorded', 'the invoice of A is undone');
select is(pg_temp.split_refused('whole', pg_temp.parts('A6:6000:6000, B6:4000:4000'), 42), 'DKB04', 'the payment is still A''s');
select is(pg_temp.undo_line('whole', 42) ->> 'status', 'open', 'a payment a match made is taken back');
select is(pg_temp.receipts('whole') || ' ' || pg_temp.free('whole'), 'none 10000 open', 'and the full amount is free');
select is((select payment_ledger_id is not null from public.bank_line_payment_reversals where request_id = pg_temp.req(42)), true, 'on record');
delete from before_replay;
insert into before_replay select pg_temp.written();
select is(pg_temp.undo_line('whole', 42) ->> 'status', 'open', 'the same request answers again');
select is(pg_temp.written(), (select w from before_replay), 'and writes nothing');
select is(pg_temp.undo_line('over', 42) ->> 'refused', 'DKG30', 'its request id is nobody else''s');
select is(pg_temp.split('whole', pg_temp.parts('A6:6000:6000, B6:4000:4000'), 43) ->> 'status', 'matched', 'then the movement is spread');

-- ── two invoices of one customer among the parts ────────────────────────────
select is(pg_temp.split('two', pg_temp.parts('A9:3000:3000, AA:2000:2000, B9:4000:4000'), 50) ->> 'status', 'recorded', 'two invoices of A and one of B');
select is(pg_temp.receipts('two'), 'A 5000*, B 4000', 'A has one payment for both');
select is(pg_temp.undo('two', 'AA', 51) ->> 'credit_left_cents', '2000', 'one of the two undone stays with A, whose payment pays the other');
select is(pg_temp.split('two', pg_temp.parts('AB:1000:1000'), 52) ->> 'credit_left_cents', '1000', 'a further part of A is paid from it first');
select is(pg_temp.receipts('two') || ' ' || pg_temp.free('two'), 'A 5000*, B 4000 1000 recorded', 'and no further payment is made');

-- ── a closed period ─────────────────────────────────────────────────────────
select is(pg_temp.split('closed', pg_temp.parts('A7:2000:2000, B7:1000:1000'), 60) ->> 'status', 'matched', 'a movement of September is spread');
insert into public.book_periods (workspace_id, period_from, period_to, reason)
values (pg_temp.v('ws')::uuid, '2026-09-01', '2026-09-30', 'owner');
select is(pg_temp.undo_refused('closed', 'B7', 61), 'DKB06', 'once September is closed no payment of it is taken back');

-- ── parts that await their approval ─────────────────────────────────────────
insert into public.validation_policies (workspace_id, event_type) values (pg_temp.v('ws')::uuid, 'invoice_payment');
select is(pg_temp.split('wait', pg_temp.parts('A8:3000:3000, B8:2000:2000'), 70) ->> 'status', 'pending', 'with a rule the parts await their approval');
select is(pg_temp.split_refused('wait', pg_temp.parts('C2:1000:1000'), 71), 'DKB01', 'and the movement takes no further part');
do $s$
declare
  a uuid := (select event_id from public.invoice_match_payments where invoice_id = pg_temp.v('A8')::uuid);
  b uuid := (select event_id from public.invoice_match_payments where invoice_id = pg_temp.v('B8')::uuid);
begin
  perform pg_temp.act('owner');
  perform public.respond_to_event(a, true);
  perform public.respond_to_event(b, false);
end
$s$;
select is(pg_temp.receipts('wait') || ' ' || pg_temp.free('wait'), 'A 3000* 2000 recorded', 'approved stands; refused is taken back and free on the movement');

-- ── a part refused once its period is closed stays that customer's credit, and can be moved ─
delete from public.book_periods where workspace_id = pg_temp.v('ws')::uuid;
select is(pg_temp.split('late', pg_temp.parts('AC:2000:2000, BC:1000:1000'), 80) ->> 'status', 'pending', 'a movement of September awaits its approval');
insert into public.book_periods (workspace_id, period_from, period_to, reason)
values (pg_temp.v('ws')::uuid, '2026-09-01', '2026-09-30', 'owner');
do $s$
declare
  v uuid := (select event_id from public.invoice_match_payments where invoice_id = pg_temp.v('BC')::uuid);
begin
  perform pg_temp.act('owner');
  perform public.respond_to_event(v, false);
end
$s$;
select is(pg_temp.receipts('late') || ' ' || pg_temp.free('late'), 'A 2000*, B 1000 0 pending', 'refused in a closed period it stays a credit of B');
delete from public.book_periods where workspace_id = pg_temp.v('ws')::uuid;
select is(pg_temp.as_json('biller', format('select public.move_payment_credit_v1(%L, %L, %L, %L)',
            (select payment_ledger_id from public.bank_line_receipts where line_id = pg_temp.v('line_late')::uuid), pg_temp.v('m_D'), 'Dia paid', pg_temp.req(81))) ->> 'replayed',
          'false', 'the credit is moved to D');
select is(pg_temp.receipts('late') || ' ' || pg_temp.free('late'), 'A 2000*, D 1000 0 pending', 'and the movement names the payment of D');

-- ── a payment that pays nothing for another reason stays when a different part goes ─
select is(pg_temp.split('kept', pg_temp.parts('AD:3000:3000, BD:2000:2000, CD:1000:1000'), 90) ->> 'status', 'pending', 'three customers share a movement of September');
do $s$
declare
  a uuid := (select event_id from public.invoice_match_payments where invoice_id = pg_temp.v('AD')::uuid);
  b uuid := (select event_id from public.invoice_match_payments where invoice_id = pg_temp.v('BD')::uuid);
  c uuid := (select event_id from public.invoice_match_payments where invoice_id = pg_temp.v('CD')::uuid);
begin
  perform pg_temp.act('owner');
  perform public.respond_to_event(a, true);
  perform public.respond_to_event(b, true);
  insert into public.book_periods (workspace_id, period_from, period_to, reason)
  values (pg_temp.v('ws')::uuid, '2026-09-01', '2026-09-30', 'owner');
  perform public.respond_to_event(c, false);
  delete from public.book_periods where workspace_id = pg_temp.v('ws')::uuid;
end
$s$;
select is(pg_temp.receipts('kept') || ' ' || pg_temp.free('kept'), 'A 3000*, B 2000, C 1000 0 recorded', 'that of the third stayed a credit: its period was closed');
select is(pg_temp.undo('kept', 'BD', 91) ->> 'left_on_line_cents', '2000', 'the part of the second is undone');
select is(pg_temp.receipts('kept') || ' ' || pg_temp.free('kept'), 'A 3000*, C 1000 2000 recorded', 'its payment is taken back, the credit of the third stands');
select is(pg_temp.as_json('biller', format('select public.move_payment_credit_v1(%L, %L, %L, %L)',
            (select payment_ledger_id from public.bank_line_receipts where line_id = pg_temp.v('line_kept')::uuid), pg_temp.v('m_D'), 'Dia paid', pg_temp.req(92))) ->> 'replayed',
          'false', 'the credit is moved to a fourth customer');
select is(pg_temp.split('kept', pg_temp.parts('BD:2000:2000'), 93) ->> 'status', 'pending', 'the second takes a part again');
do $s$
declare
  b uuid := (select event_id from public.invoice_match_payments where invoice_id = pg_temp.v('BD')::uuid);
begin
  perform pg_temp.act('owner');
  perform public.respond_to_event(b, false);
end
$s$;
select is(pg_temp.receipts('kept') || ' ' || pg_temp.free('kept'), 'A 3000*, D 1000 2000 recorded', 'which is not approved: its payment goes, the moved credit stands');
select is(pg_temp.undo_line('kept', 94) ->> 'invoice_id', pg_temp.v('AD'), 'the older undoing takes the first part');
select is(pg_temp.receipts('kept') || ' ' || pg_temp.free('kept'), 'D 1000* 5000 recorded', 'and leaves the moved credit, which takes the first place');
select ok(not has_table_privilege('authenticated', 'public.bank_line_receipts', 'insert')
          and not has_table_privilege('authenticated', 'public.bank_line_receipts', 'update')
          and not has_table_privilege('authenticated', 'public.bank_line_receipts', 'delete')
          and not has_table_privilege('anon', 'public.bank_line_receipts', 'select')
          and not has_function_privilege('authenticated', 'public.bank_line_take_back(uuid, uuid, uuid, uuid, text, uuid)', 'execute'),
          'no app writes the payments of a movement, or calls what takes one back');

select * from finish();
rollback;
