-- SPDX-License-Identifier: AGPL-3.0-or-later
--
-- A credit note is paid back in parts, and each movement out of the bank pays one of them. A credit note of 100.00, of
-- which 40.00 are paid back: a movement of 40.00 is offered that part, names it, and 60.00 stay to pay back. The rest is
-- offered to a second movement once it is recorded. Two parts of one amount are two offers. The undo frees its own part.
-- An app that sends the credit note alone gets the one free part of the amount and a refusal where there are two. The
-- entry of the bank account carries, per part, the amount and the day of its own movement. Another business and a person
-- without the right are refused.
begin;
create extension if not exists pgtap with schema extensions;
select plan(36);

-- A business with an owner, a payer of bills and a reader, a second business with its owner, four credit notes and
-- nine movements out; the ids stand in the settings bp.*.
create or replace function pg_temp.seed() returns void language plpgsql as $seed$
declare
  u uuid[] := array(select ('00000000-0000-4000-8000-0000097700a' || n)::uuid from generate_series(1, 5) n);
  ws uuid; other uuid; m_o uuid; m_c uuid; r uuid; st uuid; st2 uuid; n int; k text;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select x, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'parts-' || x || '@deskilo.test', '',
         now(), now(), now() from unnest(u) x;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Refund parts', 'FR', 'EUR', 'Europe/Paris', u[1],
          '{"moneyTab": true, "invoicing": true, "bankImport": true, "customRoles": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "accountingBook": true}'::jsonb)
  returning id into ws;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Other', 'FR', 'EUR', 'Europe/Paris', u[5], '{"moneyTab": true, "invoicing": true, "bankImport": true}'::jsonb)
  returning id into other;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  select ws, u[x], x = 1, x = 1, 'active', timestamptz '2026-01-01' from generate_series(1, 4) x
  union all select other, u[5], true, true, 'active', '2026-01-01';
  select id into m_o from public.members where workspace_id = ws and user_id = u[1];
  select id into m_c from public.members where workspace_id = ws and user_id = u[4];
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (ws, 'payer', array['recordOutgoingPayments', 'viewFinances']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id)
  select ws, r, id from public.members where workspace_id = ws and user_id = u[2];
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (ws, 'reader', array['viewFinances']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id)
  select ws, r, id from public.members where workspace_id = ws and user_id = u[3];
  if not exists (select 1 from public.sites where workspace_id = ws and is_default) then
    insert into public.sites (workspace_id, name, country_code, is_default) values (ws, 'House', 'FR', true);
  end if;
  insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                               member_name, workspace_name, issuer_name, signature, issued_at)
  select ws, m_c, m_o, 'CN-' || x, 'Credit', '[]'::jsonb, -10000, 'EUR', 'Customer', 'Refund parts', 'Owner', 'sig',
         '2026-10-01 10:00+00' from generate_series(1, 4) x;
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (ws, 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('7', 64), '2026-10-01', '2026-10-31') returning id into st;
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (other, 'camt053', 'FR7630006000011234567890190', 'EUR', repeat('9', 64), '2026-10-01', '2026-10-31') returning id into st2;
  -- L1 -40.00, L2 -60.00, L3 to L5 -25.00, L6 -100.00, L7 -40.00, L8 -60.00, L9 -40.00 of the other business.
  insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date,
                                           amount_cents, currency, transaction_id, reference, line_hash)
  select case x when 9 then st2 else st end, case x when 9 then other else ws end, 'FR7630006000011234567890189', x,
         date '2026-10-20' + x, date '2026-10-20' + x, (array[-4000, -6000, -2500, -2500, -2500, -10000, -4000, -6000, -4000])[x],
         'EUR', 'TP' || x, 'RP' || x, lpad(x::text, 64, '7') from generate_series(1, 9) x;
  perform set_config('bp.ws', ws::text, false), set_config('bp.st', st::text, false), set_config('bp.m_c', m_c::text, false);
  for n in 1..9 loop
    perform set_config('bp.l' || n, (select id::text from public.bank_statement_lines
                                      where workspace_id in (ws, other) and position = n), false);
  end loop;
  for n in 1..4 loop
    perform set_config('bp.cn' || n, (select id::text from public.invoices where workspace_id = ws and number = 'CN-' || n), false);
  end loop;
  n := 0;
  foreach k in array array['owner', 'payer', 'reader', 'customer', 'stranger'] loop
    n := n + 1;
    perform set_config('bp.' || k, u[n]::text, false);
  end loop;
