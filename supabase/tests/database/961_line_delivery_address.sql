-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Where each line of a quote and of an order goes, and where a delivery went (1293): the line's address wins over the
-- order's, one delivery goes to one address and keeps it, and its carrier and tracking code are said later. Rolled back.
begin;
select plan(41);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009610' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
$$;
-- the answer of [p_sql] as user n, or ERR, the code and its detail
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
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
-- the same, for a step the file cannot go on without: a refusal stops it
create function pg_temp.must(n int, p_sql text) returns text language plpgsql as $f$
declare v text := pg_temp.run_as(n, p_sql);
begin
  if v like 'ERR %' or v = 'null' then raise exception 'the step answered %: %', v, p_sql; end if;
  return v;
end $f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'line-address' || n || '@example.test', '', now(), now(), now() from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Line address', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
       '{"invoicing": true, "standaloneInvoicing": true, "customerQuotes": true, "services": true, "stockManagement": true,
         "goodsDelivery": true, "billingCustomers": true, "salesOrders": true, "configurableSettings": true,
         "oneTimeCustomers": true}', '{}',
       'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '4 avenue de Castelnau, 34120 Pézenas');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(401), pg_temp.u(101), 'Mugs', 1000, true, 'piece', 'none', true);
delete from public.validation_policies where workspace_id = pg_temp.u(101);

-- the party of a customer in a street of Pezenas; no street, and it has no address at all. Lea Bare is a person: a
-- business without an address is refused by the check of the invoice already
create function pg_temp.party(p_company text, p_street text) returns jsonb language sql immutable as $$
  select case when p_company = 'Lea Bare' then '{"first_name": "Lea", "last_name": "Bare", "country_code": "FR"}'::jsonb
              else jsonb_build_object('company', p_company, 'country_code', 'FR', 'vat_id', 'FR12345678901') end
         || case when p_street is null then '{}'::jsonb
                 else jsonb_build_object('street', p_street, 'postal_code', '34120', 'city', 'Pezenas') end
$$;
-- makes the customer and keeps its id under the setting [p_name]
create function pg_temp.customer(p_name text, p_company text, p_street text, p_capacity text) returns void language plpgsql as $f$
begin
  perform set_config(p_name, pg_temp.must(1, format('select public.billing_customer_create_v1(%L, %L::jsonb, %L)::text',
    pg_temp.u(101), pg_temp.party(p_company, p_street), p_capacity)), false);
end $f$;
-- saves an address of the customer [p_customer] as request r and keeps its id under the setting [p_name]
create function pg_temp.address(p_name text, r int, p_customer text, p_address jsonb) returns void language plpgsql as $f$
begin
  perform set_config(p_name, pg_temp.must(1, format('select public.save_customer_address_v1(%L, %L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(r), current_setting(p_customer), p_address))::jsonb ->> 'id', false);
end $f$;
-- two goods lines: A of three mugs, B of two; each with the address [p_a], [p_b] as it is sent (SQL null: not named)
create function pg_temp.goods(p_a jsonb default null, p_b jsonb default null) returns jsonb language sql as $$
  select jsonb_agg(jsonb_build_object('line_id', pg_temp.u(x.id), 'description', x.name, 'quantity', x.quantity,
           'unit_price', '10', 'basis', 'net', 'supply', 'goods', 'item_id', pg_temp.u(401), 'base_quantity', '1',
           'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62'))
         || case when x.address is null then '{}'::jsonb else jsonb_build_object('delivery_address', x.address) end order by x.id)
    from (values (801, 'A', '3', p_a), (802, 'B', '2', p_b)) x (id, name, quantity, address)
$$;
-- saves a draft of [p_order] (null: a new one) for the customer [p_customer]; the server's answer
create function pg_temp.save(p_order text, p_customer text, p_lines jsonb, p_header jsonb default null)
returns text language sql as $$
  select pg_temp.run_as(1, format(
    $s$select public.save_customer_order_draft_v1(%L, %L, %L, %L, null, null, '', '', %L::jsonb, %L::jsonb)::text$s$,
    pg_temp.u(101), p_order,
    (select r.draft_version from public.customer_order_revisions r where r.order_id = p_order::uuid and r.status = 'draft'),
    current_setting(p_customer), p_lines, p_header))
$$;
-- a new draft order; its id
create function pg_temp.order_of(p_customer text, p_lines jsonb, p_header jsonb default null) returns text language plpgsql as $f$
declare v text := pg_temp.save(null, p_customer, p_lines, p_header);
begin
  if v not like '{%' then raise exception 'the order was refused: %', v; end if;
  return v::jsonb ->> 'order_id';
end $f$;
-- 'ok', or the refusal
create function pg_temp.confirm(p_order text) returns text language sql as $$
  select case when v like '{%' then 'ok' else v end
    from (select pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, %s, %s)::text', pg_temp.u(101),
                 p_order, r.revision, r.draft_version)) v
            from public.customer_order_revisions r where r.order_id = p_order::uuid and r.status = 'draft') x
