-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The first day of a business of each kind, by its owner alone: the business is made, its kind is applied with that
-- kind's own profile and nothing else, the owner says who the business is, and then every act of the day is done through
-- the function (or the row) the app itself uses. An act that is refused fails under the name of its kind and of the act,
-- with the words it was refused with, so that a profile which breaks a first day later is found by its name.
-- A shop is walked three times: in France, where a till exists; in Portugal, where only the till is missing; and in
-- Italy, where the shop buys and receives, and its invoice waits for the national channel. Rolled back.
begin;
select plan(116);

-- every act of every day: ok, or the words it was refused with
create temp table day (n serial, place text, act text, said text);
-- what the acts answered, by the name of the day and of the thing: the next act needs the ids of the one before
create temp table held (place text, name text, value text, primary key (place, name));

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009751' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the thing called [p_name] of the day [p_place]
create function pg_temp.g(p_place text, p_name text) returns text language sql as $$
  select value from held where place = p_place and name = p_name
$$;
create function pg_temp.keep(p_place text, p_name text, p_value text) returns void language sql as $$
  insert into held values (p_place, p_name, p_value) on conflict (place, name) do update set value = excluded.value
$$;
-- the owner does [p_act] on the day [p_place]: the answer, or null after a refusal; either is written down
create function pg_temp.act(p_place text, p_act text, p_sql text) returns text language plpgsql as $f$
declare v text; d text; said text := 'ok';
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
    -- a row the policies hide is not written and says nothing: no answer is a refusal too
    if v is null then said := 'no answer'; end if;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    said := concat_ws(' ', sqlstate, sqlerrm, nullif(d, ''));
    v := null;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  insert into day (place, act, said) values (p_place, p_act, said);
  return v;
end
$f$;
-- what the act [p_act] of the day [p_place] ended with
create function pg_temp.said(p_place text, p_act text) returns text language sql as $$
  select coalesce((select said from day where place = p_place and act = p_act), 'never done')
$$;
-- the day it is for the businesses of this file, which all keep the time of Paris
create function pg_temp.today() returns date language sql stable as $$ select (now() at time zone 'Europe/Paris')::date $$;
create function pg_temp.day_on(p_days int, p_time time default '10:00') returns timestamptz language sql stable as $$
  select (((now() at time zone 'Europe/Paris')::date + p_days) + p_time) at time zone 'Europe/Paris'
$$;
-- in how many days the next day from Monday to Friday is: a new coworking space is closed at the weekend
create function pg_temp.to_working_day() returns int language sql stable as $$
  select case extract(isodow from pg_temp.today())::int when 5 then 3 when 6 then 2 else 1 end
$$;

