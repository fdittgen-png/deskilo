-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Payments on orders that have no document (order_payments_left_out_v1, 1471): what the form is told before the money is
-- recorded, what the check before a VAT return lists and why, and who reads it. Also: a final invoice that is refused
-- because the rate of the VAT changed since the deposit says so. Rolled back.
begin;
select plan(33);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00568120' || lpad(n::text, 4, '0'))::uuid;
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
       'leftout' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
-- 1 owner and issuer; 2 an admin who only reads the finances; 3 a coworker; 4 the owner of another business
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, role_permissions)
select pg_temp.u(w.id), w.name, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(w.owner), 'prod',
       '{"invoicing": true, "bankImport": true, "standaloneInvoicing": true, "billingCustomers": true, "salesOrders": true, "invoiceCreditNotes": true}'::jsonb,
       'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '4 avenue de Castelnau, 34120 Pézenas', '{"admin": ["viewFinances"], "member": ["makeReservations"]}'::jsonb
  from (values (101, 'Left out', 1), (102, 'Another business', 4)) w(id, name, owner);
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
  select format('select public.record_order_payment_v1(%L, %L, %s, ''bank_transfer'', nullif(current_setting(''lo.paid_on'', true), '''')::date, ''Deposit'', %L)::text',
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
    pg_temp.u(101), current_setting('lo.customer'), p_lines, jsonb_build_object('order_type', p_type)))::jsonb ->> 'order_id';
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
-- why a payment on order [p_o] makes no deposit invoice, as its page reads it
create function pg_temp.told(p_o text) returns text language sql as $$
  select coalesce(pg_temp.payment(p_o) ->> 'deposits_none_reason', 'none') || ' ' || (pg_temp.payment(p_o) ->> 'deposits_apply')
$$;
-- what user [n] reads of the payments without a document in the period: amount, reason, what is missing, and whether it is of before the period
create function pg_temp.listed(p_from date, p_to date, n int default 1, p_w int default 101) returns text language sql as $$
  select pg_temp.run_as(n, format('select coalesce(string_agg(amount_cents || '' '' || reason || coalesce('' '' || array_to_string(missing, ''+''), '''') || case when earlier then '' earlier'' else '''' end, '', '' order by day, amount_cents), ''nothing'')
    from public.order_payments_left_out_v1(%L, %L, %L)', pg_temp.u(p_w), p_from, p_to))
$$;
create function pg_temp.this_month() returns text language sql as $$ select pg_temp.listed(pg_temp.today() - 30, pg_temp.today()) $$;
-- an issuing_gate row that says [p_country] knows a deposit invoice
create function pg_temp.knows(p_country text) returns void language sql as $$
  insert into public.tax_reference (domain, country, key, valid_from, value, source, confirmed) values ('issuing_gate', p_country, 'quote_deposit', '1900-01-01',
    '{"supported": true, "requires_tax_number": false, "national_channel_required": false}', 'only in this test', false) on conflict do nothing
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $$ begin
  perform set_config('lo.customer', pg_temp.customer('Atelier Lumi'), false);
  perform set_config('lo.a', pg_temp.new_order(jsonb_build_array(pg_temp.line('1200'))), false);
end $$;

-- ── what the form is told before the money is recorded ──
select is(pg_temp.told(current_setting('lo.a')), 'none true', 'a country that knows deposits announces the deposit invoice');
delete from public.tax_reference where domain = 'issuing_gate' and key = 'quote_deposit' and country = 'FR';
select is(pg_temp.told(current_setting('lo.a')), 'country false', 'a country without one is named as the reason');
do $$ begin perform set_config('lo.l1', pg_temp.paid(current_setting('lo.a'), 1000, 401)::text, false); end $$;
select is(pg_temp.this_month(), '1000 country', 'and the list names a payment recorded there');
update public.workspaces set vat_regime = 'exempt' where id = pg_temp.u(101);
select is(pg_temp.told(current_setting('lo.a')), 'none false', 'a business without VAT is told nothing');
delete from public.workspace_vat_statuses where workspace_id = pg_temp.u(101);
select is(pg_temp.this_month(), 'nothing', 'and has nothing in the list');
update public.workspaces set vat_regime = 'vat_registered' where id = pg_temp.u(101);
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
delete from public.workspace_vat_statuses where workspace_id = pg_temp.u(101);

-- ── the period, and confirmed money only ──
do $$ begin
  perform set_config('lo.paid_on', (pg_temp.today() - 40)::text, false);
  perform set_config('lo.l2', pg_temp.paid(current_setting('lo.a'), 2000, 402)::text, false);
  perform set_config('lo.paid_on', '', false);
  perform set_config('lo.e3', pg_temp.pay(current_setting('lo.a'), 300, 403), false);
end $$;
select is(pg_temp.this_month(), '2000 country earlier, 1000 country', 'a payment that waits for its confirmation is not there; one of an earlier period still is, and says so');
select is(pg_temp.listed(pg_temp.today() - 60, pg_temp.today() - 30), '2000 country', 'in its own period it is of that period, and a later one is not there');
select is(pg_temp.listed(pg_temp.today() - 90, pg_temp.today() - 60), 'nothing', 'a period before has none');
do $$ begin perform pg_temp.must(2, format('select public.respond_to_event(%L, false)::text', current_setting('lo.e3'))); end $$;
select is(pg_temp.run_as(1, format('select order_id = %L and order_reference <> '''' and payment_id = %L and customer = ''Atelier Lumi'' and day = %L and currency = ''EUR''
    from public.order_payments_left_out_v1(%L, %L, %L) where amount_cents = 2000', current_setting('lo.a'), current_setting('lo.l2'), pg_temp.today() - 40, pg_temp.u(101), pg_temp.today() - 30, pg_temp.today())),
  'true', 'a line names the order, the payment, the customer, the day the money came in and the currency');

