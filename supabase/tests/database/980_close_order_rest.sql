-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The rest of an order is closed with a reason, selling and buying. Eight mugs ordered and six delivered: closed, the
-- backlog is empty, nothing is promised and the invoice holds six; the same request answers the same. Refused: without
-- the right, from another business, without a reason, stale, twice, nothing or everything delivered, invoiced whole,
-- more paid in advance than was delivered. A closed purchase order receives nothing more. Rolled back.
begin;
select plan(42);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00098000' || lpad(n::text, 4, '0'))::uuid;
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
  select jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('description', 'Mugs', 'quantity', '8', 'unit_price', '10',
    'basis', 'net', 'supply', 'goods', 'item_id', pg_temp.u(401), 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62'))))
$$;
create function pg_temp.code(p_answer text) returns text language sql immutable as $$
  select case when p_answer like 'ERR %' then split_part(p_answer, ' ', 2) else 'ok' end
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'closerest' || n || '@example.test', '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Close the rest', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "customerQuotes": true, "services": true, "stockManagement": true,
          "goodsDelivery": true, "billingCustomers": true, "salesOrders": true, "purchases": true, "purchaseOrders": true}',
        '{"admin": ["manageStock"]}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas');
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
values (pg_temp.u(102), 'Another business', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(2),
        '{"invoicing": true, "salesOrders": true, "standaloneInvoicing": true, "goodsDelivery": true, "purchases": true, "purchaseOrders": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(202), pg_temp.u(102), pg_temp.u(2), true, true, 'active', '2026-01-01');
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
  (pg_temp.u(401), pg_temp.u(101), 'Mugs', 1000, true, 'piece', 'none', true),
  (pg_temp.u(402), pg_temp.u(101), 'Plates', 1000, true, 'piece', 'none', true);
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(403), pg_temp.u(101), 1, 'Potter');
grant execute on all functions in schema pg_temp to authenticated, anon;
delete from public.validation_policies where workspace_id = pg_temp.u(101);
select ok(pg_temp.run_as(1, format('select public.stock_move_v1(%L, %L, %L::jsonb, %L)::text', pg_temp.u(101), pg_temp.u(901),
  jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(401), 'quantity', '90', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN'))),
  'receipt')) like '{%', 'fixture: 90 mugs at MAIN');

-- an order of 8 mugs for the member with a billing identity, confirmed when asked; its id
create function pg_temp.order_of(p_confirm boolean, p_lines jsonb default pg_temp.goods()) returns uuid language plpgsql as $f$
declare v_o uuid;
begin
  v_o := (pg_temp.run_as(1, format($s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, '', 'Mugs', %L::jsonb)::text$s$,
    pg_temp.u(101), pg_temp.u(203), p_lines))::jsonb ->> 'order_id')::uuid;
  if p_confirm then
    perform pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(101), v_o));
  end if;
  return v_o;
end $f$;
-- six of an order's mugs leave; what the delivery answers
create function pg_temp.deliver(p_order uuid, p_qty text, r int) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.deliver_goods_v1(%L, ''order'', %L, %L::jsonb, %L)::text', pg_temp.u(101), p_order,
    (select jsonb_build_array(jsonb_build_object('line_id', l ->> 'line_id', 'quantity', p_qty))
       from public.customer_order_revisions rv, jsonb_array_elements(rv.lines) l
      where rv.order_id = p_order and rv.superseded_at is null and l ->> 'description' = 'Mugs'), pg_temp.u(r)))
$$;
-- closing the rest of a sales order, as user n under request r
create function pg_temp.closes(n int, p_order uuid, p_revision int, p_reason text, r int) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.close_customer_order_rest_v1(%L, %L, %s, %L, %L)::text',
    pg_temp.u(101), p_order, p_revision, p_reason, pg_temp.u(r)))
$$;
create function pg_temp.reads(p_order uuid, p_path text) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.customer_order_v1(%L, %L) #>> %L', pg_temp.u(101), p_order, p_path))
$$;
create function pg_temp.backlog(p_order uuid) returns text language sql as $$
  select coalesce((select string_agg((x ->> 'description') || ':' || (x ->> 'left'), ',')
                     from jsonb_array_elements(pg_temp.run_as(1, format('select public.order_backlog_v1(%L)::text', pg_temp.u(101)))::jsonb) x
                    where x ->> 'order_id' = p_order::text), '')
$$;
create function pg_temp.pays(p_order uuid, p_cents int, r int) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.record_order_payment_v1(%L, %L, %s, ''bank_transfer'', null, ''Deposit'', %L)::text',
    pg_temp.u(101), p_order, p_cents, pg_temp.u(r)))