-- the business of the day: made, given its kind, and who it is, registered for VAT with its rate or [not p_registered]
create function pg_temp.opens(p_place text, p_kind text, p_country text default 'FR', p_registered boolean default true) returns void language plpgsql as $f$
declare k public.business_kinds; ws text;
begin
  select * into k from public.business_kinds where code = p_kind;
  -- the usual answer of an association: its members pay a fee, and it invoices the fee
  if p_kind = 'association' then k.feature_profile := k.feature_profile || '{"subscriptionInvoices": true}'; end if;
  -- both enter a person without an account on their first day: the page that does it belongs to a function their kind
  -- leaves off, so their owner switches it on first
  if p_kind in ('association', 'studio') then
    k.feature_profile := k.feature_profile || '{"membersDirectory": true, "managedProfiles": true}';
  end if;
  ws := pg_temp.act(p_place, 'business', format('select public.create_workspace_once(%L, %L, %L, ''EUR'', ''Europe/Paris'')::text',
    gen_random_uuid(), 'First day ' || p_place, p_country));
  perform pg_temp.keep(p_place, 'ws', ws);
  perform pg_temp.keep(p_place, 'kind stage', pg_temp.act(p_place, 'kind',
    format('select public.apply_business_kind_v1(%L, %L, %L, '''', %L, %L, %L)::text', ws, gen_random_uuid(), p_kind,
      k.profile_version, k.profile_digest, k.feature_profile)));
  perform pg_temp.act(p_place, 'identity', format($q$update public.workspaces set vat_regime = %L, vat_regime_confirmed_at = 'now',
      legal_id = case country_code when 'FR' then '30326504500017' else '' end,
      vat_id = case country_code when 'FR' then 'FR40303265045' when 'PT' then 'PT501964843' when 'IT' then 'IT00743110157' else '' end, street = '1 rue du Test', city = 'Paris', postal_code = '75001'
    where id = %L returning id::text$q$, case when p_registered then 'vat_registered' else 'not_subject' end, ws));
  if not p_registered then return; end if;
  perform pg_temp.act(p_place, 'tax rates', format('select coalesce(public.set_vat_rates(%L, %L)::text, ''saved'')', ws,
    '[{"label": "Standard", "percent": 20, "category": "S", "is_default": true}]'::jsonb));
end
$f$;
-- a customer of the business, entered by the owner
create function pg_temp.customer(p_place text) returns void language sql as $f$
  select pg_temp.keep(p_place, 'customer', pg_temp.act(p_place, 'customer',
    format('select public.billing_customer_create_v1(%L, %L)::text', pg_temp.g(p_place, 'ws'),
      '{"first_name": "Ada", "last_name": "Client", "street": "2 rue du Test", "city": "Paris", "postal_code": "75002", "country_code": "FR"}'::jsonb
      || jsonb_build_object('country_code', (select w.country_code from public.workspaces w where w.id = pg_temp.g(p_place, 'ws')::uuid)))))
$f$;
-- a client of the business, who is booked and pays: a person the owner enters, without an account
create function pg_temp.client(p_place text) returns void language sql as $f$
  select pg_temp.keep(p_place, 'customer', pg_temp.act(p_place, 'client', format('select public.create_managed_member(%L, %L)::text', pg_temp.g(p_place, 'ws'),
    '{"first_name": "Ada", "last_name": "Client"}'::jsonb)))
$f$;
-- a service, offered as [p_offer] ('' for one that is only sold)
create function pg_temp.service(p_place text, p_offer text default '') returns void language plpgsql as $f$
declare s jsonb;
begin
  s := pg_temp.act(p_place, 'service', format('select public.create_service_v1(%L, %L, %L)::text', pg_temp.g(p_place, 'ws'), gen_random_uuid(),
    '{"name": "First service", "price_cents": 6000, "duration_minutes": 60, "supply_class": "general"}'::jsonb))::jsonb;
  perform pg_temp.keep(p_place, 'service', s ->> 'id');
  if p_offer <> '' then
    perform pg_temp.act(p_place, 'offered', format('update public.services set offered_as = %L, usual_capacity = %s, room_kind = ''studio'', delivery = ''on_site'' where id = %L returning id::text',
      p_offer, case p_offer when 'class' then 8 else 1 end, s ->> 'id'));
  end if;
end
$f$;
-- where and by whom a session is given: a room, and the owner as the practitioner, there every day from 9 to 18
create function pg_temp.practice(p_place text) returns void language plpgsql as $f$
begin
  perform pg_temp.keep(p_place, 'room', pg_temp.act(p_place, 'room', format(
    'insert into public.session_rooms (workspace_id, name, kind, capacity) values (%L, ''Room 1'', ''studio'', 10) returning id::text', pg_temp.g(p_place, 'ws'))));
  perform pg_temp.keep(p_place, 'practitioner', pg_temp.act(p_place, 'practitioner', format(
    'select public.session_practitioner_save_v1(%L, null, ''The owner'', '''', array[%L]::uuid[], %L)::text', pg_temp.g(p_place, 'ws'), pg_temp.g(p_place, 'service'),
    (select jsonb_agg(jsonb_build_object('weekday', d, 'starts', '09:00', 'ends', '18:00', 'available', true)) from generate_series(1, 7) d))));
end
$f$;
-- the service invoiced to the customer, and the invoice issued
create function pg_temp.invoice(p_place text) returns void language plpgsql as $f$
declare d jsonb;
begin
  d := pg_temp.act(p_place, 'invoice draft', format('select public.save_standalone_invoice_draft_v1(%L, null, null, %L, pg_temp.today(), pg_temp.today() + 30, '''', '''', %L)::text',
    pg_temp.g(p_place, 'ws'), pg_temp.g(p_place, 'customer'), jsonb_build_array(jsonb_build_object('description', 'First service', 'quantity', '1',
      'unit_price', '60', 'basis', 'gross', 'supply', 'general', 'base_quantity', '1', 'service_id', pg_temp.g(p_place, 'service'),
      'unit', '{"code": "piece", "label": "pc", "un_ece_code": "H87"}'::jsonb))))::jsonb;
  perform pg_temp.keep(p_place, 'invoice', pg_temp.act(p_place, 'invoice issued', format('select (public.issue_standalone_invoice_v1(%L, %L, %L, %L) ->> ''invoice_id'')',
    pg_temp.g(p_place, 'ws'), d ->> 'draft_id', d ->> 'revision', gen_random_uuid())));
