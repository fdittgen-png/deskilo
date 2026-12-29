-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Money that comes in before an order is invoiced (record_order_payment_v1, customer_order_payments). The issuer records it
-- from the confirmed order; once confirmed it is a credit of the customer, and the order's payment says what is left of it
-- (`advance_minor`, `advances`). The advances of one order never pass its total (DKC18); what was refused, withdrawn,
-- returned or moved away counts no more. The same request records one payment. After the invoice the credit is assigned by
-- the command that assigns any payment. Another business reads and writes nothing. Rolled back.
begin;
select plan(46);
-- the business of this file is where no deposit invoice is known: there a payment stays a credit (927 has the others)
delete from public.tax_reference where domain = 'issuing_gate' and key = 'quote_deposit' and country = 'FR';

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00536910' || lpad(n::text, 4, '0'))::uuid;
$$;
-- runs p_sql as user n; a refusal reads as ERR, its code and its detail
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  return coalesce(v, 'null');
end $f$;
-- a step of the fixture: refused, it stops the file
create function pg_temp.must(n int, p_sql text) returns text language plpgsql as $f$
declare v text := pg_temp.run_as(n, p_sql);
begin
  if v like 'ERR %' then raise exception 'fixture step refused (%): %', v, p_sql; end if;
  return v;
end $f$;
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'orderadvance' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
-- 1 owner and issuer; 2 an admin who only reads the finances; 3 a coworker; 4 the owner of another business
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, role_permissions)
select pg_temp.u(w.id), w.name, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(w.owner), 'prod',
       '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "salesOrders": true}'::jsonb,
       'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '4 avenue de Castelnau, 34120 Pézenas', '{"admin": ["viewFinances"], "member": ["makeReservations"]}'::jsonb
  from (values (101, 'Order advance', 1), (102, 'Another business', 4)) w(id, name, owner);
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where vat_regime_confirmed_at is null;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active', '2026-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
-- no approval policy: a payment assigned to an invoice stands at once
delete from public.validation_policies where workspace_id = pg_temp.u(101);

-- a new customer of the business; answers its subject
create function pg_temp.customer(p_company text) returns text language sql as $$
  select pg_temp.must(1, format('select public.billing_customer_create_v1(%L, %L::jsonb, ''business'')::text', pg_temp.u(101),
    jsonb_build_object('company', p_company, 'street', '1 rue du Port', 'postal_code', '34120', 'city', 'Pezenas',
      'country_code', 'FR') || case when p_company = 'Atelier Lumi' then '{"vat_id": "FR12345678901"}'::jsonb else '{}'::jsonb end))
$$;
-- a new order of 83.33 and its VAT, 100.00 in all; answers its id
create function pg_temp.new_order(p_confirm boolean default true) returns text language plpgsql as $f$
declare v_o text;
begin
  v_o := pg_temp.must(1, format(
    $s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, 'PO-12', '', %L::jsonb)::text$s$,
    pg_temp.u(101), current_setting('adv.customer'),
    jsonb_build_array(jsonb_build_object('description', 'Workshop', 'quantity', '1', 'unit_price', '83.33',
      'basis', 'net', 'supply', 'general', 'base_quantity', '1',
      'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62')))))::jsonb ->> 'order_id';
  if p_confirm then
    perform pg_temp.must(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(101), v_o));
  end if;
  return v_o;
end $f$;
-- the statement that records p_cents of order p_o under request p_r, in business p_w
create function pg_temp.pay_sql(p_o text, p_cents int, p_r int, p_w int default 101) returns text language sql as $$
  select format('select public.record_order_payment_v1(%L, %L, %s, ''bank_transfer'', null, ''Deposit'', %L)::text',
    pg_temp.u(p_w), p_o, p_cents, pg_temp.u(p_r))
$$;
create function pg_temp.pay(p_o text, p_cents int, p_r int) returns text language sql as $$
  select pg_temp.run_as(1, pg_temp.pay_sql(p_o, p_cents, p_r))
