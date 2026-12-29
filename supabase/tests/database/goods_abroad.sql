-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Goods sent abroad are said early and never guessed (1480): what can be said of a line by the customer's country, the way the
-- goods take and who sends them; an order of a customer at home that is delivered abroad waits for a person who says that the
-- home VAT is right; a customer without a country is asked for one; the invoice keeps who said so. Rolled back.
begin;
select plan(99);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-0000a1b0' || lpad(n::text, 4, '0'))::uuid;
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
       'goodsabroad1@example.test', '', now(), now(), now();
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
values (pg_temp.u(101), 'Abroad', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
       '{"invoicing": true, "standaloneInvoicing": true, "customerQuotes": true, "locations": true, "services": true, "stockManagement": true,
         "goodsDelivery": true, "billingCustomers": true, "salesOrders": true, "configurableSettings": true,
         "oneTimeCustomers": true, "invoiceCreditNotes": true}', '{}',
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


-- ── the table; the twin in the app reads the rows between the two marks ──
create temp table goods_abroad_case (no int, customer text, treatment text, seller text, goes_from text, goes_to text, sender text, answer text, label text);
insert into goods_abroad_case values
-- BEGIN GOODS ABROAD CASES (number, customer's country, treatment, seller's country, from, to, who sends as somebody said, answer, why)
  (1, 'FR', 'auto', 'FR', 'FR', 'FR', '', 'ok', 'at home nothing is asked'),
  (2, 'FR', 'auto', 'FR', 'FR', 'DE', '', 'home_vat', 'goods for a customer at home that go abroad wait for a person'),
  (3, 'FR', 'auto', 'FR', 'FR', 'DE', 'business', 'ok', 'the business sends them and somebody said the home VAT is right'),
  (4, 'FR', 'auto', 'FR', 'FR', 'DE', 'customer', 'ok', 'the customer sends them and somebody said so'),
  (5, 'FR', 'auto', 'FR', 'FR', 'DE', 'carrier_business', 'ok', 'a carrier the business ordered, and somebody said so'),
  (6, 'FR', 'auto', 'FR', 'FR', 'US', '', 'home_vat', 'out of the Union it is asked as well'),
  (7, 'FR', 'auto', 'FR', 'DE', 'FR', '', 'home_vat', 'goods that come from abroad are asked about'),
  (8, 'FR', 'auto', 'FR', 'DE', 'DE', '', 'home_vat', 'goods that stay in another country are asked about'),
  (9, 'FR', 'auto', 'FR', 'FR', '', '', 'delivery_country', 'an address without a country says no way'),
  (10, '', 'auto', 'FR', 'FR', 'FR', '', 'customer_country', 'a customer without a country is asked for it, not read as one at home'),
  (11, '', 'auto', 'FR', 'FR', 'DE', 'business', 'customer_country', 'and before anything else'),
  (12, 'DE', 'auto', 'FR', 'FR', 'DE', '', 'customer_abroad', 'a customer abroad cannot be invoiced for goods yet'),
  (13, 'DE', 'auto', 'FR', 'FR', 'DE', 'business', 'customer_abroad', 'whatever was said of the home VAT'),
  (14, 'DE', 'auto', 'FR', 'FR', 'FR', '', 'customer_abroad', 'also when the goods stay at home'),
  (15, 'US', 'auto', 'FR', 'FR', 'US', '', 'customer_abroad', 'nor a customer out of the Union'),
  (16, 'FR', 'export', 'FR', 'FR', 'FR', '', 'customer_abroad', 'a treatment of its own is no home sale'),
  (17, 'FR', 'domestic', 'FR', 'FR', 'FR', '', 'ok', 'a customer reviewed as domestic is one'),
  (18, 'GR', 'auto', 'EL', 'GR', 'EL', '', 'ok', 'Greece is one country under both codes'),
  (19, 'fr', 'auto', 'FR', ' FR', 'fr', '', 'ok', 'a code is read whatever its case');
-- END GOODS ABROAD CASES
select is(public.goods_abroad_answer(c.customer, c.treatment, c.seller, c.goes_from, c.goes_to, c.sender <> ''), c.answer, c.label)
  from goods_abroad_case c order by c.no;

-- ── fixtures ──
-- the document's answer in short: its state, what is missing, the ways of its lines
create function pg_temp.says(p_kind text, p_id text) returns text language sql as $$
  select concat_ws(' ', a ->> 'state', (select string_agg(n, ',') from jsonb_array_elements_text(a -> 'needs') n),
                   (select string_agg((l ->> 'from') || '>' || (l ->> 'to'), ',') from jsonb_array_elements(a -> 'lines') l))
    from (select pg_temp.newest(p_kind, p_id) -> 'goods_abroad' a) x
