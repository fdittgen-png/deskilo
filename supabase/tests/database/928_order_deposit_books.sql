-- SPDX-License-Identifier: AGPL-3.0-or-later
-- One order with money received in the month before and the rest in this one: the VAT return, the postings and the source
-- the French sales report is made from hold the money once, each part in the month it came in, and the VAT of all documents
-- is the VAT of the order. The month before is made of two payments, so a final invoice that takes only one deposit off is
-- seen. A payment dated in a closed period of the books falls in the open one. Rolled back.
begin;
select plan(10);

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
       '{"invoicing": true, "bankImport": true, "standaloneInvoicing": true, "billingCustomers": true, "salesOrders": true, "invoiceCreditNotes": true, "accountingBook": true, "vatManagement": true, "vatDeclarations": true}'::jsonb,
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
grant execute on all functions in schema pg_temp to authenticated, anon;
-- all documents of order [p_o]: their total and their VAT
create function pg_temp.documents(p_o text) returns text language sql as $$
  select sum(i.total_cents) || '|' || sum(i.total_cents - (select sum(public.invoice_line_net_cents(l)) from jsonb_array_elements(i.lines) l)) from public.invoices i
   where i.id in (select invoice_id from public.customer_quote_deposits where order_id = p_o::uuid union all select invoice_id from public.customer_order_invoicings where order_id = p_o::uuid)
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $setup$
begin
  perform set_config('dep.customer', pg_temp.customer('Atelier Lumi'), false);
end $setup$;

-- the books are of the issuer's seat
insert into public.sites (id, workspace_id, name, legal_id, country_code, is_default)
select pg_temp.u(21), pg_temp.u(101), 'Main', '30326504500014', 'FR', true
 where not exists (select 1 from public.sites s where s.workspace_id = pg_temp.u(101) and s.is_default);
do $map$
declare r record;
begin
  for r in select * from (values ('customers', '411', 'asset'), ('bank', '512', 'asset'), ('revenue', '706', 'income'), ('revenue_goods', '707', 'income'),
                                 ('vat_output', '44571', 'liability'), ('vat_pending', '44574', 'liability')) x(role, code, kind) loop
    perform pg_temp.run_as(1, format('select public.save_book_mapping(%1$L, %2$L, %3$L, (public.save_book_account(%1$L, %2$L, null, %4$L, %4$L, %5$L, true, ''manual'', 0) ->> ''id'')::uuid, ''2020-01-01'', 0)::text',
      pg_temp.u(101), s.id, r.role, r.code, r.kind)) from public.sites s where s.workspace_id = pg_temp.u(101) and s.is_default;
  end loop;
end $map$;

