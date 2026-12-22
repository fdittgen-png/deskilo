-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4623 SO4 (1125): goods are delivered from the order. A confirmed order of 2 mugs delivers 1, then the other, the same
-- request answering the same delivery and never more than is left (DKJ03); a draft order delivers nothing (DKJ02). The
-- order says whether goods are left to deliver. Its invoice takes nothing out and has nothing left to deliver, and a void
-- of that invoice brings back what the order's deliveries took. A quote's delivery before its order is counted by the
-- order, and a quote with an order that stands delivers through its order (DKJ02). A coworker delivers nothing. Stock is
-- read as MAIN holds it. Rolled back.
begin;
select plan(26);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00046260' || lpad(n::text, 4, '0'))::uuid;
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
create function pg_temp.goods() returns jsonb language sql as $$
  select jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('description', 'Mugs', 'quantity', '2', 'unit_price', '10',
    'basis', 'net', 'supply', 'goods', 'item_id', pg_temp.u(401), 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62'))))
$$;
create function pg_temp.code(p_answer text) returns text language sql immutable as $$
  select case when p_answer like 'ERR %' then split_part(p_answer, ' ', 2) else 'ok' end
$$;
-- what MAIN holds now
create function pg_temp.main() returns text language sql stable as $$
  select trim_scale(coalesce(sum(quantity), 0))::text from public.stock_balances
   where item_id = pg_temp.u(401) and location_id = pg_temp.loc('MAIN')
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'orderdelivered' || n || '@example.test', '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Order delivered 4623', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "customerQuotes": true, "services": true, "stockManagement": true,
          "goodsDelivery": true, "billingCustomers": true, "salesOrders": true}',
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
grant execute on all functions in schema pg_temp to authenticated, anon;
delete from public.validation_policies where workspace_id = pg_temp.u(101);
select ok(pg_temp.run_as(1, format('select public.stock_move_v1(%L, %L, %L::jsonb, %L)::text', pg_temp.u(101), pg_temp.u(901),
  jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(401), 'quantity', '5', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN'))),
  'receipt')) like '{%', 'fixture: 5 mugs at MAIN');

-- an order of 2 mugs for the member with a billing identity, confirmed when asked; its id
create function pg_temp.order_of(p_confirm boolean) returns uuid language plpgsql as $f$
declare v_o uuid;
begin
  v_o := (pg_temp.run_as(1, format($s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, '', 'Mugs', %L::jsonb)::text$s$,
    pg_temp.u(101), pg_temp.u(203), pg_temp.goods()))::jsonb ->> 'order_id')::uuid;
  if p_confirm then
    perform pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(101), v_o));
  end if;
  return v_o;
end $f$;
-- a quote of 2 mugs, sent and accepted; its id
create function pg_temp.accepted() returns uuid language plpgsql as $f$
declare v_q uuid;
begin
  v_q := (pg_temp.run_as(1, format($s$select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, '', '', 'Mugs', %L::jsonb)::text$s$,
    pg_temp.u(101), pg_temp.u(203), pg_temp.goods()))::jsonb ->> 'quote_id')::uuid;
  perform pg_temp.run_as(1, format('select public.send_customer_quote_v1(%L, %L, 1, 1)::text', pg_temp.u(101), v_q));
  perform pg_temp.run_as(1, format($s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', %L, 'email', 'mail')::text$s$,
    pg_temp.u(101), v_q, pg_temp.today()));
  return v_q;
end $f$;
-- the goods line of an order (its latest revision) or a quote (its first)
create function pg_temp.line_of(p_source uuid) returns text language sql stable as $$
  select coalesce(
    (select l ->> 'line_id' from public.customer_order_revisions rv, jsonb_array_elements(rv.lines) l
      where rv.order_id = p_source order by rv.revision desc limit 1),
    (select l ->> 'line_id' from public.customer_quote_revisions rv, jsonb_array_elements(rv.lines) l
      where rv.quote_id = p_source and rv.revision = 1 limit 1))
