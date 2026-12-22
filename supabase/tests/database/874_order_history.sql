-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Who moved an order and when (1240): customer_order_history_v1 reads the events from the rows the commands already
-- write -- the order's creation, each amendment (a revision after the first), each confirmation with its revision, each
-- delivery, the invoicing with its invoice number, the cancellation with its reason -- in time order, each with the
-- member who acted. No table holds them. Two issuers share the work here: the owner drafts, confirms and delivers, an
-- administrator who may issue amends, confirms the change, invoices and cancels. A coworker, an assistant session and
-- a reader of another order read nothing. The cancellation names the member the cancel recorded, whoever writes the order
-- later; an order cancelled before the column takes that member once, its audit columns kept. Asked by page the history
-- comes newest first with a cursor; asked as the last release asks it is the whole array. Rolled back.
begin;
select plan(25);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00050782' || lpad(n::text, 4, '0'))::uuid;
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

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'orderhistory' || n || '@example.test', '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Order history 5078', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "customerQuotes": true, "services": true, "stockManagement": true,
          "goodsDelivery": true, "billingCustomers": true, "salesOrders": true}',
        '{"admin": ["manageStock", "issueInvoices"]}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active', '2026-01-01'),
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
  jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(401), 'quantity', '9', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN'))),
  'receipt')) like '{%', 'fixture: 9 mugs at MAIN');

-- what user n's command answers
create function pg_temp.act(n int, p_sql text) returns text language sql as $$
  select pg_temp.run_as(n, format(p_sql, pg_temp.u(101)))
$$;
create function pg_temp.draft() returns uuid language sql as $$
  select (pg_temp.run_as(1, format($s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, '', 'Mugs', %L::jsonb)::text$s$,
    pg_temp.u(101), pg_temp.u(203), pg_temp.goods()))::jsonb ->> 'order_id')::uuid
$$;
create function pg_temp.deliver(p_o uuid, r int) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.deliver_goods_v1(%L, %L, %L, %L::jsonb, %L)::text', pg_temp.u(101), 'order',
    p_o, jsonb_build_array(jsonb_build_object('line_id',
      (select l ->> 'line_id' from public.customer_order_revisions rv, jsonb_array_elements(rv.lines) l
        where rv.order_id = p_o order by rv.revision desc limit 1), 'quantity', '1')), pg_temp.u(r)))
$$;
-- the history of p_o as user n reads it
create function pg_temp.history(n int, p_o uuid) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.customer_order_history_v1(%L, %L)::text', pg_temp.u(101), p_o))
$$;
-- one field of every event, in the order the history gives them
create function pg_temp.field(p_history text, p_key text) returns text language sql immutable as $$
  select string_agg(coalesce(e ->> p_key, '-'), ',' order by i) from jsonb_array_elements(p_history::jsonb) with ordinality t(e, i)
$$;
create function pg_temp.who(p_history text) returns text language sql immutable as $$
  select string_agg(case e ->> 'member_id' when pg_temp.u(201)::text then 'owner' when pg_temp.u(202)::text then 'admin'
                      else coalesce(e ->> 'member_id', '-') end, ',' order by i)
    from jsonb_array_elements(p_history::jsonb) with ordinality t(e, i)
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── confirmed, amended, confirmed again, delivered twice, invoiced ──
select set_config('o.a', pg_temp.draft()::text, false);
do $story$
declare v_o text := current_setting('o.a'); v_p jsonb;
begin
  perform pg_temp.act(1, format('select public.confirm_customer_order_v1(%%L, %L, 1, 1)::text', v_o));
  perform pg_temp.act(2, format('select public.amend_customer_order_v1(%%L, %L)::text', v_o));
  perform pg_temp.act(2, format('select public.confirm_customer_order_v1(%%L, %L, 2, 1)::text', v_o));
  perform pg_temp.deliver(v_o::uuid, 910);
  perform pg_temp.deliver(v_o::uuid, 911);
  v_p := pg_temp.act(2, format('select public.prepare_order_invoice_v1(%%L, %L, %L, %L)::text',
    v_o, pg_temp.today(), pg_temp.today() + 30))::jsonb;
  perform set_config('i.a', pg_temp.act(2, format('select public.invoice_customer_order_v1(%%L, %L, %s, %L)::text',
    v_o, v_p ->> 'draft_revision', pg_temp.u(920))), false);