$$;
-- somebody says that the home VAT is right
create function pg_temp.said(p_kind text, p_id text, p_to text, p_sender text, p_reason text) returns text language sql as $$
  select case when v like '{%' then v::jsonb ->> 'state' else v end
    from (select pg_temp.run_as(1, format('select public.record_goods_home_vat_v1(%L, %L, %L, ''FR'', %L, %L, %L)::text',
                 pg_temp.u(101), p_kind, p_id, p_to, p_sender, p_reason)) v) x
$$;
create function pg_temp.missing_of_invoice(p_order text) returns text language sql as $$
  select coalesce(nullif(pg_temp.must(1, format('select public.prepare_order_invoice_v1(%L, %L, pg_temp.today(), pg_temp.today() + 30)::text',
    pg_temp.u(101), p_order))::jsonb #>> '{preview,missing}', '[]'), 'nothing')
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
do $fixture$
begin
  perform pg_temp.must(1, format('select public.stock_move_v1(%L, %L, %L::jsonb, %L)::text', pg_temp.u(101), pg_temp.u(700),
    jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(401), 'quantity', '9', 'from', pg_temp.place('supplier'),
                                         'to', pg_temp.main())), 'receipt'));
  perform pg_temp.customer('c.depot', 'Depot SARL', '2 rue du Port', 'business');
  perform pg_temp.customer('c.blank', 'Blank SARL', '3 rue du Port', 'business');
  perform pg_temp.customer('c.abroad', 'Abroad GmbH', 'Hafenweg 4', 'business');
  update public.billing_parties set country_code = '' where member_id = current_setting('c.blank')::uuid;
  update public.billing_parties set country_code = 'DE', vat_id = 'DE123456789' where member_id = current_setting('c.abroad')::uuid;
  perform pg_temp.address('a.berlin', 701, 'c.depot', '{"label": "Berlin", "street": "Hafenweg 3", "postal_code": "10115", "city": "Berlin", "country_code": "DE"}');
  perform pg_temp.address('a.madrid', 702, 'c.depot', '{"label": "Madrid", "street": "Calle Mayor 1", "postal_code": "28013", "city": "Madrid", "country_code": "ES"}');
end $fixture$;

-- ── a customer at home, delivered abroad ──
select set_config('o.berlin', pg_temp.order_of('c.depot', pg_temp.saved('a.berlin')), false);
select is(pg_temp.says('order', current_setting('o.berlin')), 'open home_vat FR>DE', 'the page says what is missing and which way the goods go');
select is(pg_temp.confirm(current_setting('o.berlin')), 'ERR DKQ06 line_1_goods_home_vat',
  'an order of a home customer delivered abroad is not confirmed until somebody has said that the home VAT is right');
