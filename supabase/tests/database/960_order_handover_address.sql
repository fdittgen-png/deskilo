-- SPDX-License-Identifier: AGPL-3.0-or-later
-- How the goods of a quote and of an order change hands, and where they go (1291): what a new document takes, the address
-- as it stood when it was taken, a confirmation in 'delivered' that needs one, the warning about a delivery to another
-- country with the VAT as it was, and a quote that gives both to its order. Rolled back.
begin;
select plan(41);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009600' || lpad(n::text, 4, '0'))::uuid;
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
select pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'handover1@example.test', '', now(), now(), now();
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Handover', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
       '{"invoicing": true, "standaloneInvoicing": true, "customerQuotes": true, "services": true, "stockManagement": true,
         "goodsDelivery": true, "billingCustomers": true, "salesOrders": true, "configurableSettings": true,
         "oneTimeCustomers": true}', '{}',
       'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '4 avenue de Castelnau, 34120 Pézenas');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01');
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
create function pg_temp.goods() returns jsonb language sql as $$
  select jsonb_build_array(jsonb_build_object('description', 'Mugs', 'quantity', '3', 'unit_price', '10', 'basis', 'net',
    'supply', 'goods', 'item_id', pg_temp.u(401), 'base_quantity', '1',
    'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62')))
$$;
-- saves a draft of [p_order] (null: a new one) for the customer [p_customer]; the server's answer
create function pg_temp.save(p_order text, p_customer text, p_header jsonb default null) returns text language sql as $$
  select pg_temp.run_as(1, format(
    $s$select public.save_customer_order_draft_v1(%L, %L, %L, %L, null, null, '', '', %L::jsonb, %L::jsonb)::text$s$,
    pg_temp.u(101), p_order,
    (select r.draft_version from public.customer_order_revisions r where r.order_id = p_order::uuid and r.status = 'draft'),
    current_setting(p_customer), pg_temp.goods(), p_header))
$$;
-- a new draft order; its id
create function pg_temp.order_of(p_customer text, p_header jsonb default null) returns text language plpgsql as $f$
declare v text := pg_temp.save(null, p_customer, p_header);
begin
  if v not like '{%' then raise exception 'the order was refused: %', v; end if;
  return v::jsonb ->> 'order_id';
end $f$;
-- somebody says that the home VAT is right for the goods of an order that go to [p_to]
create function pg_temp.home_vat_said(p_order text, p_to text) returns void language plpgsql as $f$
begin
  perform pg_temp.must(1, format('select public.record_goods_home_vat_v1(%L, ''order'', %L, ''FR'', %L, ''business'', ''asked at the tax office'')::text',
    pg_temp.u(101), p_order, p_to));
end $f$;
-- 'ok', or the refusal
create function pg_temp.confirm(p_order text) returns text language sql as $$
  select case when v like '{%' then 'ok' else v end
    from (select pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, %s, %s)::text', pg_temp.u(101),
                 p_order, r.revision, r.draft_version)) v
            from public.customer_order_revisions r where r.order_id = p_order::uuid and r.status = 'draft') x
$$;
-- the newest revision of a quote or an order as the server answers it
create function pg_temp.newest(p_kind text, p_id text) returns jsonb language sql as $$
  select r from jsonb_array_elements(pg_temp.must(1, format('select public.customer_%s_v1(%L, %L)::text', p_kind,
                                                            pg_temp.u(101), p_id))::jsonb -> 'revisions') r
   order by (r ->> 'revision')::int desc limit 1
$$;
-- how the goods change hands and where they go: mode, where the address is from, recipient, street, country
create function pg_temp.told(p_revision jsonb) returns text language sql immutable as $$
  select concat_ws('|', coalesce(p_revision #>> '{header,delivery_mode}', 'unsaid'), coalesce(d ->> 'source', 'none'),
                   d ->> 'recipient', d ->> 'street', d ->> 'country_code')
    from (select p_revision #> '{header,addresses,delivery}' as d) x
$$;
-- the business's own way of handing over; a refusal stops the file
create function pg_temp.business(p_mode text) returns void language plpgsql as $f$
begin
  perform pg_temp.must(1, format('select public.set_setting(%L, ''sales.default_delivery_mode'', %L::jsonb, ''handover test'')::text',
    pg_temp.u(101), to_jsonb(p_mode)));
end $f$;
create function pg_temp.saved(p_address text) returns jsonb language sql as $$
  select jsonb_build_object('delivery_mode', 'delivered', 'addresses',
    jsonb_build_object('delivery', jsonb_build_object('source', 'saved', 'address_id', current_setting(p_address))))
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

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
    jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(401), 'quantity', '9', 'from', pg_temp.place('supplier'),
                                         'to', pg_temp.main())), 'receipt'));
  perform pg_temp.customer('c.home', 'Home SARL', '1 rue du Port', 'business');
  perform pg_temp.customer('c.depot', 'Depot SARL', '2 rue du Port', 'business');
  perform pg_temp.customer('c.bare', 'Lea Bare', null, 'consumer');
  perform pg_temp.address('a.berlin', 701, 'c.depot', '{"label": "Berlin", "recipient": "Lager Nord", "street": "Hafenweg 3",
    "postal_code": "10115", "city": "Berlin", "country_code": "DE", "default_for_delivery": true}');
  perform pg_temp.address('a.shed', 702, 'c.depot', '{"label": "Shed", "recipient": "Shed", "street": "9 quai Vieux",
    "postal_code": "34200", "city": "Sete", "country_code": "FR"}');
  perform pg_temp.address('a.old', 703, 'c.home', '{"label": "Old", "street": "8 rue Vieille", "city": "Sete", "country_code": "FR"}');
  perform pg_temp.must(1, format('select public.archive_customer_address_v1(%L, %L, %L, true, 1)::text',
    pg_temp.u(101), pg_temp.u(704), current_setting('a.old')));
