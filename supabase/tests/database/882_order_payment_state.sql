-- SPDX-License-Identifier: AGPL-3.0-or-later
-- An order shows the state of its payment (1248), read from the payments applied to its invoice, never from a flag of
-- its own: `none` while the order has no invoice, `unpaid` with what is open, `partly` with what was paid and what is
-- open, `paid`; a payment undone takes the order back to the state before it. An issuer without the right to read the
-- finances reads the same state, and only it: the state, the invoice, what was paid, given up and is open, as the invoice
-- list gives them. A coworker reads nothing. A cancelled invoice is `void` and owes nothing; a credit note that stands
-- reduces what is owed, `credited` once it reaches the total; a cancelled credit note does not count. Rolled back.
begin;
select plan(25);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00508820' || lpad(n::text, 4, '0'))::uuid;
$$;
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
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'orderpaid' || n || '@example.test', '', now(), now(), now() from generate_series(1, 3) n;
-- 1 owner; 2 an admin who issues invoices and may not read the finances; 3 a coworker
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, role_permissions)
values (pg_temp.u(101), 'Order paid 5078', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "salesOrders": true,
          "invoiceCreditNotes": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas',
        '{"admin": ["issueInvoices"], "member": ["makeReservations"]}');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
-- no approval policy: a payment applied stands at once
delete from public.validation_policies where workspace_id = pg_temp.u(101);

-- the payment state of order p_o as user n reads it
create function pg_temp.payment(n int, p_o text) returns jsonb language sql as $$
  select case when v like '{%' then v::jsonb -> 'payment' else to_jsonb(v) end
    from (select pg_temp.run_as(n, format('select public.customer_order_v1(%L, %L)::text', pg_temp.u(101), p_o)) v) r
$$;
-- the state, what was paid and what is open, in one word
create function pg_temp.said(p_o text) returns text language sql as $$
  select p ->> 'state' || '|' || (p ->> 'paid_minor') || '|' || (p ->> 'open_minor')
    from (select pg_temp.payment(1, p_o) p) r
$$;
-- money of the customer that came in: a payment credit of p_cents, by the fixture
create function pg_temp.money_in(p_cents int) returns uuid language sql as $$
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period)
  values (pg_temp.u(101), current_setting('op.customer')::uuid, 'credit', 'payment', p_cents, 'Transfer',
          to_char(pg_temp.today(), 'YYYY-MM'))
  returning id
$$;
-- applies p_cents of payment p_pay to the order's invoice, as the owner
create function pg_temp.apply(p_pay uuid, p_cents int) returns text language sql as $$
  select pg_temp.run_as(1, format($s$select public.apply_payment_to_invoices(%L, %L, %L::jsonb, 'part of it')::text$s$,
    pg_temp.u(101), p_pay, jsonb_build_array(jsonb_build_object('invoice_id', current_setting('op.invoice'),
      'amount_cents', p_cents))))
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $setup$
begin
  perform set_config('op.customer', pg_temp.run_as(1, format(
    $s$select public.billing_customer_create_v1(%L, '{"company": "Atelier Lumi", "street": "1 rue du Port", "postal_code": "34120", "city": "Pezenas", "country_code": "FR", "vat_id": "FR12345678901"}'::jsonb, 'business')::text$s$,
    pg_temp.u(101))), false);
  perform set_config('op.order', pg_temp.run_as(1, format(
    $s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, 'PO-12', 'Aprons', %L::jsonb)::text$s$,
    pg_temp.u(101), current_setting('op.customer'),
    jsonb_build_array(jsonb_build_object('description', 'Linen apron', 'quantity', '12', 'unit_price', '24',
      'basis', 'net', 'supply', 'general', 'base_quantity', '1',
      'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62')))))::jsonb ->> 'order_id', false);
end $setup$;

-- ── PM-5: no invoice, unpaid, partly, a payment undone, paid ──
select is(pg_temp.payment(1, current_setting('op.order')),
  '{"state": "none", "invoice_id": null, "paid_minor": 0, "open_minor": 0, "given_up_minor": 0, "advance_minor": 0, "advance_pending_minor": 0,
    "advances": [], "deposits": [], "deposits_apply": false, "deposits_missing": [], "deposits_none_reason": null}'::jsonb,
  'a draft order has no invoice: its payment is none');
do $confirm$
begin
  perform pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text',
    pg_temp.u(101), current_setting('op.order')));
end $confirm$;
select is(pg_temp.payment(1, current_setting('op.order')) ->> 'state', 'none',
  'a confirmed order is not paid by inference: none while it has no invoice');