$$;
-- a new confirmed order; its id
create function pg_temp.confirmed(p_customer text, p_lines jsonb, p_header jsonb default null) returns text language plpgsql as $f$
declare v text := pg_temp.order_of(p_customer, p_lines, p_header); c text;
begin
  -- goods that go to Berlin wait for somebody who says that the home VAT is right
  if p_lines::text || coalesce(p_header::text, '') like '%' || current_setting('a.berlin') || '%' then
    perform pg_temp.must(1, format('select public.record_goods_home_vat_v1(%L, ''order'', %L, ''FR'', ''DE'', ''business'', ''asked at the tax office'')::text', pg_temp.u(101), v));
  end if;
  c := pg_temp.confirm(v);
  if c <> 'ok' then raise exception 'the confirmation was refused: %', c; end if;
  return v;
end $f$;
-- the newest revision of a quote or an order as the server answers it
create function pg_temp.newest(p_kind text, p_id text) returns jsonb language sql as $$
  select r from jsonb_array_elements(pg_temp.must(1, format('select public.customer_%s_v1(%L, %L)::text', p_kind,
                                                            pg_temp.u(101), p_id))::jsonb -> 'revisions') r
   order by (r ->> 'revision')::int desc limit 1
$$;
-- the streets the lines A and B say themselves, as the server answers them
create function pg_temp.streets(p_revision jsonb) returns text language sql stable as $$
  select concat_ws('|', coalesce(p_revision #>> array['line_addresses', pg_temp.u(801)::text, 'street'], '-'),
                        coalesce(p_revision #>> array['line_addresses', pg_temp.u(802)::text, 'street'], '-'))
$$;
-- delivers from the source the quantities [p_parts] names by line ({"801": "3"}), as request r
create function pg_temp.deliver(p_kind text, p_source text, p_parts jsonb, r int) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.deliver_goods_v1(%L, %L, %L, %L::jsonb, %L)::text', pg_temp.u(101), p_kind, p_source,
    (select jsonb_agg(jsonb_build_object('line_id', pg_temp.u(p.key::int), 'quantity', p.value)) from jsonb_each_text(p_parts) p),
    pg_temp.u(r)))
$$;
-- 'ok', or the refusal
create function pg_temp.told(p_answer text) returns text language sql immutable as $$
  select case when p_answer like '{%' then 'ok' else p_answer end
$$;
-- the delivery made as request r: the way, the street it went to; volatile, so that it sees a delivery of its own statement
create function pg_temp.went(r int) returns text language sql volatile as $$
  select coalesce(d.delivery_mode, 'unsaid') || '|' || coalesce(d.ship_to ->> 'street', '-')
    from public.goods_deliveries d where d.workspace_id = pg_temp.u(101) and d.request_id = pg_temp.u(r)
$$;
create function pg_temp.track(n int, r int, p_carrier text, p_code text) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.set_delivery_tracking_v1(%L, %L, %L, %L)::text', pg_temp.u(101),
    coalesce((select d.id from public.goods_deliveries d where d.request_id = pg_temp.u(r)), pg_temp.u(r)), p_carrier, p_code))