-- ── who may read it ──
select is(pg_temp.listed(pg_temp.today() - 30, pg_temp.today(), 2), pg_temp.this_month(), 'who reads the finances reads it');
select is(pg_temp.listed(pg_temp.today() - 30, pg_temp.today(), 3), 'ERR DKN01', 'a coworker does not');
select is(pg_temp.listed(pg_temp.today() - 30, pg_temp.today(), 4), 'ERR DKN01', 'nor does the owner of another business');
select is(pg_temp.listed(pg_temp.today(), pg_temp.today() - 1), 'ERR DKN02 period', 'a period runs from a day to a later one');
select is(has_function_privilege('anon', 'public.order_payments_left_out_v1(uuid,date,date)', 'execute'), false, 'nobody reads it without signing in');

-- ── the country knows the deposit invoice and none was made: it is made from the list ──
do $$ begin perform pg_temp.knows('FR'); end $$;
select is(pg_temp.this_month(), '2000 not_made earlier, 1000 not_made', 'payments of before can have their deposit invoice');
update public.workspaces set feature_flags = feature_flags || '{"standaloneInvoicing": false}' where id = pg_temp.u(101);
select is(pg_temp.this_month(), '2000 switched_off earlier, 1000 switched_off', 'not while standalone invoices are off, and the list says so');
select is(pg_temp.pay(current_setting('lo.a'), 1000, 409), 'ERR DKQ10', 'no payment is recorded on an order then, so its form needs no words for it');
update public.workspaces set feature_flags = feature_flags || '{"standaloneInvoicing": true}' where id = pg_temp.u(101);
select is(pg_temp.run_as(1, format('select public.make_order_deposit_v1(%L, %L, %L) ->> ''state''', pg_temp.u(101), current_setting('lo.a'), current_setting('lo.l2'))), 'made', 'it is made as on the page of the order');
select is(pg_temp.this_month(), '1000 not_made', 'and the payment leaves the list');
do $$ begin
  update public.workspaces set legal_id = '', vat_id = '', address = '', street = '', city = '', postal_code = '' where id = pg_temp.u(101);
  perform pg_temp.must(1, format('select public.make_order_deposit_v1(%L, %L, %L)::text', pg_temp.u(101), current_setting('lo.a'), current_setting('lo.l1')));
end $$;
select matches(pg_temp.this_month(), '^1000 missing .*seller', 'where something is missing the list names it');
update public.workspaces set legal_id = '30326504500014', vat_id = 'FR40303265045', address = '4 avenue de Castelnau, 34120 Pézenas',
       street = '4 avenue de Castelnau', city = 'Pézenas', postal_code = '34120' where id = pg_temp.u(101);

-- ── money that went elsewhere, and orders that have their invoice or ended ──
do $$ begin
  perform set_config('lo.other', pg_temp.customer('Hanna Weiss'), false);
  perform pg_temp.must(1, format('select public.move_payment_credit_v1(%L, %L, ''wrong customer'', %L)::text', current_setting('lo.l1'), current_setting('lo.other'), pg_temp.u(411)));