end $fixture$;

-- ── what a new document takes ──
select set_config('o.home', pg_temp.order_of('c.home'), false);
select is(pg_temp.told(pg_temp.newest('order', current_setting('o.home'))), 'delivered|customer|Home SARL|1 rue du Port|FR',
  'a new order is delivered to the customer''s own address');
select set_config('o.depot', pg_temp.order_of('c.depot'), false);
select is(pg_temp.told(pg_temp.newest('order', current_setting('o.depot'))), 'delivered|saved|Lager Nord|Hafenweg 3|DE',
  'and to the customer''s default delivery address when it has one');
select is(pg_temp.newest('order', current_setting('o.depot')) #>> '{header,addresses,invoice,street}', '2 rue du Port',
  'with the customer''s own address beside it');
select is(pg_temp.told(pg_temp.newest('order', pg_temp.order_of('c.depot', '{"order_type": "retail"}'))), 'counter|none',
  'a retail order is handed over at the counter and stores no address');
select is(pg_temp.told(pg_temp.newest('order', pg_temp.order_of('c.home', '{"delivery_mode": null}'))), 'unsaid|none',
  'a new order that names no way on purpose has none');
select is(public.document_handover_defaults(pg_temp.u(101), 'return'), '{}'::jsonb, 'a return order takes no way of handing over');
do $s$ begin perform pg_temp.business('pickup'); end $s$;
select is(pg_temp.told(pg_temp.newest('order', pg_temp.order_of('c.depot'))), 'pickup|none',
  'a business that lets its customers collect: a new order is a pick-up and stores no address');
do $s$ begin perform pg_temp.business('delivered'); end $s$;
select ok(pg_temp.run_as(1, format('select public.set_setting(%L, ''sales.default_delivery_mode'', ''"drone"''::jsonb, ''test'')::text',
  pg_temp.u(101))) like 'ERR %', 'the business''s way is one of the four');
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": false}' where id = pg_temp.u(101);
select is(pg_temp.told(pg_temp.newest('order', pg_temp.order_of('c.home'))), 'unsaid|none',
  'without deliveries a new order says nothing of them');
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": true}' where id = pg_temp.u(101);

-- ── a confirmation needs an address in delivered only ──
select set_config('o.bare', pg_temp.order_of('c.bare'), false);
select is(pg_temp.told(pg_temp.newest('order', current_setting('o.bare'))), 'delivered|none', 'a customer without an address gives none');
select is(pg_temp.confirm(current_setting('o.bare')), 'ERR DKQ15 delivery_address', 'goods to deliver need an address');
select is(pg_temp.confirm(pg_temp.order_of('c.bare', jsonb_build_object('delivery_mode', m.word))), 'ok',
  'no address is needed when the way is ' || coalesce(m.word, 'not said'))
  from (values (1, 'as_is'), (2, 'counter'), (3, 'pickup'), (4, null)) m (n, word) order by m.n;
select is(public.document_delivery_address_missing('{"delivery_mode": "delivered"}', '[{"supply": "general"}]'), false,
  'nor when the order holds no goods');
do $s$ begin
  perform pg_temp.must(1, format('select public.billing_party_save_v1(%L, %L, %L::jsonb)::text', pg_temp.u(101),
    current_setting('c.bare'), pg_temp.party('Lea Bare', '5 rue Neuve')));
end $s$;
select is(left(pg_temp.save(current_setting('o.bare'), 'c.bare'), 1), '{', 'fixture: the draft is saved again');
select is(pg_temp.confirm(current_setting('o.bare')), 'ok', 'a draft without an address takes the one the customer has by then');

