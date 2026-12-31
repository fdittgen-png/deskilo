-- SPDX-License-Identifier: AGPL-3.0-or-later
-- utc-date-file: every row is dated by the database's own clock; no assertion compares a day
--
-- What is paid above an invoice can be kept as a credit. While that payment waits for its approval the credit is there,
-- but it pays nothing: not another invoice, not a line of a new one, and it is not moved. Rejected, the invoice is open
-- again, the payment is free again and the credit is gone -- for the first payment of an invoice and for a further one.
-- Approved, all three stay as they are and the credit is never deleted. A credit used while it waited, as an older
-- version allowed, keeps its match from being rejected until that use is undone.
begin;
select plan(35);

create or replace function pg_temp.seed() returns void language plpgsql as $seed$
declare
  u_o uuid := '00000000-0000-4000-8000-0000097200a1';
  u_b uuid := '00000000-0000-4000-8000-0000097200a2';
  ws uuid; m_o uuid; m_b uuid; m_p uuid; m_q uuid; r_b uuid; i int; x uuid;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
         'waiting-credit-' || u || '@deskilo.test', '', now(), now(), now()
    from unnest(array[u_o, u_b]) u;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by, feature_flags)
  values ('Waiting credit', 'FR', 'EUR', 'Europe/Paris', u_o,
          '{"moneyTab": true, "invoicing": true, "bankImport": true, "customRoles": true}'::jsonb)
  returning id into ws;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (ws, u_o, true, true, 'active', '2026-01-01') returning id into m_o;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (ws, u_b, false, false, 'active', '2026-01-01') returning id into m_b;
  -- The payers have no login, so the owner's answer alone decides.
  insert into public.members (workspace_id, managed_name, is_owner, is_admin, status, joined_at)
  values (ws, 'Payer', false, false, 'active', '2026-01-01') returning id into m_p;
  insert into public.members (workspace_id, managed_name, is_owner, is_admin, status, joined_at)
  values (ws, 'Other payer', false, false, 'active', '2026-01-01') returning id into m_q;
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (ws, 'biller', array['issueInvoices', 'viewFinances']) returning id into r_b;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (ws, r_b, m_b);
  -- Seven invoices of 100.00, without a period: no month deducts anything on them.
  for i in 1..7 loop
    insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines,
                                 total_cents, currency, member_name, workspace_name, issuer_name, signature)
    values (ws, m_p, m_o, 'WC-' || i, 'Invoice ' || i, '[]'::jsonb, 10000, 'EUR', 'Payer', 'Waiting credit', 'Owner', 'sig')
    returning id into x;
    perform set_config('wc.i' || i, x::text, false);
  end loop;
  -- p1, p3, p4: 150.00 each; p2a 40.00, a first part; p2b 110.00, 50.00 above the rest.
  for i in 1..5 loop
    insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period)
    values (ws, m_p, 'credit', 'payment', (array[15000, 4000, 11000, 15000, 15000])[i], 'Payment ' || i, to_char(now() at time zone 'Europe/Paris', 'YYYY-MM'))
    returning id into x;
    perform set_config('wc.' || (array['p1', 'p2a', 'p2b', 'p3', 'p4'])[i], x::text, false);
  end loop;
  perform set_config('wc.ws', ws::text, false);
  perform set_config('wc.payer', m_p::text, false);
  perform set_config('wc.other', m_q::text, false);
  perform set_config('wc.owner', u_o::text, false);
  perform set_config('wc.biller', u_b::text, false);
end
$seed$;
select pg_temp.seed();

create or replace function pg_temp.v(p_key text) returns text language sql as $v$
  select current_setting('wc.' || p_key)
$v$;

-- What p_sql answers to p_who, or the code and the detail of the refusal.
create or replace function pg_temp.ask(p_who text, p_sql text) returns text language plpgsql as $j$
declare v text; v_detail text;
begin
  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', current_setting('wc.' || p_who), 'role', 'authenticated')::text, true);
  execute p_sql into v;
  return coalesce(nullif(v, ''), 'done');
exception when others then
  get stacked diagnostics v_detail = pg_exception_detail;
  return btrim(sqlstate || ' ' || coalesce(v_detail, ''));
end
$j$;

-- The biller matches a payment with an invoice.
create or replace function pg_temp.match(p_payment text, p_invoice text, p_resolution text, p_amount int default null)
returns text language sql as $m$
  select pg_temp.ask('biller', format('select public.match_invoice(%L, %L, %L, %L, %L)::text',
    pg_temp.v(p_invoice), p_payment, p_resolution, 'a note', p_amount))
$m$;

-- The part a payment pays of an invoice.
create or replace function pg_temp.part(p_payment text, p_invoice text) returns public.invoice_match_payments language sql as $m$
  select p from public.invoice_match_payments p
   where p.payment_ledger_id = p_payment::uuid and p.invoice_id = pg_temp.v(p_invoice)::uuid