end
$f$;

-- a shop: a supplier, an article, the order that is sent, the goods that come, and the first sale at the till
create function pg_temp.shop_day(p_place text, p_country text) returns void language plpgsql as $f$
declare ws text; o jsonb; r jsonb; s jsonb;
begin
  perform pg_temp.opens(p_place, 'shop', p_country);
  ws := pg_temp.g(p_place, 'ws');
  perform pg_temp.act(p_place, 'type of shop', format('select public.set_setting(%L, ''business.shop_type'', ''"corner_shop"'', '''')::text', ws));
  perform pg_temp.keep(p_place, 'supplier', pg_temp.act(p_place, 'supplier', format(
    'select public.save_supplier(%L, null, ''Wholesaler'', '''', '''', '''', '''', '''', %L, '''', '''')::text', ws, p_country)));
  s := pg_temp.act(p_place, 'article', format('select public.create_service_v1(%L, %L, %L)::text', ws, gen_random_uuid(),
    '{"name": "Apples", "price_cents": 300, "supply_class": "general"}'::jsonb))::jsonb;
  perform pg_temp.keep(p_place, 'article', s ->> 'id');
  perform pg_temp.act(p_place, 'stock kept', format('select public.save_stock_item_v1(%L, %L, %s, %L, %L)::text', ws, s ->> 'id',
    (select stock_revision from public.services where id = (s ->> 'id')::uuid), gen_random_uuid(),
    '{"stockable": true, "purchasable": true, "sellable": true, "inventory_unit": "piece", "tracking": "none", "shelf_life_days": null, "units": [], "codes": []}'::jsonb));
  o := pg_temp.act(p_place, 'order', format('select public.save_purchase_order_v1(%L, %L, 0, %L)::text', ws, gen_random_uuid(),
    jsonb_build_object('supplier_id', pg_temp.g(p_place, 'supplier'), 'lines', jsonb_build_array(jsonb_build_object('service_id', s ->> 'id',
      'description', 'Apples', 'quantity', 20, 'unit', 'piece', 'unit_price_cents', 100)))))::jsonb;
  perform pg_temp.keep(p_place, 'order', o ->> 'id');
  o := pg_temp.act(p_place, 'order sent', format('select public.mark_purchase_order_sent_v1(%L, %L, %L, %L)::text', ws, o ->> 'id', o ->> 'revision', gen_random_uuid()))::jsonb;
  perform pg_temp.act(p_place, 'receipt', format('select public.record_receipt_and_put_away_v1(%L, %L, %L, pg_temp.today(), %L, '''', %L, %L)::text', ws,
    o ->> 'id', o ->> 'revision', '[{"line_no": 1, "quantity": 20}]'::jsonb, gen_random_uuid(), jsonb_build_array(jsonb_build_object(
      'line_no', 1, 'item_id', s ->> 'id', 'quantity', 20,
      'location_id', (select l.id from public.stock_locations l where l.workspace_id = ws::uuid and l.code = 'MAIN')))));
end
$f$;
create function pg_temp.till_day(p_place text) returns void language plpgsql as $f$
declare ws text := pg_temp.g(p_place, 'ws'); t text; r jsonb;
begin
  -- the owner's own declaration, which a till asks everywhere before its first sale
  perform pg_temp.act(p_place, 'declaration', format('select public.set_setting(%L, ''counter.fiscal_obligation'', ''"none"'', '''')::text', ws));
  t := pg_temp.act(p_place, 'till', format('select public.counter_till_save_v1(%L, %L, null, ''Till 1'', null, true) ->> ''till_id''', ws, gen_random_uuid()));
  perform pg_temp.act(p_place, 'till opened', format('select public.counter_session_open_v1(%L, %L, %L, 5000, null::jsonb)::text', ws, gen_random_uuid(), t));
  r := pg_temp.act(p_place, 'basket', format('select public.counter_receipt_draft_v1(%L, %L, null, null, %L)::text', ws, gen_random_uuid(),
    jsonb_build_object('till_id', t, 'lines', jsonb_build_array(jsonb_build_object('item_id', pg_temp.g(p_place, 'article'), 'quantity', '2')))))::jsonb;
  perform pg_temp.keep(p_place, 'receipt', r ->> 'receipt_id');
  perform pg_temp.act(p_place, 'till sale', format('select public.counter_receipt_finalize_v1(%L, %L, %L, %L, ''[{"kind": "cash", "amount_minor": 600}]'')::text', ws,
    gen_random_uuid(), r ->> 'receipt_id', r ->> 'revision'));