end
$story$;
select ok(current_setting('i.a') like '{%', 'fixture: the order went through its story: ' || current_setting('i.a'));
select set_config('h.a', pg_temp.history(1, current_setting('o.a')::uuid), false);
select is(pg_temp.field(current_setting('h.a'), 'kind'), 'created,confirmed,amended,confirmed,delivered,delivered,invoiced',
  'seven events, in time order');
select is(pg_temp.who(current_setting('h.a')), 'owner,owner,admin,admin,owner,owner,admin', 'each with the member who acted');
select is(pg_temp.field(current_setting('h.a'), 'revision'), '1,1,2,2,-,-,-', 'the creation, amendment and confirmations name their revision');
select is(pg_temp.field(current_setting('h.a'), 'invoice_number'),
  '-,-,-,-,-,-,' || (select number from public.invoices where id = (current_setting('i.a')::jsonb ->> 'invoice_id')::uuid),
  'the invoicing names its invoice number');
select is((select count(distinct e ->> 'delivery_id')::int from jsonb_array_elements(current_setting('h.a')::jsonb) e
            where e ->> 'kind' = 'delivered'), 2, 'each delivery is its own event');
select ok((select bool_and(e ? 'at' and e ? 'actor') from jsonb_array_elements(current_setting('h.a')::jsonb) e),
  'every event says when and who by name');

-- ── cancelled with its reason ──
select set_config('o.b', pg_temp.draft()::text, false);
select is(pg_temp.code(pg_temp.act(1, format('select public.confirm_customer_order_v1(%%L, %L, 1, 1)::text', current_setting('o.b'))))
          || pg_temp.code(pg_temp.act(2, format($s$select public.cancel_customer_order_v1(%%L, %L, 'changed plans')::text$s$, current_setting('o.b')))),
  'okok', 'fixture: a second order confirmed by the owner, cancelled by the administrator');
select set_config('h.b', pg_temp.history(2, current_setting('o.b')::uuid), false);
select is(pg_temp.field(current_setting('h.b'), 'kind') || '|' || pg_temp.who(current_setting('h.b')),
  'created,confirmed,cancelled|owner,owner,admin', 'created, confirmed, cancelled, each by who acted');
select is(current_setting('h.b')::jsonb -> 2 ->> 'reason', 'changed plans', 'the cancellation carries its reason');

-- a later write to the order, by the owner, names nobody else
do $later$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  update public.customer_orders set ship_dates_version = ship_dates_version + 1 where id = current_setting('o.b')::uuid;
end
$later$;
select is((select modified_by_user from public.customer_orders where id = current_setting('o.b')::uuid), pg_temp.u(1),
  'fixture: the owner wrote the cancelled order last');
select is(pg_temp.who(pg_temp.history(2, current_setting('o.b')::uuid)), 'owner,owner,admin',
  'the cancellation still names the administrator who cancelled');

-- an order cancelled before the column: the account that wrote it last cancelled it
alter table public.customer_orders disable trigger zz_system_columns_stamp;
update public.customer_orders
   set cancelled_by_member_id = null, modified_by_user = pg_temp.u(2), modified_datetime = now() + interval '1 day'
 where id = current_setting('o.b')::uuid;
update public.customer_orders o
   set cancelled_by_member_id = (select m.id from public.members m
                                  where m.workspace_id = o.workspace_id and m.user_id = o.modified_by_user limit 1)
 where o.status = 'cancelled' and o.cancelled_by_member_id is null;
alter table public.customer_orders enable trigger zz_system_columns_stamp;
select is((select concat_ws('|', cancelled_by_member_id = pg_temp.u(202), modified_by_user = pg_temp.u(2),
                            modified_datetime = now() + interval '1 day')
             from public.customer_orders where id = current_setting('o.b')::uuid), 't|t|t',
  'an order cancelled before takes the person once, and its audit columns stay as they were');