select is(pg_temp.said('order', current_setting('o.berlin'), 'DE', 'nobody', 'the buyer collects'), 'ERR DKQ24 sender', 'who sends them is one of four');
select is(pg_temp.said('order', current_setting('o.berlin'), 'DE', 'business', ' '), 'ERR DKQ24 reason', 'a reason is said');
select is(pg_temp.said('order', current_setting('o.berlin'), 'ES', 'business', 'the wrong way'), 'ERR DKQ24 way', 'and it is about goods of this order');
select is(pg_temp.said('order', current_setting('o.berlin'), 'DE', 'business', 'The tax office answered so on 3 May'), 'ok', 'somebody says that it is right');
select is(pg_temp.said('order', current_setting('o.berlin'), 'DE', 'business', 'The tax office answered so on 3 May'), 'ok', 'the same words again are taken');
select is((select count(*)::int from public.goods_home_vat_records where order_id = current_setting('o.berlin')::uuid), 1, 'and add nothing');
select is(pg_temp.confirm(current_setting('o.berlin')), 'ok', 'the order is confirmed');
select is(pg_temp.newest('order', current_setting('o.berlin')) #>> '{goods_abroad,said,0,on}', pg_temp.today()::text, 'the record carries its day');
select throws_ok($$delete from public.goods_home_vat_records$$, 'DKQ24', null, 'a record is not deleted');
select throws_ok($$update public.goods_home_vat_records set reason = 'another'$$, 'DKQ24', null, 'nor changed');

select set_config('o.moved', pg_temp.order_of('c.depot', pg_temp.saved('a.berlin')), false);
select is(pg_temp.said('order', current_setting('o.moved'), 'DE', 'customer', 'The buyer sends its own lorry'), 'ok', 'fixture: another order, said');
do $$ begin perform pg_temp.save(current_setting('o.moved'), 'c.depot', pg_temp.saved('a.madrid')); end $$;
select is(pg_temp.says('order', current_setting('o.moved')) || ' / ' || pg_temp.confirm(current_setting('o.moved')),
  'open home_vat FR>ES / ERR DKQ06 line_1_goods_home_vat', 'another destination asks again');

-- ── the invoice ──
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": false}' where id = pg_temp.u(101);
select is(pg_temp.missing_of_invoice(current_setting('o.berlin')), 'nothing', 'the invoice of the order that was said is ready');
set local session_replication_role = replica;
delete from public.goods_home_vat_records where order_id = current_setting('o.berlin')::uuid;
set local session_replication_role = origin;
select is(pg_temp.missing_of_invoice(current_setting('o.berlin')), '["line_1_goods_home_vat"]',
  'an order confirmed before anybody asked stays confirmed, and its invoice asks');
select is(pg_temp.said('order', current_setting('o.berlin'), 'DE', 'carrier_customer', 'Said on the confirmed order'), 'ok', 'it is said on the confirmed order');
do $invoice$
begin
  perform pg_temp.must(1, format('select public.invoice_customer_order_v1(%L, %L, %s, %L)::text', pg_temp.u(101), current_setting('o.berlin'),
    pg_temp.must(1, format('select public.prepare_order_invoice_v1(%L, %L, pg_temp.today(), pg_temp.today() + 30)::text',
      pg_temp.u(101), current_setting('o.berlin')))::jsonb ->> 'draft_revision', pg_temp.u(708)));
end $invoice$;
select is((select concat_ws(' ', h ->> 'from', h ->> 'to', h ->> 'sender', (select r.reason from public.goods_home_vat_records r where r.id::text = h ->> 'id'), h ->> 'on')
             from (select i.lines #> '{0,commercial,home_vat}' h from public.customer_order_invoicings x
                     join public.invoices i on i.id = x.invoice_id where x.order_id = current_setting('o.berlin')::uuid) s),
  'FR DE carrier_customer Said on the confirmed order ' || pg_temp.today(), 'the invoice keeps the way, the sender and the day, and names the record that says why');
select is((select (select string_agg(k, ' ' order by k collate "C") from jsonb_object_keys(i.lines #> '{0,commercial,home_vat}') k) || ' ' || (i.lines::text like '%Said on the confirmed order%')
             from public.customer_order_invoicings x join public.invoices i on i.id = x.invoice_id where x.order_id = current_setting('o.berlin')::uuid),
  'from id on sender to false', 'the customer reads the lines, so they say neither the reason nor who said it');
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": true}' where id = pg_temp.u(101);

-- ── a customer abroad ──
select set_config('o.abroad', pg_temp.order_of('c.abroad', '{"delivery_mode": "pickup"}'), false);
select is(pg_temp.says('order', current_setting('o.abroad')) || ' / ' || pg_temp.confirm(current_setting('o.abroad')),
  'open home_vat FR>FR / ERR DKQ06 line_1_goods_home_vat', 'a customer abroad collects: the page asks whether the goods stay, and the order is not confirmed');

-- ── a customer without a country ──
select set_config('o.blank', pg_temp.order_of('c.blank', '{"delivery_mode": "delivered"}'), false);
select is(pg_temp.newest('order', current_setting('o.blank')) #>> '{header,addresses,invoice,country_assumed}', 'true',
  'the copy of the address says that its country was filled in');
select is(pg_temp.says('order', current_setting('o.blank')) || ' / ' || pg_temp.confirm(current_setting('o.blank')),
  'open customer_country FR> / ERR DKQ06 goods_customer_country', 'nobody guesses the country of a customer');
insert into public.standalone_invoice_drafts (id, workspace_id, subject_member_id, service_date, due_on, lines)
values (pg_temp.u(801), pg_temp.u(101), current_setting('c.blank')::uuid, pg_temp.today(), pg_temp.today() + 30,
        jsonb_build_array((pg_temp.goods() -> 0) || jsonb_build_object('line_id', pg_temp.u(802))));
select is(pg_temp.must(1, format('select public.preview_standalone_invoice_v1(%L, %L, 1)::text', pg_temp.u(101), pg_temp.u(801)))::jsonb ->> 'missing',
  '["goods_customer_country"]', 'an invoice written free asks for it too');
update public.standalone_invoice_drafts set lines = jsonb_build_array((lines -> 0) - 'item_id' || '{"supply": "general"}') where id = pg_temp.u(801);
select is(pg_temp.must(1, format('select public.preview_standalone_invoice_v1(%L, %L, %s)::text', pg_temp.u(101), pg_temp.u(801), (select d.revision from public.standalone_invoice_drafts d where d.id = pg_temp.u(801))))::jsonb ->> 'missing',
  '[]', 'without goods it stays as it was');
select is(pg_temp.run_as(1, format('select public.supply_customer_country_v1(%L, %L, ''XX'')::text', pg_temp.u(101), current_setting('c.blank'))),
  'ERR DKQ24 country', 'a word that is no country is refused');
select is(pg_temp.must(1, format('select public.supply_customer_country_v1(%L, %L, ''FR'')::text', pg_temp.u(101), current_setting('c.blank')))::jsonb ->> 'customer_country',
  'FR', 'the country is written where the invoice reads it');
select is(pg_temp.says('order', current_setting('o.blank')) || ' / ' || pg_temp.confirm(current_setting('o.blank')),
  'ok FR>FR / ok', 'and the document goes on without being written again');

-- ── whose record it is ──
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'goodsabroad' || n || '@example.test', '', now(), now(), now()
  from generate_series(3, 4) n;
insert into public.members (id, workspace_id, user_id, status, joined_at, managed_name) values
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), 'active', '2026-01-01', ''),
  (pg_temp.u(204), pg_temp.u(101), null, 'active', '2026-01-01', 'Mia Kept'),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(4), 'active', '2026-01-01', '');
