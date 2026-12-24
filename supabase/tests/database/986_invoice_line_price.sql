-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The price agreed with a customer is answered to a business that writes invoices and neither quotes nor orders, for whoever
-- may issue its invoices: an item, a service and a variant, the list price for another customer and with negotiations off. A
-- member without that right, an assistant and a business without standalone invoices are refused. Rolled back.
begin;
select plan(9);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00054441' || lpad(n::text, 4, '0'))::uuid;
$$;
-- runs a statement as user n and answers its text, or ERR with the code and the names in its detail
create function pg_temp.run_as(n int, p_sql text, p_claims jsonb default '{}') returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims',
    (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2') || p_claims)::text, true);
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

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'draft00054441x' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Drafts 00054441', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "services": true, "stockManagement": true, "billingCustomers": true,
          "priceNegotiations": true}',
        '{"admin": ["manageStock"], "member": ["makeReservations"]}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01');
update public.profiles set display_name = 'Ana Martin', company = 'Martin SAS', street = '1 rue X',
       postal_code = '75001', city = 'Paris', country_code = 'FR', legal_id = '12345678900012'
 where id in (pg_temp.u(3), pg_temp.u(4));
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(401), pg_temp.u(101), 'Mugs', 400, true, 'piece', 'none', true),
  (pg_temp.u(402), pg_temp.u(101), 'Setting the table', 5000, true, 'piece', 'none', false);
insert into public.item_variants (id, workspace_id, item_id, canonical, price_cents) values
  (pg_temp.u(501), pg_temp.u(101), pg_temp.u(401), 'colour:blue', 450);
insert into public.price_negotiations (workspace_id, member_id, discount_percent, items, valid_from, status)
values (pg_temp.u(101), pg_temp.u(203), 0, jsonb_build_object('services', jsonb_build_object(pg_temp.u(401), 380, pg_temp.u(402), 4500)),
        public.workspace_today(pg_temp.u(101)) - 30, 'active');
-- the price of an item for a customer, as user n asks for it: the amount and where it comes from
create function pg_temp.price(p_customer int, p_item int, p_variant int default null, n int default 1, p_claims jsonb default '{}')
returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(n, format('select public.order_line_price_v1(%L, %L, %L, %L, ''piece'', 1, null, ''EUR'')::text',
    pg_temp.u(101), pg_temp.u(p_customer), pg_temp.u(p_item), case when p_variant is not null then pg_temp.u(p_variant) end), p_claims);
  if v like 'ERR %' then return v; end if;
  return (v::jsonb ->> 'unit_price') || ' ' || (v::jsonb ->> 'source');
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

select is(pg_temp.price(203, 401), '3.8 negotiated_price', 'the agreed price is answered with quotes and orders off');
select is(pg_temp.price(204, 401), '4 list', 'another customer pays the list price');
select is(pg_temp.price(203, 402), '45 negotiated_price', 'a service has its agreed price too');
select is(pg_temp.price(203, 401, 501), '3.8 negotiated_price', 'and so has a variant of the item');
select is(pg_temp.price(204, 401, 501), '4.5 list', 'without an agreement the variant has its own price');
select is(pg_temp.price(203, 401, null, 4), 'ERR P0001', 'a member without the right to issue is refused');
select is(pg_temp.price(203, 401, null, 1, '{"client_id": "assistant"}'), 'ERR DKQ07', 'an assistant is refused');
update public.workspaces set feature_flags = feature_flags || '{"priceNegotiations": false}' where id = pg_temp.u(101);
select is(pg_temp.price(203, 401), '4 list', 'with negotiations off it is the list price');
update public.workspaces set feature_flags = feature_flags || '{"standaloneInvoicing": false}' where id = pg_temp.u(101);
select is(pg_temp.price(203, 401), 'ERR DKQ10', 'a business that writes none of the three is refused as before');
select * from finish();
rollback;