$$;
-- the statement that accepts payment p_event
create function pg_temp.accept_sql(p_event text) returns text language sql as $$
  select format('select public.respond_to_event(%L, true)::text', p_event)
$$;
-- Payment p_event confirmed by the second validator, user 2; answers its credit on the customer's account. The customer has
-- no login, so nobody waits for its own yes.
create function pg_temp.confirmed(p_event text) returns uuid language plpgsql as $f$
declare v_id uuid;
begin
  perform pg_temp.must(2, pg_temp.accept_sql(p_event));
  select id into strict v_id from public.ledger_entries
   where event_id = p_event::uuid and kind = 'credit' and category = 'payment';
  return v_id;
end $f$;
-- the payment of order p_o as user 1 reads it, and its advance alone
create function pg_temp.payment(p_o text) returns jsonb language sql as $$
  -- the keys of the deposits are 927's
  select (pg_temp.must(1, format('select public.customer_order_v1(%L, %L)::text', pg_temp.u(101), p_o))::jsonb -> 'payment') - 'deposits' - 'deposits_apply' - 'deposits_missing' - 'deposits_none_reason'
$$;
create function pg_temp.advance(p_o text) returns text language sql as $$ select pg_temp.payment(p_o) ->> 'advance_minor' $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $setup$
begin
  perform set_config('adv.customer', pg_temp.customer('Atelier Lumi'), false);
  perform set_config('adv.other', pg_temp.customer('Hanna Weiss'), false);
  perform set_config('adv.draft', pg_temp.new_order(false), false);
  perform set_config('adv.a', pg_temp.new_order(), false);
  perform set_config('adv.b', pg_temp.new_order(), false);
  perform set_config('adv.c', pg_temp.new_order(), false);
end $setup$;
select is((select frozen #>> '{totals,total_cents}' from public.customer_order_revisions
            where order_id = current_setting('adv.a')::uuid), '10000', 'fixture: the order comes to 100.00');

-- ── recorded from the order ──
select is(pg_temp.pay(current_setting('adv.draft'), 4000, 501), 'ERR DKQ03', 'a draft order takes no payment');
select set_config('adv.p1', pg_temp.pay(current_setting('adv.a'), 4000, 502), false);
select ok(current_setting('adv.p1') ~ '^[0-9a-f-]{36}$', 'the issuer records 40.00 of a confirmed order');
select is((select status || '|' || (subject_member_id = current_setting('adv.customer')::uuid) || '|' || (payload ->> 'amount_cents')
             || '|' || (payload ->> 'method') from public.events where id = current_setting('adv.p1')::uuid),
  'pending|true|4000|bank_transfer', 'it is a payment of the order''s customer that awaits its confirmation');
select is((select count(*)::int from public.ledger_entries where event_id = current_setting('adv.p1')::uuid), 0,
  'nothing is booked before it is confirmed');
select is(pg_temp.payment(current_setting('adv.a')),
  '{"state": "none", "invoice_id": null, "paid_minor": 0, "open_minor": 0, "given_up_minor": 0, "advance_minor": 0, "advance_pending_minor": 4000,
    "advances": []}'::jsonb,
  'an advance awaiting its confirmation is not in advance_minor; the order says that it is awaited');

-- ── the same request ──
select is(pg_temp.pay(current_setting('adv.a'), 4000, 502), current_setting('adv.p1'), 'the same request answers the same payment');
select is((select count(*)::int from public.events where workspace_id = pg_temp.u(101) and type = 'payment'), 1,
  'and one payment is recorded');
select is((select count(*)::int from public.customer_order_payments where order_id = current_setting('adv.a')::uuid), 1,
  'linked to the order once');
select is(pg_temp.pay(current_setting('adv.a'), 3000, 502), 'ERR DKC15', 'the same request with another amount is refused');
select is(pg_temp.pay(current_setting('adv.b'), 4000, 502), 'ERR DKC15', 'the same request for another order is refused');

