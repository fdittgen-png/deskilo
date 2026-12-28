-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Goods sent to another country are free of VAT when every fact the law asks for is there (1489): the table of cases with the
-- official text beside each, then an order to Germany and one to Switzerland from the page to the invoice, the return and the
-- credit note. Rolled back.
begin;
select plan(115);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-0000a1b4' || lpad(n::text, 4, '0'))::uuid;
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
       'goodsfree1@example.test', '', now(), now(), now();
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

-- ── the table ──
create temp table goods_free_case (no int, seller text, customer text, capacity text, number text, checked text, goes_from text, goes_to text,
  postal text, sender text, said boolean, answer text, label text);
insert into goods_free_case values
-- BEGIN GOODS FREE CASES (number, seller's country, customer's country, capacity, VAT number, state of its check, from, to, postal code there, who sends, home VAT said, answer, why and the text it stands in)
  (1, 'FR', 'DE', 'business', 'DE123456789', 'valid', 'FR', 'FR', '75001', 'business', false, 'home_vat', 'a valid number alone is not enough: goods that stay at home keep their VAT (BOI-TVA-CHAMP-30-20-10, § 10: the goods leave France)'),
  (2, 'FR', 'DE', 'business', 'DE123456789', 'valid', 'FR', 'FR', '75001', 'business', true, 'ok', 'and take it once a person has said that they stay (the same § 10)'),
  (3, 'FR', 'DE', 'business', 'DE123456789', 'valid', 'FR', 'DE', '10115', 'business', false, 'free_union', 'France to Germany with every fact (CGI art. 262 ter, I; BOI-TVA-CHAMP-30-20-10, § 10, 50, 100)'),
  (4, 'DE', 'FR', 'business', 'FR40303265045', 'valid', 'DE', 'FR', '34120', 'business', false, 'free_union', 'Germany to France with every fact (§ 4 no. 1 b, § 6a (1) UStG)'),
  (5, 'FR', 'DE', 'business', 'FR40303265045', 'valid', 'FR', 'DE', '10115', 'business', false, 'vat_id_home', 'a number of the seller''s own country (BOI-TVA-CHAMP-30-20-10, § 50: of another member state than France)'),
  (6, 'DE', 'FR', 'business', 'DE123456789', 'valid', 'DE', 'FR', '34120', 'business', false, 'vat_id_home', 'the same in Germany (§ 6a (1) no. 4 UStG: of another member state)'),
  (7, 'FR', 'DE', 'business', 'DE123456789', 'none', 'FR', 'DE', '10115', 'business', false, 'vat_check', 'a number nobody checked (BOI-TVA-CHAMP-30-20-10, § 100: valid on the day)'),
  (8, 'FR', 'DE', 'business', 'DE123456789', 'old', 'FR', 'DE', '10115', 'business', false, 'vat_check', 'a check of another day (the same § 100)'),
  (9, 'FR', 'DE', 'business', 'DE123456789', 'no_answer', 'FR', 'DE', '10115', 'business', false, 'vat_check_no_answer', 'a check without an answer: the invoice waits (the same § 100)'),
  (10, 'FR', 'DE', 'business', 'DE123456789', 'invalid', 'FR', 'DE', '10115', 'business', false, 'vat_id_invalid', 'a number the service does not know (the same § 100)'),
  (11, 'FR', 'DE', 'business', '', 'none', 'FR', 'DE', '10115', 'business', false, 'buyer_vat_id', 'no number (the same § 50: the buyer gives it)'),
  (12, 'FR', 'DE', 'business', 'ATU12345678', 'valid', 'FR', 'DE', '10115', 'business', false, 'free_union', 'a number of a third member state is one of another member state than France (the same § 50)'),
  (13, 'DE', 'FR', 'business', 'ATU12345678', 'valid', 'DE', 'FR', '34120', 'business', false, 'free_union', 'and than Germany (§ 6a (1) no. 4 UStG)'),
  (14, 'FR', 'DE', 'business', 'CHE123456789', 'valid', 'FR', 'DE', '10115', 'business', false, 'vat_id_country', 'a number of no member state (the same § 50)'),
  (15, 'FR', 'DE', 'consumer', '', 'none', 'FR', 'DE', '10115', 'business', false, 'private', 'a private customer in the Union (BOI-TVA-CHAMP-30-20-10, § 10: the buyer is a business)'),
  (16, 'FR', 'DE', 'consumer', '', 'none', 'FR', 'FR', '75001', 'customer', true, 'customer_abroad', 'has a rule of its own, which is not here'),
  (17, 'FR', 'DE', 'unknown', 'DE123456789', 'valid', 'FR', 'DE', '10115', 'business', false, 'buyer_capacity', 'nobody said whether the buyer is a business (the same § 10)'),
  (18, 'FR', 'DE', 'business', 'DE123456789', 'valid', 'FR', 'DE', '10115', 'customer', false, 'free_union', 'the customer sends them inside the Union (BOI-TVA-CHAMP-30-20-10, § 40 to 50: by the seller, the buyer or for them)'),
  (19, 'DE', 'FR', 'business', 'FR40303265045', 'valid', 'DE', 'FR', '34120', 'carrier_customer', false, 'free_union', 'also by the customer''s carrier (§ 6a (1) no. 1 UStG: the seller or the buyer)'),
  (20, 'FR', 'DE', 'business', 'DE123456789', 'valid', 'FR', 'DE', '10115', '', false, 'sender', 'nobody said who sends them'),
  (21, 'FR', 'DE', 'business', 'DE123456789', 'valid', 'FR', 'AT', '1010', 'business', false, 'third_country', 'on to another member state than the buyer''s: it may be a chain of three (BOI-TVA-CHAMP-30-20-10, § 10: for that country)'),
  (22, 'FR', 'US', 'business', '', 'none', 'FR', 'US', '10001', 'business', false, 'free_export', 'out of the Union, sent by the business (CGI art. 262, I; BOI-TVA-CHAMP-30-30-10-10, § 1, 30)'),
  (23, 'DE', 'US', 'consumer', '', 'none', 'DE', 'US', '10001', 'carrier_business', false, 'free_export', 'or by its carrier, whoever buys (§ 6 (1) no. 1 UStG)'),
  (24, 'FR', 'US', 'business', '', 'none', 'FR', 'US', '10001', 'customer', false, 'sender_customer', 'collected by the customer it stays refused (the same § 30: the seller sends them or has them sent)'),
  (25, 'DE', 'US', 'business', '', 'none', 'DE', 'US', '10001', 'carrier_customer', false, 'sender_customer', 'and by the customer''s carrier (§ 6 (1) no. 1 UStG: the seller sends them)'),
  (26, 'FR', 'CH', 'business', '', 'none', 'FR', 'CH', '8001', 'business', false, 'free_export', 'Switzerland is out of the Union (the same § 1)'),
  (27, 'DE', 'GB', 'business', '', 'none', 'DE', 'GB', 'SW1A 1AA', 'business', false, 'free_export', 'so is Great Britain (§ 6 (1) UStG)'),
  (28, 'DE', 'GB', 'business', 'XI123456789', 'valid', 'DE', 'GB', 'BT1 5GS', 'business', false, 'territory', 'Northern Ireland: no text was read for it'),
  (29, 'FR', 'XI', 'business', 'XI123456789', 'valid', 'FR', 'XI', '', 'business', false, 'delivery_country', 'and its code is no country of an address'),
  (30, 'DE', 'MC', 'business', 'FR40303265045', 'valid', 'DE', 'MC', '98000', 'business', false, 'territory', 'Monaco: no text was read for it'),
  (31, 'FR', 'RE', 'business', '', 'none', 'FR', 'RE', '97400', 'business', false, 'territory', 'La Réunion: no text was read for it'),
  (32, 'DE', 'FR', 'business', 'FR40303265045', 'valid', 'DE', 'FR', '97110', 'business', false, 'territory', 'nor for Guadeloupe, also under the code of France'),
  (33, 'ES', 'DE', 'business', 'DE123456789', 'valid', 'ES', 'DE', '10115', 'business', false, 'customer_abroad', 'a seller in Spain is refused as before'),
  (34, 'IT', 'US', 'business', '', 'none', 'IT', 'US', '10001', 'business', false, 'customer_abroad', 'and one in Italy'),
  (35, 'FR', 'DE', 'business', 'DE123456789', 'valid', 'BE', 'DE', '10115', 'business', false, 'customer_abroad', 'goods that leave from another country than the seller''s (the same § 10: they leave France)'),
  (36, 'FR', 'FI', 'business', 'FI12345678', 'valid', 'FR', 'FI', 'AX-22100', 'business', false, 'territory', 'the Åland Islands, with their own prefix: no text was read for them'),
  (37, 'FR', 'FI', 'business', 'FI12345678', 'valid', 'FR', 'FI', 'FI-22100', 'business', false, 'territory', 'and with that of Finland'),
  (38, 'FR', 'DE', 'business', 'DE123456789', 'valid', 'FR', 'DE', 'D-78266', 'business', false, 'territory', 'Büsingen: no text was read for it'),
  (39, 'DE', 'FR', 'business', 'FR40303265045', 'valid', 'DE', 'FR', 'FR-97110', 'business', false, 'territory', 'Guadeloupe with a prefix'),
  (40, 'DE', 'FR', 'business', 'FR40303265045', 'valid', 'DE', 'FR', '97-110', 'business', false, 'territory', 'and with a dash inside'),
  (41, 'DE', 'GB', 'business', '', 'none', 'DE', 'GB', 'gb-bt1 5gs', 'business', false, 'territory', 'Northern Ireland with a prefix'),
  (42, 'DE', 'FR', 'business', 'FR40303265045', 'valid', 'DE', 'FR', '', 'business', false, 'postal_code', 'an address in France without a postal code may lie outside its VAT, so it is asked for'),
  (43, 'FR', 'DE', 'business', 'DE123456789', 'valid', 'FR', 'DE', '', 'business', false, 'postal_code', 'and one in Germany'),
  (44, 'FR', 'DE', 'business', 'DE123456789', 'valid', 'FR', 'DE', '1011', 'business', false, 'postal_code', 'so is a code without the shape of the country''s'),
  (45, 'DE', 'FR', 'business', 'FR40303265045', 'valid', 'DE', 'FR', 'F-34120', 'business', false, 'free_union', 'a usual code of France, with its prefix'),
  (46, 'FR', 'DE', 'business', 'DE123456789', 'valid', 'FR', 'DE', 'D 10115', 'business', false, 'free_union', 'and one of Germany'),
  (47, 'FR', 'AT', 'business', 'ATU12345678', 'valid', 'FR', 'AT', '', 'business', false, 'free_union', 'a country without such places is not asked for a code');