end
$f$;

-- a studio: a class on the timetable, a pass of ten sold for 120.00 with its invoice and paid, a place taken with it
create function pg_temp.studio_day(p_place text) returns void language plpgsql as $f$
declare ws text; p text; e jsonb;
begin
  perform pg_temp.opens(p_place, 'studio');
  ws := pg_temp.g(p_place, 'ws');
  perform pg_temp.client(p_place);
  perform pg_temp.service(p_place, 'class');
  perform pg_temp.practice(p_place);
  perform pg_temp.act(p_place, 'class', format('select public.session_entry_save(%L, null, null, %L)::text', ws, jsonb_build_object(
    'service_id', pg_temp.g(p_place, 'service'), 'practitioner_id', pg_temp.g(p_place, 'practitioner'), 'room_id', pg_temp.g(p_place, 'room'),
    'weekday', extract(isodow from pg_temp.day_on(2) at time zone 'Europe/Paris')::int, 'starts_local', '10:00', 'duration_minutes', 60, 'capacity', 8,
    'valid_from', (pg_temp.day_on(2) at time zone 'Europe/Paris')::date)));
  p := pg_temp.act(p_place, 'pass', format($q$insert into public.session_entitlement_products (workspace_id, kind, name, sessions, validity_days, price_minor, currency)
    values (%L, 'session_pass', 'Pass 10', 10, 180, 12000, 'EUR') returning id::text$q$, ws));
  e := pg_temp.act(p_place, 'pass sold', format('select public.session_entitlement_sell_v1(%L, %L, %L, %L, ''settled'', '''')::text', ws, gen_random_uuid(),
    pg_temp.g(p_place, 'customer'), p))::jsonb;
  perform pg_temp.keep(p_place, 'pass', e ->> 'entitlement_id');
  perform pg_temp.keep(p_place, 'invoice', e ->> 'invoice_id');
  perform pg_temp.act(p_place, 'pass paid', format('select public.record_standalone_payment_v1(%L, %L, 12000, '''', ''card'', pg_temp.today(), array[%L]::uuid[], %L)::text', ws,
    pg_temp.g(p_place, 'customer'), e ->> 'invoice_id', gen_random_uuid()));
  perform pg_temp.act(p_place, 'class booked', format('select public.book_session_once(%L, %L, %L, %L)::text', ws, gen_random_uuid(),
    (select s.id from public.sessions s where s.workspace_id = ws::uuid order by s.starts_at limit 1), pg_temp.g(p_place, 'customer')));
end
$f$;
-- a practice, a salon: a caller who is given an appointment and is a client from then on, and the invoice for it
create function pg_temp.appointment_day(p_place text) returns void language plpgsql as $f$
declare b jsonb;
begin
  perform pg_temp.opens(p_place, p_place);
  perform pg_temp.service(p_place, 'appointment');
  perform pg_temp.practice(p_place);
  b := pg_temp.act(p_place, 'appointment', format('select public.appointment_book_for_client_v1(%L, %L, %L, %L, %L, null, %L)::text', pg_temp.g(p_place, 'ws'),
    gen_random_uuid(), pg_temp.g(p_place, 'service'), pg_temp.g(p_place, 'practitioner'), pg_temp.day_on(2), '{"first_name": "Ada", "last_name": "Client"}'::jsonb))::jsonb;
  perform pg_temp.keep(p_place, 'customer', b ->> 'member_id');
  perform pg_temp.invoice(p_place);