update public.profiles set country_code = '', first_name = 'Paula', last_name = 'Own' where id = pg_temp.u(3);
insert into public.managed_identities (member_id, workspace_id, identity)
values (pg_temp.u(204), pg_temp.u(101), '{"first_name": "Mia", "last_name": "Kept"}');
select set_config('c.own', pg_temp.u(203)::text, false);
-- the country the customer [p_customer] is given by user [n] and who gives it, or the refusal
create function pg_temp.supply(p_customer text, p_country text, p_address text default null, n int default 1) returns text language sql as $$
  select case when v like '{%' then coalesce(nullif(v::jsonb ->> 'customer_country', ''), 'none') || ' ' || (v::jsonb ->> 'country_by') else v end
    from (select pg_temp.run_as(n, format('select public.supply_customer_country_v1(%L, %L, %L, %L)::text', pg_temp.u(101), p_customer, p_country, p_address)) v) x
$$;
-- who gives the country of [p_customer], and whether user [n] may give it and that of a saved address
create function pg_temp.asked_of(p_customer text, n int default 1) returns text language sql as $$
  select concat_ws(' ', v ->> 'country_by', v ->> 'country_may', v ->> 'address_may')
    from (select pg_temp.must(n, format('select public.goods_abroad_facts_v1(%L, %L)::text', pg_temp.u(101), p_customer))::jsonb v) x
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
select is(pg_temp.supply(current_setting('c.blank'), 'BE'), 'FR business', 'a billing record is the business''s, and a country that stands is not replaced');
select is(pg_temp.asked_of(pg_temp.u(203)::text), 'person false true', 'the facts say that a person with an own profile adds it');
select is(pg_temp.supply(pg_temp.u(203)::text, 'FR'), 'ERR DKQ24 own_profile', 'a business does not write into the profile of a person');
select is((select country_code from public.profiles where id = pg_temp.u(3)), '', 'and the profile stays as it was');
update public.profiles set country_code = 'FR' where id = pg_temp.u(3);
select is(pg_temp.supply(pg_temp.u(203)::text, 'BE'), 'FR person', 'a country the person gave stands');
select is(pg_temp.supply(pg_temp.u(204)::text, 'FR'), 'FR business', 'a record the business keeps for somebody takes it');
select is(pg_temp.supply(pg_temp.u(204)::text, 'BE'), 'FR business', 'and keeps the one it has');
update public.customer_addresses set country_code = '' where id = current_setting('a.madrid')::uuid;
select is(pg_temp.supply(current_setting('c.depot'), 'ES', current_setting('a.madrid')), 'FR business', 'a saved address takes one too');
select is(pg_temp.supply(current_setting('c.depot'), 'PT', current_setting('a.madrid')), 'FR business', 'which is asked for once');
select is((select country_code from public.customer_addresses where id = current_setting('a.madrid')::uuid), 'ES', 'and stands');

-- who may issue invoices but not change customers
update public.workspaces set feature_flags = feature_flags || '{"customRoles": true}' where id = pg_temp.u(101);
insert into public.workspace_roles (id, workspace_id, key, permissions) values (pg_temp.u(811), pg_temp.u(101), 'invoicing', array['issueInvoices']);
insert into public.workspace_role_members (workspace_id, member_id, role_id) values (pg_temp.u(101), pg_temp.u(205), pg_temp.u(811));
update public.billing_parties set country_code = '' where member_id = current_setting('c.blank')::uuid;
select is(pg_temp.asked_of(current_setting('c.blank'), 4), 'business false false', 'who may not change customers is told so');
select is(pg_temp.supply(current_setting('c.blank'), 'FR', null, 4), 'ERR DKN01', 'and is refused');
select is((select country_code from public.billing_parties where member_id = current_setting('c.blank')::uuid), '', 'with nothing written');