$$;
create function pg_temp.saved(p_address text) returns jsonb language sql as $$
  select jsonb_build_object('source', 'saved', 'address_id', current_setting(p_address))
$$;
create function pg_temp.place(p_kind text) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(101) and kind = p_kind order by created_datetime limit 1
$f$;
create function pg_temp.main() returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(101) and code = 'MAIN'
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $fixture$
begin
  perform pg_temp.must(1, format('select public.stock_move_v1(%L, %L, %L::jsonb, %L)::text', pg_temp.u(101), pg_temp.u(700),
    jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(401), 'quantity', '90', 'from', pg_temp.place('supplier'),
                                         'to', pg_temp.main())), 'receipt'));
  perform pg_temp.customer('c.home', 'Home SARL', '1 rue du Port', 'business');
  perform pg_temp.customer('c.depot', 'Depot SARL', '2 rue du Port', 'business');
  perform pg_temp.customer('c.bare', 'Lea Bare', null, 'consumer');
  perform pg_temp.address('a.berlin', 701, 'c.depot', '{"label": "Berlin", "recipient": "Lager Nord", "street": "Hafenweg 3",
    "postal_code": "10115", "city": "Berlin", "country_code": "DE"}');
  perform pg_temp.address('a.shed', 702, 'c.depot', '{"label": "Shed", "recipient": "Shed", "street": "9 quai Vieux",
    "postal_code": "34200", "city": "Sete", "country_code": "FR"}');
  perform pg_temp.address('a.home', 703, 'c.home', '{"label": "Yard", "street": "8 rue Vieille", "postal_code": "34200",
    "city": "Sete", "country_code": "FR"}');
  perform pg_temp.address('a.bare', 704, 'c.bare', '{"label": "Yard", "street": "7 rue Nue", "postal_code": "34200",
    "city": "Sete", "country_code": "FR"}');
end $fixture$;

-- ── what a line says ──
select set_config('o.two', pg_temp.order_of('c.depot', pg_temp.goods(pg_temp.saved('a.shed'))), false);
select is(pg_temp.streets(pg_temp.newest('order', current_setting('o.two'))), '9 quai Vieux|-',
  'a line keeps the address chosen for it, and a line without one says none');
select is(pg_temp.newest('order', current_setting('o.two')) #>> array['line_addresses', pg_temp.u(801)::text, 'recipient'], 'Shed',
  'as a copy of what the customer''s record says');
select is(pg_temp.newest('order', current_setting('o.two')) ->> 'tax_place_warning', 'false', 'both go to the customer''s country');
select is(pg_temp.told(pg_temp.save(current_setting('o.two'), 'c.depot', pg_temp.goods())) || '|'
            || pg_temp.streets(pg_temp.newest('order', current_setting('o.two'))), 'ok|9 quai Vieux|-',
  'an app that does not know the key takes no address away');
select is(pg_temp.told(pg_temp.save(current_setting('o.two'), 'c.depot',
              pg_temp.goods(pg_temp.saved('a.shed') || '{"street": "typed", "country_code": "FR"}'))) || '|'
            || pg_temp.streets(pg_temp.newest('order', current_setting('o.two'))), 'ok|9 quai Vieux|-',
  'a copy sent back is not read as a text');
select is(pg_temp.told(pg_temp.save(current_setting('o.two'), 'c.depot', pg_temp.goods('{"street": "typed", "country_code": "FR"}'))),
  'ERR DKQ06 line_1_delivery_address', 'an address is chosen, never typed');
