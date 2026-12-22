-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Where a line's price comes from (1266), saved with a quote or an order: the server writes the configured price over
-- whatever a client claims; a typed price stays until it is given back; an app that does not know the key loses
-- nothing; a price that changed since the save stops the confirmation and the sending, naming the line; and an order
-- keeps the prices its customer accepted on the quote. Rolled back.
begin;
select plan(53);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00008940' || lpad(n::text, 4, '0'))::uuid;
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
create function pg_temp.flag(p_name text, p_on boolean) returns void language sql as $$
  update public.workspaces set feature_flags = feature_flags || jsonb_build_object(p_name, p_on) where id = pg_temp.u(101);
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'lineprice8940-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, role_permissions)
select pg_temp.u(100 + n), 'Kept prices ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(n),
       '{"moneyTab": true, "invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "customerQuotes": true, "salesOrders": true, "services": true, "stockManagement": true, "priceNegotiations": true}',
       'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '4 avenue de Castelnau, 34120 Pézenas', '{}' from generate_series(1, 2) n;
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where vat_regime_confirmed_at is null;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(100 + n), pg_temp.u(n), true, true, 'active', '2026-01-01' from generate_series(1, 2) n;
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;

insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(401), pg_temp.u(101), 'Mugs', 1000, true, 'piece', 'none', true);
insert into public.services (id, workspace_id, name, price_cents, active, stockable) values
  (pg_temp.u(402), pg_temp.u(101), 'Coaching', 10000, true, false);

