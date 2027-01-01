-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Money that comes in for a confirmed order before its invoice gets its deposit invoice and its VAT (order_deposits, 1467).
-- A confirmed payment recorded on an order makes one deposit invoice of exactly its amount, paid with that payment; the
-- final invoice takes every deposit off. A deposit can also be asked on an order that has no quote. Where a deposit invoice
-- is not known, nothing changes. What the issuer misses is kept on the payment, and a command makes the deposit later, once.
-- A payment taken back credits its deposit in full. Rolled back.
begin;
select plan(67);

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
       '{"invoicing": true, "bankImport": true, "standaloneInvoicing": true, "billingCustomers": true, "salesOrders": true, "invoiceCreditNotes": true}'::jsonb,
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
create function pg_temp.new_order(p_lines jsonb, p_type text default 'sales') returns text language plpgsql as $f$
declare v_o text;
begin
  v_o := pg_temp.must(1, format('select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, ''PO-12'', '''', %L::jsonb, %L::jsonb)::text',
    pg_temp.u(101), current_setting('dep.customer'), p_lines, jsonb_build_object('order_type', p_type)))::jsonb ->> 'order_id';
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
-- the open draft of order [p_o] confirmed as user 1, or the refusal
create function pg_temp.confirm_draft(p_o text) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, %s, %s)::jsonb ->> ''revision''', pg_temp.u(101), p_o, r.revision, r.draft_version))
    from public.customer_order_revisions r where r.order_id = p_o::uuid and r.status = 'draft'
$$;
-- order [p_o] amended to the lines [p_lines] and left open
create function pg_temp.amended(p_o text, p_lines jsonb) returns void language plpgsql as $f$
begin
  perform pg_temp.must(1, format('select public.amend_customer_order_v1(%L, %L)::text', pg_temp.u(101), p_o));
  perform pg_temp.must(1, format('select public.save_customer_order_draft_v1(%L, %L, %s, %L, null, null, ''PO-12'', '''', %L::jsonb)::text', pg_temp.u(101), p_o,
    (select r.draft_version from public.customer_order_revisions r where r.order_id = p_o::uuid and r.status = 'draft'), current_setting('dep.customer'), p_lines));
end $f$;
-- [p_cents] of the deposit made from credit [p_ledger] given back with a credit note over a share of each line
create function pg_temp.credit_part(p_ledger uuid, p_quantity text) returns text language sql as $$
  select pg_temp.must(1, format('select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), i.id, gen_random_uuid(),
    (select jsonb_agg(jsonb_build_object('line_id', l #>> '{commercial,line_id}', 'quantity', p_quantity)) from jsonb_array_elements(i.lines) l)))
    from public.customer_quote_deposits d join public.invoices i on i.id = d.invoice_id where d.payment_ledger_id = p_ledger
$$;
-- what the page reads before a payment of [p_cents] on order [p_o], or the refusal
create function pg_temp.told(p_o text, p_cents int) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.order_payment_deposit_v1(%L, %L, %s) ->> ''state''', pg_temp.u(101), p_o, p_cents))
$$;
-- all documents of order [p_o]: their total and their VAT
create function pg_temp.documents(p_o text) returns text language sql as $$
  select sum(i.total_cents) || '|' || sum(i.total_cents - (select sum(public.invoice_line_net_cents(l)) from jsonb_array_elements(i.lines) l)) from public.invoices i
   where i.id in (select invoice_id from public.customer_quote_deposits where order_id = p_o::uuid union all select invoice_id from public.customer_order_invoicings where order_id = p_o::uuid)
