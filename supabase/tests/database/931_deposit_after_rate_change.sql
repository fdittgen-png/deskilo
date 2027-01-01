-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A deposit was paid, then the rate of the VAT changed, then the sale is invoiced (1472): what was paid in advance keeps the
-- rate it was paid with, the rest takes the rate of the day. The sold lines stay whole; beside them stands a pair of lines
-- for the part paid in advance. An order and a quote, several rates, rounding, goods, credit notes, and a country whose
-- rule is not recorded, where the refusal stays. Rolled back.
begin;
select plan(50);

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
  return pg_temp.must(1, format('select public.convert_customer_quote_v1(%L, %L, %s, %L, %L)::text', pg_temp.u(101), p_q, v ->> 'draft_revision', pg_temp.u(p_r), v ->> 'review_digest'))::jsonb ->> 'invoice_id';
end $f$;
-- a credit note over the lines of [p_invoice] whose part in the deposit is in [p_roles], [p_quantity] of each: ok with its total, or the refusal
create function pg_temp.credit(p_invoice text, p_roles text[], p_quantity text, p_r int) returns text language plpgsql as $f$
declare v text;
begin
  select pg_temp.run_as(1, format('select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb) ->> ''invoice_id''', pg_temp.u(101), i.id, pg_temp.u(p_r),
    (select jsonb_agg(jsonb_build_object('line_id', l #>> '{commercial,line_id}', 'quantity', p_quantity)) from jsonb_array_elements(i.lines) l
      where coalesce(l #>> '{commercial,deposit,role}', 'sold') = any (p_roles)))) into v from public.invoices i where i.id::text = p_invoice;
  return case when v like 'ERR %' then v else 'ok ' || (select n.total_cents from public.invoices n where n.id::text = v) end;
end $f$;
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

-- ── several rates, several lines ──
do $$ declare v_two text; v_down text; v_down_gross text; v_mixed text; v_near text; v_zero text; v_cent text; v_q text; v_dep text; begin
  perform pg_temp.rate(320, 10), pg_temp.rate(321, 20), pg_temp.rate(322, 10), pg_temp.rate(323, 10), pg_temp.rate(324, 10), pg_temp.rate(325, 8), pg_temp.rate(326, 10);
  insert into public.vat_rates (id, workspace_id, label, percent, category, exemption_reason, active, valid_from) values (pg_temp.u(303), pg_temp.u(101), 'Without VAT', 0, 'E', 'Art. 261 CGI', true, '2000-01-01');
  v_two := pg_temp.new_order(jsonb_build_array(pg_temp.net('1000', 320)));
  v_down := pg_temp.new_order(jsonb_build_array(pg_temp.net('1000', 321)));
  v_down_gross := pg_temp.new_order(jsonb_build_array(pg_temp.line('1200', 321)));
  v_mixed := pg_temp.new_order(jsonb_build_array(pg_temp.line('1000', 322), pg_temp.line('1000', 323)));
  v_near := pg_temp.new_order(jsonb_build_array(pg_temp.line('1000', 324), pg_temp.line('1000', 325)));
  v_zero := pg_temp.new_order(jsonb_build_array(pg_temp.line('1000', 326), pg_temp.line('1000', 303)));
  v_cent := pg_temp.new_order(jsonb_build_array(pg_temp.net('100', 326)));
  v_q := pg_temp.new_quote(jsonb_build_array(pg_temp.net('1000', 326)));
  v_dep := pg_temp.quote_deposit(v_q, 30, 610);
  perform set_config('rc.credited', pg_temp.credit(v_dep, '{asked}', '0.4', 612), false);
  perform set_config('rc.paid_on', (pg_temp.today() - 5)::text, false);
  perform pg_temp.paid(v_two, 11000, 601), pg_temp.paid(v_down, 120000, 602), pg_temp.paid(v_down_gross, 120000, 603), pg_temp.paid(v_mixed, 50000, 604), pg_temp.paid(v_near, 20000, 605),
          pg_temp.paid(v_zero, 20000, 606), pg_temp.paid(v_cent, 3667, 607), pg_temp.paid(v_cent, 3667, 608), pg_temp.paid(v_cent, 3666, 609);
  perform pg_temp.changed(320, 370, 12, 3);
  perform set_config('rc.paid_on', (pg_temp.today() - 2)::text, false);
  perform pg_temp.paid(v_two, 56000, 615);
  perform set_config('rc.paid_on', '', false);
  perform pg_temp.changed(370, 390, 15), pg_temp.changed(321, 371, 10), pg_temp.changed(322, 372, 12), pg_temp.changed(324, 374, 12), pg_temp.changed(325, 375, 10), pg_temp.changed(326, 376, 12);
  perform set_config('rc.f.two', pg_temp.final_invoice(v_two, 621), false), set_config('rc.f.down', pg_temp.final_invoice(v_down, 622), false), set_config('rc.f.down.gross', pg_temp.final_invoice(v_down_gross, 623), false),
          set_config('rc.f.mixed', pg_temp.final_invoice(v_mixed, 624), false), set_config('rc.f.near', pg_temp.final_invoice(v_near, 625), false), set_config('rc.f.zero', pg_temp.final_invoice(v_zero, 626), false),
          set_config('rc.f.cent', pg_temp.final_invoice(v_cent, 627), false), set_config('rc.f.part', pg_temp.quote_final(v_q, 628), false);
end $$;
select is((select string_agg(w, ' ' order by w collate "C") from regexp_split_to_table(pg_temp.shape(current_setting('rc.f.two')), ' ') w), '46000 = deducted@10:-10000/-11000 deducted@12:-50000/-56000 rate_off@15:-10000/-11500 rate_off@15:-50000/-57500 rate_paid@10:10000/11000 rate_paid@12:50000/56000 sold@15:100000/115000', 'two deposits keep two rates, the last 400.00 take the third');
select is(pg_temp.shape(current_setting('rc.f.down')), 'sold@10:100000/110000 rate_off@10:-100000/-110000 rate_paid@20:100000/120000 deducted@20:-100000/-120000 = 0', 'a rate that went down after all was paid gives nothing back: the VAT of 20 % was due');
select is(pg_temp.shape(current_setting('rc.f.down.gross')), 'sold@10:109091/120000 rate_off@10:-109091/-120000 rate_paid@20:100000/120000 deducted@20:-100000/-120000 = 0', 'nor with a price that has the VAT in it');
select is(pg_temp.shape(current_setting('rc.f.mixed')), 'sold@12:89286/100000 sold@10:90909/100000 rate_off@12:-22321/-25000 rate_paid@10:22728/25000 deducted@10:-45455/-50000 = 150000', 'of two lines at 10 % only one changed: its half of the deposit has the pair');
select is(pg_temp.shape(current_setting('rc.f.near')), 'sold@12:89286/100000 sold@10:90909/100000 rate_off@12:-8929/-10000 rate_paid@10:9091/10000 rate_off@10:-9091/-10000 rate_paid@8:9259/10000 deducted@10:-9091/-10000 deducted@8:-9259/-10000 = 180000', 'a rate that has the same percentage only by chance is not the rate of the deposit');
select is(pg_temp.shape(current_setting('rc.f.zero')), 'sold@12:89286/100000 sold@0:100000/100000 rate_off@12:-8929/-10000 rate_paid@10:9091/10000 deducted@10:-9091/-10000 deducted@0:-10000/-10000 = 180000', 'a line without VAT beside it has no pair');
select is((select i.total_cents || '|' || (select string_agg(trim_scale((t ->> 'percent')::numeric) || ':' || (t ->> 'net_cents') || '/' || (t ->> 'gross_cents'), ' ') from jsonb_array_elements(i.vat_totals) t) from public.invoices i where i.id::text = current_setting('rc.f.cent')), '0|12:0/0 10:0/0', 'three payments whose nets come to a cent more than the price leave nothing');
select is(current_setting('rc.credited') || ' ' || pg_temp.shape(current_setting('rc.f.part')), 'ok -13200 sold@12:100000/112000 rate_off@12:-18000/-20160 rate_paid@10:18000/19800 deducted@10:-18000/-19800 = 91840', 'of a deposit credited in part, what is left keeps its rate');

-- ── goods, their freight, their stock ──
do $$ declare v_o text; begin
  perform pg_temp.rate(330, 20);
  insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable, vat_rate_id)
  values (pg_temp.u(401), pg_temp.u(101), 'Lamp', 6000, true, 'piece', 'none', true, pg_temp.u(330));
  perform pg_temp.must(1, format('select public.save_charge_code_v1(%L, %L, %L::jsonb)::text', pg_temp.u(101), gen_random_uuid(),
    '{"code": "PORT", "label": "Freight", "vat_mode": "follow", "auto": "per_order", "amount_minor": 1000, "free_from_minor": null, "active": true}'));
  perform pg_temp.must(1, format('select public.stock_move_v1(%L, gen_random_uuid(), %L::jsonb, ''receipt'')::text', pg_temp.u(101), jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(401), 'quantity', '5',
    'to', (select l.id from public.stock_locations l where l.workspace_id = pg_temp.u(101) and l.code = 'MAIN'),
    'from', (select l.id from public.stock_locations l where l.workspace_id = pg_temp.u(101) and l.kind = 'supplier' order by l.created_datetime limit 1)))));
  v_o := pg_temp.new_order(jsonb_build_array(pg_temp.line('60', 330, 'goods') || jsonb_build_object('quantity', '2', 'item_id', pg_temp.u(401), 'price_source', 'manual'),
    '{"description": "Freight", "unit_price": "12", "basis": "gross", "supply": "general", "charge": {"code": "PORT", "auto": false}}'::jsonb));
  perform pg_temp.paid(v_o, 6600, 631);
  perform pg_temp.changed(330, 380, 10);
  perform set_config('rc.o.goods', v_o, false), set_config('rc.contribution', pg_temp.must(1, format('select public.sales_contribution_v1(%L, ''order'', %L)::text', pg_temp.u(101), v_o)), false);
  perform set_config('rc.f.goods', pg_temp.final_invoice(v_o, 632), false);
end $$;
select is(pg_temp.shape(current_setting('rc.f.goods')), 'sold@10:10909/12000 sold@10:1091/1200 rate_off@10:-6000/-6600 rate_paid@20:5500/6600 deducted@20:-5500/-6600 = 6600', 'the freight follows its goods, also into the pair');
select is((select string_agg(coalesce(l #>> '{commercial,deposit,role}', 'sold') || ':' || public.invoice_line_due_at_delivery(l), ' ' order by o) from public.invoices i cross join jsonb_array_elements(i.lines) with ordinality x(l, o) where i.id::text = current_setting('rc.f.goods')),
  'sold:true sold:true rate_off:true rate_paid:true deducted:true', 'and all of it falls due at the delivery');
select is((select count(*) || '|' || trim_scale(sum(m.quantity)) from public.stock_movements m join public.stock_locations l on l.id = m.from_location_id and l.code = 'MAIN' where m.item_id = pg_temp.u(401)), '1|2', 'the two pieces leave the stock once');

-- ── credit notes of such an invoice ──
create function pg_temp.taken_off(p_invoice text) returns text language sql security definer as $$
  select coalesce(public.deposit_deducted_by((l #>> '{commercial,deposit,invoice_id}')::uuid), 'free') from public.invoices i cross join jsonb_array_elements(i.lines) l
   where i.id::text = p_invoice and l #>> '{commercial,deposit,role}' = 'deducted' limit 1
$$;
select is(pg_temp.credit(current_setting('rc.f.net'), '{sold}', '1', 641), 'ERR DKI01 deposit_line', 'the sold line alone is more than the invoice has left');
select is(pg_temp.credit(current_setting('rc.f.net'), '{rate_paid,deducted}', '1', 642), 'ERR DKI01 deposit_line', 'the deposit does not come back without the part it paid');
select is(pg_temp.credit(current_setting('rc.f.net'), '{sold,rate_off,deducted}', '1', 643), 'ERR DKI01 deposit_line', 'nor may the paid part stay when its deposit comes back');
select is(pg_temp.credit(current_setting('rc.f.net'), '{sold}', '0.5', 644), 'ok -56000', 'half of the sold line is credited at the rate of the day');
select isnt(pg_temp.taken_off(current_setting('rc.f.gross')), 'free', 'before the credit note the deposit is taken off');
select is(pg_temp.credit(current_setting('rc.f.gross'), '{sold,rate_off,rate_paid,deducted}', '1', 645), 'ok -99000', 'a credit note of the whole gives everything back');
select is(pg_temp.taken_off(current_setting('rc.f.gross')), 'free', 'and the deposit stands again');

-- ── between the check and the issue ──
do $$ declare v_o text; v jsonb; begin
  perform pg_temp.rate(340, 10);
  v_o := pg_temp.new_order(jsonb_build_array(pg_temp.net('1000', 340)));
  perform pg_temp.paid(v_o, 11000, 651);
  v := pg_temp.order_checked(v_o);
  perform pg_temp.changed(340, 391, 12);
  perform set_config('rc.stale', left(pg_temp.run_as(1, format('select public.invoice_customer_order_v1(%L, %L, %s, %L, %L)::text', pg_temp.u(101), v_o, v ->> 'draft_revision', pg_temp.u(652), v ->> 'review_digest')), 9), false);
  perform set_config('rc.f.again', pg_temp.final_invoice(v_o, 653), false);
  perform pg_temp.rate(342, 10);
  v_o := pg_temp.new_order(jsonb_build_array(pg_temp.line('1100', 342)));
  perform pg_temp.paid(v_o, 11000, 654);
  perform pg_temp.changed(342, 393, 12);
  perform set_config('rc.f.void.gross', pg_temp.final_invoice(v_o, 655), false);
end $$;
select is(current_setting('rc.stale'), 'ERR DKQ08', 'an invoice that was checked before the change is checked again');
select is((select total_cents::text from public.invoices where id::text = current_setting('rc.f.again')), '100800', 'and is then made');

-- ── a credit note of such an invoice marked void ──
create function pg_temp.void_credit(p_invoice text) returns text language sql as $$
  select pg_temp.run_as(1, format('select ''void '' || coalesce(public.void_invoice(%L)::text, '''')', (select n.id from public.invoices n where n.credit_of_invoice_id::text = p_invoice and n.voided_at is null)))
$$;
-- the deposit invoice that [p_invoice] takes off
create function pg_temp.deposit_of(p_invoice text) returns text language sql security definer as $$
  select l #>> '{commercial,deposit,invoice_id}' from public.invoices i cross join jsonb_array_elements(i.lines) l where i.id::text = p_invoice and l #>> '{commercial,deposit,role}' = 'deducted' limit 1
$$;
do $$ declare k text; f text; v text; n int := 700; begin
  foreach k in array array['net', 'gross'] loop
    f := current_setting(case k when 'net' then 'rc.f.again' else 'rc.f.void.gross' end);
    v := left(pg_temp.credit(f, '{sold,rate_off,rate_paid,deducted}', '1', n + 1), 2) || ' ' || left(pg_temp.void_credit(f), 4);
    v := v || ' ' || left(pg_temp.credit(f, '{sold,rate_off,rate_paid,deducted}', '1', n + 2), 2) || ' ' || left(pg_temp.credit(pg_temp.deposit_of(f), '{asked}', '0.4', n + 3), 2) || ' ' || regexp_replace(pg_temp.void_credit(f), '\{.*"reason": "(.*)"\}', '\1');
    perform set_config('rc.void.' || k, v, false);
    n := n + 10;
  end loop;
end $$;
select is(current_setting('rc.void.net'), 'ok void ok ok ERR DKI04 deposit_deducted', 'with prices without VAT the credit note is marked void while the deposit is as it was, and not after a part of it was credited');
select is(current_setting('rc.void.gross'), 'ok void ok ok ERR DKI04 deposit_deducted', 'nor with prices that have the VAT in them');

-- ── what is still refused ──
do $$ declare v_o text; begin
  perform pg_temp.rate(341, 10);
  v_o := pg_temp.new_order(jsonb_build_array(pg_temp.net('1000', 341)));
  perform set_config('rc.paid_on', (pg_temp.today() - 5)::text, false);
  perform pg_temp.paid(v_o, 11000, 661);
  perform set_config('rc.paid_on', '', false);
  perform pg_temp.changed(341, 392, 12, 10);
  perform set_config('rc.late', pg_temp.order_checked(v_o)::text, false);
end $$;
select is((current_setting('rc.late')::jsonb #>> '{preview,missing}') || ' ' || (current_setting('rc.late')::jsonb ->> 'deposit_rate_changed'), '["deposit_exceeds"] true', 'a deposit whose rate was not in force on its day, because the new one was entered late, is still to be credited');
select is((select string_agg(country, ' ' order by country) from public.tax_reference where key = 'quote_deposit_rate_kept'), 'FR GB', 'only a country whose rule was read keeps the rate of the deposit');
-- the pair for the sold line and the deduction of the first invoice, the deduction changed by [p_kind] and [p_times]
create function pg_temp.pairs(p_kind text, p_times int) returns jsonb language sql as $$
  select public.deposit_rate_pairs(jsonb_populate_record(null::public.standalone_invoice_drafts, jsonb_build_object('id', pg_temp.u(9), 'workspace_id', i.workspace_id, 'service_date', pg_temp.today(),
             'lines', jsonb_build_array(jsonb_build_object('line_id', s #>> '{commercial,line_id}', 'vat_rate_id', pg_temp.u(310))))), jsonb_build_array(s),
           jsonb_build_array(jsonb_set(jsonb_set(jsonb_set(d, '{commercial,deposit,for}', to_jsonb(p_kind)), '{commercial,amounts,net_minor}', to_jsonb((-10000 * p_times)::text)), '{commercial,amounts,gross_minor}', to_jsonb((-11000 * p_times)::text))), 'EUR')
    from public.invoices i, jsonb_array_elements(i.lines) s, jsonb_array_elements(i.lines) d
   where i.id::text = current_setting('rc.f.net') and s #> '{commercial,deposit}' is null and d #>> '{commercial,deposit,role}' = 'deducted'
$$;
select is((select string_agg((l #>> '{commercial,deposit,role}') || ':' || (l #>> '{commercial,deposit,for}') || ':' || (l ->> 'amount_cents'), ' ') from jsonb_array_elements(pg_temp.pairs('goods', 1)) l),
  'rate_off:service:-11200 rate_paid:goods:11000', 'a deposit for goods that an amendment replaced by a service still keeps its rate');
select is(pg_temp.pairs('service', 11), null, 'a deposit above the sale is still too high');

-- ── a deposit asked before the change and paid after it: where the VAT waits for the money the old rate was not due ──
-- The deposit of [p_percent] % of a sale (an order, or a quote with [p_quote]) asked five days ago in the country [p_country], whose
-- business chose [p_option] for its VAT; the rate goes from 10 to 12 % three days ago, and then the final invoice is checked.
-- [p_paid] names the payments as cents:days ago, [p_beside] adds a line whose rate stays at 10 %. Answers the invoice, or what is missing.
create function pg_temp.asked_before(p_country text, p_option text, p_paid text[], n int, p_quote boolean default false, p_beside boolean default false) returns text language plpgsql as $f$
declare v_sale text; v jsonb; v_inv text; v_said text; k text; i int := 0;
begin
  begin
    alter table public.workspaces disable trigger user;
    update public.workspaces set country_code = p_country, vat_id = case p_country when 'GB' then 'GB123456782' else vat_id end, currency_code = case p_country when 'GB' then 'GBP' else currency_code end,
           invoice_legal = coalesce(invoice_legal, '{}'::jsonb) || case when p_option is null then '{}'::jsonb else jsonb_build_object('vat_exigibility', p_option) end where id = pg_temp.u(101);
    alter table public.workspaces enable trigger user;
    if p_country <> 'FR' then
      perform set_config('rc.customer', pg_temp.must(1, format('select public.billing_customer_create_v1(%L, %L::jsonb, ''business'')::text', pg_temp.u(101),
        jsonb_build_object('company', 'Mill', 'street', '1 Mill Road', 'postal_code', 'CB1 2AB', 'city', 'Cambridge', 'country_code', p_country))), true);
    end if;
    perform pg_temp.rate(n, 10), pg_temp.rate(n + 1, 10);
    v := jsonb_build_array(pg_temp.line('1000', n)) || case when p_beside then jsonb_build_array(pg_temp.line('1000', n + 1)) else '[]'::jsonb end;
    v_sale := case when p_quote then pg_temp.new_quote(v) else pg_temp.new_order(v) end;
    if p_quote then
      v := pg_temp.must(1, format('select public.prepare_quote_deposit_v1(%L, %L, 20, null, %L)::text', pg_temp.u(101), v_sale, pg_temp.today()))::jsonb;
      v := pg_temp.must(1, format('select public.issue_quote_deposit_v1(%L, %L, %s, %L)::text', pg_temp.u(101), v_sale, v ->> 'draft_revision', pg_temp.u(n + 500)))::jsonb;
    else
      v := pg_temp.must(1, format('select public.prepare_order_deposit_v1(%L, %L, 20, null, %L)::text', pg_temp.u(101), v_sale, pg_temp.today()))::jsonb;
      v := pg_temp.must(1, format('select public.issue_order_deposit_v1(%L, %L, %s, %L, null)::text', pg_temp.u(101), v_sale, v ->> 'draft_revision', pg_temp.u(n + 500)))::jsonb;
    end if;
    v_inv := v ->> 'invoice_id';
    alter table public.invoices disable trigger user;
    update public.invoices x set issued_at = x.issued_at - interval '5 days', lines = (select jsonb_agg(jsonb_set(l, '{commercial,tax_facts,tax_point}', to_jsonb((pg_temp.today() - 5)::text)) order by o) from jsonb_array_elements(x.lines) with ordinality t(l, o))
     where x.id = v_inv::uuid;
    alter table public.invoices enable trigger user;
    perform pg_temp.changed(n, n + 100, 12, 3);
    foreach k in array p_paid loop
      i := i + 1;
      perform pg_temp.must(1, format('select public.take_invoice_payment_v1(%L, %L, %s, ''bank_transfer'', %L, '''', %L)::text', pg_temp.u(101), v_inv, split_part(k, ':', 1), pg_temp.today() - split_part(k, ':', 2)::int, pg_temp.u(n + 510 + i)));
    end loop;
    v := case when p_quote then pg_temp.quote_checked(v_sale) else pg_temp.order_checked(v_sale) end;
    v_said := case when v #>> '{preview,missing}' <> '[]' then (v #>> '{preview,missing}') || ' ' || (v ->> 'deposit_rate_changed')
                   else pg_temp.shape(case when p_quote then pg_temp.quote_final(v_sale, n + 520) else pg_temp.final_invoice(v_sale, n + 520) end) end;
    raise exception 'back' using errcode = 'P0777', detail = v_said;
  exception when sqlstate 'P0777' then get stacked diagnostics v_said = pg_exception_detail; end;
  return v_said;
end $f$;
select is(pg_temp.asked_before('FR', null, '{20000:1}', 350), '["deposit_exceeds"] true', 'France: a deposit paid after the change was due at the new rate, so its invoice does not say it right');
select is(pg_temp.asked_before('FR', null, '{20000:1}', 350, true), '["deposit_exceeds"] true', 'and the same for a quote');
select is(pg_temp.asked_before('FR', null, '{8000:4,12000:1}', 350), '["deposit_exceeds"] true', 'France: nor where a part of it was paid after the change');
select is(pg_temp.asked_before('FR', null, '{20000:3}', 350), '["deposit_exceeds"] true', 'France: on the day of the change the new rate is in force');
select is(pg_temp.asked_before('FR', null, '{40000:1}', 350, false, true), '["deposit_exceeds"] true', 'France: also beside a line whose rate did not change');
select is(pg_temp.asked_before('FR', null, '{8000:5,12000:4}', 350), 'sold@12:89286/100000 rate_off@12:-17857/-20000 rate_paid@10:18182/20000 deducted@10:-18182/-20000 = 80000', 'France: paid in two parts before the change, it keeps its rate');
select is(pg_temp.asked_before('FR', 'invoice', '{20000:1}', 350), 'sold@12:89286/100000 rate_off@12:-17857/-20000 rate_paid@10:18182/20000 deducted@10:-18182/-20000 = 80000', 'France: a business whose VAT falls due with its invoices owed it on the day of the deposit invoice');
select is(pg_temp.asked_before('GB', null, '{20000:1}', 350), 'sold@12:89286/100000 rate_off@12:-17857/-20000 rate_paid@10:18182/20000 deducted@10:-18182/-20000 = 80000', 'United Kingdom: the invoice before the payment is a tax point of its own, so its rate stands');
select is(pg_temp.asked_before('GB', 'payment', '{20000:1}', 350), 'sold@12:89286/100000 rate_off@12:-17857/-20000 rate_paid@10:18182/20000 deducted@10:-18182/-20000 = 80000', 'United Kingdom: cash accounting moves the day the VAT is declared, not the rate');

-- ── a later deposit after the change is shared over what each rate still has ──
do $$ declare v_a text; v_b text; v_c text; v_d text; begin
  perform pg_temp.rate(361, 10), pg_temp.rate(362, 20), pg_temp.rate(363, 10), pg_temp.rate(364, 10), pg_temp.rate(365, 10), pg_temp.rate(366, 20);
  v_a := pg_temp.new_order(jsonb_build_array(pg_temp.line('1000', 361), pg_temp.line('1000', 362)));
  v_b := pg_temp.new_order(jsonb_build_array(pg_temp.line('1000', 363), pg_temp.line('1000', 364)));
  v_c := pg_temp.new_order(jsonb_build_array(pg_temp.net('1000', 365), pg_temp.net('1000', 366)));
  perform set_config('rc.paid_on', (pg_temp.today() - 5)::text, false);
  perform pg_temp.paid(v_a, 20000, 801), pg_temp.paid(v_b, 20000, 802), pg_temp.paid(v_c, 23000, 803);
  perform pg_temp.changed(361, 461, 12, 3), pg_temp.changed(363, 463, 12, 3), pg_temp.changed(365, 465, 12, 3);
  perform set_config('rc.paid_on', (pg_temp.today() - 2)::text, false);
  perform pg_temp.paid(v_a, 60000, 804), pg_temp.paid(v_c, 23000, 805);
  perform set_config('rc.paid_on', '', false);
  perform pg_temp.paid(v_a, 120000, 806), pg_temp.paid(v_b, 180000, 807), pg_temp.paid(v_c, 184000, 808);
  -- goods that name no rate take the one of their item, which is not the default of the business
  perform pg_temp.rate(367, 10);
  insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable, vat_rate_id)
  values (pg_temp.u(402), pg_temp.u(101), 'Shade', 100000, true, 'piece', 'none', true, pg_temp.u(367));
  perform pg_temp.must(1, format('select public.stock_move_v1(%L, gen_random_uuid(), %L::jsonb, ''receipt'')::text', pg_temp.u(101), jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(402), 'quantity', '5',
    'to', (select l.id from public.stock_locations l where l.workspace_id = pg_temp.u(101) and l.code = 'MAIN'),
    'from', (select l.id from public.stock_locations l where l.workspace_id = pg_temp.u(101) and l.kind = 'supplier' order by l.created_datetime limit 1)))));
  v_d := pg_temp.new_order(jsonb_build_array((pg_temp.line('1000', 367, 'goods') - 'vat_rate_id') || jsonb_build_object('item_id', pg_temp.u(402), 'price_source', 'manual')));
  perform pg_temp.paid(v_d, 20000, 809);
  perform pg_temp.changed(367, 467, 12);
  perform set_config('rc.f.item', pg_temp.final_invoice(v_d, 814), false);
  perform set_config('rc.f.rest', pg_temp.final_invoice(v_a, 811), false), set_config('rc.f.same', pg_temp.final_invoice(v_b, 812), false), set_config('rc.f.rest.net', pg_temp.final_invoice(v_c, 813), false);
end $$;
select is((select string_agg(w, ' ' order by w collate "C") from regexp_split_to_table(pg_temp.shape(current_setting('rc.f.rest')), ' ') w), '0 = deducted@10:-9091/-10000 deducted@12:-26786/-30000 deducted@12:-53571/-60000 deducted@20:-25000/-30000 deducted@20:-50000/-60000 deducted@20:-8333/-10000 rate_off@12:-8929/-10000 rate_paid@10:9091/10000 sold@12:89286/100000 sold@20:83333/100000', 'two rates, one of them changed between the deposits, all paid in advance: nothing is left to pay');
select is((select string_agg(w, ' ' order by w collate "C") from regexp_split_to_table(pg_temp.shape(current_setting('rc.f.same')), ' ') w), '0 = deducted@10:-18182/-20000 deducted@10:-81818/-90000 deducted@12:-80357/-90000 rate_off@12:-8929/-10000 rate_paid@10:9091/10000 sold@10:90909/100000 sold@12:89286/100000', 'two rates that had one percentage before the change are two after it');
select is(pg_temp.shape(current_setting('rc.f.item')), 'sold@12:89286/100000 rate_off@12:-17857/-20000 rate_paid@10:18182/20000 deducted@10:-18182/-20000 = 80000', 'goods that name no rate keep the one of their item');
select is((select total_cents::text from public.invoices where id::text = current_setting('rc.f.rest.net')), '1800', 'with prices without VAT the customer owes the 2 % more on the 900.00 that were not paid at the old rate');

-- ── what counts what was sold ──
select is(current_setting('rc.contribution')::jsonb ->> 'net_cents', '11000', 'the contribution of the sale of the goods is read from what was sold');
select is(pg_temp.must(1, format('select public.sales_contribution_v1(%L, ''order'', %L)::text', pg_temp.u(101), current_setting('rc.o.goods'))), current_setting('rc.contribution'), 'and the pair on its invoice changes nothing of it: no line, no quantity, no net amount');
select is((select string_agg(coalesce(l #>> '{commercial,deposit,role}', 'sold') || ':' || (l #>> '{commercial,quantity}'), ' ' order by o) from jsonb_array_elements(public.goods_delivery_source_lines(pg_temp.u(101), 'invoice', current_setting('rc.f.goods')::uuid)) with ordinality x(l, o)
            where l ->> 'supply' = 'goods' or l #>> '{stock,item_id}' is not null), 'sold:2', 'a delivery from the invoice sees the two pieces and nothing of the pair');
select is((select sum(s.gross) from public.kpi_sales_lines(pg_temp.u(101), '1900-01', '2999-12') s where s.invoice_id::text = current_setting('rc.f.goods')),
  (select i.total_cents::numeric from public.invoices i where i.id::text = current_setting('rc.f.goods')), 'the sales by service hold the lines of the invoice, though it has no billing month: with the deposit taken off and the pair they come to its total');

-- ── the words ──
select is((select string_agg(public.deposit_rate_label(r, '2026-12-03', 5.5, l), ' | ' order by l, r) from unnest(array['en', 'de', 'es', 'fr_FR', 'it']) l, unnest(array['rate_off', 'rate_paid']) r),
  'Am 03.12.2026 vorausbezahlter Teil, zum heutigen Steuersatz | Am 03.12.2026 vorausbezahlter Teil, mit 5,5 % USt. | Part paid in advance on 03/12/2026, at today''s rate | Part paid in advance on 03/12/2026, at 5.5% VAT | Parte pagada por anticipado el 03/12/2026, al tipo de hoy | Parte pagada por anticipado el 03/12/2026, con el 5,5 % de IVA | Part payée d''avance le 03/12/2026, au taux du jour | Part payée d''avance le 03/12/2026, à 5,5 % de TVA | Parte pagata in anticipo il 03/12/2026, all''aliquota di oggi | Parte pagata in anticipo il 03/12/2026, con IVA al 5,5 %', 'the pair reads in the language of the document');
select is((select string_agg((l ->> 'label') || ' ' || (l #>> '{commercial,unit_price,basis}') || ' ' || (l #>> '{commercial,unit_price,amount}'), ' | ' order by o) from public.invoices i cross join jsonb_array_elements(i.lines) with ordinality x(l, o)
           where i.id::text = current_setting('rc.f.net') and l #>> '{commercial,deposit,role}' like 'rate%'),
  replace('Part payée d''avance le D, au taux du jour net -100 | Part payée d''avance le D, à 10 % de TVA net 100', 'D', to_char(pg_temp.today(), 'DD/MM/YYYY')), 'in the language of the paper, with the price of the basis the sold line has');
select * from finish();
rollback;