-- ── never more than the order's total, all its advances together ──
select is(pg_temp.pay(current_setting('adv.a'), 10001, 503), 'ERR DKC18 6000', 'more than the total is refused, with what is left');
select is(pg_temp.pay(current_setting('adv.a'), 6001, 504), 'ERR DKC18 6000', 'one that awaits its confirmation counts');
select is(pg_temp.pay(current_setting('adv.a'), 0, 505), 'ERR DKC07 {"reason": "not_positive"}', 'an amount of nothing is refused as before');
select set_config('adv.p2', pg_temp.pay(current_setting('adv.a'), 6000, 506), false);
select ok(current_setting('adv.p2') ~ '^[0-9a-f-]{36}$', 'the rest of the total is recorded');
select is(pg_temp.pay(current_setting('adv.a'), 1, 507), 'ERR DKC18 0', 'then nothing more');
do $withdrawn$
begin
  perform pg_temp.must(1, format('select public.withdraw_payment_declaration(%L)::text', current_setting('adv.p2')));
end $withdrawn$;
select is((select status from public.events where id = current_setting('adv.p2')::uuid), 'withdrawn', 'fixture: it is withdrawn');
select set_config('adv.p3', pg_temp.pay(current_setting('adv.a'), 6000, 508), false);
select ok(current_setting('adv.p3') ~ '^[0-9a-f-]{36}$', 'what was withdrawn counts no more');
update public.events set status = 'rejected', decided_at = now() where id = current_setting('adv.p3')::uuid;
select is(pg_temp.pay(current_setting('adv.a'), 6001, 509), 'ERR DKC18 6000', 'nor what was refused');
select is(pg_temp.payment(current_setting('adv.a')) ->> 'advance_pending_minor', '4000', 'and neither awaits a confirmation');
select ok(pg_get_functiondef('public.record_order_payment_v1(uuid,uuid,integer,text,date,text,uuid,bigint)'::regprocedure) ~ 'for update',
  'two requests at once take turns under the order''s lock');

-- ── confirmed: a credit of the customer the order knows ──
select is(pg_temp.run_as(1, pg_temp.accept_sql(current_setting('adv.p1'))), 'ERR DKN01', 'who recorded it does not confirm it alone');
select set_config('adv.l1', pg_temp.confirmed(current_setting('adv.p1'))::text, false);
select is((select e.status || '|' || (select count(*) from public.ledger_entries l where l.event_id = e.id)
             from public.events e where e.id = current_setting('adv.p1')::uuid), 'confirmed|1',
  'a second validator does, without the customer, who has no login: one credit');
select is(pg_temp.payment(current_setting('adv.a')), jsonb_build_object('state', 'none', 'invoice_id', null, 'paid_minor', 0,
    'open_minor', 0, 'given_up_minor', 0, 'advance_minor', 4000, 'advance_pending_minor', 0,
    'advances', jsonb_build_array(jsonb_build_object('payment_id', current_setting('adv.l1'), 'left_minor', 4000))),
  'confirmed, it is the order''s advance, and the state stays none');
select is((select count(*)::int from public.invoices where workspace_id = pg_temp.u(101)), 0, 'no invoice arises from an advance');
select is((select count(*)::int from public.ledger_entries where workspace_id = pg_temp.u(101) and kind = 'charge'), 0,
  'and no receivable, fee or VAT');

-- ── invoiced, then assigned by the issuer ──
do $invoice$
declare v_prep jsonb;
begin
  v_prep := pg_temp.must(1, format(
    $s$select public.prepare_order_invoice_v1(%L, %L, pg_temp.today(), pg_temp.today() + 30)::text$s$,
    pg_temp.u(101), current_setting('adv.a')))::jsonb;
  perform pg_temp.must(1, format($s$select public.invoice_customer_order_v1(%L, %L, %s, %L)::text$s$,
    pg_temp.u(101), current_setting('adv.a'), v_prep ->> 'draft_revision', gen_random_uuid()));
  perform set_config('adv.invoice', (select invoice_id from public.customer_order_invoicings
                                      where order_id = current_setting('adv.a')::uuid)::text, false);