-- END GOODS FREE CASES
-- the facts of a row, as goods_sale_facts gives them
create function pg_temp.sale(c goods_free_case) returns jsonb language sql stable as $$
  select jsonb_build_object('union', public.goods_free_mention(c.seller, 'union', '2026-12-28') is not null,
    'export', public.goods_free_mention(c.seller, 'export', '2026-12-28') is not null, 'regime', 'vat_registered', 'capacity', c.capacity,
    'vat_id', c.number, 'check', c.checked, 'sender', nullif(c.sender, ''), 'to_postal', c.postal,
    'from_postal', case c.seller when 'FR' then '34120' when 'DE' then '10115' else '' end)
$$;
select is(public.goods_abroad_answer(c.customer, 'auto', c.seller, c.goes_from, c.goes_to, c.said, pg_temp.sale(c)), c.answer, c.label)
  from goods_free_case c order by c.no;
select is(public.goods_abroad_answer(c.customer, 'auto', c.seller, c.goes_from, c.goes_to, false, pg_temp.sale(c) || '{"deposit": true}'), 'deposit',
  'a deposit stays refused: no text was found for it (' || c.seller || ')') from goods_free_case c where c.no in (3, 4) order by c.no;
select is(public.goods_abroad_answer('DE', 'auto', 'FR', 'FR', 'DE', false, pg_temp.sale(c) || '{"regime": "exempt"}'), 'customer_abroad',
  'a seller that charges no VAT has none to leave out') from goods_free_case c where c.no = 3;
