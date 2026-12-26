-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4173 (G6, leaf 1; 1045): a sold goods line traces through its invoice to the money paid for it. The trace of the sale
-- names its invoice with what was paid of it, as recorded -- each payment matched to it, received or reversed -- and what
-- it still owes; an unpaid invoice lists none. A stock reader without viewFinances is told an invoice exists and nothing
-- else: no number, no payment, no amount. Rolled back.
begin;
select plan(8);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00041733' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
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
create function pg_temp.loc(p_code text) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(101) and code = p_code
$f$;
create function pg_temp.place(p_kind text) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(101) and kind = p_kind order by created_datetime limit 1
$f$;
create function pg_temp.goods(p_item uuid) returns jsonb language sql as $$
  select jsonb_strip_nulls(jsonb_build_object('description', 'Mugs', 'quantity', '2', 'unit_price', '10', 'basis', 'net',
    'supply', 'goods', 'item_id', p_item, 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62')))
$$;
create function pg_temp.save(p_lines jsonb) returns text language sql as $$
  select pg_temp.run_as(1, format($s$select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, '', '', 'Mugs', %L::jsonb)::text$s$,
    pg_temp.u(101), pg_temp.u(203), p_lines))
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'salepay' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Sale payments 4173', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "customerQuotes": true, "billingCustomers": true, "services": true, "stockManagement": true, "onlinePayments": true}',
        '{"admin": ["manageStock"]}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, true, 'active', '2026-01-01');
update public.profiles set display_name = 'Ana Martin', company = 'Martin SAS', street = '1 rue X',
       postal_code = '75001', city = 'Paris', country_code = 'FR', legal_id = '12345678900012'
 where id = pg_temp.u(3);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(401), pg_temp.u(101), 'Mugs', 1000, true, 'piece', 'none', true);
select ok(pg_temp.run_as(1, format('select public.stock_move_v1(%L, %L, %L::jsonb, %L)::text', pg_temp.u(101), pg_temp.u(901),
  jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(401), 'quantity', '5', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN'))),
  'receipt')) like '{%', 'fixture: 5 mugs at MAIN');

create function pg_temp.moves() returns text language sql stable as $$
  -- every movement of the item, and what MAIN holds: the measure after each step
  select count(*)::text || ' moves|' || coalesce(string_agg(m.reason, ',' order by m.created_datetime, m.reason), '') || '|MAIN '
         || (select trim_scale(coalesce(sum(quantity), 0))::text from public.stock_balances
              where item_id = pg_temp.u(401) and location_id = pg_temp.loc('MAIN'))
    from public.stock_movements m where m.item_id = pg_temp.u(401)
$$;
-- a quote of 2 mugs, sent and accepted, as request n; its id
create function pg_temp.accepted(n int) returns uuid language plpgsql as $f$
declare v_q uuid;
begin
  v_q := (pg_temp.save(jsonb_build_array(pg_temp.goods(pg_temp.u(401))))::jsonb ->> 'quote_id')::uuid;
  perform pg_temp.run_as(1, format('select public.send_customer_quote_v1(%L, %L, 1, %s)::text', pg_temp.u(101), v_q,
    (select draft_version from public.customer_quote_revisions where quote_id = v_q and revision = 1)));
  perform pg_temp.run_as(1, format($s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', %L, 'email', 'mail')::text$s$,
    pg_temp.u(101), v_q, pg_temp.today()));
  return v_q;
end $f$;
-- the conversion of quote q under request r: the issuer's answer
create function pg_temp.convert(q uuid, r int) returns text language plpgsql as $f$
declare v_a text;
begin
  v_a := pg_temp.run_as(1, format('select public.prepare_quote_conversion_v1(%L, %L, %L, %L)::text',
    pg_temp.u(101), q, pg_temp.today(), pg_temp.today() + 30));
  if v_a not like '{%' then return v_a; end if;
  perform set_config('c.rev' || r, v_a::jsonb ->> 'draft_revision', false);
  return pg_temp.run_as(1, format('select public.convert_customer_quote_v1(%L, %L, %s, %L)::text',
    pg_temp.u(101), q, v_a::jsonb ->> 'draft_revision', pg_temp.u(r)));
