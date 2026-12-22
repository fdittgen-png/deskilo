-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A return order (1242) is a document in this round: it names a confirmed or invoiced order of the same customer, and
-- its lines take back only lines of that order's revision in force, each no more than was delivered of it less what
-- the other return orders of that order still hold (a cancelled return order holds nothing). It is confirmed, printed
-- and cancelled as any order; goods never leave on it and it is never invoiced (DKQ11). Rolled back.
begin;
select plan(28);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00050783' || lpad(n::text, 4, '0'))::uuid;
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
create function pg_temp.code(p_answer text) returns text language sql immutable as $$
  select case when p_answer like 'ERR %' then split_part(p_answer, ' ', 2) else 'ok' end
$$;
create function pg_temp.refusal(p_answer text) returns text language sql immutable as $$
  select case when p_answer like 'ERR %' then substr(p_answer, 5) else 'ok' end
$$;
create function pg_temp.loc(p_code text) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(101) and code = p_code
$f$;
create function pg_temp.place(p_kind text) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(101) and kind = p_kind order by created_datetime limit 1
$f$;
-- a goods line of mugs: its identity p_line (null: a new line) and its quantity
create function pg_temp.mugs(p_line text, p_qty text) returns jsonb language sql as $$
  select jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('line_id', p_line, 'description', 'Mugs',
    'quantity', p_qty, 'unit_price', '10', 'basis', 'net', 'supply', 'goods', 'item_id', pg_temp.u(401),
    'base_quantity', '1', 'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62'))))
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'orderreturn' || n || '@example.test', '', now(), now(), now() from generate_series(1, 3) n;
-- 1 owner and issuer; 2 and 3 two customers of the business
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Order return 5078', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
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
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01');
update public.profiles set display_name = 'Ana Martin', company = 'Martin SAS', street = '1 rue X',
       postal_code = '75001', city = 'Paris', country_code = 'FR', legal_id = '12345678900012'
 where id = pg_temp.u(3);
update public.profiles set display_name = 'Bo Lind', company = 'Lind SARL', street = '2 rue Y',
       postal_code = '75002', city = 'Paris', country_code = 'FR', legal_id = '98765432100017'
 where id = pg_temp.u(2);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(401), pg_temp.u(101), 'Mugs', 1000, true, 'piece', 'none', true);
grant execute on all functions in schema pg_temp to authenticated, anon;
delete from public.validation_policies where workspace_id = pg_temp.u(101);
select ok(pg_temp.run_as(1, format('select public.stock_move_v1(%L, %L, %L::jsonb, %L)::text', pg_temp.u(101), pg_temp.u(901),
  jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(401), 'quantity', '9', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN'))),
  'receipt')) like '{%', 'fixture: 9 mugs at MAIN');

-- saves a new order of customer member p_subject with header p_h and lines p_l, as the issuer
create function pg_temp.save(p_subject int, p_h jsonb, p_l jsonb) returns text language sql as $$
  select pg_temp.run_as(1, format(
    $s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, '', 'Mugs', %L::jsonb, %L::jsonb)::text$s$,
    pg_temp.u(101), pg_temp.u(p_subject), p_l, p_h))
$$;
create function pg_temp.order_of(p_answer text) returns uuid language sql immutable as $$
  select case when p_answer like '{%' then (p_answer::jsonb ->> 'order_id')::uuid end
$$;
-- a return order of customer 203 against order p_src, taking back p_qty of line p_line
create function pg_temp.ret(p_src uuid, p_line text, p_qty text) returns text language sql as $$
  select pg_temp.save(203, jsonb_build_object('order_type', 'return', 'returns_order_id', p_src), pg_temp.mugs(p_line, p_qty))
$$;
create function pg_temp.confirm(p_o uuid) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(101), p_o))
$$;
create function pg_temp.cancel(p_o uuid) returns text language sql as $$
  select pg_temp.run_as(1, format($s$select public.cancel_customer_order_v1(%L, %L, 'kept after all')::text$s$, pg_temp.u(101), p_o))