end
$f$;
-- a service company, a freelancer: a customer, a service, the invoice
create function pg_temp.service_day(p_place text) returns void language plpgsql as $f$
begin
  perform pg_temp.opens(p_place, p_place);
  perform pg_temp.customer(p_place);
  perform pg_temp.service(p_place);
  perform pg_temp.invoice(p_place);
end
$f$;
-- an association: the fee, a member who pays it, the invoice of this month's fee, and an expense the board decides
create function pg_temp.association_day(p_place text) returns void language plpgsql as $f$
declare ws text;
begin
  perform pg_temp.opens(p_place, 'association', 'FR', false);
  ws := pg_temp.g(p_place, 'ws');
  perform pg_temp.act(p_place, 'fee', format('select coalesce(public.replace_fee_bands(%L, %L)::text, ''saved'')', ws,
    '[{"from_pct": 0, "to_pct": 100, "fee_cents": 1000, "overage_fee_cents": 0}]'::jsonb));
  perform pg_temp.keep(p_place, 'member', pg_temp.act(p_place, 'member', format('select public.create_managed_member(%L, %L, ''{}'', 100)::text', ws,
    '{"first_name": "Ada", "last_name": "Member", "street": "2 rue du Test", "city": "Paris", "postal_code": "75002", "country_code": "FR"}'::jsonb)));
  perform pg_temp.act(p_place, 'fee invoice', format('select public.request_invoice_issue_v1(%L, %L, to_char(pg_temp.today(), ''YYYY-MM''), %L)::text', ws,
    pg_temp.g(p_place, 'member'), gen_random_uuid()));
  perform pg_temp.keep(p_place, 'expense', pg_temp.act(p_place, 'expense', format('select public.submit_expense(%L, 2500, ''supplies'', ''Paper'')::text', ws)));
  perform pg_temp.act(p_place, 'decision', format('select coalesce(public.respond_to_event(%L, true)::text, ''decided'')', pg_temp.g(p_place, 'expense')));
end
$f$;
-- a coworking: a floor with a room, a desk and its seat, and the seat booked
create function pg_temp.coworking_day(p_place text) returns void language plpgsql as $f$
declare ws text; l text; o text; d text; s text;
begin
  perform pg_temp.opens(p_place, 'coworking');
  ws := pg_temp.g(p_place, 'ws');
  l := pg_temp.act(p_place, 'floor', format('insert into public.levels (workspace_id, name) values (%L, ''Ground floor'') returning id::text', ws));
  o := pg_temp.act(p_place, 'room', format('insert into public.offices (workspace_id, level_id, name, x, y, w, h) values (%L, %L, ''Office 1'', 0, 0, 10, 10) returning id::text', ws, l));
  d := pg_temp.act(p_place, 'desk', format('insert into public.desks (workspace_id, office_id, x, y, w, h) values (%L, %L, 1, 1, 4, 2) returning id::text', ws, o));
  s := pg_temp.act(p_place, 'place', format('insert into public.seats (workspace_id, desk_id, x, y) values (%L, %L, 1, 1) returning id::text', ws, d));
  perform pg_temp.act(p_place, 'booking', format('select public.create_reservation_once(%L, %L, p_seat_id => %L, p_starts_at => %L, p_ends_at => %L)::text', gen_random_uuid(), ws, s,
    pg_temp.day_on(pg_temp.to_working_day()), pg_temp.day_on(pg_temp.to_working_day(), '12:00')));
end
$f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'first-day@example.test', '', now(), now(), now());

do $d$
begin
  perform pg_temp.coworking_day('coworking');
  perform pg_temp.studio_day('studio');
  perform pg_temp.appointment_day('practice');
  perform pg_temp.appointment_day('salon');
  perform pg_temp.service_day('freelancer');
  perform pg_temp.service_day('service');
  perform pg_temp.association_day('association');
  perform pg_temp.shop_day('shop', 'FR');
  perform pg_temp.till_day('shop');
  perform pg_temp.shop_day('shop without a till', 'PT');
  perform pg_temp.customer('shop without a till');
  perform pg_temp.service('shop without a till');
  perform pg_temp.invoice('shop without a till');
  perform pg_temp.shop_day('shop in Italy', 'IT');
  perform pg_temp.customer('shop in Italy');
  perform pg_temp.service('shop in Italy');
  perform pg_temp.invoice('shop in Italy');
end
$d$;