$$;
-- the invoice of an order, prepared and issued; its id
create function pg_temp.invoices(p_order uuid, r int) returns uuid language plpgsql as $f$
declare v jsonb;
begin
  v := pg_temp.run_as(1, format('select public.prepare_order_invoice_v1(%L, %L, %L, %L)::text', pg_temp.u(101), p_order,
    pg_temp.today(), pg_temp.today() + 30))::jsonb;
  v := pg_temp.run_as(1, format('select public.invoice_customer_order_v1(%L, %L, %s, %L)::text', pg_temp.u(101), p_order,
    v ->> 'draft_revision', pg_temp.u(r)))::jsonb;
  return (v ->> 'invoice_id')::uuid;
end $f$;
-- a purchase order of 8 mugs, sent; its answer
create function pg_temp.buys() returns jsonb language plpgsql as $f$
declare v jsonb;
begin
  v := pg_temp.run_as(1, format('select public.save_purchase_order_v1(%L, %L, 0, %L::jsonb)::text', pg_temp.u(101), gen_random_uuid(),
    jsonb_build_object('supplier_id', pg_temp.u(403), 'lines', jsonb_build_array(jsonb_build_object('service_id', pg_temp.u(401),
      'description', 'Mugs', 'quantity', '8', 'unit', 'piece', 'unit_price_cents', 100)))))::jsonb;
  return pg_temp.run_as(1, format('select public.mark_purchase_order_sent_v1(%L, %L, %s, %L)::text', pg_temp.u(101),
    v ->> 'id', v ->> 'revision', gen_random_uuid()))::jsonb;
