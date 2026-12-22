-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The whole transition table of a sales order, pinned so that a later change cannot move it (1240 moves none of
-- it). The stored states are draft, confirmed, invoiced and cancelled. A draft is confirmed, never invoiced, never
-- cancelled (it is discarded) and never amended. A confirmed order is amended once at a time, cancelled while nothing
-- was delivered from it, and invoiced. An invoiced order and a cancelled one are never confirmed, amended or cancelled
-- again; a cancelled one is neither invoiced nor delivered from. Confirming a revision that is already confirmed
-- answers `replayed` and changes nothing. Rolled back.
begin;
select plan(28);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00050780' || lpad(n::text, 4, '0'))::uuid;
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
       'orderstatus' || n || '@example.test', '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Order status 5078', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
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
  jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(401), 'quantity', '9', 'from', pg_temp.place('supplier'), 'to', pg_temp.loc('MAIN'))),
  'receipt')) like '{%', 'fixture: 9 mugs at MAIN');

-- a draft order of 2 mugs for member 203; its id
create function pg_temp.draft() returns uuid language sql as $$
  select (pg_temp.run_as(1, format($s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, '', 'Mugs', %L::jsonb)::text$s$,
    pg_temp.u(101), pg_temp.u(203), pg_temp.goods()))::jsonb ->> 'order_id')::uuid
$$;
-- what each command answers for order p_o, as the issuer
create function pg_temp.confirm(p_o uuid, p_rev int, p_version int) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, %s, %s)::text', pg_temp.u(101), p_o, p_rev, p_version))
$$;
create function pg_temp.amend(p_o uuid) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.amend_customer_order_v1(%L, %L)::text', pg_temp.u(101), p_o))
$$;
create function pg_temp.cancel(p_o uuid) returns text language sql as $$
  select pg_temp.run_as(1, format($s$select public.cancel_customer_order_v1(%L, %L, 'changed plans')::text$s$, pg_temp.u(101), p_o))
$$;
-- prepares the invoice draft (when it can) and issues it under request r
create function pg_temp.invoice(p_o uuid, r int) returns text language plpgsql as $f$
declare v_p text;
begin
  v_p := pg_temp.run_as(1, format('select public.prepare_order_invoice_v1(%L, %L, %L, %L)::text',
    pg_temp.u(101), p_o, pg_temp.today(), pg_temp.today() + 30));
  return pg_temp.run_as(1, format('select public.invoice_customer_order_v1(%L, %L, %s, %L)::text', pg_temp.u(101), p_o,
    coalesce(case when v_p like '{%' then v_p::jsonb ->> 'draft_revision' end, '1'), pg_temp.u(r)));
end $f$;
create function pg_temp.deliver(p_o uuid, r int) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.deliver_goods_v1(%L, %L, %L, %L::jsonb, %L)::text', pg_temp.u(101), 'order',
    p_o, jsonb_build_array(jsonb_build_object('line_id',
      (select l ->> 'line_id' from public.customer_order_revisions rv, jsonb_array_elements(rv.lines) l
        where rv.order_id = p_o order by rv.revision desc limit 1), 'quantity', '1')), pg_temp.u(r)))
$$;
create function pg_temp.status(p_o uuid) returns text language sql stable as $$
  select status from public.customer_orders where id = p_o
$$;
-- a working draft revision written straight into an order whose commands would never open one: the confirmation's own
-- guard is what refuses it then, not the absence of a draft
create function pg_temp.stray_draft(p_o uuid) returns int language sql as $$
  insert into public.customer_order_revisions (order_id, workspace_id, revision, ordered_on, lines)
  select p_o, pg_temp.u(101), r.revision + 1, r.ordered_on, r.lines
    from public.customer_order_revisions r where r.order_id = p_o order by r.revision desc limit 1
  returning revision
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── from draft ──
select set_config('o.a', pg_temp.draft()::text, false);
select is(pg_temp.code(pg_temp.invoice(current_setting('o.a')::uuid, 910)), 'DKQ03', 'draft → invoice: refused');
select is(pg_temp.code(pg_temp.cancel(current_setting('o.a')::uuid)), 'DKQ03',
  'draft → cancel: refused, as today (a draft is discarded, not cancelled)');
