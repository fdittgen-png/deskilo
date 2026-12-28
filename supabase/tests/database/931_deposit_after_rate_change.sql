-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A deposit was paid, then the rate of the VAT changed, then the sale is invoiced (1472): what was paid in advance keeps the
-- rate it was paid with, the rest takes the rate of the day. The sold lines stay whole; beside them stands a pair of lines
-- for the part paid in advance. An order and a quote, several rates, rounding, goods, credit notes, and a country whose
-- rule is not recorded, where the refusal stays. Rolled back.
select plan(5);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00569920' || lpad(n::text, 4, '0'))::uuid;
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
       'ratechange' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
-- 1 owner and issuer; 2 an admin who only reads the finances; 3 a coworker; 4 the owner of another business
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, role_permissions)
select pg_temp.u(w.id), w.name, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(w.owner), 'prod',
       '{"invoicing": true, "bankImport": true, "standaloneInvoicing": true, "billingCustomers": true, "salesOrders": true, "invoiceCreditNotes": true, "customerQuotes": true, "services": true, "stockManagement": true, "deliveryCharges": true}'::jsonb,
       'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '4 avenue de Castelnau, 34120 Pézenas', '{"admin": ["viewFinances"], "member": ["makeReservations"]}'::jsonb
  from (values (101, 'Rate change', 1), (102, 'Another business', 4)) w(id, name, owner);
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
  select format('select public.record_order_payment_v1(%L, %L, %s, ''bank_transfer'', nullif(current_setting(''rc.paid_on'', true), '''')::date, ''Deposit'', %L)::text',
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
    pg_temp.u(101), current_setting('rc.customer'), p_lines, jsonb_build_object('order_type', p_type)))::jsonb ->> 'order_id';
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

-- a rate of its own for each case, and the day it becomes another percentage
create function pg_temp.rate(n int, p_percent numeric) returns void language sql as $$
  insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
  values (pg_temp.u(n), pg_temp.u(101), 'Rate ' || n, p_percent, 'S', false, true, '2000-01-01')
$$;
create function pg_temp.changed(n int, p_new int, p_percent numeric, p_ago int default 0) returns void language sql as $$
  update public.vat_rates set valid_to = pg_temp.today() - p_ago where id = pg_temp.u(n);
  insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from, supersedes_id)
  values (pg_temp.u(p_new), pg_temp.u(101), 'Rate ' || p_new, p_percent, 'S', false, true, pg_temp.today() - p_ago, pg_temp.u(n))
$$;
create function pg_temp.net(p_net text, p_rate int) returns jsonb language sql as $$ select pg_temp.line(p_net, p_rate) || '{"basis": "net"}' $$;
-- the lines of invoice [p_invoice] in order, each with its part in the deposit, its rate, its net and its gross; a refusal reads as itself
create function pg_temp.shape(p_invoice text) returns text language sql as $$
  select case when p_invoice !~ '^[0-9a-f-]{36}$' then p_invoice else (
    select string_agg(coalesce(l #>> '{commercial,deposit,role}', 'sold') || '@' || trim_scale((l ->> 'vat_percent')::numeric) || ':' || (l #>> '{commercial,amounts,net_minor}')
             || '/' || (l ->> 'amount_cents'), ' ' order by o) || ' = ' || i.total_cents
      from public.invoices i cross join jsonb_array_elements(i.lines) with ordinality x(l, o) where i.id::text = p_invoice group by i.total_cents) end
$$;
-- an accepted quote over [p_lines]; answers its id
create function pg_temp.new_quote(p_lines jsonb) returns text language plpgsql as $f$
declare v_q text;
begin
  v_q := pg_temp.must(1, format('select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, ''B'', ''PO'', '''', %L::jsonb)::text', pg_temp.u(101), current_setting('rc.customer'), p_lines))::jsonb ->> 'quote_id';
  perform pg_temp.must(1, format('select public.send_customer_quote_v1(%L, %L, 1, 1)::text', pg_temp.u(101), v_q));
  perform pg_temp.must(1, format('select public.record_customer_quote_decision_v1(%L, %L, 1, ''accepted'', %L, ''email'', ''mail'')::text', pg_temp.u(101), v_q, pg_temp.today()));
  return v_q;