select is(pg_temp.told(pg_temp.save(current_setting('o.two'), 'c.depot', pg_temp.goods(null, pg_temp.saved('a.home')))),
  'ERR DKQ06 line_2_delivery_address', 'and it is one of the customer''s own');
select is(pg_temp.told(pg_temp.save(null, 'c.bare', pg_temp.goods('{"source": "customer"}'))),
  'ERR DKQ06 line_1_delivery_address', 'a customer without an address has none to choose');
select is(pg_temp.told(pg_temp.save(current_setting('o.two'), 'c.depot', pg_temp.goods('null', pg_temp.saved('a.berlin')))) || '|'
            || pg_temp.streets(pg_temp.newest('order', current_setting('o.two'))) || '|'
            || (pg_temp.newest('order', current_setting('o.two')) ->> 'tax_place_warning'), 'ok|-|Hafenweg 3|true',
  'a line sent with none goes with the order again; one line to another country is warned of');
select is(pg_temp.told(pg_temp.save(current_setting('o.two'), 'c.depot', pg_temp.goods(pg_temp.saved('a.shed')),
                                    '{"delivery_mode": "pickup"}')) || '|'
            || pg_temp.streets(pg_temp.newest('order', current_setting('o.two'))), 'ok|-|-',
  'goods the customer collects go nowhere: no line keeps an address');

-- ── the confirmation ──
select is(pg_temp.confirm(pg_temp.order_of('c.bare', pg_temp.goods(pg_temp.saved('a.bare')))), 'ERR DKQ15 delivery_address',
  'a line that says no address needs the order''s');
select is(pg_temp.confirm(pg_temp.order_of('c.bare', pg_temp.goods(pg_temp.saved('a.bare'), pg_temp.saved('a.bare')))), 'ok',
  'an order whose lines all say theirs needs none itself');

-- ── one delivery, one address ──
select set_config('o.sent', pg_temp.confirmed('c.depot', pg_temp.goods(pg_temp.saved('a.shed'))), false);
select is(pg_temp.streets(pg_temp.newest('order', current_setting('o.sent'))), '9 quai Vieux|-', 'a confirmed order says the same');
select is(pg_temp.told(pg_temp.deliver('order', current_setting('o.sent'), '{"801": "3", "802": "2"}', 501)),
  'ERR DKJ07 ' || pg_temp.u(801) || ',' || pg_temp.u(802), 'two lines to two addresses do not leave in one delivery');
select is((select count(*)::int from public.goods_deliveries where request_id = pg_temp.u(501)), 0, 'and nothing left');
select is(pg_temp.told(pg_temp.deliver('order', current_setting('o.sent'), '{"801": "1"}', 502)) || '|' || pg_temp.went(502),
  'ok|delivered|9 quai Vieux', 'a delivery keeps the address of its line');
do $s$
begin
  perform pg_temp.must(1, format('select public.save_customer_address_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(705),
    current_setting('c.depot'), jsonb_build_object('id', current_setting('a.shed'), 'revision', '1', 'street', '10 quai Neuf')));
end $s$;
select is(pg_temp.told(pg_temp.deliver('order', current_setting('o.sent'), '{"801": "2"}', 503)) || '|' || pg_temp.went(503)
            || '|' || pg_temp.went(502), 'ok|delivered|9 quai Vieux|delivered|9 quai Vieux',
  'delivered in two parts, both keep the confirmed address, after the customer''s changed too');
select is((select ship_to from public.goods_deliveries where request_id = pg_temp.u(503)),
  pg_temp.newest('order', current_setting('o.sent')) #> array['line_addresses', pg_temp.u(801)::text],
  'the address of the delivery is its line''s, whole');
select is(pg_temp.told(pg_temp.deliver('order', current_setting('o.sent'), '{"802": "2"}', 504)) || '|' || pg_temp.went(504),
  'ok|delivered|2 rue du Port', 'a line without its own goes to the order''s address');
