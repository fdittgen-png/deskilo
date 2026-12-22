-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The late orders (1258), as the real roles: an order is late when goods are left to deliver on a line whose day (the
-- ship day promised, else the day wanted) is before the business's today. customer_orders_v1 lists only those when
-- asked with p_late, and every order's JSON says whether it is late. An order shipped yesterday with its goods still
-- here is listed; once they are delivered it is not; an order wanted yesterday is late too, an order whose ship day is
-- tomorrow is not, though it was wanted yesterday. Stock is read as MAIN holds it. Rolled back.
begin;
select plan(9);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00058560' || lpad(n::text, 4, '0'))::uuid;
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
  select jsonb_build_array(jsonb_build_object('description', 'Mugs', 'quantity', '2', 'unit_price', '10',
    'basis', 'net', 'supply', 'goods', 'item_id', pg_temp.u(401), 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62')))
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'orderlate' || n || '@example.test', '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Order late 5077', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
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
  jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(401), 'quantity', '10', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN'))),
  'receipt')) like '{%', 'fixture: 10 mugs at MAIN');

-- a confirmed order of 2 mugs taken 5 days ago, wanted on day [p_wanted] (from today) when given; its id
create function pg_temp.order_of(p_wanted int) returns text language plpgsql as $f$
declare v_o text;
begin
  v_o := pg_temp.run_as(1, format($s$select public.save_customer_order_draft_v1(%L, null, null, %L, %L, %L, '', 'Mugs', %L::jsonb) ->> 'order_id'$s$,
    pg_temp.u(101), pg_temp.u(203), pg_temp.today() - 5, pg_temp.today() + p_wanted, pg_temp.goods()));
  perform pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(101), v_o));
  return v_o;
end $f$;
-- gives order [p_order] the ship day [p_day] (from today)
create function pg_temp.ship(p_order text, p_day int) returns text language sql as $$
  select pg_temp.run_as(1, format($s$select public.set_order_ship_dates_v1(%L, %L, %s, %L, '[]')::text$s$,
    pg_temp.u(101), p_order, (select ship_dates_version from public.customer_orders where id = p_order::uuid), pg_temp.today() + p_day))
$$;
-- the orders the late filter lists, by the names the fixture gave them
create function pg_temp.late() returns text language sql as $$
  select coalesce(string_agg(n.name, ',' order by n.name), '')
    from jsonb_array_elements(pg_temp.run_as(1, format('select public.customer_orders_v1(%L, p_late => true)::text', pg_temp.u(101)))::jsonb) o
    join (values ('shipped', current_setting('o.shipped')), ('wanted', current_setting('o.wanted')),
                 ('promised', current_setting('o.promised'))) n(name, id) on n.id = o ->> 'order_id'
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $setup$ begin
  -- shipped yesterday, goods still here
  perform set_config('o.shipped', pg_temp.order_of(null), false);
  perform pg_temp.ship(current_setting('o.shipped'), -1);
  -- wanted yesterday, no ship day
  perform set_config('o.wanted', pg_temp.order_of(-1), false);
  -- wanted yesterday, promised for tomorrow
  perform set_config('o.promised', pg_temp.order_of(-1), false);
  perform pg_temp.ship(current_setting('o.promised'), 1);
end $setup$;

select is(pg_temp.late(), 'shipped,wanted', 'the order shipped yesterday and the one wanted yesterday are late; the one promised for tomorrow is not');
select is(pg_temp.run_as(1, format($s$select public.customer_order_v1(%L, %L) ->> 'late'$s$, pg_temp.u(101), current_setting('o.shipped'))),
  'true', 'the order''s JSON says it is late');
select is(pg_temp.run_as(1, format($s$select public.customer_order_v1(%L, %L) ->> 'late'$s$, pg_temp.u(101), current_setting('o.promised'))),
  'false', 'and that the promised one is not');
select is(jsonb_array_length(pg_temp.run_as(1, format('select public.customer_orders_v1(%L)::text', pg_temp.u(101)))::jsonb), 3,
  'asked as before, the list gives every order');
select ok(pg_temp.run_as(1, format('select public.deliver_goods_v1(%L, %L, %L, %L::jsonb, %L)::text', pg_temp.u(101), 'order',
  current_setting('o.shipped'), jsonb_build_array(jsonb_build_object('line_id',
    (select e ->> 'line_id' from public.customer_order_revisions r, jsonb_array_elements(r.lines) e
      where r.order_id = current_setting('o.shipped')::uuid limit 1), 'quantity', '2')), pg_temp.u(910))) like '{%',
  'the late order''s 2 mugs are delivered');
select is(pg_temp.late(), 'wanted', 'fully delivered, it is no longer listed');
select is(pg_temp.run_as(1, format($s$select public.customer_order_v1(%L, %L) ->> 'late'$s$, pg_temp.u(101), current_setting('o.shipped'))),
  'false', 'nor said late');
select is(pg_temp.run_as(1, format($s$select (public.customer_orders_v1(%L, p_counts => true, p_late => true) -> 'counts' ->> 'confirmed')$s$,
  pg_temp.u(101))), '3', 'the counts still count every order of each state');

select * from finish();
rollback;