-- 1200.00 with 200.00 VAT: 200.00 and 100.00 in the month before, 900.00 today
select set_config('bk.month', date_trunc('month', pg_temp.today())::date::text, false), set_config('bk.end', (date_trunc('month', pg_temp.today()) + interval '1 month - 1 day')::date::text, false);
do $$ declare v_o text; v_f text; begin
  v_o := pg_temp.new_order(jsonb_build_array(pg_temp.line('1200')));
  perform set_config('dep.paid_on', (current_setting('bk.month')::date - 12)::text, false);
  perform pg_temp.paid(v_o, 20000, 501);
  perform set_config('dep.paid_on', (current_setting('bk.month')::date - 10)::text, false);
  perform pg_temp.paid(v_o, 10000, 502);
  v_f := pg_temp.final_invoice(v_o, 601);
  perform pg_temp.must(1, format('select public.take_invoice_payment_v1(%L, %L, (select total_cents from public.invoices where id = %L), ''bank_transfer'', null, '''', %L)::text', pg_temp.u(101), v_f, v_f, pg_temp.u(602)));
  perform set_config('bk.order', v_o, false);
  perform set_config('bk.books', pg_temp.must(1, format('select public.compute_postings(%L, %L, %L, %L)::text', pg_temp.u(101),
    (select s.id from public.sites s where s.workspace_id = pg_temp.u(101) and s.is_default), current_setting('bk.month')::date - 20, current_setting('bk.end'))), false);
  perform set_config('bk.source', pg_temp.must(1, format('select public.accounting_source_snapshot_v1(%L, %L, %L)::text', pg_temp.u(101), current_setting('bk.month')::date - 20, current_setting('bk.end'))), false);
end $$;
-- the invoices of the order
create function pg_temp.of_order() returns setof uuid language sql as $$
  select invoice_id from public.customer_quote_deposits where order_id = current_setting('bk.order')::uuid
  union all select invoice_id from public.customer_order_invoicings where order_id = current_setting('bk.order')::uuid
$$;
-- the return of the days [p_from] to [p_to] over the order's invoices: money and VAT
create function pg_temp.returned(p_from date, p_to date) returns text language sql as $$
  select coalesce(sum(a.gross_cents), 0) || '|' || coalesce(sum(a.gross_cents - a.net_cents), 0) from public.vat_return_amounts(pg_temp.u(101), p_from, p_to) a
   where a.invoice_id in (select pg_temp.of_order())
$$;
-- what the postings of those days leave on the account of [p_role]: credit less debit
create function pg_temp.booked(p_role text, p_from date, p_to date) returns bigint language sql as $$
  select coalesce(sum((l ->> 'credit_cents')::bigint - (l ->> 'debit_cents')::bigint), 0)::bigint
    from jsonb_array_elements(current_setting('bk.books')::jsonb -> 'postings') p, jsonb_array_elements(p -> 'lines') l
   where l ->> 'role' = p_role and (p ->> 'date')::date between p_from and p_to
$$;
select is(pg_temp.documents(current_setting('bk.order')), '120000|20000', 'the documents together come to the order and its VAT');
select is(pg_temp.returned(current_setting('bk.month')::date - 20, current_setting('bk.month')::date - 1), '30000|5000', 'the return of the month before holds the 300.00 received and their VAT');
select is(pg_temp.returned(current_setting('bk.month')::date, current_setting('bk.end')::date), '90000|15000', 'and this month the rest');
select is(pg_temp.booked('vat_output', current_setting('bk.month')::date - 20, current_setting('bk.month')::date - 1) || '|' || pg_temp.booked('vat_output', current_setting('bk.month')::date, current_setting('bk.end')::date),
  '5000|15000', 'the postings hold the same VAT in the same months');
select is(pg_temp.booked('bank', current_setting('bk.month')::date - 20, current_setting('bk.month')::date - 1) || '|' || pg_temp.booked('bank', current_setting('bk.month')::date, current_setting('bk.end')::date),
  '-30000|-90000', 'the money reaches the bank once');
select is(pg_temp.booked('revenue', '1900-01-01', '9999-12-31') || '|' || pg_temp.booked('customers', '1900-01-01', '9999-12-31'), '100000|0', 'the sale is booked once and the customer owes nothing');
select is((select sum((m ->> 'paid_cents')::bigint) || '|' || count(*) from jsonb_array_elements(current_setting('bk.source')::jsonb #> '{matches}') m), '120000|3', 'the source of the French report holds the money once');
select is((select sum((i ->> 'total_cents')::bigint) || '|' || count(*) from jsonb_array_elements(current_setting('bk.source')::jsonb #> '{invoices}') i), '120000|3', 'and the documents once');

-- ── a payment dated in a closed period ──
-- one is recorded before the books of its day are closed, and its deposit invoice is made after
select set_config('dep.paid_on', (pg_temp.today() - 75)::text, false);
do $$ declare v_o text := pg_temp.new_order(jsonb_build_array(pg_temp.line('100'))); begin
  update public.workspaces set legal_id = '', vat_id = '', address = '', street = '', city = '', postal_code = '' where id = pg_temp.u(101);
  perform set_config('bk.late', pg_temp.paid(v_o, 5000, 511)::text, false);
  update public.workspaces set legal_id = '30326504500014', vat_id = 'FR40303265045', address = '4 avenue de Castelnau, 34120 Pézenas',
         street = '4 avenue de Castelnau', city = 'Pézenas', postal_code = '34120' where id = pg_temp.u(101);
  insert into public.book_periods (workspace_id, period_from, period_to, reason) values (pg_temp.u(101), pg_temp.today() - 80, pg_temp.today() - 70, 'owner');
  perform set_config('bk.made', pg_temp.run_as(1, format('select public.make_order_deposit_v1(%L, %L, %L) ->> ''state''', pg_temp.u(101), v_o, current_setting('bk.late'))), false);
  perform set_config('bk.refused', pg_temp.run_as(1, pg_temp.pay_sql(v_o, 1000, 512)), false);
end $$;
select is(current_setting('bk.made') || '|' || coalesce((select (p.matched_at at time zone 'Europe/Paris')::date from public.invoice_match_payments p where p.payment_ledger_id = current_setting('bk.late')::uuid)::text, ''),
  'made|' || pg_temp.today(), 'where the books of its day are closed the VAT of a deposit made later falls in the open period');
select is(left(current_setting('bk.refused'), 9), 'ERR DKB08', 'and no payment is recorded into a closed period, as everywhere');
select * from finish();
rollback;