end $$;
select is(pg_temp.this_month(), 'nothing', 'a payment moved to another customer is not there');
delete from public.tax_reference where domain = 'issuing_gate' and key = 'quote_deposit' and country = 'FR';
do $$ begin
  perform set_config('lo.b', pg_temp.new_order(jsonb_build_array(pg_temp.line('100'))), false);
  perform set_config('lo.l4', pg_temp.paid(current_setting('lo.b'), 4000, 421)::text, false);
  perform set_config('lo.c', pg_temp.new_order(jsonb_build_array(pg_temp.line('100'))), false);
  perform set_config('lo.l5', pg_temp.paid(current_setting('lo.c'), 5000, 422)::text, false);
end $$;
select is(pg_temp.this_month(), '4000 country, 5000 country', 'two orders, one payment each');
do $$ begin
  perform set_config('lo.fb', pg_temp.final_invoice(current_setting('lo.b'), 423), false);
  perform pg_temp.must(1, format('select public.cancel_customer_order_v1(%L, %L, ''no longer needed'')::text', pg_temp.u(101), current_setting('lo.c')));
end $$;
select is(pg_temp.this_month(), 'nothing', 'an order that has its invoice has a document, and a cancelled one is no sale any more');

-- ── the rate of the VAT changes between the deposit and the final invoice ──
do $$ begin
  perform pg_temp.knows('FR');
  update public.workspaces set feature_flags = feature_flags || '{"customerQuotes": true}' where id = pg_temp.u(101);
end $$;
-- the final invoice of order [p_o] as the page checks it: what is missing, and whether the rate is why
create function pg_temp.checked(p_o text) returns text language sql as $$
  select pg_temp.run_as(1, format('select (x #>> ''{preview,missing}'') || '' '' || (x ->> ''deposit_rate_changed'') from public.prepare_order_invoice_v1(%L, %L, %L, %L) x',
    pg_temp.u(101), p_o, pg_temp.today(), pg_temp.today() + 30))
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
do $$ declare v_q text; v jsonb; begin
  perform set_config('lo.d', pg_temp.new_order(jsonb_build_array(pg_temp.line('110', 302))), false);
  perform pg_temp.paid(current_setting('lo.d'), 11000, 431);
  -- one that is asked and not paid
  perform set_config('lo.f', pg_temp.new_order(jsonb_build_array(pg_temp.line('110', 302))), false);
  v := pg_temp.must(1, format('select public.prepare_order_deposit_v1(%L, %L, 25, null, %L)::text', pg_temp.u(101), current_setting('lo.f'), pg_temp.today() + 10))::jsonb;
  perform pg_temp.must(1, format('select public.issue_order_deposit_v1(%L, %L, %s, %L, null)::text', pg_temp.u(101), current_setting('lo.f'), v ->> 'draft_revision', pg_temp.u(432)));
  v_q := pg_temp.must(1, format('select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, ''B'', ''PO'', '''', %L::jsonb)::text', pg_temp.u(101), current_setting('lo.customer'),
    jsonb_build_array(pg_temp.line('110', 302))))::jsonb ->> 'quote_id';
  perform pg_temp.must(1, format('select public.send_customer_quote_v1(%L, %L, 1, 1)::text', pg_temp.u(101), v_q));
  perform pg_temp.must(1, format('select public.record_customer_quote_decision_v1(%L, %L, 1, ''accepted'', %L, ''email'', ''mail'')::text', pg_temp.u(101), v_q, pg_temp.today()));
  v := pg_temp.must(1, format('select public.prepare_quote_deposit_v1(%L, %L, 30, null, %L)::text', pg_temp.u(101), v_q, pg_temp.today()))::jsonb;
  v := pg_temp.must(1, format('select public.issue_quote_deposit_v1(%L, %L, %s, %L)::text', pg_temp.u(101), v_q, v ->> 'draft_revision', pg_temp.u(433)))::jsonb;
  perform pg_temp.must(1, format('select public.take_invoice_payment_v1(%L, %L, 3300, ''bank_transfer'', null, '''', %L)::text', pg_temp.u(101), v ->> 'invoice_id', pg_temp.u(434)));
  perform set_config('lo.q', v_q, false);
end $$;
select is(pg_temp.checked(current_setting('lo.d')), '[] false', 'before the change the final invoice can be made');
do $$ begin
  update public.vat_rates set valid_to = pg_temp.today() where id = pg_temp.u(302);
  insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from, supersedes_id)
  values (pg_temp.u(309), pg_temp.u(101), 'Réduit 12 %', 12, 'S', false, true, pg_temp.today(), pg_temp.u(302));