-- a dry run asks nothing: the rest of an order that was confirmed is closed, whatever the record lacks today
do $$ begin
  perform pg_temp.must(1, format('select public.deliver_goods_v1(%L, ''order'', %L, %L::jsonb, %L)::text', pg_temp.u(101), current_setting('o.blank'),
    jsonb_build_array(jsonb_build_object('line_id', pg_temp.newest('order', current_setting('o.blank')) #>> '{goods_abroad,lines,0,line_id}', 'quantity', '1')), gen_random_uuid()));
end $$;
select ok(pg_temp.run_as(1, format('select public.close_customer_order_rest_v1(%L, %L, 1, ''Sold out'', %L)::text', pg_temp.u(101), current_setting('o.blank'), gen_random_uuid())) like '{%',
  'the rest of a confirmed order is closed without a country');

-- ── a quote gives what was said to its order ──
select set_config('q.berlin', pg_temp.must(1, format('select public.save_customer_quote_draft_v1(%L, null, null, %L, pg_temp.today(), pg_temp.today() + 30, '''', '''', '''', %L::jsonb, %L::jsonb)::text',
  pg_temp.u(101), current_setting('c.depot'), pg_temp.goods(), pg_temp.saved('a.berlin')))::jsonb ->> 'quote_id', false);
create function pg_temp.send(p_quote text) returns text language sql as $$
  select case when v like '{%' then 'ok' else v end
    from (select pg_temp.run_as(1, format('select public.send_customer_quote_v1(%L, %L, r.revision, r.draft_version)::text from public.customer_quote_revisions r where r.quote_id = %L',
                 pg_temp.u(101), p_quote, p_quote)) v) x
$$;
select is(pg_temp.says('quote', current_setting('q.berlin')) || ' / ' || pg_temp.send(current_setting('q.berlin')),
  'open home_vat FR>DE / ERR DKQ06 line_1_goods_home_vat', 'a quote is a draft until it is said');
select is(pg_temp.said('quote', current_setting('q.berlin'), 'DE', 'carrier_business', 'Said on the quote'), 'ok', 'it is said on the quote');
select is(pg_temp.send(current_setting('q.berlin')), 'ok', 'and the quote is sent');
do $$ begin
  perform pg_temp.must(1, format('select public.record_customer_quote_decision_v1(%L, %L, 1, ''accepted'', pg_temp.today(), ''verbal'', '''')::text', pg_temp.u(101), current_setting('q.berlin')));
  perform set_config('o.quoted', pg_temp.must(1, format('select public.create_order_from_quote_v1(%L, %L)::text', pg_temp.u(101), current_setting('q.berlin')))::jsonb ->> 'order_id', false);
end $$;
select is((pg_temp.newest('order', current_setting('o.quoted')) #>> '{goods_abroad,said,0,reason}') || ' / ' || pg_temp.confirm(current_setting('o.quoted')),
  'Said on the quote / ok', 'its order counts it');

-- ── the delivery term ──
-- the header of goods delivered to Berlin under the term [p_term]
create function pg_temp.term(p_term jsonb) returns jsonb language sql as $$
  select pg_temp.saved('a.berlin') || jsonb_build_object('delivery_term', p_term)
$$;
-- the term of the newest revision, and who sends the goods by it
create function pg_temp.term_of(p_kind text, p_id text) returns text language sql as $$
  select concat_ws(' ', r #>> '{header,delivery_term,code}', r #>> '{header,delivery_term,place}', '/', r #>> '{goods_abroad,term,code}',
                   r #>> '{goods_abroad,term,place}', r #>> '{goods_abroad,term,senders}') from (select pg_temp.newest(p_kind, p_id) r) x
$$;
-- saves the draft of the quote [p_quote] (null: a new one) for Depot with the header [p_header]; its id, or the refusal
create function pg_temp.quote(p_quote text, p_header jsonb) returns text language sql as $$
  select case when v like '{%' then v::jsonb ->> 'quote_id' else v end from (select pg_temp.run_as(1, format(
    'select public.save_customer_quote_draft_v1(%L, %L, %L, %L, pg_temp.today(), pg_temp.today() + 30, '''', '''', '''', %L::jsonb, %L::jsonb)::text',
    pg_temp.u(101), p_quote, (select r.draft_version from public.customer_quote_revisions r where r.quote_id = p_quote::uuid and r.status = 'draft'),
    current_setting('c.depot'), pg_temp.goods(), p_header)) v) x
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

select set_config('q.dap', pg_temp.quote(null, pg_temp.term('{"code": "DAP", "place": " Lyon "}')), false);
select is(pg_temp.term_of('quote', current_setting('q.dap')) || ' / ' || pg_temp.says('quote', current_setting('q.dap')) || ' / ' || pg_temp.send(current_setting('q.dap')),
  'DAP Lyon / DAP Lyon ["business", "carrier_business"] / open home_vat FR>DE / ERR DKQ06 line_1_goods_home_vat',
  'a term proposes who sends the goods and confirms nothing');
select is((select string_agg(t.code || ' ' || (pg_temp.newest('order', pg_temp.order_of('c.depot', pg_temp.term(jsonb_build_object('code', t.code, 'place', 'Lyon')))) #>> '{goods_abroad,term,senders}'), ', ' order by t.i)
             from unnest(array['EXW', 'FCA', 'FAS', 'FOB', 'CPT', 'CIP', 'DAP', 'DPU', 'DDP', 'CFR', 'CIF']) with ordinality t (code, i)),
  'EXW ["customer"], FCA ["carrier_customer"], FAS ["carrier_customer"], FOB ["carrier_customer"], '
  || 'CPT ["business", "carrier_business"], CIP ["business", "carrier_business"], DAP ["business", "carrier_business"], '
  || 'DPU ["business", "carrier_business"], DDP ["business", "carrier_business"], CFR ["business", "carrier_business"], CIF ["business", "carrier_business"]',
  'each of the eleven terms says who sends');
select is(pg_temp.quote(null, pg_temp.term(c.sent)), 'ERR DKQ06 ' || c.field, c.label)
  from (values (1, '{"code": "DAP"}'::jsonb, 'delivery_term_place', 'a code without its place is refused'),
               (2, '{"code": "DAP", "place": "  "}', 'delivery_term_place', 'blanks are no place'),
               (3, '{"place": "Lyon"}', 'delivery_term_code', 'a place without its code is refused'),
               (4, '{"code": "DAT", "place": "Lyon"}', 'delivery_term_code', 'a code that is none of the list is refused'),
               (5, '{"code": "dap", "place": "Lyon"}', 'delivery_term_code', 'nor one in other letters'),
               (6, jsonb_build_object('code', 'DAP', 'place', repeat('x', 81)), 'delivery_term_place', 'a place has at most 80 characters'),
               (7, jsonb_build_object('code', 'DAP', 'place', E'Lyon\nParis'), 'delivery_term_place', 'and stands on one line'),
               (8, '"DAP Lyon"', 'delivery_term', 'a term is its two parts'),
               (9, '{"code": "DAP", "place": "Lyon", "vat": "0"}', 'delivery_term', 'and says nothing else')) c (no, sent, field, label) order by c.no;
select is(pg_temp.newest('quote', current_setting('q.berlin')) -> 'goods_abroad' ? 'term', false, 'a document without a term answers as before');

-- an older app sends no header, or one without the term it does not know
do $$ begin perform pg_temp.quote(current_setting('q.dap'), null); end $$;
select is(pg_temp.newest('quote', current_setting('q.dap')) #>> '{header,delivery_term,place}', 'Lyon', 'a save without a header keeps the term');
do $$ begin perform pg_temp.quote(current_setting('q.dap'), pg_temp.saved('a.berlin')); end $$;
select is(pg_temp.newest('quote', current_setting('q.dap')) #>> '{header,delivery_term,place}', 'Lyon', 'so does one whose header does not name it');
select is(pg_temp.newest('quote', pg_temp.quote(pg_temp.quote(null, pg_temp.term('{"code": "DAP", "place": "Lyon"}')), pg_temp.term(null))) -> 'header' ? 'delivery_term', false,
  'a person takes it away again');
select is(pg_temp.newest('order', pg_temp.save(pg_temp.order_of('c.depot', pg_temp.term('{"code": "EXW", "place": "Hamburg"}')), 'c.depot', pg_temp.saved('a.berlin'))::jsonb ->> 'order_id')
  #>> '{header,delivery_term,place}', 'Hamburg', 'an order keeps it the same way');

-- from the quote to its order, a change of it, and the invoice
do $$ begin
  perform pg_temp.said('quote', current_setting('q.dap'), 'DE', 'carrier_customer', 'The buyer ordered the lorry');
  perform pg_temp.send(current_setting('q.dap'));
  perform pg_temp.must(1, format('select public.record_customer_quote_decision_v1(%L, %L, 1, ''accepted'', pg_temp.today(), ''verbal'', '''')::text', pg_temp.u(101), current_setting('q.dap')));
  perform set_config('o.dap', pg_temp.must(1, format('select public.create_order_from_quote_v1(%L, %L)::text', pg_temp.u(101), current_setting('q.dap')))::jsonb ->> 'order_id', false);
end $$;
select is(pg_temp.term_of('order', current_setting('o.dap')) || ' ' || (pg_temp.newest('order', current_setting('o.dap')) #>> '{goods_abroad,said,0,sender}'),
  'DAP Lyon / DAP Lyon ["business", "carrier_business"] carrier_customer', 'the order takes the term of its quote, and the record keeps the sender the person chose');
do $$ begin
  perform pg_temp.confirm(current_setting('o.dap'));
  perform pg_temp.must(1, format('select public.deliver_goods_v1(%L, ''order'', %L, %L::jsonb, %L)::text', pg_temp.u(101), current_setting('o.dap'),
    jsonb_build_array(jsonb_build_object('line_id', pg_temp.newest('order', current_setting('o.dap')) #>> '{goods_abroad,lines,0,line_id}', 'quantity', '1')), gen_random_uuid()));
  perform pg_temp.must(1, format('select public.invoice_customer_order_v1(%L, %L, %s, %L)::text', pg_temp.u(101), current_setting('o.dap'),
    pg_temp.must(1, format('select public.prepare_order_invoice_v1(%L, %L, pg_temp.today(), pg_temp.today() + 30)::text',
      pg_temp.u(101), current_setting('o.dap')))::jsonb ->> 'draft_revision', gen_random_uuid()));
  perform set_config('i.dap', (select x.invoice_id::text from public.customer_order_invoicings x where x.order_id = current_setting('o.dap')::uuid), false);
end $$;
select is((select i.parties ->> 'delivery_term' from public.invoices i where i.id = current_setting('i.dap')::uuid), '{"code": "DAP", "place": "Lyon"}',
  'the invoice keeps a copy of the term');
select is((select count(*)::int from public.invoices i where i.parties ? 'delivery_term' and i.id <> current_setting('i.dap')::uuid), 0, 'an invoice of an order without one has none');
-- an invoiced order is not changed any more; were its row, the invoice stays
set local session_replication_role = replica;
update public.customer_order_revisions set header = jsonb_set(header, '{delivery_term}', '{"code": "CIP", "place": "Paris"}') where order_id = current_setting('o.dap')::uuid;
set local session_replication_role = origin;
select is(pg_temp.term_of('order', current_setting('o.dap')) || ' ' || (select i.parties #>> '{delivery_term,place}' from public.invoices i where i.id = current_setting('i.dap')::uuid),
  'CIP Paris / CIP Paris ["business", "carrier_business"] Lyon', 'what an order says later leaves its invoice as it was');
select set_config('o.changed', pg_temp.order_of('c.depot', '{"delivery_mode": "pickup", "delivery_term": {"code": "EXW", "place": "Hamburg"}}'), false);
do $$ begin
  if pg_temp.confirm(current_setting('o.changed')) <> 'ok' then raise exception 'the order is not confirmed'; end if;
  perform pg_temp.must(1, format('select public.amend_customer_order_v1(%L, %L)::text', pg_temp.u(101), current_setting('o.changed')));
end $$;
select is(pg_temp.newest('order', current_setting('o.changed')) #>> '{header,delivery_term,place}', 'Hamburg', 'a change of a confirmed order starts from its term');
select ok((select x::text like '%"delivery_term": {"code": "DAP", "place": "Lyon"}%' from public.export_workspace_records(pg_temp.u(101)) x), 'the records of the business carry it');
do $$ begin
  perform pg_temp.must(1, format('select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb, ''One was broken'', ''{"to": "customer"}'')::text', pg_temp.u(101), current_setting('i.dap'), gen_random_uuid(),
    (select jsonb_agg(jsonb_build_object('line_id', l #>> '{commercial,line_id}', 'quantity', '1')) from public.invoices i cross join lateral jsonb_array_elements(i.lines) l where i.id = current_setting('i.dap')::uuid)));
end $$;
select is((select (i.parties ? 'delivery_term')::text || ' ' || (i.parties ? 'seller')::text from public.invoices i where i.credit_of_invoice_id = current_setting('i.dap')::uuid), 'false true',
  'a credit note names no term');
-- a quote that is invoiced without an order
select set_config('q.direct', pg_temp.quote(null, pg_temp.term('{"code": "DDP", "place": "Berlin"}')), false);
do $$ begin
  perform pg_temp.said('quote', current_setting('q.direct'), 'DE', 'business', 'Our own lorry brings them');
  perform pg_temp.send(current_setting('q.direct'));
  perform pg_temp.must(1, format('select public.record_customer_quote_decision_v1(%L, %L, 1, ''accepted'', pg_temp.today(), ''verbal'', '''')::text', pg_temp.u(101), current_setting('q.direct')));
  perform set_config('i.direct', pg_temp.must(1, format('select public.convert_customer_quote_v1(%L, %L, %s, %L)::text', pg_temp.u(101), current_setting('q.direct'),
    pg_temp.must(1, format('select public.prepare_quote_conversion_v1(%L, %L, pg_temp.today(), pg_temp.today() + 30)::text',
      pg_temp.u(101), current_setting('q.direct')))::jsonb ->> 'draft_revision', gen_random_uuid()))::jsonb ->> 'invoice_id', false);
end $$;
select is((select i.parties ->> 'delivery_term' from public.invoices i where i.id = current_setting('i.direct')::uuid)
          || (select count(*) from public.customer_orders o where o.origin_quote_id = current_setting('q.direct')::uuid),
  '{"code": "DDP", "place": "Berlin"}0', 'an invoice made from the quote itself, without an order, keeps its term');

-- where the business does not deliver goods the term counts for nothing, as the way of handing over
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": false}' where id = pg_temp.u(101);
select is(pg_temp.newest('quote', current_setting('q.dap')) -> 'goods_abroad' ? 'term', false, 'without the delivery of goods a term says nothing');
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": true}' where id = pg_temp.u(101);

-- ── the sale place stands on a site abroad ──
insert into public.sites (id, workspace_id, name, country_code) values (pg_temp.u(901), pg_temp.u(101), 'Berlin', 'DE');
update public.stock_locations set stands_kind = 'site', stands_id = pg_temp.u(901) where id = pg_temp.main();
select is(pg_temp.says('order', pg_temp.order_of('c.depot', '{"delivery_mode": "pickup"}')), 'open home_vat DE>DE', 'the goods leave from where the sale place stands');

-- ── who may say it ──
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(2), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'goodsabroad2@example.test', '', now(), now(), now();
insert into public.members (id, workspace_id, user_id, status, joined_at) values (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), 'active', '2026-01-01');
select ok(pg_temp.run_as(2, format('select public.record_goods_home_vat_v1(%L, ''order'', %L, ''FR'', ''DE'', ''business'', ''a reason'')::text', pg_temp.u(101), current_setting('o.quoted'))) like 'ERR %'
          and pg_temp.run_as(2, 'select count(*)::text from public.goods_home_vat_records') = '0', 'a member without the right neither says it nor reads it');

select set_config('o.own', pg_temp.order_of('c.own', '{"delivery_mode": "pickup"}'), false);
select is(pg_temp.run_as(1, format('select public.record_goods_home_vat_v1(%L, ''order'', %L, ''DE'', ''DE'', ''business'', ''Sold from the stand'')::jsonb ->> ''state''', pg_temp.u(101), current_setting('o.own'))), 'ok', 'fixture: said on an order of a member');
select is(pg_temp.run_as(3, 'select count(*)::text from public.goods_home_vat_records') || ' ' || left(pg_temp.run_as(3, format('select public.customer_order_v1(%L, %L)::text', pg_temp.u(101), current_setting('o.own'))), 3),
  '0 ERR', 'whom the order is for reads neither the record nor the answer');

-- ── who reads on the invoice who said it ──
select set_config('i.berlin', (select x.invoice_id::text from public.customer_order_invoicings x where x.order_id = current_setting('o.berlin')::uuid), false);
create function pg_temp.told_on_invoice(n int, p_workspace int default 101) returns text language sql as $$
  select case when v like '[{%' then (select string_agg(concat_ws(' ', s ->> 'from', s ->> 'to', s ->> 'sender', s ->> 'reason', s ->> 'on', (s ->> 'by' <> '')::text), ' / ')
                                        from jsonb_array_elements(v::jsonb) s) else v end
    from (select pg_temp.run_as(n, format('select public.invoice_goods_home_vat_v1(%L, %L)::text', pg_temp.u(p_workspace), current_setting('i.berlin'))) v) x
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'goodsabroad' || n || '@example.test', '', now(), now(), now()
  from generate_series(5, 6) n;
insert into public.members (id, workspace_id, user_id, status, joined_at) values (pg_temp.u(206), pg_temp.u(101), pg_temp.u(5), 'active', '2026-01-01');
insert into public.workspace_roles (id, workspace_id, key, permissions) values (pg_temp.u(812), pg_temp.u(101), 'reading', array['viewFinances']);
insert into public.workspace_role_members (workspace_id, member_id, role_id) values (pg_temp.u(101), pg_temp.u(206), pg_temp.u(812));
-- the customer of the invoice gets an account
set local session_replication_role = replica;
update public.members set user_id = pg_temp.u(6), status = 'active' where id = current_setting('c.depot')::uuid;
set local session_replication_role = origin;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by) values (pg_temp.u(102), 'Another', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1));
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(207), pg_temp.u(102), pg_temp.u(1), true, true, 'active', '2026-01-01');
grant execute on all functions in schema pg_temp to authenticated, anon;
select is(pg_temp.told_on_invoice(4), 'FR DE carrier_customer Said on the confirmed order ' || pg_temp.today() || ' true', 'who issues invoices reads the way, the sender, the reason, the day and the name');
select is(pg_temp.told_on_invoice(5), pg_temp.told_on_invoice(4), 'who sees the finances reads the same');
select is(pg_temp.told_on_invoice(2), 'ERR DKN01', 'another member is refused');
select is(pg_temp.run_as(6, format('select count(*)::text from public.invoices where id = %L', current_setting('i.berlin'))) || ' ' || pg_temp.told_on_invoice(6), '1 ERR DKN01',
  'the customer reads the invoice, and is refused who said it');
select is(pg_temp.told_on_invoice(1, 102), '[]', 'an invoice of another business gives nothing');
select is(pg_temp.told_on_invoice(5, 102), 'ERR DKN01', 'nor is another business asked');

select * from finish();
rollback;