end
$seed$;

create or replace function pg_temp.v(p_key text) returns text language sql as $v$ select current_setting('bp.' || p_key) $v$;
-- Records and approves one part of a credit note; its id is kept as bp.<key>.
create or replace function pg_temp.part(p_key text, p_note text, p_cents int, p_day text, p_way text default 'transfer')
returns void language plpgsql as $p$
declare v uuid;
begin
  insert into public.credit_note_refunds (workspace_id, invoice_id, member_id, amount_cents, paid_at, way, status, by_name)
  values (pg_temp.v('ws')::uuid, pg_temp.v(p_note)::uuid, pg_temp.v('m_c')::uuid, p_cents, (p_day || ' 10:00+00')::timestamptz,
          p_way, 'pending', 'Owner') returning id into v;
  perform public.credit_note_refund_apply(v);
  perform set_config('bp.' || p_key, v::text, false);
end
$p$;
-- p_sql's jsonb answer as p_who, or {"refused": sqlstate}.
create or replace function pg_temp.as_json(p_who text, p_sql text) returns jsonb language plpgsql as $j$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.v(p_who), 'role', 'authenticated')::text, true);
  execute p_sql into v;
  return v;
exception when others then
  return jsonb_build_object('refused', sqlstate, 'message', sqlerrm);
end
$j$;
-- The movement p_line pays the part p_part of p_note; the app of the last release sends no part.
create or replace function pg_temp.pay(p_who text, p_line text, p_note text, p_req int, p_part text default null)
returns jsonb language sql as $t$
  select pg_temp.as_json(p_who, format('select public.%s(p_line_id => %L, p_invoice_id => %L, p_request_id => %L%s)',
    case when p_part is null then 'reconcile_bank_line_refund_v1' else 'reconcile_bank_line_refund_part_v1' end, pg_temp.v(p_line), pg_temp.v(p_note), '00000000-0000-4000-8000-' || lpad((97700000 + p_req)::text, 12, '0'),
    case when p_part is not null then format(', p_refund_id => %L', pg_temp.v(p_part)) else '' end))
$t$;
create or replace function pg_temp.undo(p_line text, p_req int) returns jsonb language sql as $t$
  select pg_temp.as_json('payer', format('select public.unreconcile_bank_line_refund_v1(%L, %L, %L)', pg_temp.v(p_line),
    'another transfer', '00000000-0000-4000-8000-' || lpad((97700000 + p_req)::text, 12, '0')))
$t$;
create or replace function pg_temp.line(p_line text, p_who text default 'payer') returns jsonb language sql as $t$
  select x from jsonb_array_elements(pg_temp.as_json(p_who, format('select public.bank_statement_lines_v1(%L)', pg_temp.v('st')))) x
   where x ->> 'id' = pg_temp.v(p_line)
$t$;
-- What a movement is offered: the credit note, the name of the part (by its settings key) and the amount.
create or replace function pg_temp.offers(p_line text) returns text language sql as $t$
  select coalesce(string_agg(concat_ws(' ', c ->> 'number', coalesce((select k from unnest(array['p40', 'p60', 'a25', 'b25', 'kept', 'p4a', 'p4b']) k
           where current_setting('bp.' || k, true) = c ->> 'refund_id'), 'whole'), c ->> 'amount_cents', c ->> 'left_cents'), ', '
           order by c ->> 'number', c ->> 'refunded_on'), '')
    from jsonb_array_elements(pg_temp.line(p_line) -> 'refund_candidates') c