select is(pg_temp.told(pg_temp.deliver('order', pg_temp.confirmed('c.depot', pg_temp.goods(pg_temp.saved('a.berlin'), pg_temp.saved('a.berlin'))),
  '{"801": "3", "802": "2"}', 505)) || '|' || pg_temp.went(505), 'ok|delivered|Hafenweg 3', 'lines to one address leave together');
select is(pg_temp.told(pg_temp.deliver('order', pg_temp.confirmed('c.depot', pg_temp.goods(), '{"delivery_mode": "pickup"}'),
  '{"801": "3", "802": "2"}', 506)) || '|' || pg_temp.went(506), 'ok|pickup|-', 'goods collected went to no address');
select is(pg_temp.told(pg_temp.deliver('order', pg_temp.confirmed('c.depot', pg_temp.goods(), '{"delivery_mode": null}'),
  '{"801": "3"}', 507)) || '|' || pg_temp.went(507), 'ok|unsaid|-', 'an order that does not say how leaves the delivery unsaid');

-- ── an order that leaves whole ──
select set_config('o.whole', pg_temp.confirmed('c.depot', pg_temp.goods(pg_temp.saved('a.berlin')), '{"policies": {"partial_delivery": false}}'), false);
select ok(pg_temp.deliver('order', current_setting('o.whole'), '{"801": "1"}', 508) like 'ERR DKJ05 %', 'a part of a stopped line stays');
select is(pg_temp.told(pg_temp.deliver('order', current_setting('o.whole'), '{"801": "3"}', 509)) || '|'
            || pg_temp.told(pg_temp.deliver('order', current_setting('o.whole'), '{"802": "2"}', 510)) || '|' || pg_temp.went(510),
  'ok|ok|delivered|2 rue du Port', 'an order without partial delivery leaves in one delivery to each address');
select ok(pg_temp.deliver('order', pg_temp.confirmed('c.depot', pg_temp.goods(), '{"policies": {"partial_delivery": false}}'),
  '{"801": "3"}', 511) like 'ERR DKJ06 %', 'and in one when both lines go to the same');

-- ── a quote ──
create function pg_temp.accepted(p_lines jsonb) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.must(1, format($s$select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, '', '', '', %L::jsonb)::text$s$,
    pg_temp.u(101), current_setting('c.depot'), p_lines))::jsonb ->> 'quote_id';
  perform pg_temp.must(1, format('select public.record_goods_home_vat_v1(%L, ''quote'', %L, ''FR'', ''DE'', ''business'', ''asked at the tax office'')::text', pg_temp.u(101), v));
  perform pg_temp.must(1, format('select public.send_customer_quote_v1(%L, %L, 1, 1)::text', pg_temp.u(101), v));
  perform pg_temp.must(1, format($s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', %L, 'email', 'mail')::text$s$,
    pg_temp.u(101), v, pg_temp.today()));
  return v;
end $f$;
select set_config('q.sent', pg_temp.accepted(pg_temp.goods(pg_temp.saved('a.berlin'))), false);
select is(pg_temp.streets(pg_temp.newest('quote', current_setting('q.sent'))), 'Hafenweg 3|-', 'a line of a quote says its address too');
select is(pg_temp.told(pg_temp.deliver('quote', current_setting('q.sent'), '{"801": "1"}', 512)) || '|' || pg_temp.went(512),
  'ok|delivered|Hafenweg 3', 'a delivery from the quote goes there');
select is(pg_temp.streets(pg_temp.newest('order', pg_temp.must(1, format('select public.create_order_from_quote_v1(%L, %L)::text',
  pg_temp.u(101), current_setting('q.sent')))::jsonb ->> 'order_id')), 'Hafenweg 3|-', 'and its order carries it');