end $invoice$;
select is(pg_temp.payment(current_setting('adv.a')) - 'advances' - 'invoice_id',
  '{"state": "unpaid", "paid_minor": 0, "open_minor": 10000, "given_up_minor": 0, "advance_minor": 4000, "advance_pending_minor": 0}'::jsonb,
  'invoiced: nothing is applied by itself');
do $assign$
begin
  perform pg_temp.must(1, format($s$select public.apply_payment_to_invoices(%L, %L, %L::jsonb, 'the deposit')::text$s$,
    pg_temp.u(101), current_setting('adv.l1'), jsonb_build_array(jsonb_build_object('invoice_id', current_setting('adv.invoice'),
      'amount_cents', 4000))));
end $assign$;
select is(pg_temp.payment(current_setting('adv.a')) - 'invoice_id',
  '{"state": "partly", "paid_minor": 4000, "open_minor": 6000, "given_up_minor": 0, "advance_minor": 0, "advance_pending_minor": 0, "advances": []}'::jsonb,
  'assigned: 60.00 stay unpaid and no advance is left');
select is(pg_temp.pay(current_setting('adv.a'), 100, 510), 'ERR DKQ03', 'an invoiced order takes no advance');
select is(pg_temp.pay(current_setting('adv.a'), 4000, 502), current_setting('adv.p1'),
  'a request already answered still gets its answer');

-- ── a cancelled order: the money stays the customer's ──
do $cancel$
begin
  perform set_config('adv.l2', pg_temp.confirmed(pg_temp.pay(current_setting('adv.b'), 3000, 511))::text, false);
  perform pg_temp.must(1, format('select public.cancel_customer_order_v1(%L, %L, ''changed plans'')::text',
    pg_temp.u(101), current_setting('adv.b')));
end $cancel$;
select is((select member_id::text || '|' || kind || '|' || amount_cents || '|' || public.payment_used_cents(id)
             from public.ledger_entries where id = current_setting('adv.l2')::uuid),
  current_setting('adv.customer') || '|credit|3000|0', 'a cancelled order leaves the credit on the customer''s account');
select is(pg_temp.advance(current_setting('adv.b')), '3000', 'and still says it');
select is(pg_temp.pay(current_setting('adv.b'), 100, 512), 'ERR DKQ03', 'a cancelled order takes no payment');

-- ── moved to another customer ──
do $moved$
declare v_back uuid; v_new uuid;
begin
  perform set_config('adv.l3', pg_temp.confirmed(pg_temp.pay(current_setting('adv.c'), 5000, 513))::text, false);
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period)
  values (pg_temp.u(101), current_setting('adv.customer')::uuid, 'charge', 'adjustment', 5000, 'Payment moved',
          to_char(pg_temp.today(), 'YYYY-MM')) returning id into v_back;
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period)
  values (pg_temp.u(101), current_setting('adv.other')::uuid, 'credit', 'payment', 5000, 'Deposit',
          to_char(pg_temp.today(), 'YYYY-MM')) returning id into v_new;
  perform set_config('adv.before', pg_temp.advance(current_setting('adv.c')), false);
  insert into public.ledger_credit_moves (workspace_id, from_credit_id, reversal_ledger_id, to_credit_id, from_member_id,
                                          to_member_id, amount_cents, reason, request_id, actor_member_id)
  values (pg_temp.u(101), current_setting('adv.l3')::uuid, v_back, v_new, current_setting('adv.customer')::uuid,
          current_setting('adv.other')::uuid, 5000, 'the wrong customer', gen_random_uuid(), pg_temp.u(201));
end $moved$;
select is(current_setting('adv.before') || '|' || pg_temp.advance(current_setting('adv.c')), '5000|0',
  'a payment moved to another customer is no advance of the order any more');