end $f$;
-- a deposit of [p_percent] of a quote, asked and paid; answers its invoice
create function pg_temp.quote_deposit(p_q text, p_percent numeric, p_r int) returns text language plpgsql as $f$
declare v jsonb;
begin
  v := pg_temp.must(1, format('select public.prepare_quote_deposit_v1(%L, %L, %s, null, %L)::text', pg_temp.u(101), p_q, p_percent, pg_temp.today()))::jsonb;
  v := pg_temp.must(1, format('select public.issue_quote_deposit_v1(%L, %L, %s, %L)::text', pg_temp.u(101), p_q, v ->> 'draft_revision', pg_temp.u(p_r)))::jsonb;
  perform pg_temp.must(1, format('select public.take_invoice_payment_v1(%L, %L, (select total_cents from public.invoices where id = %L), ''bank_transfer'', null, '''', %L)::text', pg_temp.u(101), v ->> 'invoice_id', v ->> 'invoice_id', pg_temp.u(p_r + 1)));
  return v ->> 'invoice_id';
end $f$;
-- the check before the final invoice of a quote, and of an order
create function pg_temp.quote_checked(p_q text) returns jsonb language sql as $$
  select pg_temp.must(1, format('select public.prepare_quote_conversion_v1(%L, %L, %L, %L)::text', pg_temp.u(101), p_q, pg_temp.today(), pg_temp.today() + 30))::jsonb
$$;
create function pg_temp.order_checked(p_o text) returns jsonb language sql as $$
  select pg_temp.must(1, format('select public.prepare_order_invoice_v1(%L, %L, %L, %L)::text', pg_temp.u(101), p_o, pg_temp.today(), pg_temp.today() + 30))::jsonb
$$;
-- the final invoice of quote [p_q]; answers its id, or the refusal
create function pg_temp.quote_final(p_q text, p_r int) returns text language plpgsql as $f$
declare v jsonb := pg_temp.quote_checked(p_q);
begin
  if jsonb_array_length(v #> '{preview,missing}') > 0 then return 'missing ' || (v #>> '{preview,missing}'); end if;
  return pg_temp.must(1, format('select public.convert_customer_quote_v1(%L, %L, %L, %L)::text', pg_temp.u(101), p_q, v ->> 'draft_revision', pg_temp.u(p_r)))::jsonb ->> 'invoice_id';
end $f$;
-- a credit note over the lines of [p_invoice] whose part in the deposit is in [p_roles], [p_quantity] of each: ok with its total, or the refusal
create function pg_temp.credit(p_invoice text, p_roles text[], p_quantity text, p_r int) returns text language sql as $$
  select pg_temp.run_as(1, format('select ''ok '' || (select total_cents from public.invoices n where n.id = (x ->> ''invoice_id'')::uuid) from public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb) x', pg_temp.u(101), i.id, pg_temp.u(p_r),
    (select jsonb_agg(jsonb_build_object('line_id', l #>> '{commercial,line_id}', 'quantity', p_quantity)) from jsonb_array_elements(i.lines) l
      where coalesce(l #>> '{commercial,deposit,role}', 'sold') = any (p_roles)))) from public.invoices i where i.id::text = p_invoice
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
do $$ begin perform set_config('rc.customer', pg_temp.customer('Atelier Lumi'), false); end $$;

-- ── the refusal of before: a deposit, a change of the rate, the final invoice ──
do $$ declare v_net text; v_gross text; v_all text; v_q text; begin
  perform pg_temp.rate(310, 10);
  v_net := pg_temp.new_order(jsonb_build_array(pg_temp.net('1000', 310)));
  v_gross := pg_temp.new_order(jsonb_build_array(pg_temp.line('1100', 310)));
  v_all := pg_temp.new_order(jsonb_build_array(pg_temp.net('1000', 310)));
  perform pg_temp.paid(v_net, 11000, 501), pg_temp.paid(v_gross, 11000, 502), pg_temp.paid(v_all, 110000, 503);
  perform set_config('rc.q', pg_temp.new_quote(jsonb_build_array(pg_temp.net('1000', 310))), false);
  perform pg_temp.quote_deposit(current_setting('rc.q'), 30, 511);
  -- the whole of a quote is paid through its order: a deposit of the quote, then a payment of the rest
  v_q := pg_temp.new_quote(jsonb_build_array(pg_temp.net('1000', 310)));
  perform pg_temp.quote_deposit(v_q, 30, 514);
  perform set_config('rc.qo', pg_temp.must(1, format('select public.create_order_from_quote_v1(%L, %L)::text', pg_temp.u(101), v_q))::jsonb ->> 'order_id', false);
  perform pg_temp.must(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(101), current_setting('rc.qo')));
  perform pg_temp.paid(current_setting('rc.qo'), 77000, 517);
  perform pg_temp.changed(310, 360, 12);
  perform set_config('rc.f.net', pg_temp.final_invoice(v_net, 521), false), set_config('rc.f.gross', pg_temp.final_invoice(v_gross, 522), false), set_config('rc.f.all', pg_temp.final_invoice(v_all, 523), false);
  perform set_config('rc.f.q', pg_temp.quote_final(current_setting('rc.q'), 524), false), set_config('rc.f.qo', pg_temp.final_invoice(current_setting('rc.qo'), 525), false);
end $$;
select is(pg_temp.shape(current_setting('rc.f.net')), 'sold@12:100000/112000 rate_off@12:-10000/-11200 rate_paid@10:10000/11000 deducted@10:-10000/-11000 = 100800', 'an order priced without VAT: the 100.00 paid in advance keep 10 %, the other 900.00 take 12 %');
select is(pg_temp.shape(current_setting('rc.f.gross')), 'sold@12:98214/110000 rate_off@12:-9821/-11000 rate_paid@10:10000/11000 deducted@10:-10000/-11000 = 99000', 'an order priced with VAT: the customer owes what the price says');
select is(pg_temp.shape(current_setting('rc.f.all')), 'sold@12:100000/112000 rate_off@12:-100000/-112000 rate_paid@10:100000/110000 deducted@10:-100000/-110000 = 0', 'an order paid whole in advance owes nothing more');
select is(pg_temp.shape(current_setting('rc.f.q')), 'sold@12:100000/112000 rate_off@12:-30000/-33600 rate_paid@10:30000/33000 deducted@10:-30000/-33000 = 78400', 'a quote with a deposit of 30 %');
select is((select total_cents::text from public.invoices where id::text = current_setting('rc.f.qo')), '0', 'a quote paid whole through its order');
select * from finish();
rollback;