-- ── an order that is invoiced before it leaves ──
-- invoices the confirmed order [p_order]; the invoice's id
create function pg_temp.invoiced(p_order text) returns text language plpgsql as $f$
declare v jsonb;
begin
  v := pg_temp.must(1, format('select public.prepare_order_invoice_v1(%L, %L, pg_temp.today(), pg_temp.today() + 30)::text',
    pg_temp.u(101), p_order))::jsonb;
  return pg_temp.must(1, format('select public.invoice_customer_order_v1(%L, %L, %s, %L)::text', pg_temp.u(101), p_order,
    v ->> 'draft_revision', pg_temp.u(710)))::jsonb ->> 'invoice_id';
end $f$;
grant execute on function pg_temp.today() to authenticated;
select set_config('i.sent', pg_temp.invoiced(pg_temp.confirmed('c.depot', pg_temp.goods(pg_temp.saved('a.berlin')))), false);
select is((select lines::text like '%Hafenweg%' from public.invoices where id = current_setting('i.sent')::uuid), false,
  'the invoice of an order does not say where a line goes');
select is(pg_temp.told(pg_temp.deliver('invoice', current_setting('i.sent'), '{"801": "3", "802": "2"}', 513)),
  'ERR DKJ07 ' || pg_temp.u(801) || ',' || pg_temp.u(802), 'delivered from the invoice, one delivery still goes to one address');
select is(pg_temp.told(pg_temp.deliver('invoice', current_setting('i.sent'), '{"801": "3"}', 514)) || '|' || pg_temp.went(514),
  'ok|delivered|Hafenweg 3', 'and to the address of the order''s line');

-- ── the carrier and the code ──
select is(pg_temp.told(pg_temp.track(2, 502, 'Colis Sud', 'CS-0001')), 'ERR P0001', 'a person without the order''s right says no carrier');
select is(pg_temp.track(1, 502, '  Colis Sud ', ' CS-0001 ')::jsonb - 'delivery_id',
  '{"carrier_name": "Colis Sud", "tracking_code": "CS-0001"}'::jsonb, 'the carrier and the code are said later');
select set_config('t.first', (select tracked_at::text from public.goods_deliveries where request_id = pg_temp.u(502)), false);
select is(pg_temp.told(pg_temp.track(1, 502, 'Colis Sud', 'CS-0001')) || '|'
            || (select (tracked_at::text = current_setting('t.first'))::text from public.goods_deliveries where request_id = pg_temp.u(502)),
  'ok|true', 'the same said again changes nothing');
select is((select string_agg((e ->> 'kind') || ':' || (e ->> 'member_id'), ',')
             from jsonb_array_elements(pg_temp.must(1, format('select public.customer_order_history_v1(%L, %L)::text',
                    pg_temp.u(101), current_setting('o.sent')))::jsonb) e where e ->> 'kind' = 'tracked'),
  'tracked:' || pg_temp.u(201), 'the order''s history says who did it, once');
select is(pg_temp.told(pg_temp.track(1, 502, repeat('x', 81), null)), 'ERR DKJ08 carrier_name', 'a carrier''s name has up to 80 characters');
select is(pg_temp.told(pg_temp.track(1, 502, null, repeat('x', 65))), 'ERR DKJ08 tracking_code', 'a tracking code up to 64');
select is(pg_temp.told(pg_temp.track(1, 599, 'Colis Sud', null)), 'ERR DKJ09', 'a delivery of nobody is refused');
select is(pg_temp.track(1, 502, repeat('y', 80), '')::jsonb ->> 'tracking_code', null, 'a blank code is none');
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": false}' where id = pg_temp.u(101);
select is(pg_temp.told(pg_temp.track(1, 502, 'Colis Sud', null)), 'ERR DKJ01', 'without deliveries there is nothing to say');

select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace
             and p.proname in ('document_address_choice_valid', 'document_line_addresses', 'document_line_addresses_set',
                               'document_line_destination', 'document_address_place', 'goods_delivery_destination')
             and (has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('anon', p.oid, 'execute'))), 0,
  'no app calls the inner functions');

select * from finish();
rollback;
