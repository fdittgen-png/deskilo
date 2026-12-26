-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A line of an invoice says whether it sells goods or a service (1417), under its own key "sells". The month's invoice says it
-- for a charge from the catalogue, by the service it names, and for a rental, a package and a guest pass; a charge that names
-- no service, one whose service is gone, an adjustment and a payment say nothing. A line typed freely keeps the answer it was
-- sent, another word is refused, no answer is allowed; a catalogue service and an item are never asked. The answer goes from a
-- quote to its order, its deposit and its invoice, to a credit note and to regrouped invoices. The VAT, its category, the tax
-- point and the frozen rules are the same with and without it. Rolled back.
begin;
select plan(37);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00005600' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.today() returns date language sql stable security definer as $$ select public.workspace_today(pg_temp.u(101)) $$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'sells-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 2) n;
-- 1 the owner, 2 a member billed by the month
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, booking_rules)
values (pg_temp.u(101), 'Goods or service', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
        '{"invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "placeBooking": true, "billingCustomers": true, "spaceRental": true, "customerQuotes": true, "salesOrders": true, "services": true, "stockManagement": true, "guestPasses": true, "invoiceSettlement": true}',
        'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
        '4 avenue de Castelnau, 34120 Pézenas',
        '{"open_weekdays":[1,2,3,4,5,6,7],"granularity":"flexible","work_start_minutes":0,"work_end_minutes":1440,"min_duration_minutes":1}');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
delete from public.validation_policies where workspace_id = pg_temp.u(101);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at, subscription_pct, customer_capacity) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01', 100, null),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01', 0, 'consumer');
update public.profiles set display_name = 'Ana Martin', first_name = 'Ana', last_name = 'Martin', street = '1 rue X',
       postal_code = '75001', city = 'Paris', country_code = 'FR' where id = pg_temp.u(2);
insert into public.members (id, workspace_id, user_id, status, origin, subscription_pct, overage_policy, customer_capacity) values
  (pg_temp.u(211), pg_temp.u(101), null, 'customer', 'delegated', 0, 'blocked', 'consumer');
insert into public.billing_parties (member_id, workspace_id, company, street, city, postal_code, country_code)
values (pg_temp.u(211), pg_temp.u(101), 'Atelier Plume', '2 rue Y', 'Pézenas', '34120', 'FR');
insert into public.services (id, workspace_id, name, price_cents, supply_class, stockable) values
  (pg_temp.u(401), pg_temp.u(101), 'Notebook', 500, 'general', true),
  (pg_temp.u(402), pg_temp.u(101), 'Mail handling', 1500, 'general', false);
-- what is on hand is not the question here
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'stock.allow_negative', 'true'::jsonb);
insert into public.levels (id, workspace_id, name) values (pg_temp.u(501), pg_temp.u(101), 'Ground');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u(502), pg_temp.u(101), pg_temp.u(501), 'Office 1', 0, 0, 10, 10),
  (pg_temp.u(503), pg_temp.u(101), pg_temp.u(501), 'Open space', 20, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, x, y, w, h) values (pg_temp.u(504), pg_temp.u(101), pg_temp.u(503), 1, 1, 4, 2);
insert into public.seats (id, workspace_id, desk_id, x, y) values (pg_temp.u(505), pg_temp.u(101), pg_temp.u(504), 1, 1);

-- as person n: the text of a scalar, or ERR with the code and the detail
create function pg_temp.q(n int, p_sql text) returns text language plpgsql as $f$
declare v text; v_detail text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  return coalesce(v, 'null');
exception when others then
  get stacked diagnostics v_detail = pg_exception_detail;
  execute 'reset role';
  return 'ERR ' || sqlstate || ' ' || coalesce(nullif(v_detail, ''), sqlerrm);
