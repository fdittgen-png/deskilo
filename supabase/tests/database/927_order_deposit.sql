-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Money that comes in for a confirmed order before its invoice gets its deposit invoice and its VAT (order_deposits, 1463).
-- A confirmed payment recorded on an order makes one deposit invoice of exactly its amount, paid with that payment; the
-- final invoice takes every deposit off. A deposit can also be asked on an order that has no quote. Where a deposit invoice
-- is not known, nothing changes. What the issuer misses is kept on the payment, and a command makes the deposit later, once.
-- A payment taken back credits its deposit in full. Rolled back.
begin;
select plan(35);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00568110' || lpad(n::text, 4, '0'))::uuid;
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
       'orderdeposit' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
-- 1 owner and issuer; 2 an admin who only reads the finances; 3 a coworker; 4 the owner of another business
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, role_permissions)
select pg_temp.u(w.id), w.name, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(w.owner), 'prod',
       '{"invoicing": true, "bankImport": true, "standaloneInvoicing": true, "billingCustomers": true, "salesOrders": true}'::jsonb,
       'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '4 avenue de Castelnau, 34120 Pézenas', '{"admin": ["viewFinances"], "member": ["makeReservations"]}'::jsonb
  from (values (101, 'Order deposit', 1), (102, 'Another business', 4)) w(id, name, owner);
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where vat_regime_confirmed_at is null;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active', '2026-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01'),
       (pg_temp.u(302), pg_temp.u(101), 'Réduit 10 %', 10, 'S', false, true, '2000-01-01');
-- no approval policy: a payment assigned to an invoice stands at once
delete from public.validation_policies where workspace_id = pg_temp.u(101);

-- a new customer of the business; answers its subject
create function pg_temp.customer(p_company text) returns text language sql as $$
  select pg_temp.must(1, format('select public.billing_customer_create_v1(%L, %L::jsonb, ''business'')::text', pg_temp.u(101),
    jsonb_build_object('company', p_company, 'street', '1 rue du Port', 'postal_code', '34120', 'city', 'Pezenas',
      'country_code', 'FR') || case when p_company = 'Atelier Lumi' then '{"vat_id": "FR12345678901"}'::jsonb else '{}'::jsonb end))
$$;
-- the statement that records p_cents of order p_o under request p_r, in business p_w
create function pg_temp.pay_sql(p_o text, p_cents int, p_r int, p_w int default 101) returns text language sql as $$
  select format('select public.record_order_payment_v1(%L, %L, %s, ''bank_transfer'', nullif(current_setting(''dep.paid_on'', true), '''')::date, ''Deposit'', %L)::text',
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
  -- called without the two helpers above: the confirmation makes the deposit invoice inside a trigger, and the engine that
  -- runs this file on a developer's machine has a small stack
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(2), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  perform public.respond_to_event(p_event::uuid, true);
  execute 'reset role';
  select id into strict v_id from public.ledger_entries
   where event_id = p_event::uuid and kind = 'credit' and category = 'payment';
  return v_id;
end $f$;
-- the payment of order p_o as user 1 reads it, and its advance alone
create function pg_temp.payment(p_o text) returns jsonb language sql as $$
  select pg_temp.must(1, format('select public.customer_order_v1(%L, %L)::text', pg_temp.u(101), p_o))::jsonb -> 'payment'
$$;
create function pg_temp.advance(p_o text) returns text language sql as $$ select pg_temp.payment(p_o) ->> 'advance_minor' $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- a confirmed order over the lines [p_lines]; answers its id
create function pg_temp.new_order(p_lines jsonb) returns text language plpgsql as $f$
declare v_o text;
begin
  v_o := pg_temp.must(1, format('select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, ''PO-12'', '''', %L::jsonb)::text',
    pg_temp.u(101), current_setting('dep.customer'), p_lines))::jsonb ->> 'order_id';
  perform pg_temp.must(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(101), v_o));
  return v_o;
