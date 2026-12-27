-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The configured price of a catalogue item for a customer (1266), as the editor of a quote or an order asks for it: the
-- list price, the price or the percentage of the negotiation in force on the document's date, the promotion when it is
-- lower, a unit's own price, a variant's, a service's; none without an item, in another currency or in a unit without
-- a conversion; and nobody prices against another business's negotiation. Rolled back.
begin;
select plan(37);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00008930' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the day of the business: workspace_today is not the caller's to execute, so the fixture reads it as its owner
create function pg_temp.today() returns date language sql stable security definer as $$
  select public.workspace_today(pg_temp.u(101))
$$;
-- the answer of [p_sql] as user n, or ERR, the code and its detail
create function pg_temp.as_user(n int, p_sql text) returns text language plpgsql as $f$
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
  return coalesce(nullif(v, ''), 'ok');
end $f$;
-- a billing customer of the business, made by its issuer
create function pg_temp.customer(p_company text) returns text language sql as $$
  select pg_temp.as_user(1, format('select public.billing_customer_create_v1(%L, %L::jsonb, ''business'')::text', pg_temp.u(101),
    jsonb_build_object('company', p_company, 'street', '1 rue du Port', 'postal_code', '34120', 'city', 'Pezenas',
                       'country_code', 'FR', 'vat_id', 'FR12345678901')))
$$;
-- a negotiation of customer [p_key], stored as the decision leaves it
create function pg_temp.deal(p_key text, p_percent numeric, p_items jsonb, p_status text default 'active', p_from int default -30)
returns void language sql as $$
  insert into public.price_negotiations (workspace_id, member_id, discount_percent, items, valid_from, status)
  values (pg_temp.u(101), current_setting(p_key)::uuid, p_percent, jsonb_build_object('services', p_items), pg_temp.today() + p_from, p_status);
$$;
-- the days from today to the first of next month: a deal holds for whole months
create function pg_temp.next_month() returns int language sql as $$
  select (date_trunc('month', pg_temp.today()) + interval '1 month')::date - pg_temp.today();
$$;
create function pg_temp.flag(p_name text, p_on boolean) returns void language sql as $$
  update public.workspaces set feature_flags = feature_flags || jsonb_build_object(p_name, p_on) where id = pg_temp.u(101);
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'lineprice8930-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, role_permissions)
select pg_temp.u(100 + n), 'Line prices ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(n),
       '{"moneyTab": true, "invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "salesOrders": true, "services": true, "stockManagement": true, "counterReceipts": true, "promotions": true, "priceNegotiations": true}',
       'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '4 avenue de Castelnau, 34120 Pézenas', '{}' from generate_series(1, 2) n;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(100 + n), pg_temp.u(n), true, true, 'active', '2026-01-01' from generate_series(1, 2) n;
-- 3 is an ordinary member of the business, without the right to issue
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;

insert into public.workspace_units (workspace_id, code, label, dimension, factor_num, factor_den) values
  (pg_temp.u(101), 'carton', 'Carton', 'package', 1, 1), (pg_temp.u(101), 'box', 'Box', 'package', 1, 1);
insert into public.services (id, workspace_id, name, price_cents, promo_price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(401), pg_temp.u(101), 'Mugs', 1000, null, true, 'piece', 'none', true),
  (pg_temp.u(402), pg_temp.u(101), 'Bowls', 1000, 880, true, 'piece', 'none', true),
  (pg_temp.u(403), pg_temp.u(101), 'Vases', 1000, 950, true, 'piece', 'none', true),
  (pg_temp.u(404), pg_temp.u(101), 'Prints', 5000, 4200, true, 'piece', 'none', true),
  (pg_temp.u(405), pg_temp.u(101), 'Shirts', 1000, 900, true, 'piece', 'none', true),
  (pg_temp.u(406), pg_temp.u(101), 'Candles', 999, null, true, 'piece', 'none', true);
insert into public.services (id, workspace_id, name, price_cents, active, stockable) values
  (pg_temp.u(407), pg_temp.u(101), 'Coaching', 10000, true, false);
insert into public.item_units (workspace_id, item_id, unit, factor_num, factor_den, price_cents) values
  (pg_temp.u(101), pg_temp.u(401), 'carton', 12, 1, 11000), (pg_temp.u(101), pg_temp.u(401), 'box', 6, 1, null);
insert into public.item_variants (id, workspace_id, item_id, canonical, price_cents) values
  (pg_temp.u(501), pg_temp.u(101), pg_temp.u(405), 'size:xl', 1200), (pg_temp.u(502), pg_temp.u(101), pg_temp.u(405), 'size:m', null);