$$;
-- what delivering p_qty of p_line from a source answers, as user n under request r
create function pg_temp.deliver(n int, p_kind text, p_source uuid, p_line text, p_qty text, r int) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.deliver_goods_v1(%L, %L, %L, %L::jsonb, %L)::text', pg_temp.u(101), p_kind,
    p_source, jsonb_build_array(jsonb_build_object('line_id', p_line, 'quantity', p_qty)), pg_temp.u(r)))
$$;
create function pg_temp.to_deliver(p_order uuid) returns text language sql as $$
  select pg_temp.run_as(1, format($s$select public.customer_order_v1(%L, %L) ->> 'goods_to_deliver'$s$, pg_temp.u(101), p_order))
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── an order is delivered, a part at a time, never more than is left ──
select set_config('o.b', pg_temp.order_of(false)::text, false);
select is(pg_temp.code(pg_temp.deliver(1, 'order', current_setting('o.b')::uuid, pg_temp.line_of(current_setting('o.b')::uuid), '1', 910)),
  'DKJ02', 'a draft order delivers nothing');
select set_config('o.a', pg_temp.order_of(true)::text, false);
select set_config('l.a', pg_temp.line_of(current_setting('o.a')::uuid), false);
select is(pg_temp.to_deliver(current_setting('o.a')::uuid), 'true', 'a confirmed order of goods has goods to deliver');
select ok(pg_temp.code(pg_temp.deliver(3, 'order', current_setting('o.a')::uuid, current_setting('l.a'), '1', 911)) <> 'ok',
  'a coworker delivers nothing');
select set_config('d.a1', pg_temp.deliver(1, 'order', current_setting('o.a')::uuid, current_setting('l.a'), '1', 912), false);
select is(pg_temp.code(current_setting('d.a1')), 'ok', 'the issuer delivers 1 of the 2 mugs from the order: ' || current_setting('d.a1'));
select is(pg_temp.main(), '4', 'the delivery takes 1 mug out of MAIN');
select is(pg_temp.deliver(1, 'order', current_setting('o.a')::uuid, current_setting('l.a'), '1', 912)::jsonb ->> 'delivery_id',
  current_setting('d.a1')::jsonb ->> 'delivery_id', 'the same request answers the same delivery');
select is(pg_temp.main(), '4', 'and takes nothing out again');
select is(pg_temp.code(pg_temp.deliver(1, 'order', current_setting('o.a')::uuid, current_setting('l.a'), '2', 913)), 'DKJ03',
  'more than the 1 left is refused');
select is(pg_temp.deliver(1, 'order', current_setting('o.a')::uuid, current_setting('l.a'), '1', 914)::jsonb #>> '{lines,0,left}', '0',
  'the last mug is delivered: nothing is left');
select is(pg_temp.to_deliver(current_setting('o.a')::uuid), 'false', 'the order has nothing left to deliver');
select is(pg_temp.main(), '3', 'the two deliveries took the 2 mugs of the order, once each');

-- ── its invoice takes nothing out and has nothing left to deliver ──
do $invoice$
declare v_p jsonb;
begin
  v_p := pg_temp.run_as(1, format('select public.prepare_order_invoice_v1(%L, %L, %L, %L)::text',
    pg_temp.u(101), current_setting('o.a'), pg_temp.today(), pg_temp.today() + 30))::jsonb;
  perform set_config('i.a', pg_temp.run_as(1, format('select public.invoice_customer_order_v1(%L, %L, %s, %L)::text',
    pg_temp.u(101), current_setting('o.a'), v_p ->> 'draft_revision', pg_temp.u(920))), false);