end $f$;
-- a line of [p_gross] with its VAT, at the rate [p_rate], goods or a service
create function pg_temp.line(p_gross text, p_rate int default 301, p_supply text default 'general') returns jsonb language sql as $$
  select jsonb_build_object('description', 'Line ' || p_gross, 'quantity', '1', 'unit_price', p_gross, 'basis', 'gross',
    'supply', p_supply, 'base_quantity', '1', 'vat_rate_id', pg_temp.u(p_rate),
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62'))
$$;
-- a payment of order [p_o] recorded and accepted; answers its credit
create function pg_temp.paid(p_o text, p_cents int, p_r int) returns uuid language sql as $$
  select pg_temp.confirmed(pg_temp.must(1, pg_temp.pay_sql(p_o, p_cents, p_r)))
$$;
-- the final invoice of order [p_o]; answers its id, or the refusal
create function pg_temp.final_invoice(p_o text, p_r int) returns text language plpgsql as $f$
declare v jsonb;
begin
  v := pg_temp.must(1, format('select public.prepare_order_invoice_v1(%L, %L, %L, %L)::text', pg_temp.u(101), p_o, pg_temp.today(), pg_temp.today() + 30))::jsonb;
  if jsonb_array_length(v #> '{preview,missing}') > 0 then return 'missing ' || (v #>> '{preview,missing}'); end if;
  v := pg_temp.must(1, format('select public.invoice_customer_order_v1(%L, %L, %s, %L, %L)::text', pg_temp.u(101), p_o,
         v ->> 'draft_revision', pg_temp.u(p_r), v ->> 'review_digest'))::jsonb;
  return v ->> 'invoice_id';
end $f$;
-- what the deposit made from credit [p_ledger] says: its total, its VAT, what is open on it and whether it stands
create function pg_temp.deposit_of(p_ledger uuid) returns text language sql as $$
  select i.total_cents || '|' || (i.total_cents - (select sum(public.invoice_line_net_cents(l)) from jsonb_array_elements(i.lines) l))
         || '|' || greatest(i.total_cents - public.invoice_settled_cents(i.id), 0) || '|'
         || exists (select 1 from public.invoices c where c.credit_of_invoice_id = i.id and c.voided_at is null)
    from public.customer_quote_deposits d join public.invoices i on i.id = d.invoice_id where d.payment_ledger_id = p_ledger
$$;
create function pg_temp.deposits(p_o text) returns int language sql as $$
  select count(*)::int from public.customer_quote_deposits where order_id = p_o::uuid
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
do $setup$
begin
  perform set_config('dep.customer', pg_temp.customer('Atelier Lumi'), false);
  perform set_config('dep.a', pg_temp.new_order(jsonb_build_array(pg_temp.line('1200'))), false);
end $setup$;

-- ── the first case: 300.00 received on an order of 1200.00 without a quote ──
select set_config('dep.paid_on', (pg_temp.today() - 40)::text, false);
select is(pg_temp.run_as(1, format('select (public.order_payment_deposit_v1(%L, %L, 30000) - ''currency'')::text', pg_temp.u(101), current_setting('dep.a')))::jsonb,
  '{"state": "made", "amount_minor": 30000, "vat_minor": 5000, "missing": []}'::jsonb, 'before it is recorded the page reads the deposit invoice and its VAT');
select is(pg_temp.deposits(current_setting('dep.a')), 0, 'and reading it makes nothing');
do $$ begin perform set_config('dep.e1', pg_temp.must(1, pg_temp.pay_sql(current_setting('dep.a'), 30000, 501)), false); end $$;
select is(pg_temp.deposits(current_setting('dep.a')), 0, 'a pending payment makes no invoice');
select is(pg_temp.payment(current_setting('dep.a')) ->> 'advance_pending_minor', '30000', 'and counts against the total');
do $$ begin perform set_config('dep.l1', pg_temp.confirmed(current_setting('dep.e1'))::text, false); end $$;
select is(pg_temp.deposit_of(current_setting('dep.l1')::uuid), '30000|5000|0|false', 'confirmed, it has a deposit invoice of 300.00 with 50.00 VAT, paid');
select is((select i.issuer_member_id = pg_temp.u(201) from public.invoices i join public.customer_quote_deposits d on d.invoice_id = i.id
            where d.order_id = current_setting('dep.a')::uuid), true, 'in the name of who recorded the payment');
select is((select (p.matched_at at time zone 'Europe/Paris')::date from public.invoice_match_payments p where p.payment_ledger_id = current_setting('dep.l1')::uuid),
  pg_temp.today() - 40, 'its VAT falls due on the day the money came in');
select is(pg_temp.payment(current_setting('dep.a')) ->> 'advance_minor', '0', 'the payment has nothing left');
select is((select jsonb_agg(x - 'invoice_id' - 'number' - 'asked_on') from jsonb_array_elements(pg_temp.payment(current_setting('dep.a')) -> 'deposits') x),
  jsonb_build_array(jsonb_build_object('from_payment', true, 'amount_minor', 30000, 'vat_minor', 5000, 'due_minor', 0)), 'the order names its deposit');
select is(pg_temp.pay(current_setting('dep.a'), 90001, 502), 'ERR DKC18 90000', 'what a deposit used still counts against the total');
do $$ begin perform set_config('dep.f1', pg_temp.final_invoice(current_setting('dep.a'), 601), false); end $$;
select is((select total_cents from public.invoices where id = current_setting('dep.f1')::uuid), 90000, 'the final invoice leaves 900.00 to pay');

-- ── three payments use the total up ──
do $$ begin
  perform set_config('dep.b', pg_temp.new_order(jsonb_build_array(pg_temp.line('100'))), false);
  perform pg_temp.paid(current_setting('dep.b'), 3333, 511);
  perform pg_temp.paid(current_setting('dep.b'), 3333, 512);
  perform pg_temp.paid(current_setting('dep.b'), 3334, 513);
  perform set_config('dep.f2', pg_temp.final_invoice(current_setting('dep.b'), 602), false);
end $$;
select is(pg_temp.deposits(current_setting('dep.b')), 3, 'three payments make three deposits');
select is((select total_cents from public.invoices where id::text = current_setting('dep.f2')), 0, 'and a final invoice of 0.00');
select is((select sum(i.total_cents) || '|' || sum(i.total_cents - (select sum(public.invoice_line_net_cents(l)) from jsonb_array_elements(i.lines) l))
             from public.invoices i where i.id::text = current_setting('dep.f2')
                or i.id in (select invoice_id from public.customer_quote_deposits where order_id = current_setting('dep.b')::uuid)),
  '10000|1667', 'the VAT of all documents together is the VAT of the order');

-- ── two rates ──
do $$ begin
  perform set_config('dep.c', pg_temp.new_order(jsonb_build_array(pg_temp.line('60'), pg_temp.line('40', 302))), false);
  perform set_config('dep.l3', pg_temp.paid(current_setting('dep.c'), 9000, 521)::text, false);
  perform set_config('dep.l4', pg_temp.paid(current_setting('dep.c'), 1000, 522)::text, false);
end $$;
select is((select string_agg(x.r || ':' || x.g, ',' order by x.r) from (
    select trim_scale((l ->> 'vat_percent')::numeric)::text as r, sum((l ->> 'amount_cents')::int) as g from public.customer_quote_deposits d
      join public.invoices i on i.id = d.invoice_id cross join jsonb_array_elements(i.lines) l
     where d.order_id = current_setting('dep.c')::uuid group by 1) x), '10:4000,20:6000', 'two deposits take what each rate still has');

-- ── an asked deposit on an order without a quote ──
do $$ begin
  perform set_config('dep.d', pg_temp.new_order(jsonb_build_array(pg_temp.line('200'))), false);
  perform set_config('dep.prep', pg_temp.must(1, format('select public.prepare_order_deposit_v1(%L, %L, 25, null, %L)::text', pg_temp.u(101), current_setting('dep.d'), pg_temp.today() + 10)), false);
  perform set_config('dep.asked', pg_temp.must(1, format('select public.issue_order_deposit_v1(%L, %L, %s, %L, null)::text', pg_temp.u(101), current_setting('dep.d'),
    current_setting('dep.prep')::jsonb ->> 'draft_revision', pg_temp.u(531))), false);
end $$;
select is(current_setting('dep.prep')::jsonb ->> 'amount_minor', '5000', 'an order without a quote asks for a quarter');
select is(pg_temp.pay(current_setting('dep.d'), 1000, 532), (select 'ERR DKQ23 ' || jsonb_build_object('number', i.number, 'due_minor', 5000)::text
  from public.invoices i where i.id::text = current_setting('dep.asked')::jsonb ->> 'invoice_id'), 'while it is unpaid a payment is recorded on that invoice');
select is(pg_temp.run_as(1, format('select public.prepare_order_deposit_v1(%L, %L, 10, null, %L)::text', pg_temp.u(101), current_setting('dep.d'), pg_temp.today() + 10)),
  pg_temp.pay(current_setting('dep.d'), 1000, 533), 'and no second one is asked');
select is(pg_temp.final_invoice(current_setting('dep.d'), 603), 'missing ["deposit_unpaid"]', 'the final invoice waits for it');

-- ── something the issuer misses, made later, and once ──
do $$ begin
  perform set_config('dep.e', pg_temp.new_order(jsonb_build_array(pg_temp.line('100'))), false);
  update public.workspaces set legal_id = '', vat_id = '', address = '', street = '', city = '', postal_code = '' where id = pg_temp.u(101);
  perform set_config('dep.l5', pg_temp.paid(current_setting('dep.e'), 5000, 541)::text, false);
end $$;
select is(pg_temp.deposits(current_setting('dep.e')), 0, 'the payment is confirmed without a deposit invoice');
select isnt(pg_temp.payment(current_setting('dep.e')) #>> '{deposits_missing,0,missing}', null, 'and the order says what is missing');
select is(pg_temp.payment(current_setting('dep.e')) ->> 'advance_minor', '5000', 'it stays a credit');
update public.workspaces set legal_id = '30326504500014', vat_id = 'FR40303265045', address = '4 avenue de Castelnau, 34120 Pézenas',
       street = '4 avenue de Castelnau', city = 'Pézenas', postal_code = '34120' where id = pg_temp.u(101);
select is((pg_temp.run_as(1, format('select public.make_order_deposit_v1(%L, %L, %L)::text', pg_temp.u(101), current_setting('dep.e'), current_setting('dep.l5')))::jsonb ->> 'state'), 'made', 'it is made later from the same payment');
select is((pg_temp.run_as(1, format('select public.make_order_deposit_v1(%L, %L, %L)::text', pg_temp.u(101), current_setting('dep.e'), current_setting('dep.l5')))::jsonb ->> 'state') || pg_temp.deposits(current_setting('dep.e')), 'made1', 'and not twice');
select is(pg_temp.payment(current_setting('dep.e')) -> 'deposits_missing', '[]'::jsonb, 'nothing is missing any more');

-- ── a payment taken back ──
do $$ begin
  perform set_config('dep.other', pg_temp.customer('Hanna Weiss'), false);
end $$;
select is(left(pg_temp.run_as(1, format('select public.move_payment_credit_v1(%L, %L, ''wrong customer'', %L)::text', current_setting('dep.l5'), current_setting('dep.other'), pg_temp.u(551))), 3) || '', '{"i', 'a payment with a deposit is moved to another customer');
select is(pg_temp.deposit_of(current_setting('dep.l5')::uuid), '5000|833|0|true', 'its deposit is credited in full, and nothing is open on it');
select is(jsonb_array_length(pg_temp.payment(current_setting('dep.e')) -> 'deposits'), 0, 'and stands no more');
select is(left(pg_temp.run_as(1, format('select public.move_payment_credit_v1(%L, %L, ''wrong customer'', %L)::text', current_setting('dep.l1'), current_setting('dep.other'), pg_temp.u(552))), 3) || '', '{"i', 'after the final invoice too');
select is(pg_temp.deposit_of(current_setting('dep.l1')::uuid), '30000|5000|30000|false', 'the deposit is then unpaid again');

-- ── cancelled afterwards, refused, the VAT that changed, the same request ──
do $$ begin
  perform pg_temp.must(1, format('select public.cancel_customer_order_v1(%L, %L, ''no longer needed'')::text', pg_temp.u(101), current_setting('dep.c')));
  perform set_config('dep.g', pg_temp.new_order(jsonb_build_array(pg_temp.line('100'))), false);
  perform set_config('dep.e6', pg_temp.pay(current_setting('dep.g'), 2000, 561), false);
  perform pg_temp.must(2, format('select public.respond_to_event(%L, false)::text', current_setting('dep.e6')));
end $$;
select is(jsonb_array_length(pg_temp.payment(current_setting('dep.c')) -> 'deposits'), 2, 'a cancelled order still names the deposits that stand');
select is(pg_temp.deposits(current_setting('dep.g')), 0, 'a refused payment makes no deposit');
select is(pg_temp.run_as(1, format('select public.record_order_payment_v1(%L, %L, 2000, ''bank_transfer'', null, '''', %L, 111)::text', pg_temp.u(101), current_setting('dep.g'), pg_temp.u(562))),
  'ERR DKQ02 {"vat_minor": 333}', 'a payment is refused when its VAT is not what was shown');

-- ── a country without a known deposit invoice ──
delete from public.tax_reference where domain = 'issuing_gate' and key = 'quote_deposit' and country = 'FR';
select is(pg_temp.run_as(1, format('select public.order_payment_deposit_v1(%L, %L, 1000) ->> ''state''', pg_temp.u(101), current_setting('dep.g'))), 'none', 'elsewhere no deposit is announced');
do $$ begin perform pg_temp.paid(current_setting('dep.g'), 1000, 563); end $$;
select is(pg_temp.deposits(current_setting('dep.g')) || pg_temp.advance(current_setting('dep.g')), '01000', 'and a payment stays an advance');
select * from finish();
rollback;