$m$;

-- The owner approves or rejects the request of a part.
create or replace function pg_temp.decide(p_event uuid, p_accept boolean) returns text language sql as $m$
  select pg_temp.ask('owner', format('select public.respond_to_event(%L, %L)::text', p_event, p_accept))
$m$;

-- The first part of the second invoice stands before the rule exists.
select is(pg_temp.match(pg_temp.v('p2a'), 'i2', 'under_accepted'), 'done', 'a first part of 40.00 is recorded without a rule');
insert into public.validation_policies (workspace_id, event_type) values (pg_temp.v('ws')::uuid, 'invoice_payment');

-- ── 150.00 on an invoice of 100.00, with a credit note, waiting ───────────
select is(pg_temp.match(pg_temp.v('p1'), 'i1', 'over_credit_note'), 'done', '150.00 is matched with an invoice of 100.00');
select set_config('wc.c1', (pg_temp.part(pg_temp.v('p1'), 'i1')).credit_ledger_id::text, false);
select set_config('wc.e1', (pg_temp.part(pg_temp.v('p1'), 'i1')).event_id::text, false);
select results_eq($t$select e.status, l.amount_cents from public.events e, public.ledger_entries l
                      where e.id = pg_temp.v('e1')::uuid and l.id = pg_temp.v('c1')::uuid$t$,
  $t$values ('pending'::text, 5000)$t$, 'the match waits and its credit of 50.00 is booked');
select is(pg_temp.ask('biller', format('select public.apply_payment_to_invoices(%L, %L, %L, %L)::text', pg_temp.v('ws'), pg_temp.v('c1'),
    jsonb_build_array(jsonb_build_object('invoice_id', pg_temp.v('i4'), 'amount_cents', 5000)), 'a note')),
  'DKI12', 'the waiting credit is not applied to an invoice');
select is(pg_temp.match(pg_temp.v('c1'), 'i4', 'under_accepted'), 'DKI12', 'nor matched with one');
select is(pg_temp.ask('biller', format('select public.move_payment_credit_v1(%L, %L, %L, %L)::text', pg_temp.v('c1'), pg_temp.v('other'),
    'wrong payer', gen_random_uuid())), 'DKI12', 'nor moved to somebody else');
select is(public.invoice_still_due_cents(pg_temp.v('i4')::uuid)::int, 10000, 'the other invoice owes what it owed');
select is(pg_temp.ask('biller', format('select (public.member_account(%L) ->> %L)', pg_temp.v('payer'), 'credit_cents')), '5000',
  'the account still shows the credit');
select is(pg_temp.decide(pg_temp.v('e1')::uuid, false), 'done', 'the match is rejected');
select is((select status from public.events where id = pg_temp.v('e1')::uuid), 'rejected', 'the request is rejected');
select is(public.invoice_still_due_cents(pg_temp.v('i1')::uuid)::int, 10000, 'the invoice owes 100.00 again');
select is((select count(*)::int from public.invoice_matches where invoice_id = pg_temp.v('i1')::uuid), 0, 'no match is left');
select is(public.payment_used_cents(pg_temp.v('p1')::uuid)::int, 0, 'the 150.00 are free again');
select is((select count(*)::int from public.ledger_entries where id = pg_temp.v('c1')::uuid), 0, 'the credit is gone');

-- ── the same as a further payment: only its own row names the credit ──────
select is(pg_temp.match(pg_temp.v('p2b'), 'i2', 'over_credit_note'), 'done', '110.00 is matched with the 60.00 still due');
select set_config('wc.c2', (pg_temp.part(pg_temp.v('p2b'), 'i2')).credit_ledger_id::text, false);
select is((select credit_ledger_id from public.invoice_matches where invoice_id = pg_temp.v('i2')::uuid), null, 'the match itself names no credit');
select is(pg_temp.match(pg_temp.v('c2'), 'i4', 'under_accepted'), 'DKI12', 'its credit pays nothing while it waits');
select is(pg_temp.decide((pg_temp.part(pg_temp.v('p2b'), 'i2')).event_id, false), 'done', 'the further payment is rejected');
select is((select count(*)::int from public.ledger_entries where id = pg_temp.v('c2')::uuid), 0, 'its credit is gone');
select results_eq($t$select m.status, m.paid_cents, public.invoice_still_due_cents(m.invoice_id)::int from public.invoice_matches m
                      where m.invoice_id = pg_temp.v('i2')::uuid$t$,
  $t$values ('confirmed'::text, 4000, 6000)$t$, 'the first part stands, 60.00 are due');