end $$;
-- since 1472 only a country whose rule is recorded keeps the rate of the deposit: here a country without one
delete from public.tax_reference where domain = 'issuing_gate' and key = 'quote_deposit_rate_kept' and country = 'FR';
select is(pg_temp.checked(current_setting('lo.d')), '["deposit_exceeds"] true', 'after it an order is refused with the word an older app knows, and beside it stands that the rate changed');
select is(pg_temp.checked(current_setting('lo.f')), '["deposit_unpaid"] false', 'an unpaid deposit is still the reason that is named');
select is(pg_temp.run_as(1, format('select (x #>> ''{preview,missing}'') || '' '' || (x ->> ''deposit_rate_changed'') from public.prepare_quote_conversion_v1(%L, %L, %L, %L) x',
    pg_temp.u(101), current_setting('lo.q'), pg_temp.today(), pg_temp.today() + 30)), '["deposit_exceeds"] true', 'a quote too');
-- a deposit that takes off more for another reason: the draft's rate had this percentage at no time
select is(public.deposit_rate_changed(jsonb_populate_record(null::public.standalone_invoice_drafts, jsonb_build_object('workspace_id', pg_temp.u(101), 'service_date', pg_temp.today(),
    'origin_order_id', current_setting('lo.d'), 'lines', jsonb_build_array(pg_temp.line('10', 301)))), '{"missing": ["deposit_exceeds"]}'), false, 'a deposit that is higher for another reason is not called a change of the rate');

-- ── why Germany, Austria and Spain do not know a deposit invoice yet: the tax on an advance arises when the money comes in, and the
-- return would state it on the day a deposit is asked, paid or not. When this turns red the return has learned it, and the
-- countries can have their row. ──
create function pg_temp.asked_in(p_country text, p_vat_id text, p_r int) returns text language plpgsql as $f$
declare v_o text; v jsonb; v_said text;
begin
  begin
    alter table public.workspaces disable trigger user;
    update public.workspaces set country_code = p_country, vat_id = p_vat_id where id = pg_temp.u(101);
    alter table public.workspaces enable trigger user;
    perform pg_temp.knows(p_country);
    perform set_config('lo.customer', pg_temp.must(1, format('select public.billing_customer_create_v1(%L, %L::jsonb, ''business'')::text', pg_temp.u(101),
      jsonb_build_object('company', 'Kunde', 'street', 'Weg 1', 'postal_code', '1010', 'city', 'Ort', 'country_code', p_country)
        || case when p_country = 'FR' then '{"vat_id": "FR12345678901"}'::jsonb else '{}'::jsonb end)), true);
    v_o := pg_temp.new_order(jsonb_build_array(pg_temp.line('1200')));
    v := pg_temp.must(1, format('select public.prepare_order_deposit_v1(%L, %L, 25, null, %L)::text', pg_temp.u(101), v_o, pg_temp.today() + 10))::jsonb;
    v := pg_temp.must(1, format('select public.issue_order_deposit_v1(%L, %L, %s, %L, null)::text', pg_temp.u(101), v_o, v ->> 'draft_revision', pg_temp.u(p_r)))::jsonb;
    select string_agg(p.gross_cents || ' ' || (p.tax_point = pg_temp.today()), ',') into v_said
      from public.vat_return_parts(pg_temp.u(101), '2000-01-01', '2100-01-01') p where p.invoice_id = (v ->> 'invoice_id')::uuid;
    raise exception 'back' using errcode = 'P0777', detail = coalesce(v_said, 'nothing');
  exception when sqlstate 'P0777' then get stacked diagnostics v_said = pg_exception_detail; end;
  return v_said;
end $f$;
select is(pg_temp.asked_in('DE', 'DE136695976', 441), '30000 true', 'Germany: an unpaid deposit stands in the return on the day it is asked');
select is(pg_temp.asked_in('AT', 'ATU13585627', 442), '30000 true', 'Austria: the same');
-- Spain issues only through its national channel, so it is read from the rule itself: the one of Germany
select is((select rule from public.vat_tax_point_basis('ES', null)), (select rule from public.vat_tax_point_basis('DE', null)), 'Spain dates a deposit as Germany does');
select is(pg_temp.asked_in('FR', 'FR40303265045', 443), 'nothing', 'France: nothing is stated until it is paid');
select is((select count(*) from public.tax_reference where domain = 'issuing_gate' and key = 'quote_deposit' and country in ('DE', 'AT', 'ES', 'IT', 'BE')), 0::bigint,
  'so these countries have no row, and the form says that no document is made');
select * from finish();
rollback;