end $invoice$;
select is(pg_temp.code(current_setting('i.a')), 'ok', 'the delivered order is invoiced: ' || current_setting('i.a'));
select is(pg_temp.main(), '3', 'its invoice takes no mug out again');
select is(pg_temp.code(pg_temp.deliver(1, 'invoice', (current_setting('i.a')::jsonb ->> 'invoice_id')::uuid, current_setting('l.a'), '1', 921)),
  'DKJ03', 'the invoice has nothing left to deliver');
select is((select count(*)::int from public.invoice_sale_movements(pg_temp.u(101), (current_setting('i.a')::jsonb ->> 'invoice_id')::uuid)),
  2, 'the invoice''s sales are the order''s two deliveries');
select is(pg_temp.code(pg_temp.run_as(1, format('select public.void_invoice(%L)::text', current_setting('i.a')::jsonb ->> 'invoice_id'))),
  'ok', 'the invoice is voided');
select is(pg_temp.main(), '5', 'the void brings back the 2 mugs the order''s deliveries took');

-- ── a quote's delivery before its order is counted by the order ──
select set_config('q.c', pg_temp.accepted()::text, false);
select set_config('l.c', pg_temp.line_of(current_setting('q.c')::uuid), false);
select is(pg_temp.code(pg_temp.deliver(1, 'quote', current_setting('q.c')::uuid, current_setting('l.c'), '1', 930)), 'ok',
  'an accepted quote delivers 1 of its 2 mugs');
do $order$
begin
  perform set_config('o.c', pg_temp.run_as(1, format('select public.create_order_from_quote_v1(%L, %L)::text',
    pg_temp.u(101), current_setting('q.c')))::jsonb ->> 'order_id', false);
  perform pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(101), current_setting('o.c')));
end $order$;
select is(pg_temp.code(pg_temp.deliver(1, 'quote', current_setting('q.c')::uuid, current_setting('l.c'), '1', 931)), 'DKJ02',
  'a quote with an order that stands delivers through its order');
select is(pg_temp.code(pg_temp.deliver(1, 'order', current_setting('o.c')::uuid, current_setting('l.c'), '2', 932)), 'DKJ03',
  'its order counts what the quote delivered: 1 is left');
select is(pg_temp.code(pg_temp.deliver(1, 'order', current_setting('o.c')::uuid, current_setting('l.c'), '1', 933)), 'ok',
  'and delivers the last one');

select is(pg_temp.code(pg_temp.run_as(1, format($s$select public.cancel_customer_order_v1(%L, %L, 'changed my mind')::text$s$,
  pg_temp.u(101), current_setting('o.c')))), 'DKQ03',
  'an order goods were delivered from is not cancelled: its quote would deliver them again');

-- ── an order invoiced while deliveries were off: its invoice took the goods out, nothing is left ──
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": false}' where id = pg_temp.u(101);
do $off$
declare v_o uuid; v_p jsonb;
begin
  v_o := pg_temp.order_of(true);
  perform set_config('o.d', v_o::text, false);
  v_p := pg_temp.run_as(1, format('select public.prepare_order_invoice_v1(%L, %L, %L, %L)::text',
    pg_temp.u(101), v_o, pg_temp.today(), pg_temp.today() + 30))::jsonb;
  perform set_config('i.d', pg_temp.run_as(1, format('select public.invoice_customer_order_v1(%L, %L, %s, %L)::text',
    pg_temp.u(101), v_o, v_p ->> 'draft_revision', pg_temp.u(940))), false);
end $off$;
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": true}' where id = pg_temp.u(101);
select is(pg_temp.code(current_setting('i.d')), 'ok', 'with deliveries off an order is invoiced: ' || current_setting('i.d'));
select is(pg_temp.main(), '1', 'and its issue takes the 2 mugs out');
select is(pg_temp.code(pg_temp.deliver(1, 'order', current_setting('o.d')::uuid, pg_temp.line_of(current_setting('o.d')::uuid), '1', 941)),
  'DKJ03', 'deliveries on again, that order has nothing left to deliver');

select * from finish();
rollback;