-- the price of item [p_item] for customer [p_key], as price|list|percent|source
create function pg_temp.price(p_key text, p_item int, p_unit text default 'piece', p_variant int default null, p_day int default 0,
  p_currency text default 'EUR') returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.as_user(1, format('select public.order_line_price_v1(%L, %L, %L, %L, %L, 1, %L, %L)::text', pg_temp.u(101),
    nullif(current_setting(p_key, true), ''), pg_temp.u(p_item), case when p_variant is not null then pg_temp.u(p_variant) end,
    p_unit, pg_temp.today() + p_day, p_currency));
  if v like 'ERR%' then return v; end if;
  return concat_ws('|', coalesce(v::jsonb ->> 'unit_price', '-'), coalesce(v::jsonb ->> 'list_unit_price', '-'),
                   coalesce(v::jsonb ->> 'discount_percent', '-'), v::jsonb ->> 'source');
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $setup$ begin
  perform set_config('c.none', pg_temp.customer('Atelier Lumi'), false);
  perform set_config('c.item', pg_temp.customer('Atelier Terra'), false);
  perform set_config('c.ten', pg_temp.customer('Atelier Marin'), false);
  perform set_config('c.half', pg_temp.customer('Atelier Soleil'), false);
  perform set_config('c.wait', pg_temp.customer('Atelier Vent'), false);
  perform pg_temp.deal('c.item', 10, jsonb_build_object(pg_temp.u(401), 850, pg_temp.u(404), 4500, pg_temp.u(405), 950, pg_temp.u(407), 8500));
  perform pg_temp.deal('c.ten', 10, '{}');
  perform pg_temp.deal('c.half', 12.5, '{}');
  -- every negotiation that is not in force: waiting, refused, replaced, and one that starts in five days
  perform pg_temp.deal('c.wait', 50, '{}', 'pending');
  perform pg_temp.deal('c.wait', 50, '{}', 'rejected');
  perform pg_temp.deal('c.wait', 50, '{}', 'superseded');
  perform pg_temp.deal('c.wait', 20, '{}', 'active', pg_temp.next_month());
end $setup$;

-- ── the list, a price agreed, a percentage agreed ──
select is(pg_temp.price('c.none', 401), '10|10|-|list', 'without a negotiation it is the list price');
select is(pg_temp.price('c.nobody', 401), '10|10|-|list', 'and so it is before a customer is named');
select is(pg_temp.price('c.item', 401), '8.5|10|-|negotiated_price', 'a price agreed for the item is the price');
select is(pg_temp.price('c.ten', 401), '9|10|10|negotiated_discount', '10 % agreed is taken off the list price');
select is(pg_temp.price('c.half', 406), '8.74|9.99|12.5|negotiated_discount', 'a percentage is rounded to the cent, as at the till');

-- ── the promotion ──
select is(pg_temp.price('c.none', 402), '8.8|10|-|promo', 'the promotion is the price while it runs');
select is(pg_temp.price('c.ten', 402), '8.8|10|-|promo', 'a promotion of 8.80 is lower than 10 % off');
select is(pg_temp.price('c.ten', 403), '9|10|10|negotiated_discount', '10 % off is lower than a promotion of 9.50');
select is(pg_temp.price('c.ten', 404), '42|50|-|promo', '50 on the list, 42 in promotion and 10 % agreed make 42');
select is(pg_temp.price('c.item', 404), '45|50|-|negotiated_price', 'a price agreed for the item stands before a lower promotion');

-- ── since when it is agreed ──
create function pg_temp.since(p_key text, p_item int) returns text language sql as $$
  select coalesce(pg_temp.as_user(1, format('select public.order_line_price_v1(%L, %L, %L, null, ''piece'', 1, null, ''EUR'')::text',
    pg_temp.u(101), current_setting(p_key), pg_temp.u(p_item)))::jsonb ->> 'agreed_from', '-')
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
select is(pg_temp.since('c.item', 401), (pg_temp.today() - 30)::text, 'an agreed price says the first day of the agreement');
select is(pg_temp.since('c.ten', 401), (pg_temp.today() - 30)::text, 'and so does an agreed percentage');
select is(pg_temp.since('c.ten', 402), '-', 'a promotion that is lower names no agreement');
select is(pg_temp.since('c.none', 401), '-', 'nor does the list price');

-- ── negotiations not in force ──
select is(pg_temp.price('c.wait', 401), '5|10|50|negotiated_discount',
  'one waiting, refused or not started yet is ignored; the replaced one holds until the next one starts');