end $f$;
-- the invoice an answer names; none when the answer is a refusal
create function pg_temp.id_of(p_answer text) returns text language sql immutable as $$
  select case when p_answer like '{%' then p_answer::jsonb ->> 'invoice_id' else p_answer end
$$;
create function pg_temp.inv(p_setting text) returns uuid language sql stable as $$
  select case when current_setting(p_setting) like '{%' then (current_setting(p_setting)::jsonb ->> 'invoice_id')::uuid end
$$;
-- the document of invoice s's sale, in its trace, as user n reads it
create function pg_temp.doc(n int, s text) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(n, format('select public.stock_trace_chain_v1(%L, p_movement_id => %L)::text', pg_temp.u(101),
         (select id from public.stock_movements where invoice_id = pg_temp.inv(s) and reason = 'sale')));
  if v not like '{%' then return v; end if;
  return (select st -> 'document' from jsonb_array_elements(v::jsonb -> 'steps') st where st ->> 'reason' = 'sale')::text;
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;
delete from public.validation_policies where workspace_id = pg_temp.u(101);

select set_config('c.a', pg_temp.convert(pg_temp.accepted(1), 902), false);
select set_config('c.b', pg_temp.convert(pg_temp.accepted(2), 912), false);
select is(pg_temp.moves(), '3 moves|receipt,sale,sale|MAIN 1', 'two quotes of 2 mugs are converted: each sale leaves once');

-- ── unpaid: no payment, all owed ──
select is((pg_temp.doc(1, 'c.a')::jsonb - 'id' - 'label')::text,
  '{"kind": "invoice", "currency": "EUR", "payments": [], "still_due_cents": 2400, "payments_truncated": false}',
  'the sale names its invoice, nothing paid yet, 24.00 owed');

-- ── paid by a declaration the business confirms ──
select set_config('p.d', pg_temp.run_as(3, format($s$select public.record_standalone_payment_v1(%L, %L, 2400, 'transfer', 'bank_transfer', %L, array[%L]::uuid[], %L)::text$s$,
  pg_temp.u(101), pg_temp.u(203), pg_temp.today(), pg_temp.inv('c.a'), pg_temp.u(903))), false);
select set_config('p.r', pg_temp.run_as(1, format('select public.respond_to_event(%L, true)::text', current_setting('p.d'))), false);
select is(pg_temp.doc(1, 'c.a')::jsonb -> 'payments', jsonb_build_array(jsonb_build_object('amount_cents', 2400, 'paid_on', pg_temp.today(), 'state', 'received')),
  'once the declared payment is confirmed, the sale''s invoice lists it, received on its day');
select is((pg_temp.doc(1, 'c.a')::jsonb ->> 'still_due_cents')::int || '|' || (pg_temp.doc(1, 'c.a')::jsonb ->> 'label'),
  '0|' || (select number from public.invoices where id = pg_temp.inv('c.a')), 'and nothing is owed on the invoice it names');

-- ── paid online, captured, then reversed ──
select ok(pg_temp.run_as(3, format($s$select public.open_standalone_payment_intent_v1(%L, %L, 'stripe', 2400, 'EUR', %L, array[%L]::uuid[])::text$s$,
  pg_temp.u(101), pg_temp.u(203), pg_temp.u(914), pg_temp.inv('c.b'))) not like 'ERR%', 'the second invoice is paid online');
select public.settle_online_payment('stripe', order_id, 'cap-4173-1', 2400) from public.payment_intents where request_id = pg_temp.u(914);
select public.mark_payment_reversed('stripe', order_id, 'chargeback') from public.payment_intents where request_id = pg_temp.u(914);
select is(pg_temp.doc(1, 'c.b')::jsonb -> 'payments', jsonb_build_array(jsonb_build_object('amount_cents', 2400, 'paid_on', pg_temp.today(), 'state', 'reversed')),
  'a payment the provider took back is listed as reversed, never as received');

-- ── a stock reader without viewFinances ──
select is(pg_temp.doc(4, 'c.a'), '{"kind": "invoice", "state": "unavailable"}',
  'a reader of the stock alone is told an invoice exists, and nothing of it: no number, no payment, no amount');

select * from finish();
rollback;