select is(array_to_string(public.goods_free_missing('DE', 'FR', 'FR', 'DE', '{"capacity": "unknown", "check": "none"}'), ' '),
  'sender from_postal_code postal_code buyer_capacity buyer_vat_id', 'every fact that is missing is named at once');
select is(concat_ws(' ', public.goods_union_last_day('FR', '2026-12-05'), public.goods_union_last_day('DE', '2026-12-31'), public.goods_union_last_day('DE', '2027-01-31')),
  '2027-01-15 2027-01-31 2027-02-28', 'the last day: the 15th of the next month (BOI-TVA-DECLA-20-20-40, I.B), or within the next month (§ 18a (8) UStG)');

select is(array_to_string(public.goods_free_missing('US', 'FR', 'FR', 'US', '{"sender": "business", "to_postal": "10001"}'), ' '), 'from_postal_code',
  'the place the goods leave from is asked for its postal code too');

-- the places and the later last day stand in the tax reference, and a row of a later day does not count before it
select is(array(select public.goods_union_last_day(x.c, x.d::date) from (values (1, 'FR', '2026-01-31'), (2, 'DE', '2026-01-31'), (3, 'DE', '2026-12-05')) x (i, c, d) order by x.i),
  array['2026-02-15', '2026-02-28', '2027-01-31']::date[], 'the 15th of the next month, in Germany the end of it');
insert into public.tax_reference (domain, country, key, valid_from, value, source) values ('issuing_gate', 'AT', 'goods_territory', '2027-01-01',
  '{"supported": false, "requires_tax_number": false, "national_channel_required": false, "outside_vat_postal_codes": ["6691"]}', 'a fixture');
select is(array[public.goods_place_state('AT', '66911', '2026-12-31'), public.goods_place_state('AT', '66911', '2027-01-01'), public.goods_place_state('MC', '', null)],
  array['settled', 'open', 'open'], 'a place counts from the day its row names');

-- ── from the order to the invoice ──
create function pg_temp.party(p_company text, p_country text) returns jsonb language sql immutable as $$
  select jsonb_build_object('company', p_company, 'country_code', p_country, 'street', 'Hafenweg 4', 'postal_code', '10115', 'city', 'Hafen')
         || case p_country when 'DE' then '{"vat_id": "DE123456789"}'::jsonb else '{}'::jsonb end
$$;
-- records what the checking service answered about the number of the customer, [p_days] days ago
create function pg_temp.checked(p_customer text, p_status text, p_days int) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', '', true);
  perform public.record_vies_check(current_setting(p_customer)::uuid, 'DE123456789', p_status, 'WAPI1', '');
  perform set_config('deskilo.vies', 'record', true);
  update public.members set vies_checked_at = vies_checked_at - make_interval(days => p_days) where id = current_setting(p_customer)::uuid;
  perform set_config('deskilo.vies', '', true);
end $f$;
create function pg_temp.place(p_kind text) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(101) and kind = p_kind order by created_datetime limit 1
$f$;
-- what stops the invoice of an order delivered on [p_on], or 'nothing'
create function pg_temp.missing(p_order text, p_on date default pg_temp.today()) returns text language sql as $$
  select coalesce(nullif(pg_temp.must(1, format('select public.prepare_order_invoice_v1(%L, %L, %L, pg_temp.today() + 30)::text',
    pg_temp.u(101), p_order, p_on))::jsonb #>> '{preview,missing}', '[]'), 'nothing')
$$;
-- issues the invoice of an order delivered on [p_on] and keeps its id under the setting [p_name]
create function pg_temp.invoice(p_name text, p_order text, p_on date, r int) returns void language plpgsql as $f$
begin
  perform pg_temp.must(1, format('select public.invoice_customer_order_v1(%L, %L, %s, %L)::text', pg_temp.u(101), p_order,
    pg_temp.must(1, format('select public.prepare_order_invoice_v1(%L, %L, %L, pg_temp.today() + 30)::text',
      pg_temp.u(101), p_order, p_on))::jsonb ->> 'draft_revision', pg_temp.u(r)));
  perform set_config(p_name, (select x.invoice_id::text from public.customer_order_invoicings x where x.order_id = p_order::uuid), false);
end $f$;
create function pg_temp.the(p_name text) returns public.invoices language sql stable as $$
  select i from public.invoices i where i.id = current_setting(p_name)::uuid
$$;
-- what the return holds of a document: kind, amount, day
create function pg_temp.stated(p_invoice uuid) returns text language sql stable security definer as $$
  select string_agg(concat_ws(' ', p.category, p.net_cents, p.tax_point), ', ' order by p.category collate "C")
    from public.vat_return_parts(pg_temp.u(101), '2020-01-01', '2040-01-01') p where p.invoice_id = p_invoice
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
do $fixture$
begin
  perform pg_temp.must(1, format('select public.stock_move_v1(%L, %L, %L::jsonb, %L)::text', pg_temp.u(101), pg_temp.u(700),
    jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(401), 'quantity', '20', 'from', pg_temp.place('supplier'),
      'to', (select id from public.stock_locations where workspace_id = pg_temp.u(101) and code = 'MAIN'))), 'receipt'));
  perform set_config('c.de', pg_temp.must(1, format('select public.billing_customer_create_v1(%L, %L::jsonb, ''business'')::text', pg_temp.u(101), pg_temp.party('Hafen GmbH', 'DE'))), false);
  perform set_config('c.ch', pg_temp.must(1, format('select public.billing_customer_create_v1(%L, %L::jsonb, ''business'')::text', pg_temp.u(101), pg_temp.party('Berg AG', 'CH'))), false);
  perform pg_temp.address('a.de', 701, 'c.de', '{"label": "Lager", "street": "Hafenweg 4", "postal_code": "10115", "city": "Berlin", "country_code": "DE"}');
  perform pg_temp.address('a.ch', 702, 'c.ch', '{"label": "Lager", "street": "Bergweg 4", "postal_code": "8001", "city": "Zürich", "country_code": "CH"}');