$$;
-- delivers p_qty of the first line of order p_o under request r
create function pg_temp.deliver(p_o uuid, p_qty text, r int) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.deliver_goods_v1(%L, %L, %L, %L::jsonb, %L)::text', pg_temp.u(101), 'order',
    p_o, jsonb_build_array(jsonb_build_object('line_id',
      (select l ->> 'line_id' from public.customer_order_revisions rv, jsonb_array_elements(rv.lines) l
        where rv.order_id = p_o order by rv.revision desc limit 1), 'quantity', p_qty)), pg_temp.u(r)))
$$;
create function pg_temp.prepare(p_o uuid) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.prepare_order_invoice_v1(%L, %L, %L, %L)::text',
    pg_temp.u(101), p_o, pg_temp.today(), pg_temp.today() + 30))
$$;
create function pg_temp.invoice(p_o uuid, r int) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.invoice_customer_order_v1(%L, %L, 1, %L)::text', pg_temp.u(101), p_o, pg_temp.u(r)))
$$;
create function pg_temp.status(p_o uuid) returns text language sql stable as $$
  select status from public.customer_orders where id = p_o
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- the order returned: 3 mugs for customer 203, confirmed, 2 of them delivered; its line's identity
do $setup$ begin
  perform set_config('o.src', pg_temp.order_of(pg_temp.save(203, null, pg_temp.mugs(null, '3')))::text, false);
  perform pg_temp.confirm(current_setting('o.src')::uuid);
  perform pg_temp.deliver(current_setting('o.src')::uuid, '2', 801);
  perform set_config('o.line', (select l ->> 'line_id' from public.customer_order_revisions rv, jsonb_array_elements(rv.lines) l
    where rv.order_id = current_setting('o.src')::uuid), false);
  -- an order of the other customer, confirmed; and an order of the same customer never confirmed
  perform set_config('o.other', pg_temp.order_of(pg_temp.save(202, null, pg_temp.mugs(null, '1')))::text, false);
  perform pg_temp.confirm(current_setting('o.other')::uuid);
  perform set_config('o.draft', pg_temp.order_of(pg_temp.save(203, null, pg_temp.mugs(null, '1')))::text, false);
end $setup$;
select is(pg_temp.status(current_setting('o.src')::uuid) || '|' || pg_temp.status(current_setting('o.other')::uuid)
          || '|' || pg_temp.status(current_setting('o.draft')::uuid), 'confirmed|confirmed|draft',
  'fixture: the order returned and the other customer''s are confirmed, the third is a draft');
select is((select sum(g.delivered)::text from public.goods_delivered(pg_temp.u(101), 'order', current_setting('o.src')::uuid) g),
  '2', 'fixture: 2 of its 3 mugs were delivered');

-- ── T2: what a return order names and takes back ──
select is(pg_temp.refusal(pg_temp.save(203, '{"order_type": "return"}', pg_temp.mugs(current_setting('o.line'), '1'))),
  'DKQ06 returns_order_id', 'a return order naming no order: refused');
select is(pg_temp.refusal(pg_temp.ret(current_setting('o.other')::uuid, current_setting('o.line'), '1')),
  'DKQ06 returns_order_id', 'a return order naming an order of another customer: refused');
select is(pg_temp.refusal(pg_temp.ret(current_setting('o.draft')::uuid, current_setting('o.line'), '1')),
  'DKQ06 returns_order_id', 'a return order naming an order never confirmed: refused');
select is(pg_temp.refusal(pg_temp.ret(gen_random_uuid(), current_setting('o.line'), '1')),
  'DKQ06 returns_order_id', 'a return order naming an order the business does not hold: refused');
select is(pg_temp.refusal(pg_temp.ret(current_setting('o.src')::uuid, gen_random_uuid()::text, '1')),
  'DKQ12 line_1_line_id', 'a line that is not on the order returned: refused');
select is(pg_temp.refusal(pg_temp.ret(current_setting('o.src')::uuid, current_setting('o.line'), '3')),
  'DKQ12 line_1_quantity', 'more than was delivered (3 of 2): refused');