do $invoice$
declare v_prep jsonb;
begin
  v_prep := pg_temp.run_as(1, format(
    $s$select public.prepare_order_invoice_v1(%L, %L, pg_temp.today(), pg_temp.today() + 30)::text$s$,
    pg_temp.u(101), current_setting('op.order')))::jsonb;
  perform pg_temp.run_as(1, format($s$select public.invoice_customer_order_v1(%L, %L, %s, %L)::text$s$,
    pg_temp.u(101), current_setting('op.order'), v_prep ->> 'draft_revision', gen_random_uuid()));
  perform set_config('op.invoice', (select invoice_id from public.customer_order_invoicings
                                     where order_id = current_setting('op.order')::uuid)::text, false);
  perform set_config('op.total', (select total_cents from public.invoices
                                   where id = current_setting('op.invoice')::uuid)::text, false);
end $invoice$;
select ok(current_setting('op.total')::int > 0, 'fixture: the order is invoiced');
select is(pg_temp.said(current_setting('op.order')), 'unpaid|0|' || current_setting('op.total'),
  'invoiced and nothing paid: unpaid, the whole invoice open');
select is(pg_temp.payment(1, current_setting('op.order')) ->> 'invoice_id', current_setting('op.invoice'),
  'the payment names the order''s invoice');
select set_config('op.half', (current_setting('op.total')::int / 2)::text, false);
select set_config('op.p1', pg_temp.money_in(current_setting('op.half')::int)::text, false);
select alike(pg_temp.apply(current_setting('op.p1')::uuid, current_setting('op.half')::int), '{%',
  'fixture: half the invoice is paid');
select is(pg_temp.said(current_setting('op.order')),
  'partly|' || current_setting('op.half') || '|' || (current_setting('op.total')::int - current_setting('op.half')::int),
  'half paid: partly, with what was paid and what is open');
-- the payment undone, as a reversal of its money undoes the invoice's match
delete from public.invoice_match_payments where invoice_id = current_setting('op.invoice')::uuid;
delete from public.invoice_matches where invoice_id = current_setting('op.invoice')::uuid;
select is(pg_temp.said(current_setting('op.order')), 'unpaid|0|' || current_setting('op.total'),
  'the payment undone: the order is unpaid again');
select set_config('op.p2', pg_temp.money_in(current_setting('op.total')::int)::text, false);
select alike(pg_temp.run_as(1, format($s$select public.apply_payment_to_invoices(%L, %L, %L::jsonb)::text$s$,
  pg_temp.u(101), current_setting('op.p2'), jsonb_build_array(jsonb_build_object('invoice_id', current_setting('op.invoice'),
    'amount_cents', current_setting('op.total')::int)))), '{%', 'fixture: the whole invoice is paid');
select is(pg_temp.said(current_setting('op.order')), 'paid|' || current_setting('op.total') || '|0',
  'paid whole: paid, nothing open');