end $fixture$;
create function pg_temp.sent(p_address text, p_way jsonb) returns jsonb language sql as $$
  select jsonb_build_object('delivery_mode', 'delivered', 'goods_way', p_way, 'addresses',
    jsonb_build_object('delivery', jsonb_build_object('source', 'saved', 'address_id', current_setting(p_address))))
$$;
-- a copy in a document says no usable postal code, and the record it was taken from has one since
select is((select string_agg((public.document_goods_abroad(pg_temp.u(101), current_setting('c.de')::uuid,
    jsonb_build_object('delivery_mode', 'delivered', 'goods_way', '{"sender": "business"}'::jsonb, 'addresses', jsonb_build_object('delivery',
      jsonb_build_object('source', x.source, 'address_id', x.id, 'street', 'Hafenweg 4', 'city', x.town, 'country_code', 'DE', 'postal_code', x.code))),
    '[{"line_id": "l-1", "supply": "goods"}]', null, null) -> 'needs' ? 'postal_code')::text, ' ' order by x.i)
    from (values (1, 'saved', current_setting('a.de'), '', 'Berlin'), (2, 'saved', current_setting('a.de'), '1011', ' BER lin'),
                 (3, 'customer', null, '', 'Hafen'), (4, 'saved', pg_temp.u(999)::text, '', 'Berlin'), (5, 'saved', current_setting('a.de'), '', ''),
                 (6, 'saved', current_setting('a.de'), '', 'Hamburg'), (7, 'customer', null, '', 'Hamburg')) x (i, source, id, code, town)),
  'false false false true false true true',
  'a postal code that was filled in in the record is read again while the record names the same town; one that is nowhere is still asked for');
grant execute on all functions in schema pg_temp to authenticated, anon;

select set_config('o.de', pg_temp.order_of('c.de', pg_temp.sent('a.de', null)), false);
select is(pg_temp.confirm(current_setting('o.de')), 'ERR DKQ06 line_1_goods_sender,line_1_goods_vat_check', 'an order to Germany names what is missing, all at once');
do $$ begin perform pg_temp.save(current_setting('o.de'), 'c.de', pg_temp.sent('a.de', '{"sender": "carrier_business"}')); perform pg_temp.checked('c.de', 'valid', 3); end $$;
select is(pg_temp.save(current_setting('o.de'), 'c.de', pg_temp.sent('a.de', '{"sender": "somebody"}')), 'ERR DKQ06 goods_way_sender', 'who sends them is one of four');
select is(pg_temp.confirm(current_setting('o.de')), 'ok', 'with a check of this week the order is confirmed');
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": false}' where id = pg_temp.u(101);
select is(pg_temp.missing(current_setting('o.de')), '["line_1_goods_vat_check"]', 'the invoice asks for a check of its own day');
do $$ begin perform pg_temp.checked('c.de', 'unavailable', 0); end $$;
select is(pg_temp.missing(current_setting('o.de')), '["line_1_goods_vat_check_no_answer"]', 'and waits when the service gives no answer');
do $$ begin perform pg_temp.checked('c.de', 'valid', 0); end $$;
select is(pg_temp.missing(current_setting('o.de')), 'nothing', 'the answer of the day lets it go');
do $$ begin perform pg_temp.invoice('i.de', current_setting('o.de'), pg_temp.today() - 70, 711); end $$;
select is((select concat_ws('|', l ->> 'vat_category', l ->> 'vat_percent', l ->> 'amount_cents', i.total_cents) from pg_temp.the('i.de') i, jsonb_array_elements(i.lines) l),
  'K|0|3000|3000', 'the invoice sells the goods inside the Union, without VAT');