$t$;
-- The entries of the bank account for a credit note: amount and the day of the movement.
create or replace function pg_temp.booked(p_note text) returns text language sql as $t$
  select string_agg(concat_ws(' ', x.cents, coalesce(p ->> 'value_date', '-'), p ->> 'bank_reference'), ', ' order by p ->> 'date', x.cents)
    from jsonb_array_elements(pg_temp.as_json('owner', format('select public.compute_postings(%L, %L, %L, %L)', pg_temp.v('ws'),
           (select id from public.sites where workspace_id = pg_temp.v('ws')::uuid and is_default), '2026-10-01', '2026-10-31')) -> 'postings') p
    cross join lateral (select sum((l ->> 'debit_cents')::bigint) as cents from jsonb_array_elements(p -> 'lines') l) x
   where p ->> 'kind' = 'refund' and p ->> 'document_id' = pg_temp.v(p_note)
$t$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $s$
declare r text;
begin
  perform pg_temp.seed();
  -- the accounts the books need: the customers and the bank
  foreach r in array array['customers', 'bank'] loop
    if pg_temp.as_json('owner', format('select to_jsonb(public.save_book_mapping(%1$L, s.id, %2$L, (public.save_book_account(%1$L, s.id, null, %2$L, %2$L, ''asset'', true, ''manual'', 0) ->> ''id'')::uuid, ''2020-01-01'', 0)) from public.sites s where s.workspace_id = %1$L and s.is_default',
         pg_temp.v('ws'), r)) ? 'refused' then raise exception 'fixture: no account for %', r; end if;
  end loop;
  perform pg_temp.part('p40', 'cn1', 4000, '2026-10-10');
end $s$;

-- ── one part of a credit note ───────────────────────────────────────────────
select is(pg_temp.offers('l1'), 'CN-1 p40 4000 6000', 'a movement of 40.00 is offered the part of 40.00; 60.00 stay to pay back');
select is(pg_temp.offers('l2'), '', 'what is not paid back yet is not offered');
select is(pg_temp.pay('reader', 'l1', 'cn1', 1, 'p40') ->> 'refused', '42501', 'a person without the right is refused');
select is(pg_temp.pay('stranger', 'l1', 'cn1', 1, 'p40') ->> 'refused', '42501', 'a person of another business is refused');
select is(pg_temp.pay('stranger', 'l9', 'cn1', 1, 'p40') ->> 'refused', 'DKB02', 'a movement of another business pays no part of this one');
select is(jsonb_array_length(pg_temp.line('l1', 'reader') -> 'refund_candidates'), 0, 'a reader is offered nothing');
select is(pg_temp.pay('payer', 'l2', 'cn1', 2, 'p40') ->> 'refused', 'DKB02', 'a movement of another amount is refused');
select is(pg_temp.pay('payer', 'l1', 'cn2', 2, 'p40') ->> 'refused', 'DKB02', 'a part of another credit note is refused');
select is(pg_temp.pay('payer', 'l1', 'cn1', 3, 'p40') ->> 'status', 'reconciled', 'the movement pays the part');
select is(pg_temp.line('l1') -> 'refund', jsonb_build_object('refund_id', pg_temp.v('p40'), 'amount_cents', 4000,
            'refunded_on', '2026-10-10', 'left_cents', 6000), 'the movement names the part, and 60.00 stay to pay back');
select is(pg_temp.pay('payer', 'l1', 'cn1', 3, 'p40') ->> 'replayed', 'true', 'the same request is answered again');
select is(pg_temp.offers('l7'), '', 'a part held by a movement is not offered again');
select is(pg_temp.pay('payer', 'l7', 'cn1', 4, 'p40') ->> 'refused', 'DKB01', 'a second movement cannot hold the same part');
select is(pg_temp.pay('payer', 'l7', 'cn1', 4) ->> 'refused', 'DKB01', 'nor can it without naming the part');