select is(pg_temp.code(pg_temp.amend(current_setting('o.a')::uuid)), 'DKQ03', 'draft → amend: refused');
select is(pg_temp.status(current_setting('o.a')::uuid), 'draft', 'the refused draft is still a draft');
select is(pg_temp.confirm(current_setting('o.a')::uuid, 1, 1)::jsonb ->> 'replayed', 'false', 'draft → confirm: accepted');
select is(pg_temp.status(current_setting('o.a')::uuid), 'confirmed', 'the order is confirmed');
select is(pg_temp.confirm(current_setting('o.a')::uuid, 1, 1)::jsonb ->> 'replayed', 'true',
  'the same confirmation replayed answers replayed');

-- ── from confirmed ──
select is(pg_temp.amend(current_setting('o.a')::uuid)::jsonb ->> 'revision', '2', 'confirmed → amend: accepted, revision 2');
select is(pg_temp.code(pg_temp.amend(current_setting('o.a')::uuid)), 'DKQ03', 'a second open change is refused');
select is(pg_temp.status(current_setting('o.a')::uuid), 'confirmed', 'an open change leaves the order confirmed');

select set_config('o.c', pg_temp.draft()::text, false);
select is(pg_temp.code(pg_temp.confirm(current_setting('o.c')::uuid, 1, 1)), 'ok', 'fixture: a second order confirmed');
select is(pg_temp.code(pg_temp.cancel(current_setting('o.c')::uuid)), 'ok', 'confirmed → cancel: accepted');
select is(pg_temp.status(current_setting('o.c')::uuid), 'cancelled', 'the order is cancelled');

select set_config('o.d', pg_temp.draft()::text, false);
select is(pg_temp.code(pg_temp.confirm(current_setting('o.d')::uuid, 1, 1)), 'ok', 'fixture: a third order confirmed');
select is(pg_temp.code(pg_temp.deliver(current_setting('o.d')::uuid, 920)), 'ok', 'fixture: one mug delivered from it');
select is(pg_temp.code(pg_temp.cancel(current_setting('o.d')::uuid)), 'DKQ03',
  'confirmed → cancel: refused once goods were delivered');
select is(pg_temp.code(pg_temp.invoice(current_setting('o.d')::uuid, 921)), 'ok', 'confirmed → invoice: accepted');
select is(pg_temp.status(current_setting('o.d')::uuid), 'invoiced', 'the order is invoiced');

-- ── from invoiced ──
select is(pg_temp.code(pg_temp.cancel(current_setting('o.d')::uuid)), 'DKQ03', 'invoiced → cancel: refused');
select is(pg_temp.code(pg_temp.amend(current_setting('o.d')::uuid)), 'DKQ03', 'invoiced → amend: refused');
select is(pg_temp.code(pg_temp.confirm(current_setting('o.d')::uuid, pg_temp.stray_draft(current_setting('o.d')::uuid), 1)),
  'DKQ03', 'invoiced → confirm: refused, even for a draft revision that stands');
select is(pg_temp.status(current_setting('o.d')::uuid), 'invoiced', 'the invoiced order stays invoiced');

-- ── from cancelled ──
select is(pg_temp.code(pg_temp.deliver(current_setting('o.c')::uuid, 931)), 'DKJ02', 'cancelled → deliver: refused');
select is(pg_temp.code(pg_temp.invoice(current_setting('o.c')::uuid, 930)), 'DKQ03', 'cancelled → invoice: refused');
select is(pg_temp.code(pg_temp.cancel(current_setting('o.c')::uuid)), 'DKQ03', 'cancelled → cancel: refused');
select is(pg_temp.code(pg_temp.amend(current_setting('o.c')::uuid)), 'DKQ03', 'cancelled → amend: refused');
select is(pg_temp.code(pg_temp.confirm(current_setting('o.c')::uuid, pg_temp.stray_draft(current_setting('o.c')::uuid), 1)),
  'DKQ03', 'cancelled → confirm: refused, even for a draft revision that stands');

select * from finish();
rollback;