-- ── every act, by its kind and its name ──
select is(pg_temp.said(e.place, e.act), 'ok', format('%s: %s', e.place, e.act))
  from (select place, act, ord, n from (values
      (1, 'coworking', 'business,kind,identity,floor,room,desk,place,booking'),
      (2, 'studio', 'business,kind,identity,tax rates,client,service,offered,room,practitioner,class,pass,pass sold,pass paid,class booked'),
      (3, 'practice', 'business,kind,identity,tax rates,service,offered,practitioner,appointment,invoice issued'),
      (4, 'salon', 'business,kind,identity,tax rates,service,offered,practitioner,appointment,invoice issued'),
      (5, 'freelancer', 'business,kind,identity,tax rates,customer,service,invoice issued'),
      (6, 'service', 'business,kind,identity,tax rates,customer,service,invoice issued'),
      (7, 'shop', 'business,kind,identity,tax rates,type of shop,supplier,article,stock kept,order,order sent,receipt,declaration,till,till opened,basket,till sale'),
      (8, 'shop without a till', 'business,kind,identity,tax rates,type of shop,supplier,article,stock kept,order,order sent,receipt,customer,service,invoice issued'),
      (9, 'shop in Italy', 'business,kind,identity,tax rates,type of shop,supplier,article,stock kept,order,order sent,receipt,customer,service,invoice draft'),
      (10, 'association', 'business,kind,identity,fee,member,fee invoice,expense,decision')) w (ord, place, acts),
      unnest(string_to_array(acts, ',')) with ordinality a (act, n)) e
 order by e.ord, e.n;
-- the guide knows it too: the first goal of the kind is reached on the first day, by the acts above
create function pg_temp.goal_of(p_place text) returns text language plpgsql as $f$
declare g jsonb;
begin
  g := pg_temp.act(p_place, 'guide', format('select public.workspace_setup_status(%L) ->> ''first_goal''', pg_temp.g(p_place, 'ws')))::jsonb;
  return concat_ws(' ', p_place, g ->> 'goal', g ->> 'reached');
end
$f$;
select is((select string_agg(pg_temp.goal_of(p), ', ' order by i) from unnest(array['coworking', 'studio', 'practice', 'salon', 'freelancer', 'service', 'association']) with ordinality x(p, i)),
  'coworking place_booking true, studio class_booking true, practice appointment true, salon appointment true, freelancer invoice true, service invoice true, association membership_fee true',
  'the first goal of each kind is reached by its first day');
-- the association's day ended with what it is for: the fee is on an invoice without VAT, and the expense is decided
select is((select string_agg(i.total_cents::text, ',') from public.invoices i where i.member_id = pg_temp.g('association', 'member')::uuid),
  '1000', 'association: one invoice, of the fee');
select is((select count(*)::int from public.vat_rates r where r.workspace_id = pg_temp.g('association', 'ws')::uuid), 0,
  'association: not registered for VAT, so no rate');
select is((select e.status from public.events e where e.id = pg_temp.g('association', 'expense')::uuid), 'confirmed', 'association: the expense is approved');
select is((select count(*)::int from public.fee_bands b where b.workspace_id = pg_temp.g('association', 'ws')::uuid), 1, 'association: one fee for everybody');
-- the day the national channel is accepted, this line says so
select matches(pg_temp.said('shop in Italy', 'invoice issued'), 'seller_country_unsupported', 'shop in Italy: the invoice waits for the national channel');

-- ── the till is switched on where the country has one, and named where it has none ──
select is(pg_temp.g('shop', 'kind stage')::jsonb -> 'left_off', '[]'::jsonb, 'in France nothing of the proposal is left off');
select is(pg_temp.g('shop without a till', 'kind stage')::jsonb -> 'left_off', '["counterReceipts", "counterTillSessions"]'::jsonb,
  'in Portugal the answer names the till as left off');
select is((select count(*)::int from unnest(array['counterReceipts', 'counterTillSessions']) k
            where public.feature_effective(pg_temp.g('shop', 'ws')::uuid, k)), 2, 'in France the till is on');
select is((select count(*)::int from unnest(array['counterReceipts', 'counterTillSessions']) k
            where public.feature_raw((select w.feature_flags from public.workspaces w where w.id = pg_temp.g('shop without a till', 'ws')::uuid), k)), 0,
  'in Portugal its features stay off');
select * from finish();
rollback;