end $f$;
-- what each line of [p_lines] says, in the order of the lines: its label and its answer
create function pg_temp.said(p_lines jsonb) returns text language sql as $$
  select string_agg(coalesce(nullif(split_part(l ->> 'label', ' · ', 1), ''), l ->> 'description', l ->> 'kind') || '=' ||
                    coalesce(l #>> '{commercial,sells}', l ->> 'sells', '-'), ', ' order by o)
    from jsonb_array_elements(p_lines) with ordinality x(l, o);
$$;
create function pg_temp.of_invoice(p_id text) returns text language sql as $$
  select pg_temp.said(i.lines) from public.invoices i where i.id = p_id::uuid;
$$;
-- a free line; p_more adds or replaces keys
create function pg_temp.line(p_label text, p_more jsonb default '{}') returns jsonb language sql as $$
  select jsonb_build_object('description', p_label, 'quantity', '3', 'unit_price', '9.99', 'basis', 'gross', 'supply', 'general',
    'base_quantity', '1', 'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'C62')) || p_more;
$$;
create function pg_temp.save(p_lines jsonb) returns text language sql as $$
  select pg_temp.q(1, format('select public.save_standalone_invoice_draft_v1(%L, null, null, %L, %L, %L, %L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(211), pg_temp.today(), pg_temp.today() + 30, '', '', p_lines));
$$;
-- saves and issues; the invoice's id or the refusal
create function pg_temp.issue(p_lines jsonb) returns text language plpgsql as $f$
declare v text := pg_temp.save(p_lines);
begin
  if v like 'ERR%' then return 'SAVE ' || v; end if;
  v := pg_temp.q(1, format('select public.issue_standalone_invoice_v1(%L, %L, 1, gen_random_uuid())::text', pg_temp.u(101), v::jsonb ->> 'draft_id'));
  return case when v like 'ERR%' then v else v::jsonb ->> 'invoice_id' end;
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── the month's invoice ─────────────────────────────────────────────────────────────────────────────────────────────
-- a charge booked from the catalogue as event_ledger_entry books it, in the month p_period
create function pg_temp.sold(p_label text, p_service uuid, p_period text) returns void language plpgsql as $f$
declare v_event uuid;
begin
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (pg_temp.u(101), 'expense', 'submitted', pg_temp.u(201), pg_temp.u(202),
          jsonb_strip_nulls(jsonb_build_object('service_id', p_service, 'name', p_label, 'amount_cents', 1200)), 'pending')
  returning id into v_event;
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, event_id, vat_percent)
  values (pg_temp.u(101), pg_temp.u(202), 'charge', 'service', 1200, p_label, p_period, v_event, 20);
end $f$;
create function pg_temp.month(p_member uuid, p_period text) returns text language sql as $$
  select string_agg(x, ', ' order by x collate "C") from regexp_split_to_table(pg_temp.said(public.invoice_lines_for(p_member, p_period)), ', ') x;
$$;
-- the owner reads the months; the statement behind them is shown to nobody else
do $$ begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
  perform pg_temp.sold('Article', pg_temp.u(401), '2032-01');
  perform pg_temp.sold('Service', pg_temp.u(402), '2032-02');
  perform pg_temp.sold('Article', pg_temp.u(401), '2032-03');
  perform pg_temp.sold('Service', pg_temp.u(402), '2032-03');
  perform pg_temp.sold('Gone', pg_temp.u(499), '2032-04');
  perform pg_temp.sold('Nameless', null, '2032-04');
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, vat_percent) values
    (pg_temp.u(101), pg_temp.u(202), 'charge', 'adjustment', 300, 'Rounding', '2032-04', 20),
    (pg_temp.u(101), pg_temp.u(202), 'credit', 'adjustment', 100, 'Discount', '2032-04', 20),
    (pg_temp.u(101), pg_temp.u(202), 'charge', 'package', 900, 'Ten days', '2032-04', 20);
end $$;
select is(pg_temp.month(pg_temp.u(202), '2032-01'), 'Article=goods', 'an article from the stock sells goods');
select is(pg_temp.month(pg_temp.u(202), '2032-02'), 'Service=service', 'a service of the catalogue sells a service');
select is(pg_temp.month(pg_temp.u(202), '2032-03'), 'Article=goods, Service=service', 'each charge speaks for itself');
select is(pg_temp.month(pg_temp.u(202), '2032-04'), 'Discount=-, Gone=-, Nameless=-, Rounding=-, Ten days=service',
          'a service that is gone or not named, an adjustment and a credit say nothing; a package is a service');
update public.services set stockable = true where id = pg_temp.u(402);
select is(pg_temp.month(pg_temp.u(202), '2032-02'), 'Service=goods', 'it is said by what the service is when the invoice is made');
update public.services set stockable = false where id = pg_temp.u(402);
select is((select string_agg(coalesce(l ->> 'supply', '-') || ' ' || trim_scale((l ->> 'vat_percent')::numeric) || ' ' || (l ->> 'amount_cents'), ', ' order by o)
             from jsonb_array_elements(public.invoice_lines_for(pg_temp.u(202), '2032-03')) with ordinality x(l, o)),
          'general 20 1200, general 20 1200', 'what VAT reads of the two charges is the same');

do $$ begin
  perform pg_temp.q(1, format('select public.set_space_rental_fees_v1(%L, %L, null, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(502),
    '[{"unit":"hour","fee_cents":2400}]'));
  insert into public.reservations (id, workspace_id, member_id, office_id, starts_at, ends_at, status, rented)
  values (pg_temp.u(601), pg_temp.u(101), pg_temp.u(202), pg_temp.u(502), '2032-06-01 10:00+02', '2032-06-01 12:00+02', 'reserved', true);
  perform set_config('t.offer', pg_temp.q(1, format('select public.save_guest_pass_offer(%L, null, %L, %L, 600, null, true)::text',
    pg_temp.u(101), 'Hourly pass', 'hour')), true);
  perform set_config('t.pass', pg_temp.q(1, format(
    'select public.sell_guest_pass(%L, %L, %L::jsonb, %L, %L, %L, %L, false, %L, 1)::text', pg_temp.u(101), current_setting('t.offer'),
    '{"first_name": "Gil", "last_name": "Guest", "street": "3 rue Z", "postal_code": "34120", "city": "Pézenas", "country_code": "FR"}',
    pg_temp.u(505), ((pg_temp.today() + 3)::timestamp + interval '10 hours') at time zone 'Europe/Paris',
    ((pg_temp.today() + 3)::timestamp + interval '12 hours') at time zone 'Europe/Paris', pg_temp.u(602), 'card')), true);
end $$;
select is((select string_agg(coalesce(l ->> 'sells', '-'), ', ') from jsonb_array_elements(public.invoice_lines_for(pg_temp.u(202), '2032-06')) l),
          'service', 'a rental on the month''s invoice sells a service');
select is((select string_agg(coalesce(l ->> 'sells', '-'), ', ') from public.invoices i, jsonb_array_elements(i.lines) l
            where i.id = (current_setting('t.pass')::jsonb ->> 'invoice_id')::uuid), 'service', 'a guest pass sells a service');

-- the issued months keep the answer, and an invoice that regroups them as well
do $$ begin
  perform set_config('t.jan', pg_temp.q(1, format('select public.create_invoice(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(202), '2032-01')), true);
  perform set_config('t.feb', pg_temp.q(1, format('select public.create_invoice(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(202), '2032-02')), true);
  update public.services set stockable = true where id = pg_temp.u(402);
  perform set_config('t.both', pg_temp.q(1, format('select public.settle_invoices(%L, %L, array[%L, %L]::uuid[])::text', pg_temp.u(101),
    pg_temp.u(202), current_setting('t.jan'), current_setting('t.feb'))), true);
  update public.services set stockable = false where id = pg_temp.u(402);
end $$;
select is(pg_temp.of_invoice(current_setting('t.jan')) || ', ' || pg_temp.of_invoice(current_setting('t.feb')),
          'Article=goods, Service=service', 'an issued invoice of a month keeps what its charge sold');
select is(pg_temp.of_invoice(current_setting('t.both')), 'Article=goods, Service=service', 'an invoice that regroups them says the same');

-- ── a line typed freely, and what is never asked ────────────────────────────────────────────────────────────────────
do $$ begin
  perform set_config('t.free', pg_temp.issue(jsonb_build_array(pg_temp.line('Mugs', '{"sells": "goods"}'),
    pg_temp.line('Advice', '{"sells": "service"}'), pg_temp.line('Thing'), pg_temp.line('Empty', '{"sells": ""}'),
    pg_temp.line('Mail', jsonb_build_object('sells', 'goods', 'service_id', pg_temp.u(402))))), true);
end $$;
select is(pg_temp.of_invoice(current_setting('t.free')), 'Mugs=goods, Advice=service, Thing=-, Empty=-, Mail=service',
          'a free line keeps its answer, none is allowed, and a catalogue service is a service whatever was sent');
select is(pg_temp.save(jsonb_build_array(pg_temp.line('Notebook', jsonb_build_object('sells', 'service', 'supply', 'goods', 'item_id', pg_temp.u(401)))))::jsonb #> '{lines,0,sells}',
          null, 'a stock item keeps no answer: its supply says it');
select is(pg_temp.issue(jsonb_build_array(pg_temp.line('Mugs', '{"sells": "goods"}'), pg_temp.line('Thing', '{"sells": "maybe"}'))),
          'ERR DKI01 line_2_sells', 'another word is refused with the line it stands on');
select is(pg_temp.issue(jsonb_build_array(pg_temp.line('Thing', '{"sells": "Goods"}'))), 'ERR DKI01 line_1_sells', 'the word is read as it is written');
select is((public.standalone_invoice_line_v1(pg_temp.line('Rental', jsonb_build_object('sells', 'goods', 'supply', 'property', 'line_id', gen_random_uuid(),
             'reservation_charge_id', gen_random_uuid())), 1, 'EUR', 20, 'S', pg_temp.today()) #>> '{line,commercial,sells}'), 'service',
          'a rental is a service whatever was sent');

-- ── the VAT does not move ───────────────────────────────────────────────────────────────────────────────────────────
-- everything an invoice of one free line freezes, but its own identity, its payment references and the answer
create function pg_temp.frozen(p_id text) returns text language sql as $$
  select concat_ws(' | ', (select jsonb_agg((l #- '{commercial,sells}') #- '{commercial,line_id}')::text from jsonb_array_elements(i.lines) l),
                   i.vat_totals::text, i.total_cents, i.service_date, i.due_on, (i.legal_snapshot - 'fingerprint' - 'rf' - 'qrr')::text)
    from public.invoices i where i.id = p_id::uuid;
$$;
do $$ begin
  perform set_config('t.v0', pg_temp.issue(jsonb_build_array(pg_temp.line('Same'))), true);
  perform set_config('t.v1', pg_temp.issue(jsonb_build_array(pg_temp.line('Same', '{"sells": "service"}'))), true);
  perform set_config('t.v2', pg_temp.issue(jsonb_build_array(pg_temp.line('Same', '{"sells": "goods"}'))), true);
end $$;
select ok(pg_temp.frozen(current_setting('t.v0')) like '%"tax_point"%' and pg_temp.frozen(current_setting('t.v0')) like '%vat_exigibility%',
          'the comparison holds the tax point and the rule by which the tax falls due');
select is(pg_temp.frozen(current_setting('t.v1')), pg_temp.frozen(current_setting('t.v0')), 'answered service, everything about the VAT is as without an answer');
select is(pg_temp.frozen(current_setting('t.v2')), pg_temp.frozen(current_setting('t.v0')), 'answered goods as well');
select is((select string_agg(l ->> 'supply', ',') from public.invoices i, jsonb_array_elements(i.lines) l where i.id = current_setting('t.v2')::uuid),
          'general', 'goods in the answer is no supply of goods for the VAT');

-- ── a credit note ───────────────────────────────────────────────────────────────────────────────────────────────────
create function pg_temp.credit(p_invoice text, p_quantity text) returns text language sql as $$
  select pg_temp.q(1, format('select public.issue_invoice_credit_note_v1(%L, %L, gen_random_uuid(), %L::jsonb)::text', pg_temp.u(101), p_invoice,
    (select jsonb_build_array(jsonb_build_object('line_id', i.lines #>> '{0,commercial,line_id}', 'quantity', p_quantity))
       from public.invoices i where i.id = p_invoice::uuid)));
$$;
do $$ begin
  perform set_config('t.credit', pg_temp.credit(current_setting('t.v2'), '1'), true);
end $$;
select is((select l #>> '{commercial,sells}' from public.invoices i, jsonb_array_elements(i.lines) l
            where i.id = (current_setting('t.credit')::jsonb ->> 'invoice_id')::uuid), 'goods', 'a credit note says what the line it takes back sold');

-- ── a quote, its order, its deposit and its invoice ─────────────────────────────────────────────────────────────────
create function pg_temp.quote(p_lines jsonb) returns text language sql as $$
  select pg_temp.q(1, format($s$select public.save_customer_quote_draft_v1(%L, null, null, %L, null, null, '', 'PO-77', '', %L::jsonb)::text$s$,
    pg_temp.u(101), pg_temp.u(211), p_lines));
$$;
create function pg_temp.accepted(p_quote text) returns void language plpgsql as $f$
begin
  perform pg_temp.q(1, format('select public.send_customer_quote_v1(%L, %L, 1, 1)::text', pg_temp.u(101), p_quote));
  perform pg_temp.q(1, format($s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', pg_temp.today(), 'email', 'mail')::text$s$,
    pg_temp.u(101), p_quote));
end $f$;
create function pg_temp.quote_lines(p_quote text) returns text language sql as $$
  select pg_temp.said(r.lines) from public.customer_quote_revisions r where r.quote_id = p_quote::uuid;
$$;
create function pg_temp.order_lines(p_order text) returns text language sql as $$
  select pg_temp.said(r.lines) from public.customer_order_revisions r where r.order_id = p_order::uuid;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
do $$ begin
  perform set_config('t.quote', pg_temp.quote(jsonb_build_array(pg_temp.line('Mugs', '{"sells": "goods"}'),
    pg_temp.line('Advice', '{"sells": "service"}'), pg_temp.line('Thing'),
    pg_temp.line('Mail', jsonb_build_object('sells', 'goods', 'service_id', pg_temp.u(402))),
    pg_temp.line('Notebook', jsonb_build_object('sells', 'service', 'supply', 'goods', 'item_id', pg_temp.u(401)))))::jsonb ->> 'quote_id', true);
  perform pg_temp.accepted(current_setting('t.quote'));
  perform set_config('t.order', pg_temp.q(1, format('select public.create_order_from_quote_v1(%L, %L)::text',
    pg_temp.u(101), current_setting('t.quote')))::jsonb ->> 'order_id', true);
  perform pg_temp.q(1, format('select public.confirm_customer_order_v1(%L, %L, 1, 1)::text', pg_temp.u(101), current_setting('t.order')));
  perform pg_temp.q(1, format('select public.prepare_order_invoice_v1(%L, %L, pg_temp.today(), pg_temp.today() + 30)::text',
    pg_temp.u(101), current_setting('t.order')));
  perform set_config('t.billed', pg_temp.q(1, format('select public.invoice_customer_order_v1(%L, %L, 1, gen_random_uuid())::text',
    pg_temp.u(101), current_setting('t.order'))), true);
end $$;
select is(pg_temp.quote_lines(current_setting('t.quote')), 'Mugs=goods, Advice=service, Thing=-, Mail=service, Notebook=-',
          'a quote keeps the answer, writes it for a catalogue service and drops it for an item');
select is(pg_temp.order_lines(current_setting('t.order')), pg_temp.quote_lines(current_setting('t.quote')), 'the order says what the quote said');
select is(pg_temp.of_invoice(current_setting('t.billed')::jsonb ->> 'invoice_id'),
          'Mugs=goods, Advice=service, Thing=-, Mail=service, Notebook=-', 'and so does the invoice of the order');
select is((select l ->> 'supply' from public.invoices i, jsonb_array_elements(i.lines) l
            where i.id = (current_setting('t.billed')::jsonb ->> 'invoice_id')::uuid and l ->> 'label' like 'Notebook%'), 'goods',
          'the item says goods by its supply');
select is(pg_temp.quote(jsonb_build_array(pg_temp.line('Thing', '{"sells": "maybe"}'))), 'ERR DKQ06 line_1_sells', 'another word is refused in a quote');
select is(pg_temp.q(1, format($s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, '', '', %L::jsonb)::text$s$,
    pg_temp.u(101), pg_temp.u(211), jsonb_build_array(pg_temp.line('Thing', '{"sells": "maybe"}')))), 'ERR DKQ06 line_1_sells', 'and in an order');

-- the deposit of an accepted quote: what its lines answered, where they agree
create function pg_temp.deposit(p_lines jsonb) returns text language plpgsql as $f$
declare v_quote text := pg_temp.quote(p_lines)::jsonb ->> 'quote_id'; v_invoice uuid;
begin
  perform pg_temp.accepted(v_quote);
  perform pg_temp.q(1, format('select public.prepare_quote_deposit_v1(%L, %L, 30, null, pg_temp.today())::text', pg_temp.u(101), v_quote));
  v_invoice := (pg_temp.q(1, format('select public.issue_quote_deposit_v1(%L, %L, 1, gen_random_uuid())::text', pg_temp.u(101), v_quote))::jsonb
                  ->> 'invoice_id')::uuid;
  perform set_config('t.deposit_quote', v_quote, true);
  perform set_config('t.deposit_invoice', v_invoice::text, true);
  return (select string_agg((l #>> '{commercial,deposit,for}') || '/' || coalesce(l #>> '{commercial,sells}', '-'), ', ' order by o)
            from public.invoices i, jsonb_array_elements(i.lines) with ordinality x(l, o)
           where i.id = v_invoice);
end $f$;
select is(pg_temp.deposit(jsonb_build_array(pg_temp.line('Mugs', '{"sells": "goods"}'))), 'service/goods',
          'the deposit of a free line answered goods says goods, and is asked for as before');
insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status, matched_at)
select i.workspace_id, i.id, i.total_cents, 'exact', 'confirmed', now() from public.invoices i where i.id = current_setting('t.deposit_invoice')::uuid;
select is((select string_agg(coalesce(l #>> '{commercial,deposit,role}', 'line') || '=' || coalesce(l #>> '{commercial,sells}', '-'), ', ' order by o)
             from jsonb_array_elements(pg_temp.q(1, format('select public.prepare_quote_conversion_v1(%L, %L, pg_temp.today(), pg_temp.today() + 30)::text',
                    pg_temp.u(101), current_setting('t.deposit_quote')))::jsonb #> '{preview,preview,lines}') with ordinality x(l, o)),
          'line=goods, deducted=goods', 'and the invoice that deducts it bills goods alone');
select is(pg_temp.deposit(jsonb_build_array(pg_temp.line('Thing'))), 'service/-', 'without an answer it says nothing new');
select is(pg_temp.deposit(jsonb_build_array(pg_temp.line('Mugs', '{"sells": "goods"}'), pg_temp.line('Advice', '{"sells": "service"}'))), 'service/-',
          'nor where the lines of one part disagree');
select is(pg_temp.deposit(jsonb_build_array(pg_temp.line('Mugs', '{"sells": "goods"}'), pg_temp.line('Thing'))), 'service/-', 'nor where one of them has no answer');

-- ── the till ────────────────────────────────────────────────────────────────────────────────────────────────────────
create function pg_temp.till(p_line jsonb) returns text language sql as $$
  select coalesce(x.r #>> '{lines,0,line,commercial,sells}', '-') || ' ' || (x.r -> 'missing')::text
    from (select public.counter_lines_of(pg_temp.u(101), jsonb_build_array(p_line), 'EUR', 'gross', pg_temp.today()) as r) x;
$$;
select is(pg_temp.till(jsonb_build_object('item_id', pg_temp.u(402), 'quantity', '1', 'sells', 'goods')), 'service []', 'a service sold at the till is a service');
select is(pg_temp.till(jsonb_build_object('item_id', pg_temp.u(401), 'quantity', '1', 'sells', 'service')), '- []', 'an item says goods by its supply');
select is(pg_temp.till(pg_temp.line('Mugs', '{"sells": "goods"}')), 'goods []', 'a line typed at the till keeps an answer it is sent');
select is(pg_temp.till(pg_temp.line('Mugs')), '- []', 'and needs none');
select is(pg_temp.till(pg_temp.line('Mugs', '{"sells": "maybe"}')), '- ["line_1_sells"]', 'another word is refused there too');
select ok(public.deskilo_schema_version() >= 1417, 'the server says that it keeps the answer');

select * from finish();
rollback;
