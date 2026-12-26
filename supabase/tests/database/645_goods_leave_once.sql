-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4173 (G6, leaf 2): goods leave stock once, at the issue of their invoice, and nothing later takes them out again. In
-- v2.2 a goods line has no delivery step of its own: an accepted quote moves nothing; its conversion issues the invoice
-- and writes one sale per goods line; the conversion replayed under its request id answers the same invoice and moves
-- nothing more. The money that follows is money only: a declared part payment approved by the business, the rest paid
-- online and captured, then that capture reversed -- after each, the stock of the item and the sale of the invoice are
-- unchanged, and the invoice says what is still owed. (A credited invoice is not voided, DKI04: pgTAP 644 E.) Rolled back.
begin;
select plan(13);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00041732' || lpad(n::text, 4, '0'))::uuid;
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
       'goodsonce' || n || '@example.test', '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Goods leave once 4173', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "customerQuotes": true, "billingCustomers": true, "services": true, "stockManagement": true, "onlinePayments": true}',
        '{"admin": ["manageStock"]}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01');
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
grant execute on all functions in schema pg_temp to authenticated, anon;
delete from public.validation_policies where workspace_id = pg_temp.u(101);

-- ── a quote accepted: no stock moves ──
select set_config('q.a', pg_temp.accepted(1)::text, false);
select is((select status from public.customer_quotes where id = current_setting('q.a')::uuid), 'accepted', 'the quote of 2 mugs is accepted');
select is(pg_temp.moves(), '1 moves|receipt|MAIN 5', 'an accepted quote takes nothing out of stock');

-- ── its conversion: one sale per goods line; the replay moves nothing more ──
select set_config('c.a', pg_temp.convert(current_setting('q.a')::uuid, 902), false);
select is(pg_temp.moves(), '2 moves|receipt,sale|MAIN 3', 'the conversion issues the invoice, and its 2 mugs leave with one sale: ' || current_setting('c.a'));
select is(pg_temp.id_of(pg_temp.run_as(1, format('select public.convert_customer_quote_v1(%L, %L, %s, %L)::text',
  pg_temp.u(101), current_setting('q.a'), current_setting('c.rev902'), pg_temp.u(902)))), pg_temp.inv('c.a')::text,
  'the conversion again under its request id answers the same invoice');
select is(pg_temp.moves(), '2 moves|receipt,sale|MAIN 3', 'and takes nothing out again');

-- ── paid by a declaration the business approves: money only ──
select set_config('p.d', pg_temp.run_as(3, format($s$select public.record_standalone_payment_v1(%L, %L, 2400, 'transfer', 'bank_transfer', %L, array[%L]::uuid[], %L)::text$s$,
  pg_temp.u(101), pg_temp.u(203), pg_temp.today(), pg_temp.inv('c.a'), pg_temp.u(903))), false);
select set_config('p.r', pg_temp.run_as(1, format('select public.respond_to_event(%L, true)::text', current_setting('p.d'))), false);
-- a new statement, so that what follows reads after the approval
select is(current_setting('p.r') || '|' || (select status from public.events where id = current_setting('p.d')::uuid) || '|'
          || public.invoice_still_due_cents(pg_temp.inv('c.a')), '|confirmed|0',
  'the customer declares the 24.00 and the business approves it: nothing is owed (' || current_setting('p.d') || ')');
select is(pg_temp.moves(), '2 moves|receipt,sale|MAIN 3', 'the invoice paid takes nothing out of stock');

-- ── a second sale, paid online, captured, then reversed: money only ──
select set_config('c.b', pg_temp.convert(pg_temp.accepted(2), 912), false);
select is(pg_temp.moves(), '3 moves|receipt,sale,sale|MAIN 1', 'a second quote converted: its 2 mugs leave once');
select ok(pg_temp.run_as(3, format($s$select public.open_standalone_payment_intent_v1(%L, %L, 'stripe', 2400, 'EUR', %L, array[%L]::uuid[])::text$s$,
  pg_temp.u(101), pg_temp.u(203), pg_temp.u(914), pg_temp.inv('c.b'))) not like 'ERR%', 'the customer opens a payment of it online');
select lives_ok(format($s$select public.settle_online_payment('stripe', %L, 'cap-4173', 2400)$s$,
  (select order_id from public.payment_intents where request_id = pg_temp.u(914))), 'the provider captures it');
select is(public.invoice_still_due_cents(pg_temp.inv('c.b'))::text || '|' || pg_temp.moves(), '0|3 moves|receipt,sale,sale|MAIN 1',
  'nothing is owed, and the capture takes nothing out of stock');
select is((select public.mark_payment_reversed('stripe', order_id, 'chargeback') || '|' || pg_temp.moves()
             from public.payment_intents where request_id = pg_temp.u(914)),
  'reversed|3 moves|receipt,sale,sale|MAIN 1', 'a reversed payment brings no goods back and takes none out');

select * from finish();
rollback;
