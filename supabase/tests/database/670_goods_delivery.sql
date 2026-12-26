-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4561: goods leave on a delivery of their own. With goodsDelivery on, an invoice issued from an accepted quote takes
-- nothing out; a delivery does, for part of a line and then the rest, the same request answering the same delivery and
-- never more than is left (DKJ03). A quote's goods delivered before it is invoiced are not taken out again by the invoice,
-- and voiding that invoice brings back what its quote's delivery took. With the feature off a delivery is refused (DKJ01).
-- A line short of stock is refused with the item, the place, what is there and what is asked, and nothing moves.
-- Stock is read as the movements leave it: what MAIN holds is the signed sum of the moves through it. Rolled back.
begin;
select plan(24);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00045610' || lpad(n::text, 4, '0'))::uuid;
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
       'goodsdelivery' || n || '@example.test', '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Goods delivered 4561', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "customerQuotes": true, "billingCustomers": true, "services": true, "stockManagement": true}',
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

-- what a delivery answers, and the refusal code when it refuses
create function pg_temp.deliver(p_kind text, p_source uuid, p_qty text, r int) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.deliver_goods_v1(%L, %L, %L, %L::jsonb, %L)::text', pg_temp.u(101), p_kind,
    p_source, jsonb_build_array(jsonb_build_object('line_id',
      (select l ->> 'line_id' from public.customer_quote_revisions rv, jsonb_array_elements(rv.lines) l
        where rv.quote_id = coalesce((select c.quote_id from public.customer_quote_conversions c where c.invoice_id = p_source), p_source)
        limit 1), 'quantity', p_qty)), pg_temp.u(r)))
$$;
create function pg_temp.code(p_answer text) returns text language sql immutable as $$
  select case when p_answer like 'ERR %' then split_part(p_answer, ' ', 2) else 'ok' end
$$;
-- MAIN as the movements leave it: what came in less what went out
create function pg_temp.main_by_moves() returns text language sql stable as $$
  select trim_scale(coalesce(sum(case when m.to_location_id = pg_temp.loc('MAIN') then m.quantity else 0 end)
                     - sum(case when m.from_location_id = pg_temp.loc('MAIN') then m.quantity else 0 end), 0))::text
    from public.stock_movements m where m.item_id = pg_temp.u(401)
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── the feature off: a delivery is refused ──
select set_config('q.a', pg_temp.accepted(1)::text, false);
select is(pg_temp.code(pg_temp.deliver('quote', current_setting('q.a')::uuid, '1', 920)), 'DKJ01',
  'with goodsDelivery off, a delivery is refused');
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": true}' where id = pg_temp.u(101);

-- ── invoice before delivery: the issue takes nothing out ──
select set_config('c.a', pg_temp.convert(current_setting('q.a')::uuid, 902), false);
select ok(pg_temp.inv('c.a') is not null, 'the accepted quote of 2 mugs is converted: ' || current_setting('c.a'));
select is(pg_temp.moves(), '1 moves|receipt|MAIN 5', 'issued with deliveries on, the invoice takes no mug out');

-- ── two partial deliveries of its one line; a replay; never more than is left ──
select set_config('d.a1', pg_temp.deliver('invoice', pg_temp.inv('c.a'), '1', 921), false);
select is(pg_temp.moves(), '2 moves|receipt,sale|MAIN 4', 'a delivery of 1 of the 2 mugs takes 1 out: ' || current_setting('d.a1'));
select is(pg_temp.deliver('invoice', pg_temp.inv('c.a'), '1', 921)::jsonb ->> 'delivery_id', current_setting('d.a1')::jsonb ->> 'delivery_id',
  'the same request answers the same delivery');
select is(pg_temp.moves(), '2 moves|receipt,sale|MAIN 4', 'and takes nothing out again');
select is(pg_temp.code(pg_temp.deliver('invoice', pg_temp.inv('c.a'), '2', 922)), 'DKJ03', 'more than the 1 left is refused');
select is(pg_temp.deliver('invoice', pg_temp.inv('c.a'), '1', 923)::jsonb #>> '{lines,0,left}', '0', 'the last mug is delivered: nothing is left');
select is(pg_temp.moves(), '3 moves|receipt,sale,sale|MAIN 3', 'the two deliveries took the 2 mugs of the line, once each');
select is(pg_temp.code(pg_temp.deliver('invoice', pg_temp.inv('c.a'), '1', 924)), 'DKJ03', 'a delivery when nothing is left is refused');

-- ── delivery before invoice: the quote's goods are not taken out again ──
select set_config('q.b', pg_temp.accepted(2)::text, false);
select set_config('d.q', pg_temp.deliver('quote', current_setting('q.b')::uuid, '2', 931), false);
select is(pg_temp.code(current_setting('d.q')), 'ok', 'the 2 mugs of a second accepted quote are delivered before any invoice: ' || current_setting('d.q'));
select is(pg_temp.moves(), '4 moves|receipt,sale,sale,sale|MAIN 1', 'the quote''s delivery takes them out');
-- a delivery is named as a sale's document by the delivery command only: the stock path refuses it from anyone else
select ok(pg_temp.run_as(1, format('select public.stock_move_v1(%L, %L, %L::jsonb, %L, null, %L::jsonb)::text',
  pg_temp.u(101), pg_temp.u(941),
  jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(401), 'quantity', '1', 'from', pg_temp.loc('MAIN'), 'to', pg_temp.place('customer'))),
  'sale', jsonb_build_object('goods_delivery_id', current_setting('d.q')::jsonb ->> 'delivery_id'))) like 'ERR DKG11%reason_places%',
  'a sale citing a real delivery is refused when it does not come from the delivery command');