-- ── by page ──
-- a third order with 45 deliveries, five of them at each instant, the first five at the instant of its confirmation
select set_config('o.c', pg_temp.draft()::text, false);
do $many$
begin
  perform pg_temp.act(1, format('select public.confirm_customer_order_v1(%%L, %L, 1, 1)::text', current_setting('o.c')));
  insert into public.goods_deliveries (workspace_id, source_kind, source_id, request_id, delivered_by_member_id, delivered_at)
  select pg_temp.u(101), 'order', current_setting('o.c')::uuid, gen_random_uuid(), pg_temp.u(201), now() - make_interval(mins => n / 5)
    from generate_series(0, 44) n;
end
$many$;
-- a page of p_o's history as user n reads it
create function pg_temp.page(n int, p_o uuid, p_limit int, p_before jsonb) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.customer_order_history_v1(%L, %L, %L::integer, %L::jsonb)::text',
    pg_temp.u(101), p_o, p_limit, p_before))
$$;
select set_config('page.n1', pg_temp.page(1, current_setting('o.c')::uuid, 20, null), false);
select set_config('page.n2', pg_temp.page(1, current_setting('o.c')::uuid, 20, current_setting('page.n1')::jsonb -> 'next'), false);
select set_config('page.n3', pg_temp.page(1, current_setting('o.c')::uuid, 20, current_setting('page.n2')::jsonb -> 'next'), false);
select is((select string_agg(jsonb_array_length(current_setting('page.n' || n)::jsonb -> 'events')::text
                               || case when jsonb_typeof(current_setting('page.n' || n)::jsonb -> 'next') = 'object' then '+' else '.' end,
                             ',' order by n) from generate_series(1, 3) n), '20+,20+,7.',
  '47 events by pages of 20: twenty, twenty and the rest, and only the last page names no next');
select is((select jsonb_agg(e order by n desc, i desc)
             from generate_series(1, 3) n, jsonb_array_elements(current_setting('page.n' || n)::jsonb -> 'events') with ordinality t(e, i)),
  pg_temp.history(1, current_setting('o.c')::uuid)::jsonb,
  'the pages turned round are the whole history asked without a page: nothing twice, nothing missing, also at one instant');
select is(jsonb_typeof(pg_temp.page(1, current_setting('o.c')::uuid, null, null)::jsonb), 'array',
  'asked without a page it answers the array the last release reads');
insert into public.goods_deliveries (workspace_id, source_kind, source_id, request_id, delivered_by_member_id)
select pg_temp.u(101), 'order', current_setting('o.c')::uuid, gen_random_uuid(), pg_temp.u(201) from generate_series(1, 10);
select is((select string_agg(jsonb_array_length(p::jsonb -> 'events')::text, ',' order by i)
             from (values (1, pg_temp.page(1, current_setting('o.c')::uuid, 500, null)),
                          (2, pg_temp.page(1, current_setting('o.c')::uuid, null, current_setting('page.n2')::jsonb -> 'next'))) t(i, p)),
  '50,7', 'a page holds fifty at most, also when only the cursor is given');
select is(pg_temp.page(1, current_setting('o.c')::uuid, 20, '{"at": "yesterday", "rank": 1}'::jsonb), 'ERR DKQ06 before',
  'a cursor the server did not give is refused');
select is(pg_temp.code(pg_temp.page(3, current_setting('o.c')::uuid, 20, null)), 'DKN01',
  'a coworker reads no page either');

-- ── who may read it ──
select is(pg_temp.code(pg_temp.history(3, current_setting('o.a')::uuid)), 'DKN01',
  'a coworker without viewFinances or issueInvoices is refused');
select is(pg_temp.code(pg_temp.run_as(1, format('select public.customer_order_history_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(999)))),
  'DKQ01', 'an order the business does not hold is unknown');
select is(pg_temp.code(pg_temp.history(1, current_setting('o.a')::uuid)), 'ok', 'the issuer reads it');
do $delegated$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2',
    'client_id', 'assistant')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.customer_order_history_v1(pg_temp.u(101), current_setting('o.a')::uuid);
    perform set_config('h.d', 'ok', false);
  exception when others then
    perform set_config('h.d', sqlstate, false);
  end;
  execute 'reset role';
end
$delegated$;
select is(current_setting('h.d'), 'DKN01', 'an assistant session reads no history');
select is(pg_temp.code(pg_temp.history(2, current_setting('o.a')::uuid)), 'ok', 'the administrator who may issue reads it too');

select * from finish();
rollback;