-- ── approved, everything stays ─────────────────────────────────────────────
select is(pg_temp.match(pg_temp.v('p3'), 'i3', 'over_credit_note'), 'done', 'another 150.00 is matched with 100.00');
select set_config('wc.c3', (pg_temp.part(pg_temp.v('p3'), 'i3')).credit_ledger_id::text, false);
select is(pg_temp.decide((pg_temp.part(pg_temp.v('p3'), 'i3')).event_id, true), 'done', 'and approved');
select results_eq($t$select m.status, m.paid_cents, m.credit_ledger_id, l.amount_cents, public.payment_used_cents(pg_temp.v('p3')::uuid)::int
                       from public.invoice_matches m join public.ledger_entries l on l.id = m.credit_ledger_id
                      where m.invoice_id = pg_temp.v('i3')::uuid$t$,
  $t$values ('confirmed'::text, 15000, pg_temp.v('c3')::uuid, 5000, 15000)$t$, 'invoice, credit and payment stay as they were');
select throws_ok(format('delete from public.ledger_entries where id = %L', pg_temp.v('c3')), 'P0001', null,
  'the credit of an approved match is never deleted');
select is(pg_temp.match(pg_temp.v('c3'), 'i4', 'under_accepted'), 'done', 'the approved credit pays another invoice');

insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period)
values (pg_temp.v('ws')::uuid, pg_temp.v('payer')::uuid, 'credit', 'adjustment', 700, 'A free credit', to_char(now() at time zone 'Europe/Paris', 'YYYY-MM'));
select throws_ok($t$delete from public.ledger_entries where description = 'A free credit'$t$, 'P0001', null,
  'nor a credit no match made');

-- ── a credit an older version booked: taken off the month, and used while it waited ──
select is(pg_temp.match(pg_temp.v('p4'), 'i5', 'exact', 10000), 'done', 'a match waits');
insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, allocation_mode)
values (pg_temp.v('ws')::uuid, pg_temp.v('payer')::uuid, 'credit', 'adjustment', 5000, 'Credit note WC-5', to_char(now() at time zone 'Europe/Paris', 'YYYY-MM'), 'legacy');
select set_config('wc.c5', (select id from public.ledger_entries where description = 'Credit note WC-5')::text, false);
select set_config('wc.e5', (pg_temp.part(pg_temp.v('p4'), 'i5')).event_id::text, false);
select is(jsonb_path_exists(public.invoice_lines_for(pg_temp.v('payer')::uuid, to_char(now() at time zone 'Europe/Paris', 'YYYY-MM')), '$[*] ? (@.label == "Credit note WC-5")'),
  true, 'a credit no match made is a line of the next invoice');
update public.invoice_match_payments set credit_ledger_id = pg_temp.v('c5')::uuid, resolution = 'over_credit_note'
 where event_id = pg_temp.v('e5')::uuid;
select is(jsonb_path_exists(public.invoice_lines_for(pg_temp.v('payer')::uuid, to_char(now() at time zone 'Europe/Paris', 'YYYY-MM')), '$[*] ? (@.label == "Credit note WC-5")'),
  false, 'the credit of a waiting match is not');
insert into public.invoice_match_payments (workspace_id, invoice_id, payment_ledger_id, amount_cents, resolution)
values (pg_temp.v('ws')::uuid, pg_temp.v('i6')::uuid, pg_temp.v('c5')::uuid, 5000, 'under_accepted');
select is(pg_temp.decide(pg_temp.v('e5')::uuid, false), 'DKI13 {"number": "WC-6"}', 'a used credit keeps its match from being rejected: the invoice it pays is named');
select is((select amount_cents from public.invoice_match_payments where invoice_id = pg_temp.v('i6')::uuid), 5000, 'that invoice keeps its money');
-- The clean-up of old requests leaves this one and ends the others.
select is(pg_temp.match(pg_temp.v('p1'), 'i7', 'over_credit_note'), 'done', 'another match waits');
update public.events set created_at = now() - make_interval(days => 8)
 where workspace_id = pg_temp.v('ws')::uuid and status = 'pending' and payload ->> 'invoice_id' in (pg_temp.v('i5'), pg_temp.v('i7'));
select is(pg_temp.ask('owner', format('select public.sweep_pending_events(%L)::text', pg_temp.v('ws'))), 'done', 'the clean-up runs through');
select is((select string_agg(' ' || (payload ->> 'number') || ' ' || status, '' order by payload ->> 'number') from public.events
               where workspace_id = pg_temp.v('ws')::uuid and type = 'invoice_payment'
                 and payload ->> 'invoice_id' in (pg_temp.v('i5'), pg_temp.v('i7'))),
  ' WC-5 pending WC-7 expired', 'old requests expire, the one whose credit is used stays');
-- Once the use is undone, the rejection goes through.
delete from public.invoice_match_payments where invoice_id = pg_temp.v('i6')::uuid;
select is(pg_temp.decide(pg_temp.v('e5')::uuid, false), 'done', 'undone there, the match is rejected');

select * from finish();
rollback;