select set_config('c.b', pg_temp.convert(current_setting('q.b')::uuid, 932), false);
select is(pg_temp.moves(), '4 moves|receipt,sale,sale,sale|MAIN 1', 'its invoice takes nothing out again: ' || current_setting('c.b'));
select is(pg_temp.code(pg_temp.deliver('invoice', pg_temp.inv('c.b'), '1', 933)), 'DKJ03', 'and has nothing left to deliver');

-- ── a void brings back what the quote's delivery took ──
select set_config('v.b', pg_temp.run_as(1, format('select public.void_invoice(%L)::text', pg_temp.inv('c.b'))), false);
select is(pg_temp.moves(), '5 moves|receipt,return_in,sale,sale,sale|MAIN 3',
  'voiding that invoice brings back the 2 mugs its quote''s delivery took: ' || current_setting('v.b'));

-- ── stock as the movements leave it ──
select is(pg_temp.main_by_moves(), (select trim_scale(sum(quantity))::text from public.stock_balances
  where item_id = pg_temp.u(401) and location_id = pg_temp.loc('MAIN')), 'what MAIN holds is the signed sum of its moves');

-- ── a short stock says where and how much ──
update public.stock_locations set name = 'Main store' where id = pg_temp.loc('MAIN');
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(402), pg_temp.u(101), 'Bowls', 1000, true, 'piece', 'none', true),
  (pg_temp.u(403), pg_temp.u(101), 'Plates', 1000, true, 'piece', 'none', true),
  (pg_temp.u(404), pg_temp.u(101), 'Teas', 1000, true, 'piece', 'lot', true);
select ok(pg_temp.run_as(1, format('select public.stock_move_v1(%L, %L, %L::jsonb, %L)::text', pg_temp.u(101), pg_temp.u(951),
  jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(403), 'quantity', '4', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN'))),
  'receipt')) like '{%', 'fixture: 4 plates at the main store, no bowl and no tea');
-- delivers every line of an accepted quote of [p_lines] whole, under request r; a shortage as item|place|have|asked
create function pg_temp.short(p_lines jsonb, r int) returns text language plpgsql as $f$
declare v_q uuid; v_a text; d jsonb;
begin
  v_a := pg_temp.save(p_lines);
  if v_a not like '{%' then return 'save ' || v_a; end if;
  v_q := (v_a::jsonb ->> 'quote_id')::uuid;
  perform pg_temp.run_as(1, format('select public.send_customer_quote_v1(%L, %L, 1, 1)::text', pg_temp.u(101), v_q));
  perform pg_temp.run_as(1, format($s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', %L, 'email', 'mail')::text$s$,
    pg_temp.u(101), v_q, pg_temp.today()));
  v_a := pg_temp.run_as(1, format('select public.deliver_goods_v1(%L, %L, %L, %L::jsonb, %L)::text', pg_temp.u(101), 'quote', v_q,
    (select jsonb_agg(jsonb_build_object('line_id', l ->> 'line_id', 'quantity', l ->> 'quantity'))
       from public.customer_quote_revisions rv, jsonb_array_elements(rv.lines) l where rv.quote_id = v_q), pg_temp.u(r)));
  if v_a not like 'ERR DKG03 {%' then return v_a; end if;
  d := substr(v_a, 11)::jsonb;
  return concat_ws('|', d ->> 'item', d ->> 'place', d ->> 'have', d ->> 'asked');
end $f$;
select is(pg_temp.short(jsonb_build_array(pg_temp.goods(pg_temp.u(402)) || '{"quantity": "12"}'), 961),
  'Bowls|Main store|0|12', 'none there: the refusal names the item, the place, none and the 12 asked');
select is(pg_temp.short(jsonb_build_array(pg_temp.goods(pg_temp.u(403)) || '{"quantity": "12"}'), 962),
  'Plates|Main store|4|12', 'some there: 4 of the 12 asked');
select is(pg_temp.short(jsonb_build_array(pg_temp.goods(pg_temp.u(403)) || '{"quantity": "3"}',
                                          pg_temp.goods(pg_temp.u(403)) || '{"quantity": "3"}'), 963),
  'Plates|Main store|4|6', 'two lines short together are told as one shortage: 4 there, 6 asked');
select is(pg_temp.short(jsonb_build_array(pg_temp.goods(pg_temp.u(404)) || '{"quantity": "2"}'), 964),
  'Teas|Main store|0|2', 'an item kept by lot says the same');
select is((select trim_scale(sum(quantity))::text from public.stock_balances
            where item_id = pg_temp.u(403) and location_id = pg_temp.loc('MAIN')), '4', 'and nothing was moved');

select * from finish();
rollback;