select set_config('adv.p4', pg_temp.pay(current_setting('adv.c'), 10000, 514), false);
select ok(current_setting('adv.p4') ~ '^[0-9a-f-]{36}$', 'nor does it count for the total');

-- ── returned ──
do $returned$
declare v_credit uuid; v_back uuid; v_statement uuid; v_line uuid;
begin
  v_credit := pg_temp.confirmed(current_setting('adv.p4'));
  perform set_config('adv.before', pg_temp.advance(current_setting('adv.c')), false);
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period)
  values (pg_temp.u(101), current_setting('adv.customer')::uuid, 'charge', 'refund', 10000, 'Payment taken back',
          to_char(pg_temp.today(), 'YYYY-MM')) returning id into v_back;
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (pg_temp.u(101), 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('a', 64), '2026-10-01', '2026-10-31')
  returning id into v_statement;
  insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date,
                                           amount_cents, currency, transaction_id, reference, line_hash)
  values (v_statement, pg_temp.u(101), 'FR7630006000011234567890189', 1, '2026-10-20', '2026-10-21', 10000, 'EUR', 'ADV1', 'RF1',
          repeat('7', 64)) returning id into v_line;
  insert into public.bank_line_payment_reversals (workspace_id, line_id, payment_ledger_id, reversal_ledger_id, member_id,
                                                  amount_cents, reason, request_id, actor_member_id)
  values (pg_temp.u(101), v_line, v_credit, v_back, current_setting('adv.customer')::uuid, 10000, 'returned by the bank',
          gen_random_uuid(), pg_temp.u(201));
end $returned$;
select is(current_setting('adv.before') || '|' || pg_temp.advance(current_setting('adv.c')), '10000|0',
  'a payment taken back is no advance any more');
select ok(pg_temp.pay(current_setting('adv.c'), 10000, 515) ~ '^[0-9a-f-]{36}$', 'nor does it count for the total');

-- ── who may ──
select is(pg_temp.run_as(2, pg_temp.pay_sql(current_setting('adv.c'), 100, 516)), 'ERR P0001',
  'a reader of the finances records none');
select is(pg_temp.run_as(3, pg_temp.pay_sql(pg_temp.u(999)::text, 100, 517)), 'ERR P0001',
  'the right is asked before anything is told of the order');
select is(pg_temp.run_as(4, pg_temp.pay_sql(current_setting('adv.c'), 100, 518)), 'ERR P0001', 'another business is refused');
select is(pg_temp.run_as(4, pg_temp.pay_sql(current_setting('adv.c'), 100, 519, 102)), 'ERR DKQ01',
  'and does not find the order in its own');
select is(pg_temp.run_as(4, 'select count(*)::text from public.customer_order_payments'), '0', 'it reads no link');
select is(pg_temp.run_as(4, format('insert into public.customer_order_payments (workspace_id, order_id, event_id, request_id)
    values (%L, %L, %L, gen_random_uuid()) returning order_id::text', pg_temp.u(101), current_setting('adv.c'), current_setting('adv.p2'))),
  'ERR 42501', 'and writes none');
select is(pg_temp.run_as(1, format('insert into public.customer_order_payments (workspace_id, order_id, event_id, request_id)
    values (%L, %L, %L, gen_random_uuid()) returning order_id::text', pg_temp.u(101), current_setting('adv.c'), current_setting('adv.p2'))),
  'ERR 42501', 'the owner writes a link only through the command');
select is(pg_temp.run_as(2, format('select count(*)::text from public.customer_order_payments where order_id = %L',
    current_setting('adv.a'))), '3', 'a reader of the finances reads the order''s links');

-- ── switched off ──
update public.workspaces set feature_flags = feature_flags || '{"salesOrders": false}' where id = pg_temp.u(101);
select is(pg_temp.run_as(1, pg_temp.pay_sql(current_setting('adv.c'), 100, 520)), 'ERR DKQ10',
  'with sales orders off nothing is recorded from an order');

select * from finish();
rollback;