-- ── what a header may say ──
select is(pg_temp.save(null, 'c.home', '{"delivery_mode": "drone"}'), 'ERR DKQ06 delivery_mode', 'an unknown way is refused');
select is(pg_temp.save(null, 'c.home', '{"delivery_mode": "delivered", "addresses": {"delivery": {"source": "customer", "street": "1 Forged"}}}'),
  'ERR DKQ06 addresses', 'an address is chosen, never written into the document');
select is(pg_temp.told(pg_temp.newest('order', pg_temp.order_of('c.home', '{"delivery_mode": "delivered", "addresses":
    {"invoice": {"street": "1 Forged"}, "delivery": {"source": "customer", "street": "1 Forged"}}}'))),
  'delivered|customer|Home SARL|1 rue du Port|FR', 'and one sent as though the server had answered it is not taken');
select is(pg_temp.save(null, 'c.home', pg_temp.saved('a.berlin')), 'ERR DKQ06 delivery_address', 'another customer''s address is refused');
select is(pg_temp.save(null, 'c.home', pg_temp.saved('a.old')), 'ERR DKQ06 delivery_address', 'an archived address is refused');

-- ── the address stays as it was taken ──
do $$ begin perform pg_temp.home_vat_said(current_setting('o.depot'), 'DE'); end $$;
select is(pg_temp.confirm(current_setting('o.depot')), 'ok', 'fixture: the order to Berlin is confirmed');
do $edit$ begin
  perform pg_temp.must(1, format('select public.save_customer_address_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(705),
    current_setting('c.depot'), jsonb_build_object('id', current_setting('a.berlin'), 'revision', '1', 'street', 'Neuer Weg 7')));
  perform pg_temp.must(1, format('select public.billing_party_save_v1(%L, %L, %L::jsonb)::text', pg_temp.u(101),
    current_setting('c.depot'), pg_temp.party('Depot SARL', '77 rue Autre')));
end $edit$;
select is((select concat_ws('|', r.frozen #>> '{header,addresses,delivery,street}', r.frozen #>> '{header,addresses,invoice,street}')
             from public.customer_order_revisions r where r.order_id = current_setting('o.depot')::uuid and r.revision = 1),
  'Hafenweg 3|2 rue du Port', 'the confirmed order keeps both addresses after the customer''s changed');
do $amend$ begin
  perform pg_temp.must(1, format('select public.amend_customer_order_v1(%L, %L)::text', pg_temp.u(101), current_setting('o.depot')));
end $amend$;
select is(left(pg_temp.save(current_setting('o.depot'), 'c.depot',
  pg_temp.newest('order', current_setting('o.depot')) -> 'header'), 1), '{', 'a save may send the header back as it was answered');
select is(pg_temp.told(pg_temp.newest('order', current_setting('o.depot'))), 'delivered|saved|Lager Nord|Hafenweg 3|DE',
  'an amendment keeps the address while nobody chooses another');
select is(left(pg_temp.save(current_setting('o.depot'), 'c.depot', pg_temp.saved('a.berlin')), 1), '{', 'fixture: the address is chosen again');
select is(pg_temp.told(pg_temp.newest('order', current_setting('o.depot'))), 'delivered|saved|Lager Nord|Neuer Weg 7|DE',
  'chosen again it is taken as it stands now');
select is(left(pg_temp.save(current_setting('o.depot'), 'c.depot', '{"delivery_mode": "pickup"}'), 1), '{', 'fixture: the way becomes a pick-up');
select is(pg_temp.newest('order', current_setting('o.depot')) #> '{header,addresses}', null, 'and the address goes');

-- ── another country, the same VAT ──
select set_config('o.abroad', pg_temp.order_of('c.depot', pg_temp.saved('a.berlin')), false);
select set_config('o.near', pg_temp.order_of('c.depot', pg_temp.saved('a.shed')), false);
do $$ begin perform pg_temp.home_vat_said(current_setting('o.abroad'), 'DE'); end $$;
select is(pg_temp.confirm(current_setting('o.abroad')) || pg_temp.confirm(current_setting('o.near')), 'okok', 'fixture: both are confirmed');
select is((pg_temp.newest('order', current_setting('o.abroad')) ->> 'tax_place_warning') || '|'
            || (pg_temp.newest('order', current_setting('o.near')) ->> 'tax_place_warning'), 'true|false',
  'a delivery to another country than the customer''s carries a warning, one at home none');
select is(pg_temp.newest('order', current_setting('o.abroad')) -> 'totals', pg_temp.newest('order', current_setting('o.near')) -> 'totals',
  'and its totals are those of the same order at home');

-- with deliveries off the invoice takes the mugs out itself, so nothing has to be delivered first
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": false}' where id = pg_temp.u(101);
do $invoice$
declare v_draft text;
begin
  v_draft := pg_temp.must(1, format('select public.prepare_order_invoice_v1(%L, %L, pg_temp.today(), pg_temp.today() + 30)::text',
    pg_temp.u(101), current_setting('o.abroad')))::jsonb ->> 'draft_revision';
  perform pg_temp.must(1, format('select public.invoice_customer_order_v1(%L, %L, %s, %L)::text', pg_temp.u(101),
    current_setting('o.abroad'), v_draft, pg_temp.u(708)));
end $invoice$;
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": true}' where id = pg_temp.u(101);
select is((select concat_ws('|', i.parties #>> '{buyer,street}', i.parties #>> '{buyer,country}')
             from public.customer_order_invoicings x join public.invoices i on i.id = x.invoice_id
            where x.order_id = current_setting('o.abroad')::uuid), '77 rue Autre|FR',
  'the invoice names the customer''s own address, not the one the goods went to');

-- ── a quote gives both to its order ──
create function pg_temp.quote(p_header jsonb) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.must(1, format($s$select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, '', '', '', %L::jsonb, %L::jsonb)::text$s$,
    pg_temp.u(101), current_setting('c.depot'), pg_temp.goods(), p_header))::jsonb ->> 'quote_id';
  return v;
end $f$;
create function pg_temp.ordered(p_quote text) returns text language plpgsql as $f$
begin
  perform pg_temp.must(1, format('select public.send_customer_quote_v1(%L, %L, 1, 1)::text', pg_temp.u(101), p_quote));
  perform pg_temp.must(1, format($s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', %L, 'email', 'mail')::text$s$,
    pg_temp.u(101), p_quote, pg_temp.today()));
  return pg_temp.must(1, format('select public.create_order_from_quote_v1(%L, %L)::text', pg_temp.u(101), p_quote))::jsonb ->> 'order_id';
end $f$;
select set_config('q.shed', pg_temp.quote(pg_temp.saved('a.shed')), false);
select set_config('q.plain', pg_temp.quote(null), false);
select is(pg_temp.told(pg_temp.newest('quote', current_setting('q.plain'))) || '|'
            || (pg_temp.newest('quote', current_setting('q.plain')) ->> 'tax_place_warning'),
  'delivered|saved|Lager Nord|Neuer Weg 7|DE|true', 'a new quote takes the same defaults, and warns of the other country');
do $edit$ begin
  perform pg_temp.must(1, format('select public.save_customer_address_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(706),
    current_setting('c.depot'), jsonb_build_object('id', current_setting('a.shed'), 'revision', '1', 'street', '1 quai Neuf')));
end $edit$;
select is(pg_temp.told(pg_temp.newest('order', pg_temp.ordered(current_setting('q.shed')))), 'delivered|saved|Shed|9 quai Vieux|FR',
  'the order of a quote goes where the quote said, as it said it');
select is(pg_temp.told(pg_temp.newest('order', pg_temp.ordered(pg_temp.quote('{"delivery_mode": "counter"}')))), 'counter|none',
  'and changes hands the way the quote said');

-- ── a revision from before ──
update public.customer_order_revisions set header = header - 'delivery_mode' - 'addresses'
 where order_id = current_setting('o.home')::uuid;
select is(pg_temp.told(pg_temp.newest('order', current_setting('o.home'))) || '|' || pg_temp.confirm(current_setting('o.home')),
  'unsaid|none|ok', 'a revision from before says nothing, and is confirmed as it was');

-- ── the party typed with a one-time customer's order ──
create function pg_temp.one_time(p_order text, p_version int, p_street text) returns jsonb language sql as $$
  select pg_temp.must(1, format(
    $s$select public.save_customer_order_draft_v1(%L, %L, %L, null, null, null, '', '', %L::jsonb, null, %L::jsonb, %L)::text$s$,
    pg_temp.u(101), p_order, p_version, pg_temp.goods(), pg_temp.party('Once SARL', p_street), pg_temp.u(707)))::jsonb
$$;
select set_config('o.once', pg_temp.one_time(null, null, '1 rue Seule') ->> 'order_id', false);
do $s$ begin perform pg_temp.one_time(current_setting('o.once'), 1, '2 rue Seule'); end $s$;
select is(pg_temp.told(pg_temp.newest('order', current_setting('o.once'))), 'delivered|customer|Once SARL|2 rue Seule|FR',
  'the address of a one-time customer follows its party while the draft is edited');

select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace
             and p.proname in ('document_handover_clean', 'document_handover_defaults', 'document_addresses_set',
                               'document_delivery_address_missing', 'document_tax_place_warning')
             and (has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('anon', p.oid, 'execute'))), 0,
  'no app calls the inner functions');

select * from finish();
rollback;