-- a line of [p_item] (401 goods, 402 a service, null neither) at the price typed or shown, with [p_more] of its keys
create function pg_temp.line(p_item int, p_price text, p_more jsonb default '{}') returns jsonb language sql as $$
  select jsonb_build_object('description', 'Line', 'quantity', '1', 'unit_price', p_price, 'basis', 'gross',
    'supply', case when p_item = 401 then 'goods' else 'general' end, 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62'))
    || case p_item when 401 then jsonb_build_object('item_id', pg_temp.u(401))
                   when 402 then jsonb_build_object('service_id', pg_temp.u(402)) else '{}'::jsonb end
    || p_more
$$;
create function pg_temp.draft(p_order text) returns public.customer_order_revisions language sql as $$
  select * from public.customer_order_revisions where order_id = p_order::uuid and status = 'draft'
$$;
create function pg_temp.quote_draft(p_quote text) returns public.customer_quote_revisions language sql as $$
  select * from public.customer_quote_revisions where quote_id = p_quote::uuid and status = 'draft'
$$;
-- saves [p_lines] on order [p_order] (null: a new one, whose id is answered); the refusal otherwise
create function pg_temp.save(p_order text, p_lines jsonb) returns text language plpgsql as $f$
begin
  return pg_temp.as_user(1, format(
    $s$select public.save_customer_order_draft_v1(%L, %L, %s, %L, pg_temp.today(), null, '', '', %L::jsonb) ->> 'order_id'$s$,
    pg_temp.u(101), p_order, coalesce((pg_temp.draft(p_order)).draft_version::text, 'null'), current_setting('c.id'), p_lines::text));
end $f$;
create function pg_temp.save_quote(p_quote text, p_lines jsonb) returns text language plpgsql as $f$
begin
  return pg_temp.as_user(1, format(
    $s$select public.save_customer_quote_draft_v1(%L, %L, %s, %L, null, null, '', '', '', %L::jsonb) ->> 'quote_id'$s$,
    pg_temp.u(101), p_quote, coalesce((pg_temp.quote_draft(p_quote)).draft_version::text, 'null'), current_setting('c.id'),
    p_lines::text));
end $f$;
-- [p_lines] as price|basis|source|list|percent, in their order
create function pg_temp.shown(p_lines jsonb) returns text language sql as $$
  select string_agg(concat_ws('|', e ->> 'unit_price', e ->> 'basis', e ->> 'price_source', coalesce(e ->> 'list_unit_price', '-'),
                              coalesce(e ->> 'discount_percent', '-')), ' ' order by i)
    from jsonb_array_elements(p_lines) with ordinality t(e, i)
$$;
create function pg_temp.prices(p_order text) returns text language sql as $$ select pg_temp.shown((pg_temp.draft(p_order)).lines) $$;
-- the first draft line of [p_order], with [p_more] over its keys and without [p_less]
create function pg_temp.first(p_order text, p_more jsonb default '{}', p_less text[] default '{}') returns jsonb language sql as $$
  select jsonb_build_array(((pg_temp.draft(p_order)).lines -> 0) - p_less || p_more)
$$;
create function pg_temp.confirm(p_order text) returns text language sql as $$
  select pg_temp.as_user(1, format('select (public.confirm_customer_order_v1(%L, %L, %s, %s) ->> ''replayed'')', pg_temp.u(101), p_order,
    (pg_temp.draft(p_order)).revision, (pg_temp.draft(p_order)).draft_version))
$$;
create function pg_temp.send(p_quote text) returns text language sql as $$
  select pg_temp.as_user(1, format('select (public.send_customer_quote_v1(%L, %L, %s, %s) ->> ''replayed'')', pg_temp.u(101), p_quote,
    (pg_temp.quote_draft(p_quote)).revision, (pg_temp.quote_draft(p_quote)).draft_version))
$$;
-- the price the customer's negotiation agrees for the service from now on
create function pg_temp.agree(p_cents int) returns void language sql as $$
  update public.price_negotiations set items = jsonb_build_object('services', items -> 'services' || jsonb_build_object(pg_temp.u(402)::text, p_cents))
   where member_id = current_setting('c.id')::uuid;
$$;
-- the sources a reader is given for the newest revision of a document's JSON, as source|list|percent
create function pg_temp.read_prices(p_json text) returns text language sql as $$
  select string_agg(concat_ws('|', p ->> 'source', coalesce(p ->> 'list_unit_price', '-'), coalesce(p ->> 'discount_percent', '-')), ' ')
    from jsonb_each(p_json::jsonb -> 'revisions' -> -1 -> 'line_prices') x(k, p)
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

do $setup$ begin
  perform set_config('c.id', pg_temp.customer('Atelier Lumi'), false);
  perform pg_temp.deal('c.id', null, jsonb_build_object(pg_temp.u(401), 850, pg_temp.u(402), 8500));
end $setup$;

-- ── the server's price, not the client's ──
do $a$ begin
  perform set_config('o.a', pg_temp.save(null, jsonb_build_array(pg_temp.line(401, '1',
    '{"price_source": "negotiated_price", "basis": "net", "list_unit_price": "99", "discount_percent": "90"}'))), false);
end $a$;
select is(pg_temp.prices(current_setting('o.a')), '8.5|gross|negotiated_price|10|-', 'a claimed source with a forged price is stored with the server''s');
select is(pg_temp.save(current_setting('o.a'), pg_temp.first(current_setting('o.a'), '{"price_source": "gift"}')),
  'ERR DKQ06 line_1_price_source', 'a word that names no source is refused');

-- ── a typed price ──
do $b$ begin
  perform pg_temp.save(current_setting('o.a'), pg_temp.first(current_setting('o.a'), '{"price_source": "manual", "unit_price": "7"}'));
end $b$;
select is(pg_temp.prices(current_setting('o.a')), '7|gross|manual|-|-', 'a typed price is kept and said to be typed');
do $c$ begin
  perform pg_temp.save(current_setting('o.a'), pg_temp.first(current_setting('o.a'), '{"quantity": "4"}'));
end $c$;
select is(pg_temp.prices(current_setting('o.a')), '7|gross|manual|-|-', 'it stays through the next save and another quantity');
do $d$ begin
  perform pg_temp.save(current_setting('o.a'), pg_temp.first(current_setting('o.a'), '{"price_source": null}'));
end $d$;
select is(pg_temp.prices(current_setting('o.a')), '8.5|gross|negotiated_price|10|-', 'given back, the line has the configured price again');

-- ── an app of the last release ──
do $e$ begin
  perform pg_temp.save(current_setting('o.a'), pg_temp.first(current_setting('o.a'), '{"quantity": "5"}',
    array['price_source', 'list_unit_price', 'discount_percent']));
end $e$;
select is(pg_temp.prices(current_setting('o.a')), '8.5|gross|negotiated_price|10|-', 'a line it did not reprice keeps its stored source');
do $f$ begin
  perform pg_temp.save(current_setting('o.a'), pg_temp.first(current_setting('o.a'), '{"unit_price": "6"}',
    array['price_source', 'list_unit_price', 'discount_percent']));
  perform set_config('o.b', pg_temp.save(null, jsonb_build_array(pg_temp.line(401, '6.5'))), false);
end $f$;
select is(pg_temp.prices(current_setting('o.a')), '6|gross|manual|-|-', 'a price it changed is a typed one');
select is(pg_temp.prices(current_setting('o.b')), '6.5|gross|manual|-|-', 'and so is the price of a line it adds');

-- ── a line without an item ──
do $g$ begin
  perform set_config('o.c', pg_temp.save(null, jsonb_build_array(pg_temp.line(null, '12.345', '{"price_source": "manual"}'))), false);
end $g$;
select is(pg_temp.prices(current_setting('o.c')), '12.345|gross|none|-|-', 'a line without an item has no configured price and keeps the typed one');

-- ── a price that changed before the confirmation ──
do $h$ begin
  perform set_config('o.d', pg_temp.save(null, jsonb_build_array(pg_temp.line(null, '1'), pg_temp.line(402, '1', '{"price_source": "list"}'),
    pg_temp.line(402, '30', '{"price_source": "manual"}'))), false);
  perform pg_temp.agree(9000);
end $h$;
select is(pg_temp.confirm(current_setting('o.d')), 'ERR DKQ13 line_2_unit_price:85:90',
  'the confirmation names the line whose price changed, with both prices, and no typed one');
select is((select status from public.customer_orders where id = current_setting('o.d')::uuid), 'draft', 'and the order stays a draft');
do $i$ begin perform pg_temp.save(current_setting('o.d'), (pg_temp.draft(current_setting('o.d'))).lines); end $i$;
select is(pg_temp.prices(current_setting('o.d')), '1|gross|none|-|- 90|gross|negotiated_price|100|- 30|gross|manual|-|-',
  'saved again, the line has the new price');
select is(pg_temp.confirm(current_setting('o.d')), 'false', 'and the order is confirmed');
select is((select frozen #>> '{totals,total_cents}' from public.customer_order_revisions where order_id = current_setting('o.d')::uuid), '12100',
  'its totals are the lines'' prices, taxes included');
select matches(pg_temp.read_prices(pg_temp.as_user(1, format('select public.customer_order_v1(%L, %L)::text', pg_temp.u(101), current_setting('o.d')))),
  'negotiated_price\|100\|-', 'the confirmed order still says where each price came from');

-- ── a quote, and the order made from it ──
do $j$ begin
  perform set_config('q.a', pg_temp.save_quote(null, jsonb_build_array(pg_temp.line(402, '1', '{"price_source": "list", "quantity": "2"}'),
    pg_temp.line(null, '3'))), false);
end $j$;
select is(pg_temp.shown((pg_temp.quote_draft(current_setting('q.a'))).lines), '90|gross|negotiated_price|100|- 3|gross|none|-|-',
  'a quote''s lines are priced as an order''s');
do $k$ begin perform pg_temp.agree(9500); end $k$;
select is(pg_temp.send(current_setting('q.a')), 'ERR DKQ13 line_1_unit_price:90:95', 'a quote is not sent with a price that changed');
do $l$ begin perform pg_temp.save_quote(current_setting('q.a'), (pg_temp.quote_draft(current_setting('q.a'))).lines); end $l$;
select is(pg_temp.send(current_setting('q.a')), 'false', 'saved again, it is sent');
select matches(pg_temp.read_prices(pg_temp.as_user(1, format('select public.customer_quote_v1(%L, %L)::text', pg_temp.u(101), current_setting('q.a')))),
  'negotiated_price\|100\|-', 'the sent quote still says where its price came from');
do $m$ begin
  perform pg_temp.as_user(1, format($s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', pg_temp.today(), 'email', 'mail')::text$s$,
    pg_temp.u(101), current_setting('q.a')));
  perform set_config('o.q', pg_temp.as_user(1, format($s$select public.create_order_from_quote_v1(%L, %L) ->> 'order_id'$s$,
    pg_temp.u(101), current_setting('q.a'))), false);
  perform pg_temp.agree(9900);
end $m$;
select is(pg_temp.prices(current_setting('o.q')), '95|gross|negotiated_price|100|- 3|gross|none|-|-', 'the order made from it keeps the prices and their sources');
do $n$ begin
  perform pg_temp.save(current_setting('o.q'), (select jsonb_agg((e - 'line_no') || case when e ? 'service_id' then '{"quantity": "3"}'::jsonb else '{}'::jsonb end order by i desc)
    from jsonb_array_elements((pg_temp.draft(current_setting('o.q'))).lines) with ordinality t(e, i)));
end $n$;
select is(pg_temp.prices(current_setting('o.q')), '3|gross|none|-|- 95|gross|negotiated_price|100|-',
  'the price the customer accepted stays through another quantity and another order of the lines');
select is(pg_temp.confirm(current_setting('o.q')), 'false', 'and the order is confirmed at it, whatever is agreed since');
do $o$ begin
  perform pg_temp.as_user(1, format('select public.amend_customer_order_v1(%L, %L)::text', pg_temp.u(101), current_setting('o.q')));
  perform pg_temp.save(current_setting('o.q'), (select jsonb_agg(case when e ? 'service_id' then e || '{"unit_price": "99"}' else e end order by i)
    from jsonb_array_elements((pg_temp.draft(current_setting('o.q'))).lines) with ordinality t(e, i)));
end $o$;
select is(pg_temp.prices(current_setting('o.q')), '3|gross|none|-|- 99|gross|negotiated_price|100|-',
  'a line that no longer shows the accepted price takes the configured one');

-- ── an amendment keeps the confirmed prices ──
insert into public.services (id, workspace_id, name, price_cents, active, stockable) values
  (pg_temp.u(403), pg_temp.u(101), 'Workshop', 20000, true, false);
-- the draft of [p_order] saved with [p_more] laid over its lines by position (1 first), and the lines [p_new] added
create function pg_temp.resave(p_order text, p_more jsonb default '{}', p_new jsonb default '[]') returns text language sql as $$
  select pg_temp.save(p_order, (select jsonb_agg(e || coalesce(p_more -> i::text, '{}'::jsonb) order by i)
    from jsonb_array_elements((pg_temp.draft(p_order)).lines) with ordinality t(e, i)) || p_new)
$$;
create function pg_temp.amend(p_order text) returns text language sql as $$
  select pg_temp.as_user(1, format('select public.amend_customer_order_v1(%L, %L)::text', pg_temp.u(101), p_order))
$$;
-- how many lines of the draft of [p_order] its reader is told keep an accepted price
create function pg_temp.accepted(p_order text) returns int language sql as $$
  select jsonb_array_length(pg_temp.as_user(1, format('select public.customer_order_v1(%L, %L)::text', pg_temp.u(101), p_order))::jsonb
    -> 'revisions' -> -1 -> 'accepted_lines')
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
do $r$ begin
  perform pg_temp.agree(8500);
  perform set_config('o.r', pg_temp.save(null, jsonb_build_array(pg_temp.line(402, '1', '{"price_source": "list"}'),
    pg_temp.line(402, '1', '{"price_source": "list"}'), pg_temp.line(402, '30', '{"price_source": "manual"}'))), false);
end $r$;
select is(pg_temp.accepted(current_setting('o.r')), 0, 'no price of a draft never confirmed is an accepted one');
do $s$ begin
  perform pg_temp.confirm(current_setting('o.r'));
  perform pg_temp.amend(current_setting('o.r'));
  perform pg_temp.agree(9000);
  perform pg_temp.resave(current_setting('o.r'), '{"1": {"quantity": "7", "description": "Coaching, more of it"}}',
    jsonb_build_array(pg_temp.line(402, '1', '{"price_source": "list"}')));
end $s$;
select is(pg_temp.prices(current_setting('o.r')),
  '85|gross|negotiated_price|100|- 85|gross|negotiated_price|100|- 30|gross|manual|-|- 90|gross|negotiated_price|100|-',
  'amended, each line keeps its confirmed price and source, and the new line has the price of the day');
select is(pg_temp.accepted(current_setting('o.r')), 2, 'and the reader is told which lines keep theirs');

-- an app of the last release says nothing of the source: its lines keep their prices too
do $t$ begin
  perform pg_temp.save(current_setting('o.r'), (select jsonb_agg(e - array['price_source', 'list_unit_price', 'discount_percent'] order by i)
    from jsonb_array_elements((pg_temp.draft(current_setting('o.r'))).lines) with ordinality t(e, i)));
end $t$;
select is(pg_temp.prices(current_setting('o.r')),
  '85|gross|negotiated_price|100|- 85|gross|negotiated_price|100|- 30|gross|manual|-|- 90|gross|negotiated_price|100|-',
  'saved by an app that does not know the source, every price stays');

-- the configured price asked for on line 2: the editor sends the price it was given
do $u$ begin perform pg_temp.resave(current_setting('o.r'), '{"2": {"unit_price": "90"}}'); end $u$;
select is(pg_temp.accepted(current_setting('o.r')), 1, 'a line priced again is no longer a kept one');
do $v$ begin perform pg_temp.resave(current_setting('o.r'), '{"2": {"quantity": "3"}}'); end $v$;
select is(pg_temp.prices(current_setting('o.r')),
  '85|gross|negotiated_price|100|- 90|gross|negotiated_price|100|- 30|gross|manual|-|- 90|gross|negotiated_price|100|-',
  'it has the price of the day, and a further save does not bring the confirmed one back');
do $w$ begin perform pg_temp.resave(current_setting('o.r'), '{"2": {"unit_price": "85"}}'); end $w$;
select is(pg_temp.prices(current_setting('o.r')),
  '85|gross|negotiated_price|100|- 90|gross|negotiated_price|100|- 30|gross|manual|-|- 90|gross|negotiated_price|100|-',
  'nor does a save that claims the confirmed price for it');

-- a line that is priced by the day is still checked, a kept one is not
do $x$ begin perform pg_temp.agree(9200); end $x$;
select is(pg_temp.confirm(current_setting('o.r')), 'ERR DKQ13 line_2_unit_price:90:92,line_4_unit_price:90:92',
  'the confirmation names the lines priced by the day, not the kept one');
do $y$ begin perform pg_temp.resave(current_setting('o.r')); end $y$;
select is(pg_temp.confirm(current_setting('o.r')), 'false', 'saved again, the amendment is confirmed');
select is((select pg_temp.shown(lines) from public.customer_order_revisions
            where order_id = current_setting('o.r')::uuid and status = 'confirmed' and superseded_at is null),
  '85|gross|negotiated_price|100|- 92|gross|negotiated_price|100|- 30|gross|manual|-|- 92|gross|negotiated_price|100|-',
  'with the kept price beside the new ones');

-- the next amendment compares with the revision in force, and another unit or item is another line
do $z$ begin
  perform pg_temp.amend(current_setting('o.r'));
  perform pg_temp.agree(9500);
  perform pg_temp.resave(current_setting('o.r'), jsonb_build_object(
    '1', '{"unit": {"code": "hour", "label": "h", "un_ece_code": "HUR"}}'::jsonb,
    '4', jsonb_build_object('service_id', pg_temp.u(403))));
end $z$;
select is(pg_temp.prices(current_setting('o.r')),
  '95|gross|negotiated_price|100|- 92|gross|negotiated_price|100|- 30|gross|manual|-|- 200|gross|list|200|-',
  'another unit or another item takes the price of the day, the other line its last confirmed one');
-- a price claimed as confirmed: on a new line, on a line under a made-up identity, and on a kept line with a forged price
do $a1$ begin
  perform pg_temp.resave(current_setting('o.r'), '{"2": {"unit_price": "1"}}', jsonb_build_array(
    pg_temp.line(402, '92', '{"price_source": "negotiated_price"}'),
    pg_temp.line(402, '92', jsonb_build_object('price_source', 'negotiated_price', 'line_id', pg_temp.u(990)))));
end $a1$;
select is(pg_temp.prices(current_setting('o.r')),
  '95|gross|negotiated_price|100|- 95|gross|negotiated_price|100|- 30|gross|manual|-|- 200|gross|list|200|- '
  || '95|gross|negotiated_price|100|- 95|gross|negotiated_price|100|-',
  'a forged keep is overwritten with the price of the day');
-- a line taken out of the amendment and sent again under its old identity is a new line
do $b1$
declare
  v_first jsonb;
begin
  perform pg_temp.as_user(1, format('select public.discard_customer_order_draft_v1(%L, %L)::text', pg_temp.u(101), current_setting('o.r')));
  perform pg_temp.amend(current_setting('o.r'));
  v_first := (pg_temp.draft(current_setting('o.r'))).lines -> 0;
  perform pg_temp.save(current_setting('o.r'), (pg_temp.draft(current_setting('o.r'))).lines - 0);
  perform pg_temp.save(current_setting('o.r'), jsonb_build_array(v_first - 'line_no'));
end $b1$;
select is(pg_temp.prices(current_setting('o.r')), '95|gross|negotiated_price|100|-', 'a line removed and sent again is a new one');
select is(pg_temp.accepted(current_setting('o.r')), 0, 'and keeps nothing');

-- ── the first day of the agreement, a key of the line as the others ──
-- the first days the reader is given for the newest revision of [p_order], one per line
create function pg_temp.since(p_order text) returns text language sql as $$
  select string_agg(coalesce(p ->> 'agreed_from', '-'), ' ')
    from jsonb_each(pg_temp.as_user(1, format('select public.customer_order_v1(%L, %L)::text', pg_temp.u(101), p_order))::jsonb
      -> 'revisions' -> -1 -> 'line_prices') x(k, p)
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
do $since$ begin
  perform set_config('o.k', pg_temp.save(null, jsonb_build_array(pg_temp.line(402, '1',
    '{"price_source": "negotiated_price", "agreed_from": "2000-01-01"}'))), false);
end $since$;
select is(pg_temp.since(current_setting('o.k')), (pg_temp.today() - 30)::text, 'the server writes the first day, not the client');
select is(pg_temp.confirm(current_setting('o.k')), 'false', 'fixture: the order is confirmed');
do $moved$ begin
  update public.price_negotiations set valid_from = pg_temp.today() - 10 where member_id = current_setting('c.id')::uuid;
  perform pg_temp.amend(current_setting('o.k'));
  perform pg_temp.resave(current_setting('o.k'), '{"1": {"quantity": "2"}}');
end $moved$;
select is(pg_temp.since(current_setting('o.k')), (pg_temp.today() - 30)::text, 'a kept price keeps the day of the agreement it came from');
do $typed$ begin perform pg_temp.resave(current_setting('o.k'), '{"1": {"unit_price": "70", "price_source": "manual"}}'); end $typed$;
select is(pg_temp.since(current_setting('o.k')), '-', 'a typed price names none');

-- ── negotiations off ──
do $p$ begin
  perform pg_temp.flag('priceNegotiations', false);
  perform set_config('o.e', pg_temp.save(null, jsonb_build_array(pg_temp.line(402, '1', '{"price_source": "negotiated_price"}'))), false);
end $p$;
select is(pg_temp.prices(current_setting('o.e')), '100|gross|list|100|-', 'with negotiations off the list price is applied');

-- ── twelve at 45.00 net on an accepted quote, the list then at 50.00 net, the lines reordered ──
-- catalogue prices include the tax: 54.00 and 60.00 at 20 %
insert into public.services (id, workspace_id, name, price_cents, active, stockable) values
  (pg_temp.u(404), pg_temp.u(101), 'Prints', 5400, true, false);
create function pg_temp.prints() returns jsonb language sql as $$
  select pg_temp.line(null, '1', jsonb_build_object('service_id', pg_temp.u(404), 'quantity', '12', 'price_source', 'list'))
$$;
-- the order made from a new quote of [p_lines], sent and accepted before [p_then] ran
create function pg_temp.converted(p_lines jsonb, p_then text) returns text language plpgsql as $f$
declare v_quote text;
begin
  v_quote := pg_temp.save_quote(null, p_lines);
  perform pg_temp.send(v_quote);
  perform pg_temp.as_user(1, format($s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', pg_temp.today(), 'email', 'mail')::text$s$,
    pg_temp.u(101), v_quote));
  execute p_then;
  return pg_temp.as_user(1, format($s$select public.create_order_from_quote_v1(%L, %L) ->> 'order_id'$s$, pg_temp.u(101), v_quote));
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;
do $twelve$ begin
  perform set_config('o.p', pg_temp.converted(jsonb_build_array(pg_temp.prints(), pg_temp.line(null, '6')),
    format('update public.services set price_cents = 6000 where id = %L', pg_temp.u(404))), false);
  perform pg_temp.save(current_setting('o.p'), (select jsonb_agg(e - 'line_no' order by i desc)
    from jsonb_array_elements((pg_temp.draft(current_setting('o.p'))).lines) with ordinality t(e, i)));
end $twelve$;
select is(pg_temp.prices(current_setting('o.p')), '6|gross|none|-|- 54|gross|list|54|-', 'the quoted price stays, whatever the list says since');
select is(pg_temp.confirm(current_setting('o.p')), 'false', 'the order is confirmed at it');
select is((select frozen #>> '{lines,1,commercial,amounts,net_minor}' from public.customer_order_revisions
            where order_id = current_setting('o.p')::uuid and status = 'confirmed'), '54000', 'twelve at 45.00 make 540.00 net');

-- ── the currency the draft ends up in ──
-- the business's currency changed by its owner as the app changes it
create function pg_temp.business_currency(p_code text) returns text language sql as $$
  select pg_temp.as_user(1, format('update public.workspaces set currency_code = %L where id = %L returning currency_code', p_code, pg_temp.u(101)))
$$;
-- saves [p_lines] on order [p_order] with the header currency [p_code]; the order's id, or the refusal
create function pg_temp.save_in(p_order text, p_lines jsonb, p_code text) returns text language plpgsql as $f$
begin
  return pg_temp.as_user(1, format(
    $s$select public.save_customer_order_draft_v1(%L, %L, %s, %L, pg_temp.today(), null, '', '', %L::jsonb, %L::jsonb) ->> 'order_id'$s$,
    pg_temp.u(101), p_order, coalesce((pg_temp.draft(p_order)).draft_version::text, 'null'), current_setting('c.id'), p_lines::text,
    jsonb_build_object('currency', p_code)));
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;
do $before$ begin
  -- a draft never confirmed, a confirmed order, and an order made from a quote accepted in euros
  perform set_config('o.f', pg_temp.save(null, jsonb_build_array(pg_temp.line(402, '1', '{"price_source": "list"}'))), false);
  perform set_config('o.g', pg_temp.save(null, jsonb_build_array(pg_temp.line(402, '1', '{"price_source": "list"}'))), false);
  perform pg_temp.confirm(current_setting('o.g'));
  perform set_config('o.h', pg_temp.converted(jsonb_build_array(pg_temp.line(402, '1', '{"price_source": "list"}')), 'select 1'), false);
end $before$;
select is(pg_temp.accepted(current_setting('o.h')), 1, 'fixture: the order made from the quote keeps its price in euros');
select is(pg_temp.business_currency('CHF'), 'CHF', 'fixture: the business changes its currency');
do $price$ begin update public.services set price_cents = 12000 where id = pg_temp.u(402); end $price$;
do $draft$ begin
  perform pg_temp.save_in(current_setting('o.f'), (pg_temp.draft(current_setting('o.f'))).lines, 'EUR');
  perform set_config('o.n', pg_temp.save_in(null, jsonb_build_array(pg_temp.line(402, '1', '{"price_source": "list"}')), 'USD'), false);
end $draft$;
select is(pg_temp.prices(current_setting('o.f')), '120|gross|list|120|-',
  'a draft that follows the business into its new currency is priced in it, whatever currency was sent');
select is(pg_temp.prices(current_setting('o.n')), '120|gross|list|120|-', 'and so is a new order that names another one');
do $quoted$ begin
  perform pg_temp.save_in(current_setting('o.h'), (pg_temp.draft(current_setting('o.h'))).lines, 'EUR');
end $quoted$;
select is(pg_temp.prices(current_setting('o.h')), '120|gross|list|120|-', 'a price accepted in euros is no price in francs');
select is(pg_temp.accepted(current_setting('o.h')), 0, 'and the reader is told of no accepted one');
do $amended$ begin
  perform pg_temp.amend(current_setting('o.g'));
  perform pg_temp.save_in(current_setting('o.g'), (pg_temp.draft(current_setting('o.g'))).lines
    || jsonb_build_array(pg_temp.line(402, '7', '{"price_source": "list"}')), 'EUR');
end $amended$;
select is(pg_temp.prices(current_setting('o.g')), '100|gross|list|100|- 7|gross|none|-|-',
  'an amendment stays in the currency it was confirmed in: its price is kept, and a new line has none configured');
select is(pg_temp.accepted(current_setting('o.g')), 1, 'the kept one is the only accepted price');

select * from finish();
rollback;