select set_config('o.r1', pg_temp.order_of(pg_temp.ret(current_setting('o.src')::uuid, current_setting('o.line'), '1'))::text, false);
select is((select order_type || '|' || returns_order_id::text from public.customer_orders where id = current_setting('o.r1')::uuid),
  'return|' || current_setting('o.src'), 'one mug of the two delivered: a return order naming the order');
select is((pg_temp.run_as(1, format('select public.customer_order_v1(%L, %L)::text', pg_temp.u(101), current_setting('o.r1')))::jsonb
            ->> 'returns_order_reference'),
          (select reference from public.customer_orders where id = current_setting('o.src')::uuid),
  'its JSON names the returned order''s number');
select is(pg_temp.refusal(pg_temp.ret(current_setting('o.src')::uuid, current_setting('o.line'), '2')),
  'DKQ12 line_1_quantity', 'a second return order taking 2 more: refused, the first holds 1 of the 2 delivered');
select set_config('o.r2', pg_temp.order_of(pg_temp.ret(current_setting('o.src')::uuid, current_setting('o.line'), '1'))::text, false);
select ok(current_setting('o.r2') <> '', 'a second return order taking the last mug: accepted');
select is(pg_temp.code(pg_temp.ret(current_setting('o.src')::uuid, current_setting('o.line'), '1')), 'DKQ12',
  'a third, with nothing left to take back: refused');

-- ── T3: confirmed and cancelled as any order; never delivered, never invoiced ──
select is(pg_temp.code(pg_temp.confirm(current_setting('o.r1')::uuid)), 'ok', 'a return order is confirmed');
select is(pg_temp.code(pg_temp.confirm(current_setting('o.r2')::uuid)), 'ok', 'and the second');
select is(pg_temp.refusal(pg_temp.save(203, jsonb_build_object('order_type', 'return', 'returns_order_id', current_setting('o.r2')),
  pg_temp.mugs(current_setting('o.line'), '1'))), 'DKQ06 returns_order_id', 'a return order of a return order: refused');
select is(pg_temp.code(pg_temp.deliver(current_setting('o.r2')::uuid, '1', 802)), 'DKQ11', 'goods delivered on a return order: refused');
select is(pg_temp.code(pg_temp.prepare(current_setting('o.r2')::uuid)), 'DKQ11', 'its invoice prepared: refused');
select is(pg_temp.code(pg_temp.invoice(current_setting('o.r2')::uuid, 803)), 'DKQ11', 'it invoiced: refused');
select is(pg_temp.status(current_setting('o.r2')::uuid), 'confirmed', 'the return order stays confirmed');
select is((select count(*)::int from public.goods_deliveries where source_id = current_setting('o.r2')::uuid)
          + (select count(*)::int from public.standalone_invoice_drafts where origin_order_id = current_setting('o.r2')::uuid),
  0, 'no delivery and no invoice draft were written for it');
select is((pg_temp.run_as(1, format('select public.customer_order_v1(%L, %L)::text', pg_temp.u(101), current_setting('o.r2')))::jsonb
            ->> 'goods_to_deliver'),
  'false', 'a confirmed return order has no goods to deliver');
select is(pg_temp.code(pg_temp.cancel(current_setting('o.r1')::uuid)), 'ok', 'a return order is cancelled');
select is(pg_temp.status(current_setting('o.r1')::uuid), 'cancelled', 'the first return order is cancelled');
select set_config('o.r3', pg_temp.order_of(pg_temp.ret(current_setting('o.src')::uuid, current_setting('o.line'), '1'))::text, false);
select ok(current_setting('o.r3') <> '', 'the cancelled return order freed its mug: a third return order takes it back');
select is(pg_temp.code(pg_temp.confirm(current_setting('o.r3')::uuid)), 'ok', 'and is confirmed');
select is((select count(*)::int from public.customer_orders
            where returns_order_id = current_setting('o.src')::uuid and status <> 'cancelled'), 2,
  'two return orders of the order stand, one mug each');

select * from finish();
rollback;