-- ── the second part, and the books ──────────────────────────────────────────
do $s$ begin perform pg_temp.part('p60', 'cn1', 6000, '2026-10-12'); end $s$;
select is(pg_temp.offers('l2'), 'CN-1 p60 6000 0', 'the second part is offered beside the first one that is held');
select is(pg_temp.offers('l6'), '', 'two parts are not one refund of 100.00');
select is(pg_temp.booked('cn1'), '4000 2026-10-21 RP1, 6000 -', 'the entry of the first part alone has the day of its movement');
select is(public.bank_line_facts(pg_temp.v('ws')::uuid, pg_temp.v('cn1')::uuid), '{}'::jsonb,
          'a movement of one part is not told for the whole credit note');
select is(pg_temp.pay('payer', 'l2', 'cn1', 5) ->> 'refund_id', pg_temp.v('p60'), 'an app that names no part gets the free one of the amount');
select is(pg_temp.pay('payer', 'l2', 'cn1', 5) ->> 'replayed', 'true', 'and its request is answered again');
select is(pg_temp.pay('payer', 'l2', 'cn1', 5, 'p40') ->> 'refused', 'DKG30', 'the same request for another part is refused');
select is(pg_temp.booked('cn1'), '4000 2026-10-21 RP1, 6000 2026-10-22 RP2', 'each part is booked once, on the day of its own movement');

-- ── the undo frees its own part ─────────────────────────────────────────────
select is(pg_temp.undo('l1', 6) ->> 'status', 'open', 'the undo opens the movement');
select is(pg_temp.offers('l1'), 'CN-1 p40 4000 0', 'its part is offered again');
select is(pg_temp.line('l2') #>> '{refund,refund_id}', pg_temp.v('p60'), 'the other movement keeps its part');
select is(pg_temp.line('l1') -> 'refund', 'null'::jsonb, 'the opened movement names no part');

-- ── two parts of one amount, and a part kept as credit ──────────────────────
do $s$ begin
  perform pg_temp.part('a25', 'cn2', 2500, '2026-10-11');
  perform pg_temp.part('b25', 'cn2', 2500, '2026-10-13');
  perform pg_temp.part('kept', 'cn2', 2500, '2026-10-14', 'credit');
end $s$;
select is(pg_temp.offers('l3'), 'CN-2 a25 2500 2500, CN-2 b25 2500 2500', 'two equal parts are two offers; what was kept as credit is none');
select is(pg_temp.pay('payer', 'l3', 'cn2', 7) ->> 'refused', 'DKB02', 'an app that names no part is refused where two have the amount');
select is(pg_temp.pay('payer', 'l3', 'cn2', 8, 'kept') ->> 'refused', 'DKB02', 'a part kept as credit left no money');
select is(pg_temp.pay('payer', 'l3', 'cn2', 9, 'b25') ->> 'status', 'reconciled', 'the named one of two equal parts is taken');
select is(pg_temp.pay('payer', 'l4', 'cn2', 10) ->> 'refund_id', pg_temp.v('a25'), 'the one that is left is taken without its name');
select is(pg_temp.pay('payer', 'l5', 'cn2', 11) ->> 'refused', 'DKB01', 'no third movement holds a part of this amount');

-- ── a refund recorded without a part ────────────────────────────────────────
do $s$ begin
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status, matched_at)
  values (pg_temp.v('ws')::uuid, pg_temp.v('cn3')::uuid, 10000, 'refunded', 'confirmed', '2026-10-15 10:00+00');
end $s$;
select is(pg_temp.offers('l6'), 'CN-3 whole 10000', 'a credit note paid back whole without a part is offered whole');
select is(pg_temp.pay('payer', 'l6', 'cn3', 12) ->> 'status', 'reconciled', 'and its movement is reconciled');
select is(pg_temp.booked('cn3'), '10000 2026-10-26 RP6', 'its entry carries the day of that movement');

select ok(not has_function_privilege('anon', 'public.reconcile_bank_line_refund_part_v1(uuid, uuid, uuid, uuid)', 'execute')
          and not has_function_privilege('authenticated', 'public.bank_line_refund_core(uuid, uuid, uuid, uuid, uuid)', 'execute')
          and not has_function_privilege('authenticated', 'public.bank_refund_offers(uuid, text, bigint)', 'execute'),
          'the command is not for a visitor, and its helpers are for nobody');

select * from finish();
rollback;