$$;
create function pg_temp.advances_of(p_o text) returns bigint language sql as $$
  select public.customer_order_prepaid_minor(o) from public.customer_orders o where o.id = p_o::uuid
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
select is((select coalesce(i.service_date::text, 'none') || '|' || coalesce(i.period, 'none') || '|' || coalesce(i.title, 'none') || '|' || coalesce(i.lines #>> '{0,commercial,tax_facts,tax_point}', 'none') from public.invoices i join public.customer_quote_deposits d on d.invoice_id = i.id
            where d.order_id = current_setting('dep.a')::uuid), (pg_temp.today() - 40) || '|none|' || (pg_temp.today() - 40) || '|' || (pg_temp.today() - 40), 'its deposit invoice states the day the money came in');
select is(pg_temp.payment(current_setting('dep.a')) ->> 'advance_minor', '0', 'the payment has nothing left');
select is((select jsonb_agg(x - 'invoice_id' - 'number' - 'asked_on') from jsonb_array_elements(pg_temp.payment(current_setting('dep.a')) -> 'deposits') x),
  jsonb_build_array(jsonb_build_object('from_payment', true, 'amount_minor', 30000, 'vat_minor', 5000, 'due_minor', 0, 'given_up_minor', 0)), 'the order names its deposit');
select is(pg_temp.pay(current_setting('dep.a'), 90001, 502), 'ERR DKC18 90000', 'what a deposit used still counts against the total');
do $$ begin perform set_config('dep.f1', pg_temp.final_invoice(current_setting('dep.a'), 601), false); end $$;
select is((select total_cents from public.invoices where id = current_setting('dep.f1')::uuid), 90000, 'the final invoice leaves 900.00 to pay');
-- the customer reads German: the next deposit and the invoice that takes it off are German, line and paper (1585)
do $$ begin
  insert into public.member_preference_overrides (member_id, preferences) values (current_setting('dep.customer')::uuid, '{"preferred_locale": "de"}');
  update public.members set status = status where id = current_setting('dep.customer')::uuid;
  perform set_config('dep.g', pg_temp.new_order(jsonb_build_array(pg_temp.line('100'))), false);
  perform set_config('dep.gl', pg_temp.paid(current_setting('dep.g'), 5000, 503)::text, false);
  perform set_config('dep.gf', pg_temp.final_invoice(current_setting('dep.g'), 603), false);
end $$;
select is((select string_agg(i.document_language || ': ' || (i.lines -> -1 ->> 'label'), ' | ' order by i.total_cents, i.number) from public.invoices i
            where i.id in (current_setting('dep.gf')::uuid, (select d.invoice_id from public.customer_quote_deposits d where d.payment_ledger_id = current_setting('dep.gl')::uuid))),
  (select 'de: Anzahlung: Auftrag ' || o.reference || ' | de: Abzüglich Anzahlungsrechnung Nr. ' || i.number from public.customer_orders o, public.customer_quote_deposits d
     join public.invoices i on i.id = d.invoice_id where o.id = current_setting('dep.g')::uuid and d.payment_ledger_id = current_setting('dep.gl')::uuid), 'an order of a customer who reads German: both lines are German');
do $$ begin
  delete from public.member_preference_overrides where member_id = current_setting('dep.customer')::uuid;
  update public.members set status = status where id = current_setting('dep.customer')::uuid;
end $$;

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
select is((pg_temp.payment(current_setting('dep.e')) #>> '{deposits_missing,0,missing}' is not null) || '|' || (pg_temp.payment(current_setting('dep.e')) ->> 'deposits_apply'), 'true|true', 'and the order says what is missing, and that a payment on it makes a deposit invoice');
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

-- ── the page refuses what the command refuses, and only its own dry run is one ──
do $$ begin perform set_config('dep.h', pg_temp.new_order(jsonb_build_array(pg_temp.line('100'))), false); end $$;
select is(pg_temp.told(current_setting('dep.d'), 1000), pg_temp.pay(current_setting('dep.d'), 1000, 701), 'the page names the unpaid deposit as the command does');
select is(pg_temp.told(current_setting('dep.h'), 10001), 'ERR DKC18 10000', 'and what is left when the amount is above it');
select is(pg_temp.told(current_setting('dep.a'), 100) || pg_temp.told(current_setting('dep.c'), 100), 'ERR DKQ03ERR DKQ03', 'and an order that is invoiced or cancelled');
do $$ begin
  alter table public.workspaces disable trigger user;
  update public.workspaces set currency_code = 'GBP' where id = pg_temp.u(101);
  perform set_config('dep.gbp', pg_temp.told(current_setting('dep.h'), 100) || '/' || pg_temp.pay(current_setting('dep.h'), 100, 702), false);
  update public.workspaces set currency_code = 'EUR' where id = pg_temp.u(101);
  alter table public.workspaces enable trigger user;
end $$;
select is(current_setting('dep.gbp'), 'ERR DKQ06 currency/ERR DKQ06 currency', 'and an order in another currency');
create function pg_temp.stopped() returns trigger language plpgsql as $f$ begin raise exception 'the issuer refuses' using errcode = 'DKI02'; end $f$;
create trigger stopped before insert on public.invoices for each row execute function pg_temp.stopped();
select is(pg_temp.told(current_setting('dep.h'), 100), 'ERR DKI02', 'a refusal of the issuer is never read as made');
drop trigger stopped on public.invoices;

-- ── a payment while an amendment is open; an amendment below the deposits ──
do $$ begin
  perform pg_temp.amended(current_setting('dep.h'), jsonb_build_array(pg_temp.line('40')));
  perform set_config('dep.l7', pg_temp.paid(current_setting('dep.h'), 5000, 711)::text, false);
end $$;
select is(pg_temp.deposit_of(current_setting('dep.l7')::uuid), '5000|833|0|false', 'money that comes in while an amendment is open has its deposit invoice');
select is(pg_temp.confirm_draft(current_setting('dep.h')), 'ERR DKQ16 advance,1000', 'the amendment is not confirmed below the deposits that stand');
do $$ begin perform pg_temp.credit_part(current_setting('dep.l7')::uuid, '0.2'); end $$;
select is(pg_temp.confirm_draft(current_setting('dep.h')), '2', 'and is once the difference was credited');
select is(pg_temp.advances_of(current_setting('dep.h')), 4000::bigint, 'the credited part counts no more');

-- ── a payment taken back at the bank while its deposit is credited in part; at the counter ──
do $$ declare v_statement uuid; v_line uuid; begin
  insert into public.bank_statements (workspace_id, format, account, currency, source_sha256, period_from, period_to)
  values (pg_temp.u(101), 'camt053', 'FR7630006000011234567890189', 'EUR', repeat('a', 64), '2026-10-01', '2026-10-31') returning id into v_statement;
  insert into public.bank_statement_lines (statement_id, workspace_id, account, position, booking_date, value_date, amount_cents, currency, transaction_id, reference,
                                           line_hash, payment_ledger_id)
  values (v_statement, pg_temp.u(101), 'FR7630006000011234567890189', 1, '2026-10-20', '2026-10-21', 5000, 'EUR', 'DEP1', 'RF1', repeat('7', 64), current_setting('dep.l7')::uuid) returning id into v_line;
  perform set_config('dep.back', pg_temp.run_as(1, format('select public.unmatch_bank_line_in_v1(%L, ''returned'', %L)::text', v_line, pg_temp.u(721))), false);
end $$;
select is((select count(*) from public.bank_line_payment_reversals where payment_ledger_id = current_setting('dep.l7')::uuid)::text || left(current_setting('dep.back'), 1), '1{',
  'the bank takes the payment back though its deposit was credited in part');
select is(pg_temp.deposit_of(current_setting('dep.l7')::uuid), '5000|833|4000|true', 'the rest of the deposit is unpaid again');
select is(pg_temp.advances_of(current_setting('dep.h')), 4000::bigint, 'and still counts, once');
select is(pg_temp.pay(current_setting('dep.h'), 100, 722) || '/' || pg_temp.told(current_setting('dep.h'), 100), (select replace('ERR DKQ23 X/ERR DKQ23 X', 'X', jsonb_build_object('number', i.number, 'due_minor', 4000)::text)
  from public.customer_quote_deposits d join public.invoices i on i.id = d.invoice_id where d.payment_ledger_id = current_setting('dep.l7')::uuid), 'a payment names the deposit left without its money');
create function pg_temp.back_at_counter(p_ledger uuid) returns void language plpgsql as $f$
declare v_back uuid; c record;
begin
  for c in select conname from pg_constraint where conrelid = 'public.counter_payment_reversals'::regclass and contype = 'f' and confrelid = 'public.counter_receipts'::regclass loop
    execute format('alter table public.counter_payment_reversals drop constraint %I', c.conname);
  end loop;
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period)
  select workspace_id, member_id, 'charge', 'refund', amount_cents, 'Given back at the till', period from public.ledger_entries where id = p_ledger returning id into v_back;
  insert into public.counter_payment_reversals (workspace_id, payment_receipt_id, reversal_receipt_id, invoice_id, payment_ledger_id, ledger_reversal_id, reversal_event_id,
                                                amount_minor, request_id, actor_member_id)
  select d.workspace_id, gen_random_uuid(), gen_random_uuid(), d.invoice_id, p_ledger, v_back, (select le.event_id from public.ledger_entries le where le.id = p_ledger), d.amount_minor, gen_random_uuid(), pg_temp.u(201)
    from public.customer_quote_deposits d where d.payment_ledger_id = p_ledger;
end $f$;
do $$ begin
  perform set_config('dep.i', pg_temp.new_order(jsonb_build_array(pg_temp.line('100'))), false);
  perform set_config('dep.l8', pg_temp.paid(current_setting('dep.i'), 5000, 731)::text, false);
  perform pg_temp.back_at_counter(current_setting('dep.l8')::uuid);
  perform set_config('dep.l9', pg_temp.paid(current_setting('dep.i'), 5000, 732)::text, false);
  perform pg_temp.credit_part(current_setting('dep.l9')::uuid, '0.5');
  perform pg_temp.back_at_counter(current_setting('dep.l9')::uuid);
end $$;
select is(pg_temp.deposit_of(current_setting('dep.l8')::uuid) || ' ' || pg_temp.deposit_of(current_setting('dep.l9')::uuid), '5000|833|0|true 5000|833|2500|true',
  'at the counter a standing deposit is credited in full, one credited in part is unpaid again');

-- ── who assigned the payment, and a retail order ──
insert into public.validation_policies (workspace_id, event_type, required_count, validator_scope) values (pg_temp.u(101), 'invoice_payment', 1, 'admins');
do $$ begin
  perform set_config('dep.j', pg_temp.new_order(jsonb_build_array(pg_temp.line('100'))), false);
  perform set_config('dep.l10', pg_temp.paid(current_setting('dep.j'), 5000, 741)::text, false);
end $$;
delete from public.validation_policies where workspace_id = pg_temp.u(101);
select is((select e.status || '|' || (e.actor_member_id = pg_temp.u(201)) || '|' || (d.member_id = pg_temp.u(202)) || '|' || d.decision
             from public.invoice_match_payments p join public.events e on e.id = p.event_id left join public.event_decisions d on d.event_id = e.id
            where p.payment_ledger_id = current_setting('dep.l10')::uuid), 'confirmed|true|true|accept', 'a rule for invoice payments asks nobody twice; the history says who confirmed the money');
do $$ begin
  perform set_config('dep.k', pg_temp.new_order(jsonb_build_array(pg_temp.line('100')), 'retail'), false);
  perform set_config('dep.l11', pg_temp.paid(current_setting('dep.k'), 10000, 742)::text, false);
  perform set_config('dep.f3', pg_temp.final_invoice(current_setting('dep.k'), 743), false);
end $$;
select is(pg_temp.deposits(current_setting('dep.k')) || '|' || (select i.total_cents || '|' || public.invoice_settled_cents(i.id) from public.invoices i where i.id::text = current_setting('dep.f3')),
  '1|0|0', 'a payment on a retail order makes its deposit invoice, and the final invoice takes it off');

-- ── goods, a charge that goes with goods, no VAT, withdrawn, twice, a quote's deposit of before ──
do $$ declare v text; begin
  update public.workspaces set feature_flags = feature_flags || '{"services": true, "stockManagement": true, "deliveryCharges": true, "customerQuotes": true}' where id = pg_temp.u(101);
  insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable, vat_rate_id)
  values (pg_temp.u(401), pg_temp.u(101), 'Lamp', 6000, true, 'piece', 'none', true, pg_temp.u(301));
  perform pg_temp.must(1, format('select public.save_charge_code_v1(%L, %L, %L::jsonb)::text', pg_temp.u(101), gen_random_uuid(),
    '{"code": "PORT", "label": "Freight", "vat_mode": "follow", "auto": "per_order", "amount_minor": 1000, "free_from_minor": null, "active": true}'));
  perform set_config('dep.lamp', (pg_temp.line('60', 301, 'goods') || jsonb_build_object('item_id', pg_temp.u(401), 'price_source', 'manual'))::text, false);
  perform set_config('dep.m', pg_temp.new_order(jsonb_build_array(current_setting('dep.lamp')::jsonb, pg_temp.line('40'),
    '{"description": "Freight", "unit_price": "12", "basis": "gross", "supply": "general", "charge": {"code": "PORT", "auto": false}}'::jsonb)), false);
  perform set_config('dep.l12', pg_temp.paid(current_setting('dep.m'), 5600, 751)::text, false);
end $$;
select is((select string_agg((l #>> '{commercial,deposit,for}') || ':' || (l ->> 'amount_cents'), ',' order by l #>> '{commercial,deposit,for}')
             from public.customer_quote_deposits d join public.invoices i on i.id = d.invoice_id cross join jsonb_array_elements(i.lines) l
            where d.payment_ledger_id = current_setting('dep.l12')::uuid), 'goods:3600,service:2000', 'a deposit is split over goods, their freight with them, and services');
do $$ declare v_event text; begin
  insert into public.vat_rates (id, workspace_id, label, percent, category, active, valid_from) values (pg_temp.u(303), pg_temp.u(101), 'Franchise', 0, 'E', true, '2000-01-01');
  update public.workspaces set vat_regime = 'exempt', vat_id = '' where id = pg_temp.u(101);
  perform set_config('dep.n', pg_temp.new_order(jsonb_build_array(pg_temp.line('100', 303))), false);
  perform set_config('dep.l13', pg_temp.paid(current_setting('dep.n'), 4000, 752)::text, false);
  perform set_config('dep.n.final', pg_temp.final_invoice(current_setting('dep.n'), 753), false);
  update public.workspaces set vat_regime = 'vat_registered', vat_id = 'FR40303265045' where id = pg_temp.u(101);
  perform set_config('dep.o', pg_temp.new_order(jsonb_build_array(pg_temp.line('100'))), false);
  v_event := pg_temp.must(1, pg_temp.pay_sql(current_setting('dep.o'), 3000, 754));
  perform pg_temp.must(1, format('select public.withdraw_payment_declaration(%L)::text', v_event));
end $$;
select is(pg_temp.deposit_of(current_setting('dep.l13')::uuid) || ' ' || pg_temp.documents(current_setting('dep.n')), '4000|0|0|false 10000|0', 'a business without VAT has the deposit invoice without VAT');
select is(pg_temp.deposits(current_setting('dep.o')) || '|' || pg_temp.advances_of(current_setting('dep.o')), '0|0', 'a payment withdrawn before its confirmation makes nothing and counts nothing');
do $$ begin perform set_config('dep.l14', pg_temp.paid(current_setting('dep.o'), 3000, 755)::text, false); end $$;
select is((pg_temp.pay(current_setting('dep.o'), 3000, 755) = (select event_id::text from public.ledger_entries where id = current_setting('dep.l14')::uuid)) || '|' || pg_temp.deposits(current_setting('dep.o')), 'true|1',
  'the same request twice answers the first payment and makes one deposit');
do $$ declare v_q text; v jsonb; begin
  v_q := pg_temp.must(1, format('select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, ''B'', ''PO'', '''', %L::jsonb)::text', pg_temp.u(101), current_setting('dep.customer'),
    jsonb_build_array(pg_temp.line('100'))))::jsonb ->> 'quote_id';
  perform pg_temp.must(1, format('select public.send_customer_quote_v1(%L, %L, 1, 1)::text', pg_temp.u(101), v_q));
  perform pg_temp.must(1, format('select public.record_customer_quote_decision_v1(%L, %L, 1, ''accepted'', %L, ''email'', ''mail'')::text', pg_temp.u(101), v_q, pg_temp.today()));
  v := pg_temp.must(1, format('select public.prepare_quote_deposit_v1(%L, %L, 30, null, %L)::text', pg_temp.u(101), v_q, pg_temp.today()))::jsonb;
  v := pg_temp.must(1, format('select public.issue_quote_deposit_v1(%L, %L, %s, %L)::text', pg_temp.u(101), v_q, v ->> 'draft_revision', pg_temp.u(761)))::jsonb;
  perform pg_temp.must(1, format('select public.take_invoice_payment_v1(%L, %L, 3000, ''bank_transfer'', null, '''', %L)::text', pg_temp.u(101), v ->> 'invoice_id', pg_temp.u(762)));
  update public.events set status = status;
  perform set_config('dep.q', pg_temp.must(1, format('select public.create_order_from_quote_v1(%L, %L)::text', pg_temp.u(101), v_q))::jsonb ->> 'order_id', false);
  perform pg_temp.confirm_draft(current_setting('dep.q'));
  perform set_config('dep.q.told', pg_temp.told(current_setting('dep.q'), 7001), false);
  perform set_config('dep.l15', pg_temp.paid(current_setting('dep.q'), 4000, 763)::text, false);
  perform set_config('dep.f4', pg_temp.final_invoice(current_setting('dep.q'), 764), false);
end $$;
select is(current_setting('dep.q.told') || '|' || (select total_cents from public.invoices where id::text = current_setting('dep.f4')), 'ERR DKC18 7000|3000', 'a deposit of the quote counts for its order, and both are taken off');

-- ── what may still be asked, a payment whose assignment was undone, and the rest closed after a payment ──
do $$ declare v_q text; v_o text; begin
  v_o := pg_temp.new_order(jsonb_build_array(pg_temp.line('100')));
  perform pg_temp.paid(v_o, 4000, 771);
  perform set_config('dep.ask', pg_temp.run_as(1, format('select public.prepare_order_deposit_v1(%L, %L, null, 6001, %L)::text', pg_temp.u(101), v_o, pg_temp.today())) || '|'
    || (pg_temp.must(1, format('select public.prepare_order_deposit_v1(%L, %L, null, 6000, %L)::text', pg_temp.u(101), v_o, pg_temp.today()))::jsonb ->> 'amount_minor'), false);
  v_q := pg_temp.must(1, format('select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, ''B'', ''PO'', '''', %L::jsonb)::text', pg_temp.u(101), current_setting('dep.customer'),
    jsonb_build_array(pg_temp.line('100'))))::jsonb ->> 'quote_id';
  perform pg_temp.must(1, format('select public.send_customer_quote_v1(%L, %L, 1, 1)::text', pg_temp.u(101), v_q));
  perform pg_temp.must(1, format('select public.record_customer_quote_decision_v1(%L, %L, 1, ''accepted'', %L, ''email'', ''mail'')::text', pg_temp.u(101), v_q, pg_temp.today()));
  v_o := pg_temp.must(1, format('select public.create_order_from_quote_v1(%L, %L)::text', pg_temp.u(101), v_q))::jsonb ->> 'order_id';
  perform pg_temp.confirm_draft(v_o);
  perform pg_temp.paid(v_o, 4000, 772);
  perform set_config('dep.ask.quote', pg_temp.run_as(1, format('select public.prepare_quote_deposit_v1(%L, %L, null, 6001, %L)::text', pg_temp.u(101), v_q, pg_temp.today())) || '|'
    || (pg_temp.must(1, format('select public.prepare_quote_deposit_v1(%L, %L, null, 6000, %L)::text', pg_temp.u(101), v_q, pg_temp.today()))::jsonb ->> 'amount_minor'), false);
end $$;
select is(current_setting('dep.ask'), 'ERR DKQ06 {"below": 6001, "field": "amount"}|6000', 'an order asks for no more than what is left of it');
select is(current_setting('dep.ask.quote'), 'ERR DKQ06 {"below": 6001, "field": "amount"}|6000', 'nor does its quote');
do $$ begin
  delete from public.invoice_match_payments where payment_ledger_id = current_setting('dep.l14')::uuid;
  delete from public.invoice_matches where payment_ledger_id = current_setting('dep.l14')::uuid;
end $$;
select is(pg_temp.advances_of(current_setting('dep.o')), 3000::bigint, 'a payment and the deposit it was taken off are one sum of money');
do $$ declare v_o text; v_line jsonb := current_setting('dep.lamp')::jsonb || '{"quantity": "4"}'; begin
  update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": true}' where id = pg_temp.u(101);
  perform pg_temp.must(1, format('select public.stock_move_v1(%L, %L, %L::jsonb, %L)::text', pg_temp.u(101), gen_random_uuid(), (
    select jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(401), 'quantity', '10', 'to', (select id from public.stock_locations where workspace_id = pg_temp.u(101) and code = 'MAIN'),
      'from', (select id from public.stock_locations where workspace_id = pg_temp.u(101) and kind = 'supplier' order by created_datetime limit 1)))), 'receipt'));
  v_o := pg_temp.new_order(jsonb_build_array(v_line));
  -- one lamp of 60.00 and its freight of 12.00 were delivered
  perform pg_temp.paid(v_o, 8200, 781);
  perform pg_temp.must(1, format('select public.deliver_goods_v1(%L, ''order'', %L, %L::jsonb, %L)::text', pg_temp.u(101), v_o, jsonb_build_array(jsonb_build_object(
    'line_id', (select r.lines #>> '{0,line_id}' from public.customer_order_revisions r where r.order_id = v_o::uuid), 'quantity', '1')), gen_random_uuid()));
  perform set_config('dep.rest', pg_temp.run_as(1, format('select public.close_customer_order_rest_v1(%L, %L, 1, ''no more'', %L)::text', pg_temp.u(101), v_o, pg_temp.u(782))), false);
end $$;
select is(current_setting('dep.rest'), 'ERR DKQ16 advance,1000', 'the rest is not closed below what a payment and its deposit hold');

-- ── the VAT rate changes between the day of the money and today ──
do $$ begin
  perform set_config('dep.paid_on', (pg_temp.today() - 40)::text, false);
  -- the reduced rate is 12 % since ten days
  update public.vat_rates set valid_to = pg_temp.today() - 10 where id = pg_temp.u(302);
  insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from, supersedes_id)
  values (pg_temp.u(309), pg_temp.u(101), 'Réduit 12 %', 12, 'S', false, true, pg_temp.today() - 10, pg_temp.u(302));
  perform set_config('dep.r', pg_temp.new_order(jsonb_build_array(pg_temp.line('110', 302))), false);
end $$;
create function pg_temp.told_vat(p_o text, p_cents int, p_day text) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.order_payment_deposit_v1(%L, %L, %s%s) ->> ''vat_minor''', pg_temp.u(101), p_o, p_cents, p_day))
$$;
-- records [p_cents] of order [p_o] with the VAT [p_vat] the page showed
create function pg_temp.pay_shown(p_o text, p_cents int, p_vat int, p_r int) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.record_order_payment_v1(%L, %L, %s, ''bank_transfer'', %L::date, ''Deposit'', %L, %s)::text',
    pg_temp.u(101), p_o, p_cents, current_setting('dep.paid_on'), pg_temp.u(p_r), p_vat))
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
select is(pg_temp.told_vat(current_setting('dep.r'), 11000, format(', %L', pg_temp.today() - 40)) || '|' || pg_temp.told_vat(current_setting('dep.r'), 11000, ''), '1000|1179',
  'the page reads the VAT of the day the money came in, and that of today where no day is named');
select is(pg_temp.pay_shown(current_setting('dep.r'), 11000, 1179, 791), 'ERR DKQ02 {"vat_minor": 1000}', 'the recording checks the VAT of that same day');
do $$ begin perform set_config('dep.l16', pg_temp.confirmed(pg_temp.pay_shown(current_setting('dep.r'), 11000, 1000, 791))::text, false); end $$;
select is(pg_temp.deposit_of(current_setting('dep.l16')::uuid), '11000|1000|0|false', 'and the deposit invoice has the VAT that was shown');

-- ── the books of the day of the money are closed before its invoice is made ──
do $$ begin
  update public.workspaces set feature_flags = feature_flags || '{"accountingBook": true, "accountingPeriods": true}' where id = pg_temp.u(101);
  perform set_config('dep.s', pg_temp.new_order(jsonb_build_array(pg_temp.line('200'))), false);
  -- confirmed while the issuer misses the details of the business; a second payment still waits for its confirmation
  update public.workspaces set legal_id = '', vat_id = '', address = '', street = '', city = '', postal_code = '' where id = pg_temp.u(101);
  perform set_config('dep.l17', pg_temp.paid(current_setting('dep.s'), 12000, 795)::text, false);
  perform set_config('dep.e18', pg_temp.must(1, pg_temp.pay_sql(current_setting('dep.s'), 1000, 796)), false);
  perform pg_temp.must(1, format('select public.close_book_period_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.today() - 41, pg_temp.today() - 39));
  update public.workspaces set legal_id = '30326504500014', vat_id = 'FR40303265045', address = '4 avenue de Castelnau, 34120 Pézenas',
         street = '4 avenue de Castelnau', city = 'Pézenas', postal_code = '34120' where id = pg_temp.u(101);
end $$;
select is(left(pg_temp.pay(current_setting('dep.s'), 1000, 797), 9) || '|' || left(pg_temp.run_as(2, pg_temp.accept_sql(current_setting('dep.e18'))), 9) || '|' || pg_temp.deposits(current_setting('dep.s')),
  'ERR DKB08|ERR DKB08|0', 'a payment of a day in closed books is neither recorded nor confirmed, and makes no invoice');
do $$ begin
  perform pg_temp.must(1, format('select public.make_order_deposit_v1(%L, %L, %L)::text', pg_temp.u(101), current_setting('dep.s'), current_setting('dep.l17')));
end $$;
select is((select pg_temp.deposit_of(current_setting('dep.l17')::uuid) || '|' || i.service_date || '|' || (i.issued_at at time zone 'Europe/Paris')::date || '|' || (p.matched_at at time zone 'Europe/Paris')::date
             from public.customer_quote_deposits d join public.invoices i on i.id = d.invoice_id join public.invoice_match_payments p on p.invoice_id = i.id
            where d.payment_ledger_id = current_setting('dep.l17')::uuid),
  '12000|2000|0|false|' || (pg_temp.today() - 40) || '|' || pg_temp.today() || '|' || pg_temp.today(),
  'one confirmed before gets its invoice today with the day of the money, and its VAT stays in the open period');
select set_config('dep.paid_on', '', false);

-- ── a country without a known deposit invoice ──
delete from public.tax_reference where domain = 'issuing_gate' and key = 'quote_deposit' and country = 'FR';
select is(pg_temp.run_as(1, format('select public.order_payment_deposit_v1(%L, %L, 1000) ->> ''state''', pg_temp.u(101), current_setting('dep.g'))), 'none', 'elsewhere no deposit is announced');
do $$ begin perform pg_temp.paid(current_setting('dep.g'), 1000, 563); end $$;
select is(pg_temp.deposits(current_setting('dep.g')) || pg_temp.advance(current_setting('dep.g')), '01000', 'and a payment stays an advance');
select * from finish();
rollback;