end $f$;
-- what a command on a purchase order answers: a delivery of p_qty, a closing, a cancelling
create function pg_temp.arrives(p_order jsonb, p_qty text) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.record_purchase_order_receipt_v1(%L, %L, %s, %L, %L::jsonb, '''', %L)::text',
    pg_temp.u(101), p_order ->> 'id', p_order ->> 'revision', pg_temp.today(),
    jsonb_build_array(jsonb_build_object('line_no', 1, 'quantity', p_qty)), gen_random_uuid()))
$$;
create function pg_temp.ends(n int, p_verb text, p_order jsonb, p_reason text, r int, p_older int default 0) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.%I(%L, %L, %s, %L, %L)::text', p_verb, pg_temp.u(101), p_order ->> 'id',
    (p_order ->> 'revision')::int - p_older, p_reason, pg_temp.u(r)))
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── eight ordered, six delivered, the customer wants no more ──
select set_config('o.a', pg_temp.order_of(true)::text, false);
select is(pg_temp.closes(1, current_setting('o.a')::uuid, 1, 'enough', 900), 'ERR DKQ16 nothing_delivered', 'nothing left yet: the order is cancelled, not closed');
select set_config('d.a', pg_temp.deliver(current_setting('o.a')::uuid, '6', 901), false);
select is(pg_temp.backlog(current_setting('o.a')::uuid), 'Mugs:2', 'six of eight delivered: two in the backlog');
select is(pg_temp.closes(3, current_setting('o.a')::uuid, 1, 'enough', 902), 'ERR P0001', 'a coworker closes nothing');
select is(pg_temp.closes(2, current_setting('o.a')::uuid, 1, 'enough', 902), 'ERR P0001', 'nor does the owner of another business');
select is(pg_temp.closes(1, current_setting('o.a')::uuid, 1, '  ', 902), 'ERR DKQ06 reason', 'a closing says why');
select is(pg_temp.closes(1, current_setting('o.a')::uuid, 7, 'enough', 902), 'ERR DKQ02', 'an order that changed since it was read is not closed');
select is(pg_temp.backlog(current_setting('o.a')::uuid), 'Mugs:2', 'and every refusal left the rest where it was');
select set_config('c.a', pg_temp.closes(1, current_setting('o.a')::uuid, 1, 'enough', 903), false);
select is((current_setting('c.a')::jsonb ->> 'delivered') || ' of ' || (current_setting('c.a')::jsonb ->> 'ordered'), '6 of 8', 'the rest is closed');
select is(pg_temp.closes(1, current_setting('o.a')::uuid, 1, 'enough', 903), current_setting('c.a'), 'the same request answers the same');
select is(pg_temp.closes(1, current_setting('o.a')::uuid, 2, 'again', 904), 'ERR DKQ16 closed', 'another closing is refused');
select is((select count(*)::int from public.customer_order_revisions where order_id = current_setting('o.a')::uuid), 2, 'and nothing was written twice');
select is(pg_temp.backlog(current_setting('o.a')::uuid), '', 'the backlog is empty');
select is((select count(*)::int from public.stock_outlook(pg_temp.u(101)) s where s.item_id = pg_temp.u(401) and s.promised > 0), 0, 'nothing is promised any more');
select is(pg_temp.reads(current_setting('o.a')::uuid, '{goods_to_deliver}') || pg_temp.reads(current_setting('o.a')::uuid, '{late}'), 'falsefalse', 'no goods to deliver, and never late');
select is(pg_temp.reads(current_setting('o.a')::uuid, '{closed,reason}') || pg_temp.reads(current_setting('o.a')::uuid, '{revisions,0,lines,0,commercial,quantity}'),
  'enough8', 'the order says why, and its first revision keeps the eight');
select is(pg_temp.code(pg_temp.deliver(current_setting('o.a')::uuid, '1', 905)), 'DKJ03', 'nothing more is delivered');
select is(pg_temp.run_as(1, format('select public.amend_customer_order_v1(%L, %L)::text', pg_temp.u(101), current_setting('o.a'))), 'ERR DKQ16 closed',
  'a closed order is not amended');
select is((select string_agg(e ->> 'kind', ',' order by i) from jsonb_array_elements(pg_temp.run_as(1, format('select public.customer_order_history_v1(%L, %L)::text',
  pg_temp.u(101), current_setting('o.a')))::jsonb) with ordinality x (e, i) where e ->> 'kind' in ('amended', 'closed')), 'closed', 'its history tells the closing, not an amendment');
select set_config('i.a', pg_temp.invoices(current_setting('o.a')::uuid, 906)::text, false);
select is((select v.total_cents || ':' || (v.lines #>> '{0,commercial,quantity}') from public.invoices v where v.id = current_setting('i.a')::uuid), '7200:6',
  'the invoice holds the six delivered');

-- ── orders that have no rest to close ──
select set_config('o.b', pg_temp.order_of(true)::text, false);
select set_config('d.b', pg_temp.deliver(current_setting('o.b')::uuid, '8', 910), false);
select is(pg_temp.closes(1, current_setting('o.b')::uuid, 1, 'enough', 911), 'ERR DKQ16 nothing_left', 'everything was delivered');
select set_config('o.c', pg_temp.order_of(true)::text, false);
select set_config('d.c', pg_temp.deliver(current_setting('o.c')::uuid, '6', 912), false);
select set_config('i.c', pg_temp.invoices(current_setting('o.c')::uuid, 913)::text, false);
select is(pg_temp.closes(1, current_setting('o.c')::uuid, 1, 'enough', 914), 'ERR DKQ16 invoiced', 'an order invoiced whole keeps its rest');
select is(pg_temp.backlog(current_setting('o.c')::uuid), 'Mugs:2', 'which is still to deliver');
select set_config('o.d', pg_temp.order_of(true)::text, false);
select set_config('d.d', pg_temp.deliver(current_setting('o.d')::uuid, '6', 915), false);
select set_config('a.d', pg_temp.run_as(1, format('select public.amend_customer_order_v1(%L, %L)::text', pg_temp.u(101), current_setting('o.d'))), false);
select is(pg_temp.closes(1, current_setting('o.d')::uuid, 1, 'enough', 916), 'ERR DKQ03', 'an open amendment is confirmed or discarded first');

-- ── money paid in advance ──
select set_config('o.e', pg_temp.order_of(true)::text, false);
select set_config('p.e', pg_temp.pays(current_setting('o.e')::uuid, 9000, 920), false);
select set_config('d.e', pg_temp.deliver(current_setting('o.e')::uuid, '6', 921), false);
select is(pg_temp.closes(1, current_setting('o.e')::uuid, 1, 'enough', 922), 'ERR DKQ16 advance,1800', '90.00 paid and 72.00 delivered: 18.00 is paid back first');
select set_config('o.f', pg_temp.order_of(true)::text, false);
select set_config('p.f', pg_temp.pays(current_setting('o.f')::uuid, 7200, 923), false);
select set_config('d.f', pg_temp.deliver(current_setting('o.f')::uuid, '6', 924), false);
select is(pg_temp.code(pg_temp.closes(1, current_setting('o.f')::uuid, 1, 'enough', 925)), 'ok', 'what was delivered is paid: the rest is closed');
select is(pg_temp.reads(current_setting('o.f')::uuid, '{payment,advance_pending_minor}'), '7200', 'and the payment, which awaits its confirmation, stays with the order');

-- ── a line of which nothing left goes, one that is no goods stays ──
select set_config('o.g', pg_temp.order_of(true, pg_temp.goods()
  || jsonb_build_array((pg_temp.goods() -> 0) || jsonb_build_object('description', 'Plates', 'item_id', pg_temp.u(402), 'quantity', '2'),
                       ((pg_temp.goods() -> 0) - 'item_id') || '{"description": "Engraving", "supply": "general", "quantity": "1"}'))::text, false);
select set_config('d.g', pg_temp.deliver(current_setting('o.g')::uuid, '6', 930), false);
select is((pg_temp.closes(1, current_setting('o.g')::uuid, 1, 'enough', 931))::jsonb ->> 'ordered', '10', 'ten pieces were ordered over two lines');
select is((select string_agg((l ->> 'description') || ':' || (l ->> 'quantity'), ',') from public.customer_order_revisions r, jsonb_array_elements(r.lines) l
            where r.order_id = current_setting('o.g')::uuid and r.superseded_at is null), 'Mugs:6,Engraving:1', 'six mugs and the engraving are left to invoice');

-- ── a purchase order ──
select set_config('b.a', pg_temp.buys()::text, false);
select is(pg_temp.ends(1, 'close_purchase_order_rest_v1', current_setting('b.a')::jsonb, 'gone', 940), 'ERR DKG32 {"reason": "nothing_received"}', 'nothing arrived: it is cancelled');
select set_config('b.a', pg_temp.arrives(current_setting('b.a')::jsonb, '6'), false);
select is(pg_temp.ends(3, 'close_purchase_order_rest_v1', current_setting('b.a')::jsonb, 'gone', 941), 'ERR 42501', 'a coworker closes nothing');
select is(pg_temp.ends(2, 'close_purchase_order_rest_v1', current_setting('b.a')::jsonb, 'gone', 941), 'ERR 42501', 'nor does the owner of another business');
select is(pg_temp.ends(1, 'close_purchase_order_rest_v1', current_setting('b.a')::jsonb, ' ', 941), 'ERR DKG32 {"reason": "no_reason"}', 'a closing says why');
select is(pg_temp.ends(1, 'close_purchase_order_rest_v1', current_setting('b.a')::jsonb, 'gone', 941, 1), 'ERR 40001', 'a stale revision is refused');
select set_config('b.c', pg_temp.ends(1, 'close_purchase_order_rest_v1', current_setting('b.a')::jsonb, 'gone', 942), false);
select is((select concat_ws('|', x ->> 'close_reason', (x ->> 'closed_at') is not null, trim_scale((x #>> '{lines,0,received_quantity}')::numeric),
                            trim_scale((x #>> '{lines,0,quantity}')::numeric)) from (select current_setting('b.c')::jsonb x) q),
  'gone|t|6|8', 'closed: six of eight received');
select is(pg_temp.ends(1, 'close_purchase_order_rest_v1', current_setting('b.a')::jsonb, 'gone', 942)::jsonb, current_setting('b.c')::jsonb, 'the same request answers the same');
select is(pg_temp.ends(1, 'close_purchase_order_rest_v1', current_setting('b.c')::jsonb, 'gone', 943), 'ERR DKG32 {"reason": "closed"}', 'another closing is refused');
select is(pg_temp.arrives(current_setting('b.c')::jsonb, '2'), 'ERR DKG32 {"reason": "closed"}', 'nothing more is received');
select is(pg_temp.ends(1, 'cancel_purchase_order_v1', current_setting('b.c')::jsonb, 'gone', 944), 'ERR DKG32 {"reason": "closed"}', 'and it is not cancelled');
select is((select count(*)::int from public.purchase_order_receipts r where r.order_id = (current_setting('b.c')::jsonb ->> 'id')::uuid), 1, 'the refused delivery left nothing');
select is(pg_temp.ends(1, 'close_purchase_order_rest_v1', pg_temp.arrives(pg_temp.buys(), '8')::jsonb, 'gone', 945), 'ERR DKG32 {"reason": "nothing_left"}', 'everything arrived');
select is(pg_temp.ends(1, 'close_purchase_order_rest_v1', pg_temp.ends(1, 'cancel_purchase_order_v1', pg_temp.buys(), 'no', 946)::jsonb, 'gone', 947),
  'ERR DKG32 {"reason": "cancelled"}', 'a cancelled order has no rest');

select * from finish();
rollback;
