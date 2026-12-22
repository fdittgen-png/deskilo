-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The header store of an order revision (1240): one jsonb `header` the later header fields of an order are keys of.
-- save_customer_order_draft_v1 takes it as p_header, cleaned by customer_order_header_clean -- only the keys it knows,
-- each validated; any other key is refused (DKQ06 naming it), and a header that is no object too. Every save states the
-- order's currency in it (1243). A save that sends no header keeps the one stored, so an app of the last release loses
-- nothing a newer app wrote; a header
-- sent is merged into the stored one. The confirmation freezes it whole (it is in the frozen content and its digest),
-- the amendment copies it to the new draft, and the order's JSON returns it on every revision. A key no step wrote is
-- written here straight into the row, to follow it through those steps. Rolled back.
begin;
select plan(14);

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
       'orderheader' || n || '@example.test', '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Order header 5078', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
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

create function pg_temp.save(p_o uuid, p_version int, p_header text) returns text language sql as $$
  select pg_temp.run_as(1, format($s$select public.save_customer_order_draft_v1(%L, %L, %s, %L, null, null, '', 'Mugs', %L::jsonb, %s)::text$s$,
    pg_temp.u(101), p_o, coalesce(p_version::text, 'null'), pg_temp.u(203), pg_temp.goods(), coalesce(quote_literal(p_header) || '::jsonb', 'null')))
$$;
create function pg_temp.header(p_o uuid, p_rev int) returns jsonb language sql stable as $$
  select header from public.customer_order_revisions where order_id = p_o and revision = p_rev
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

select is(public.customer_order_header_clean(pg_temp.u(101), null), '{}'::jsonb, 'no header cleans to an empty one');
select set_config('o.a', pg_temp.save(null, null, '{"delivery_mode": null}')::jsonb ->> 'order_id', false);
select is(pg_temp.header(current_setting('o.a')::uuid, 1), '{"currency": "EUR"}'::jsonb,
  'a new order that names nothing, not even how its goods change hands, stores only the currency every save states');
select is(pg_temp.save(current_setting('o.a')::uuid, 1, '{"colour": "red"}'), 'ERR DKQ06 header.colour',
  'a key the cleaner does not know is refused, named');
select is(pg_temp.save(current_setting('o.a')::uuid, 1, '["colour"]'), 'ERR DKQ06 header',
  'a header that is no object is refused');
select is(pg_temp.save(null, null, null)::jsonb ->> 'revision', '1', 'a new order saved without a header is accepted');

-- a key written straight into the draft, as a later step's cleaner would let through
update public.customer_order_revisions set header = '{"later": "kept"}' where order_id = current_setting('o.a')::uuid;
select is(pg_temp.save(current_setting('o.a')::uuid, 1, null)::jsonb ->> 'version', '2', 'a save without a header is accepted');
select is(pg_temp.header(current_setting('o.a')::uuid, 1), '{"later": "kept", "currency": "EUR"}'::jsonb,
  'and keeps the header stored, the currency stated again');
select is(pg_temp.save(current_setting('o.a')::uuid, 2, '{}')::jsonb ->> 'version', '3', 'a save with an empty header is accepted');
select is(pg_temp.header(current_setting('o.a')::uuid, 1), '{"later": "kept", "currency": "EUR"}'::jsonb,
  'and merges it: nothing stored is lost');

select is(pg_temp.code(pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 3)::text', pg_temp.u(101), current_setting('o.a')))),
  'ok', 'fixture: the order is confirmed');
select is((select (frozen -> 'header')::text || '|' || (content_digest = encode(sha256(convert_to(frozen::text, 'UTF8')), 'hex'))::text
             from public.customer_order_revisions where order_id = current_setting('o.a')::uuid and revision = 1),
  '{"later": "kept", "currency": "EUR"}|true', 'the confirmation freezes the header whole, inside the digest');
select is(pg_temp.code(pg_temp.run_as(1, format('select public.amend_customer_order_v1(%L, %L)::text', pg_temp.u(101), current_setting('o.a')))),
  'ok', 'fixture: the order is amended');
select is(pg_temp.run_as(1, format($s$select string_agg(r ->> 'header', '|' order by (r ->> 'revision')::int) from jsonb_array_elements(public.customer_order_v1(%L, %L) -> 'revisions') r$s$,
  pg_temp.u(101), current_setting('o.a'))), '{"later": "kept", "currency": "EUR"}|{"later": "kept", "currency": "EUR"}',
  'the amendment copies the header, and the order returns it on every revision');

select * from finish();
rollback;