select is((pg_temp.run_as(1, format('select public.customer_orders_v1(%L)::text', pg_temp.u(101)))::jsonb -> 0
            #>> '{payment,state}'), 'paid', 'the list''s row says it too');
select is((select count(*)::int from public.customer_orders o, public.customer_order_revisions r
            where o.id = current_setting('op.order')::uuid and r.order_id = o.id
              and (r.header ? 'payment' or r.header ? 'paid' or r.frozen ? 'payment')), 0,
  'nothing of the payment is stored on the order: it is read from the invoice');

-- ── PM-6: an issuer without the finances right reads the state as the invoice list gives it, no more ──
select is(pg_temp.payment(2, current_setting('op.order')), pg_temp.payment(1, current_setting('op.order')),
  'an issuer who may not read the finances reads the same payment as the owner');
select is((select string_agg(k, ',' order by k) from jsonb_object_keys(pg_temp.payment(2, current_setting('op.order'))) k),
  'advance_minor,advance_pending_minor,advances,deposits,deposits_apply,deposits_missing,deposits_none_reason,given_up_minor,invoice_id,open_minor,paid_minor,state',
  'and only the state, the invoice, the three amounts and what was paid in advance');
select is((pg_temp.run_as(2, format($s$select count(*)::text from public.invoice_matches where invoice_id = %L$s$,
  current_setting('op.invoice')))), '1', 'what the invoice list reads to that issuer: the invoice''s match');
select alike(pg_temp.payment(3, current_setting('op.order')) #>> '{}', 'ERR %', 'a coworker reads no order and no payment');

-- ── an invoice cancelled, credited whole, credited in part ──
-- the setup's order again, confirmed and invoiced: op.order, op.invoice and op.total are the new one's
create function pg_temp.invoiced_again() returns text language plpgsql as $f$
declare v_o text; v_prep jsonb;
begin
  v_o := pg_temp.run_as(1, format(
    $s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, 'PO-13', 'Aprons', %L::jsonb)::text$s$,
    pg_temp.u(101), current_setting('op.customer'),
    jsonb_build_array(jsonb_build_object('description', 'Linen apron', 'quantity', '12', 'unit_price', '24',
      'basis', 'net', 'supply', 'general', 'base_quantity', '1',
      'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62')))))::jsonb ->> 'order_id';
  perform pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(101), v_o));
  v_prep := pg_temp.run_as(1, format(
    $s$select public.prepare_order_invoice_v1(%L, %L, pg_temp.today(), pg_temp.today() + 30)::text$s$, pg_temp.u(101), v_o))::jsonb;
  perform pg_temp.run_as(1, format($s$select public.invoice_customer_order_v1(%L, %L, %s, %L)::text$s$,
    pg_temp.u(101), v_o, v_prep ->> 'draft_revision', gen_random_uuid()));
  perform set_config('op.order', v_o, false);
  perform set_config('op.invoice', (select invoice_id from public.customer_order_invoicings where order_id = v_o::uuid)::text, false);
  perform set_config('op.total', (select total_cents from public.invoices where id = current_setting('op.invoice')::uuid)::text, false);
  return pg_temp.said(v_o);
end $f$;
-- a credit note of p_quantity of the twelve aprons; answers its id
create function pg_temp.credit(p_quantity text) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb) ->> ''invoice_id''',
    pg_temp.u(101), current_setting('op.invoice'), gen_random_uuid(),
    jsonb_build_array(jsonb_build_object('line_id',
      (select lines #>> '{0,commercial,line_id}' from public.invoices where id = current_setting('op.invoice')::uuid),
      'quantity', p_quantity))))
$$;
create function pg_temp.voided(p_invoice text) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.void_invoice(%L)::text', p_invoice))
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

select set_config('op.said', pg_temp.invoiced_again(), false);
select is(current_setting('op.said') || '|' || pg_temp.voided(current_setting('op.invoice')),
  'unpaid|0|' || current_setting('op.total') || '|', 'fixture: a second order, invoiced, its invoice then cancelled');
select is(pg_temp.said(current_setting('op.order')), 'void|0|0', 'a cancelled invoice counts for nothing: void, nothing paid, nothing open');
select is((pg_temp.run_as(1, format('select public.customer_order_v1(%L, %L)::text', pg_temp.u(101), current_setting('op.order')))::jsonb ->> 'status')
          || '|' || (pg_temp.payment(1, current_setting('op.order')) ->> 'invoice_id'),
  'invoiced|' || current_setting('op.invoice'), 'the order stays invoiced and still names that invoice');

select set_config('op.said', pg_temp.invoiced_again(), false);
select set_config('op.credit', pg_temp.credit('3'), false);
select set_config('op.rest', (current_setting('op.total')::int * 9 / 12)::text, false);
select is(pg_temp.said(current_setting('op.order')), 'unpaid|0|' || current_setting('op.rest'),
  'a quarter credited and nothing paid: unpaid, only the rest open');
select set_config('op.p3', pg_temp.money_in(current_setting('op.rest')::int)::text, false);
select alike(pg_temp.apply(current_setting('op.p3')::uuid, current_setting('op.rest')::int), '{%', 'fixture: the rest is paid');
select is(pg_temp.said(current_setting('op.order')), 'paid|' || current_setting('op.rest') || '|0',
  'credited in part and the rest paid: paid, nothing open');

select set_config('op.said', pg_temp.invoiced_again(), false);
select set_config('op.credit', pg_temp.credit('12'), false);
select is(pg_temp.said(current_setting('op.order')), 'credited|0|0', 'credited whole: credited, never unpaid');

select set_config('op.said', pg_temp.invoiced_again(), false);
select set_config('op.credit', pg_temp.credit('3'), false);
select is(pg_temp.voided(current_setting('op.credit')), '', 'fixture: the credit note is itself cancelled');
select is(pg_temp.said(current_setting('op.order')), 'unpaid|0|' || current_setting('op.total'),
  'a cancelled credit note does not count: the whole invoice is open');

select * from finish();
rollback;