select is(pg_temp.price('c.wait', 401, 'piece', null, pg_temp.next_month()), '8|10|20|negotiated_discount', 'it counts for a document dated on its first day');

-- ── units ──
select is(pg_temp.price('c.none', 401, 'carton'), '110|110|-|list', 'a unit with a price of its own takes it');
select is((pg_temp.price('c.none', 401, 'carton') like (public.item_unit_price(pg_temp.u(101), pg_temp.u(401), 'carton') / 100)::text || '|%'), true,
  'which is the price item_unit_price gives');
select is(pg_temp.price('c.none', 401, 'box'), '60|60|-|list', 'a unit without one takes the factor');
select is(pg_temp.price('c.item', 401, 'carton'), '102|110|-|negotiated_price', 'a price agreed for the item is taken by the factor');
select is(pg_temp.price('c.ten', 401, 'carton'), '99|110|10|negotiated_discount', 'a percentage is taken off the unit''s own price');
select is(pg_temp.price('c.none', 401, 'kg'), '-|-|-|none', 'a unit without a conversion has no configured price');

-- ── variants and services ──
select is(pg_temp.price('c.none', 405, 'piece', 501), '12|12|-|list', 'a variant with a price of its own takes it, not the item''s promotion');
select is(pg_temp.price('c.none', 405, 'piece', 502), '9|10|-|promo', 'a variant without one is priced as the item');
select is(pg_temp.price('c.item', 405, 'piece', 501), '9.5|12|-|negotiated_price', 'a price agreed for the item holds for its variants');
select is(pg_temp.price('c.none', 401, 'piece', 501), '-|-|-|none', 'a variant of another item has no price');
select is(pg_temp.price('c.item', 407, 'hour'), '85|100|-|negotiated_price', 'a service has one price, whatever its line calls the unit');

-- ── no configured price ──
select is(pg_temp.price('c.item', 401, 'piece', null, 0, 'USD'), '-|-|-|none', 'another currency never takes the business''s amount');
select is(pg_temp.price('c.item', 499), '-|-|-|none', 'an item the business does not have has no price');

-- ── the features and who may ask ──
do $off$ begin perform pg_temp.flag('priceNegotiations', false); perform pg_temp.flag('promotions', false); end $off$;
select is(pg_temp.price('c.item', 401), '10|10|-|list', 'with negotiations off, the agreed price is not applied');
select is(pg_temp.price('c.none', 402), '10|10|-|list', 'with promotions off, the promotion is not either');
do $on$ begin
  perform pg_temp.flag('priceNegotiations', true); perform pg_temp.flag('promotions', true); perform pg_temp.flag('salesOrders', false);
end $on$;
select is(pg_temp.price('c.item', 401), '8.5|10|-|negotiated_price', 'without sales orders whoever writes the quotes may ask');
do $none$ begin perform pg_temp.flag('customerQuotes', false); perform pg_temp.flag('standaloneInvoicing', false); end $none$;
select is(pg_temp.price('c.item', 401), 'ERR DKQ10', 'with neither document and no invoices there is nothing to price');
do $back$ begin perform pg_temp.flag('standaloneInvoicing', true); perform pg_temp.flag('customerQuotes', true); perform pg_temp.flag('salesOrders', true); end $back$;
select matches(pg_temp.as_user(2, format('select public.order_line_price_v1(%L, %L, %L, null, ''piece'', 1, null, ''EUR'')::text',
  pg_temp.u(101), current_setting('c.item'), pg_temp.u(401))), '^ERR ', 'someone of another business does not price in this one');
select is(pg_temp.as_user(2, format('select public.order_line_price_v1(%L, %L, %L, null, ''piece'', 1, null, ''EUR'')::text',
  pg_temp.u(102), current_setting('c.item'), pg_temp.u(401))), 'ERR DKQ06 member_id', 'nor names this one''s customer in their own');

-- the business's own member without the right to issue is refused, for a customer's agreed price and for the list price alike
select is(pg_temp.as_user(3, format('select public.order_line_price_v1(%L, %L, %L, null, ''piece'', 1, null, ''EUR'')::text',
  pg_temp.u(101), current_setting('c.item'), pg_temp.u(401))), 'ERR P0001', 'a member who may not issue reads no customer''s price');
select is(pg_temp.as_user(3, format('select public.order_line_price_v1(%L, null, %L, null, ''piece'', 1, null, ''EUR'')::text',
  pg_temp.u(101), pg_temp.u(401))), 'ERR P0001', 'nor any price through it');

select * from finish();
rollback;