select is((select i.vat_totals #>> '{0,exemption_reason}' from pg_temp.the('i.de') i),
  'Exonération de TVA, article 262 ter I du CGI (livraison intracommunautaire).', 'it says the article that frees them');
select is((select concat_ws(' ', f ->> 'kind', f ->> 'from', f ->> 'to', f ->> 'sender', (f ->> 'delivered_on')::date = pg_temp.today() - 70,
                            (f ->> 'day')::date = public.goods_union_last_day('FR', pg_temp.today() - 70))
             from pg_temp.the('i.de') i cross join lateral (select i.lines #> '{0,commercial,tax_facts,free_of_vat}' f) x),
  'union FR DE carrier_business t t', 'and keeps the way, who sends them, the day of delivery and the day it is stated on');
select is((select i.parties -> 'goods_vat_check' from pg_temp.the('i.de') i),
  jsonb_build_object('vat_id', 'DE123456789', 'status', 'valid', 'checked_on', pg_temp.today(), 'consultation', 'WAPI1'), 'with the number and the answer of the check');
select is(pg_temp.stated(current_setting('i.de')::uuid), 'K 3000 ' || public.goods_union_last_day('FR', pg_temp.today() - 70),
  'the return states the sale with the goods for the Union, on the last day the text allows, paid or not');

select set_config('o.ch', pg_temp.order_of('c.ch', pg_temp.sent('a.ch', '{"sender": "customer"}')), false);
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": true}' where id = pg_temp.u(101);
select is(pg_temp.confirm(current_setting('o.ch')), 'ERR DKQ06 line_1_goods_sender_customer', 'an export the customer sends is refused');
do $$ begin perform pg_temp.save(current_setting('o.ch'), 'c.ch', pg_temp.sent('a.ch', '{"sender": "business"}')); end $$;
select is(pg_temp.confirm(current_setting('o.ch')), 'ok', 'one the business sends is confirmed');
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": false}' where id = pg_temp.u(101);
do $$ begin perform pg_temp.invoice('i.ch', current_setting('o.ch'), pg_temp.today(), 712); end $$;
select is((select concat_ws('|', i.lines #>> '{0,vat_category}', i.lines #>> '{0,commercial,tax_facts,free_of_vat,kind}', i.vat_totals #>> '{0,exemption_reason}', i.parties ? 'goods_vat_check') from pg_temp.the('i.ch') i),
  'G|export|Exonération de TVA, article 262 I du CGI (exportation).|f', 'its invoice says so, and needs no number');
select is(pg_temp.stated(current_setting('i.ch')::uuid), 'G 3000 ' || pg_temp.today(), 'the return states it with the exports');

-- ── goods that stay at home, and a seller whose VAT falls due with the invoice ──
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": true}' where id = pg_temp.u(101);
select set_config('o.stay', pg_temp.order_of('c.de', '{"delivery_mode": "pickup"}'), false);
select is(pg_temp.confirm(current_setting('o.stay')), 'ERR DKQ06 line_1_goods_home_vat', 'goods the customer collects are asked about, whatever its number');
select is((pg_temp.must(1, format('select public.record_goods_home_vat_v1(%L, ''order'', %L, ''FR'', ''FR'', ''customer'', ''They are used in Lyon'')::text',
  pg_temp.u(101), current_setting('o.stay')))::jsonb ->> 'state') || ' ' || pg_temp.confirm(current_setting('o.stay')), 'ok ok', 'a person says that they stay');
select set_config('o.late', pg_temp.order_of('c.de', '{"delivery_mode": "pickup", "goods_way": {"sender": "customer", "to": "DE"}}'), false);
select is(pg_temp.confirm(current_setting('o.late')), 'ok', 'goods the customer collects and takes to Germany are free of VAT');
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": false}',
       invoice_legal = coalesce(invoice_legal, '{}'::jsonb) || '{"vat_exigibility": "invoice"}' where id = pg_temp.u(101);
do $$ begin
  perform pg_temp.invoice('i.stay', current_setting('o.stay'), pg_temp.today(), 714);
  perform pg_temp.invoice('i.late', current_setting('o.late'), pg_temp.today() - 70, 715);
end $$;
select is((select concat_ws('|', i.lines #>> '{0,vat_category}', trim_scale((i.lines #>> '{0,vat_percent}')::numeric), i.total_cents, i.lines #>> '{0,commercial,home_vat,sender}') from pg_temp.the('i.stay') i),
  'S|20|3600|customer', 'its invoice takes the home VAT and names the record');
select is(pg_temp.stated(current_setting('i.late')::uuid), 'K 3000 ' || public.goods_union_last_day('FR', pg_temp.today() - 70),
  'where VAT falls due with the invoice the last day holds as well');

-- ── closing the rest keeps the rule the order was confirmed with ──
create function pg_temp.part_delivered(p_name text) returns void language plpgsql as $f$
begin
  perform set_config(p_name, pg_temp.order_of('c.de', pg_temp.sent('a.de', '{"sender": "business"}')), false);
  if pg_temp.confirm(current_setting(p_name)) <> 'ok' then raise exception 'fixture: not confirmed'; end if;
  perform pg_temp.must(1, format('select public.deliver_goods_v1(%L, ''order'', %L, %L::jsonb, %L)::text', pg_temp.u(101), current_setting(p_name),
    (select jsonb_build_array(jsonb_build_object('line_id', r.lines #>> '{0,line_id}', 'quantity', '1')) from public.customer_order_revisions r
      where r.order_id = current_setting(p_name)::uuid), gen_random_uuid()));
end $f$;
-- the total the preview says and the one the closing takes, with the VAT rule and the share of VAT the order holds then
create function pg_temp.closed(p_name text) returns text language plpgsql as $f$
declare
  v_total text := pg_temp.run_as(1, format('select public.customer_order_rest_preview_v1(%L, %L, 1)::jsonb ->> ''total_after''', pg_temp.u(101), current_setting(p_name)));
  v text;
begin
  if v_total like 'ERR %' then return v_total; end if;
  v := pg_temp.run_as(1, format('select public.close_customer_order_rest_v1(%L, %L, 1, ''Sold out'', %L, %L)::text', pg_temp.u(101), current_setting(p_name),
                                gen_random_uuid(), v_total));
  if v not like '{%' then return v; end if;
  return (select concat_ws(' ', v_total, r.frozen #>> '{totals,total_cents}', r.frozen #>> '{lines,0,vat_category}',
                           r.frozen #>> '{lines,0,commercial,tax_facts,free_of_vat,sender}')
            from public.customer_order_revisions r where r.order_id = current_setting(p_name)::uuid order by r.revision desc limit 1);
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": true}' where id = pg_temp.u(101);
do $$ begin perform pg_temp.part_delivered('o.part'); perform pg_temp.part_delivered('o.gone'); perform pg_temp.part_delivered('o.lost'); perform pg_temp.part_delivered('o.moved'); end $$;
select is(pg_temp.closed('o.part'), '1000 1000 K business', 'an order free of VAT is closed after a part delivery, and the preview says the same total');
do $$ begin perform pg_temp.checked('c.de', 'invalid', 0); end $$;
select is(pg_temp.closed('o.gone'), '1000 1000 K business', 'a number that is invalid by then changes neither the total nor the closing');
select set_config('c.kept', (select identity::text from public.managed_identities where member_id = current_setting('c.de')::uuid), false);
set local session_replication_role = replica;
update public.managed_identities set identity = identity || '{"country_code": "FR", "postal_code": "34120"}' where member_id = current_setting('c.de')::uuid;
set local session_replication_role = origin;
select is(pg_temp.closed('o.moved'), '1000 1000 K business', 'nor does a customer that moved to the seller''s country');
set local session_replication_role = replica;
update public.managed_identities set identity = current_setting('c.kept')::jsonb where member_id = current_setting('c.de')::uuid;
set local session_replication_role = origin;
-- a line the confirmed order does not hold has no rule to read
set local session_replication_role = replica;
update public.customer_order_revisions set frozen = jsonb_set(frozen, '{lines}', '[]') where order_id = current_setting('o.lost')::uuid;
set local session_replication_role = origin;
select is(pg_temp.closed('o.lost'), 'ERR DKQ06 line_1_goods_vat_id_invalid', 'where the rule cannot be read, what is missing is named');
select is((public.customer_quote_dry_run(pg_temp.u(101), (select m from public.members m where m.id = pg_temp.u(201)), current_setting('c.de')::uuid,
    r.lines, pg_temp.today(), public.document_goods_abroad(pg_temp.u(101), current_setting('c.de')::uuid, r.header, r.lines, null, r.order_id))) -> 'missing',
  '["line_1_goods_vat_id_invalid"]'::jsonb, 'a dry run names what the answer lacks by itself, so that no caller can drop it')
  from public.customer_order_revisions r where r.order_id = current_setting('o.lost')::uuid;
-- a return takes the rule of the order it returns, and there is none without one
create function pg_temp.returned(p_name text, p_source text) returns text language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(1, format('select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, '''', '''', %L::jsonb, %L::jsonb)::text',
    pg_temp.u(101), current_setting('c.de'),
    (select jsonb_build_array(r.lines -> 0 || '{"quantity": "1"}') from public.customer_order_revisions r where r.order_id = current_setting('o.gone')::uuid
      order by r.revision desc limit 1),
    pg_temp.sent('a.de', '{"sender": "business"}') || jsonb_strip_nulls(jsonb_build_object('order_type', 'return', 'returns_order_id', p_source))));
  if v not like '{%' then return v; end if;
  perform set_config(p_name, v::jsonb ->> 'order_id', false);
  v := pg_temp.confirm(current_setting(p_name));
  -- read after it: one statement would still see the draft
  return concat_ws(' ', v, (select r.frozen #>> '{lines,0,vat_category}' from public.customer_order_revisions r
    where r.order_id = current_setting(p_name)::uuid));
end $f$;
select is(pg_temp.returned('o.back', current_setting('o.gone')), 'ok K', 'a return takes the VAT rule of the order it returns, whatever the number is today');
select is(pg_temp.returned('o.stray', null), 'ERR DKQ06 returns_order_id', 'one of no order is refused, so a return always has a rule to take');

-- ── the papers of an issued invoice ── they are kept beside it: the invoice, its VAT and the return stay as they were
create temp table proofs_before as select md5(i::text) invoice, pg_temp.stated(i.id) stated from pg_temp.the('i.de') i;
create function pg_temp.proof(p_kind text, p_issuer text) returns jsonb language sql as $$
  select pg_temp.must(1, format('select public.record_goods_proof_v1(%L, %L, null, %L, %L, ''R-1'', %L, '''')::text',
    pg_temp.u(101), current_setting('i.de'), p_kind, p_issuer, pg_temp.today()))::jsonb
$$;
select is(pg_temp.proof('transport', 'Nord Fracht') #>> '{ways,0,missing}', '["second_paper"]', 'an invoice issued from an order asks for its papers');
select is(pg_temp.proof('carrier_invoice', 'Banque du Sud') #>> '{ways,0,missing}', '[]', 'until two of two issuers are there');
select is((select concat_ws(' ', md5(i::text) = b.invoice, pg_temp.stated(i.id) = b.stated) from pg_temp.the('i.de') i, proofs_before b), 't t',
  'the invoice, its VAT and the return are what they were');

-- ── the credit note ──
do $$ begin
  perform set_config('n.de', pg_temp.must(1, format('select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb, %L)::text', pg_temp.u(101), current_setting('i.de'), pg_temp.u(713),
    jsonb_build_array(jsonb_build_object('line_id', (select i.lines #>> '{0,commercial,line_id}' from pg_temp.the('i.de') i), 'quantity', '2')), 'Two came back')), false);
end $$;
select is((select concat_ws(' ', l ->> 'vat_category', l ->> 'amount_cents') || ' / ' || pg_temp.stated(i.id) from public.invoices i, jsonb_array_elements(i.lines) l
            where i.credit_of_invoice_id = current_setting('i.de')::uuid), 'K -2000 / K -2000 ' || pg_temp.today(), 'a credit note takes the sale back, on its own day');
select is((select l #>> '{commercial,tax_facts,free_of_vat,to}' from public.invoices i, jsonb_array_elements(i.lines) l where i.credit_of_invoice_id = current_setting('i.de')::uuid),
  'DE', 'and says the country the goods went to, as its electronic form must');
-- ── a customer with a VAT number in more than one country ──
-- Whoever may write the first number of a customer keeps, reads and removes the others.
create function pg_temp.number_as(n int, p_customer text, p_number text) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.save_customer_vat_number_v1(%L, %L, %L) #>> ''{numbers,0,country}''', pg_temp.u(101), current_setting(p_customer), p_number))
$$;
-- the header of the draft of the order [p_order]
create function pg_temp.header(p_order text) returns jsonb language sql stable security definer as $$
  select r.header from public.customer_order_revisions r where r.order_id = current_setting(p_order)::uuid order by r.revision desc limit 1
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
do $$ begin
  perform set_config('c.two', pg_temp.must(1, format('select public.billing_customer_create_v1(%L, %L::jsonb, ''business'')::text', pg_temp.u(101),
    pg_temp.party('Elbe GmbH', 'DE') || '{"vat_id": "ATU12345678"}')), false);
  perform pg_temp.address('a.two', 721, 'c.two', '{"label": "Lager", "street": "Elbweg 4", "postal_code": "20095", "city": "Hamburg", "country_code": "DE"}');
end $$;
select is(pg_temp.number_as(1, 'c.two', ' de 123 456 789'), 'DE', 'the country of a further number is read from the number');
select is(pg_temp.number_as(1, 'c.two', 'ATU99999999'), 'ERR DKU25 first', 'the country of the first number has that one');
select is(pg_temp.number_as(1, 'c.two', '123456789'), 'ERR DKU25 country', 'a number without its country is refused');
select is(pg_temp.number_as(9, 'c.two', 'IT12345678901'), 'ERR DKN01', 'who may not write the first number writes no other');
update public.workspaces set feature_flags = feature_flags || '{"goodsDelivery": true, "vatManagement": true, "supplyClassification": true, "viesVerification": true}' where id = pg_temp.u(101);
select set_config('n.de', (select id::text from public.customer_vat_numbers where member_id = current_setting('c.two')::uuid), false);
select is((public.vies_check_subject(pg_temp.u(101), current_setting('c.two')::uuid, x.id) ->> 'vat_id'), x.vat, x.why)
  from (values (null::uuid, 'ATU12345678', 'the check asks about the first number when none is named'),
               (current_setting('n.de')::uuid, 'de 123 456 789', 'and about the one that is named')) x (id, vat, why)
 where set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true) <> '';
select set_config('o.two', pg_temp.order_of('c.two', pg_temp.sent('a.two', '{"sender": "business"}')), false);
select is(pg_temp.save(current_setting('o.two'), 'c.two', '{"buyer_vat_id": "FR40303265045"}'), 'ERR DKQ06 buyer_vat_id', 'a document takes no number its customer does not have');
select is((select public.document_goods_abroad(pg_temp.u(101), current_setting('c.two')::uuid, pg_temp.header('o.two') || h, '[{"line_id": "l-1", "supply": "goods"}]', null, null) #>> '{sale,vat_id}'), n, w)
  from (values ('{}'::jsonb, 'de 123 456 789', 'the number of the country the goods go to is proposed'),
               ('{"buyer_vat_id": "ATU12345678"}', 'ATU12345678', 'the number a person chose holds'),
               ('{"buyer_vat_id": "IT12345678901"}', 'de 123 456 789', 'a number that is gone is proposed anew')) x (h, n, w);
do $$ begin
  perform pg_temp.must(1, format('select %L', pg_temp.save(current_setting('o.two'), 'c.two', '{"buyer_vat_id": "ATU 12345678"}')));
  perform pg_temp.must(1, format('select %L', pg_temp.save(current_setting('o.two'), 'c.two', '{"goods_way": {"sender": "carrier_business"}}')));
end $$;
select is(pg_temp.header('o.two') ->> 'buyer_vat_id', 'ATU12345678', 'the choice stands in the header, and a header without it wipes nothing');
do $$ begin
  perform pg_temp.must(1, format('select %L', pg_temp.save(current_setting('o.two'), 'c.two', '{"buyer_vat_id": "DE123456789"}')));
  perform set_config('request.jwt.claims', '', true);
  perform public.record_vies_check(current_setting('c.two')::uuid, 'de 123 456 789', 'valid', 'TWO1', '', current_setting('n.de')::uuid);
end $$;
select is((select concat_ws('|', m.vies_status, n.vies_status, n.vies_consultation) from public.members m join public.customer_vat_numbers n on n.member_id = m.id
            where m.id = current_setting('c.two')::uuid), 'valid|TWO1', 'the answer stands with the number it is about');
update public.customer_vat_numbers set vies_status = 'invalid' where id = current_setting('n.de')::uuid;
select is((select vies_status from public.customer_vat_numbers where id = current_setting('n.de')::uuid), 'valid', 'nobody but the checking function writes an answer');
select is(pg_temp.confirm(current_setting('o.two')), 'ok', 'the order is confirmed with the check of the further number');
do $$ begin perform pg_temp.invoice('i.two', current_setting('o.two'), pg_temp.today(), 722); end $$;
select is((select concat_ws('|', i.parties #>> '{buyer,vat_id}', i.parties #>> '{goods_vat_check,vat_id}', i.parties #>> '{goods_vat_check,consultation}',
                            i.legal_snapshot #>> '{vies,consultation}') from pg_temp.the('i.two') i),
  'de 123 456 789|de 123 456 789|TWO1|TWO1', 'the invoice freezes the number it was sold with as the one of its buyer, with its check');
select is(pg_temp.number_as(1, 'c.two', 'DE 100000017'), 'DE', 'one country has one number: another one replaces it');
select is((select vies_status from public.customer_vat_numbers where id = current_setting('n.de')::uuid), null, 'and has no answer yet');
select throws_ok(format('select public.record_vies_check(%L, %L, %L, %L, %L, %L)', current_setting('c.two'), 'de 123 456 789', 'valid', '', '', current_setting('n.de')),
  'DKU04', null, 'a late answer about the replaced number is not kept') where set_config('request.jwt.claims', '', true) = '';
select is(pg_temp.run_as(1, format('select public.remove_customer_vat_number_v1(%L, %L, %L) -> ''numbers''', pg_temp.u(101), current_setting('c.two'), current_setting('n.de'))), '[]', 'a number can be removed');
select is((select i.parties #>> '{buyer,vat_id}' from pg_temp.the('i.two') i), 'de 123 456 789', 'and the invoice keeps it');

-- ── two records of one customer become one ──
do $$ begin
  perform set_config('c.twin', pg_temp.must(1, format('select public.billing_customer_create_v1(%L, %L::jsonb, ''business'')::text', pg_temp.u(101),
    pg_temp.party('Elbe GmbH', 'DE') || '{"vat_id": "ATU12345678"}')), false);
  perform pg_temp.number_as(1, 'c.two', 'DE123456789');
  perform pg_temp.number_as(1, 'c.twin', 'DE999999999');
  perform pg_temp.number_as(1, 'c.twin', 'IT12345678901');
end $$;
select matches(pg_temp.run_as(1, format('select public.records_join_v1(%1$L, %2$L, %3$L, public.records_join_preview_v1(%1$L, %2$L, %3$L) -> ''one_stays'' ->> ''revision'', %4$L)::text',
  pg_temp.u(101), current_setting('c.two'), current_setting('c.twin'), pg_temp.u(723))), '^[{]', 'the two records are joined');
select is((select string_agg(n.vat_id, ' ' order by n.country collate "C") from public.customer_vat_numbers n where n.member_id = current_setting('c.two')::uuid),
  'DE123456789 IT12345678901', 'the record that stays keeps its number of a country and takes the one it has none for');

-- ── the newest answer about a number holds ──
do $$ begin
  perform set_config('c.turn', pg_temp.must(1, format('select public.billing_customer_create_v1(%L, %L::jsonb, ''business'')::text', pg_temp.u(101), pg_temp.party('Alster GmbH', 'DE'))), false);
  perform pg_temp.checked('c.turn', 'valid', 3);
end $$;
update public.billing_parties set vat_id = 'ATU12345678' where member_id = current_setting('c.turn')::uuid;
do $$ begin
  perform pg_temp.number_as(1, 'c.turn', 'DE123456789');
  perform set_config('request.jwt.claims', '', true);
  perform public.record_vies_check(current_setting('c.turn')::uuid, 'DE123456789', 'invalid', '', '',
    (select id from public.customer_vat_numbers where member_id = current_setting('c.turn')::uuid));
end $$;
select is((select concat_ws(' ', a #>> '{sale,vat_id}', a #>> '{sale,check}', a #>> '{lines,0,answer}')
             from public.document_goods_abroad(pg_temp.u(101), current_setting('c.turn')::uuid, '{"goods_way": {"sender": "business", "to": "DE"}}',
                                               '[{"line_id": "l-1", "supply": "goods"}]', null, null) a),
  'DE123456789 invalid vat_id_invalid', 'a number that was the first one and is a further one now has the newest answer about it, not the older one');

-- ── what goes with a customer ──
select is((select count(*)::int from public.customer_vat_numbers n where n.member_id in (current_setting('c.two')::uuid, current_setting('c.twin')::uuid)), 3,
  'both joined records hold numbers');
do $$ begin perform public.member_records_erase(pg_temp.u(101), current_setting('c.two')::uuid); end $$;
select is((select count(*)::int from public.customer_vat_numbers n where n.member_id in (current_setting('c.two')::uuid, current_setting('c.twin')::uuid)), 0,
  'erasing a customer takes the further numbers of every record of it');
select is((select i.parties #>> '{buyer,vat_id}' from pg_temp.the('i.two') i), 'de 123 456 789', 'and an issued invoice stays as it was');
do $$ begin
  perform set_config('c.once', pg_temp.must(1, format('select public.billing_customer_create_v1(%L, %L::jsonb, ''business'')::text', pg_temp.u(101), pg_temp.party('Einmal GmbH', 'DE'))), false);
  perform pg_temp.number_as(1, 'c.once', 'IT12345678901');
end $$;
update public.members set one_time = true where id = current_setting('c.once')::uuid;
select is(public.one_time_customer_release(pg_temp.u(101), current_setting('c.once')::uuid), true, 'a one-time customer nothing refers to is released with its further numbers');
select * from finish();
rollback;
