-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A rental charge of a customer knows its invoice (1315). Bureau 1 for two hours (48.00) and Parking 1 for a day (72.00) become
-- one invoice of 120.00; amount, rate and text come from the charge, whatever the caller sent. A charge that is on an invoice
-- is refused with the number, also by the preview; a void frees it. A rental cancelled before any invoice leaves the
-- customer's statement at 0.00, one that a month's invoice took keeps its credit. An invoiced rental is cancelled without a
-- credit, is not moved, reads as on its invoice until its line is credited, and is not offered again after a void. The month
-- of a customer who became a member leaves out a rental that is on its own invoice; voided later, the rental is offered again.
-- A member's rental that no month took is offered like a customer's (1407).
begin;
select plan(56);

create function pg_temp.u(n int) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-00005467' || lpad(n::text, 4, '0'))::uuid;
$$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'rentinv-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 5) n;
-- 1 the owner, 2 a member without the right, 3 a member billed by the month, 4 the owner of the other business,
-- 5 the login of a customer who becomes a member
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
select pg_temp.u(w.id), w.name, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(w.owner),
       '{"invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "placeBooking": true, "billingCustomers": true, "spaceRental": true}',
       'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '4 avenue de Castelnau, 34120 Pézenas'
  from (values (101, 'Rental invoice', 1), (102, 'Other', 4)) w(id, name, owner);
update public.workspaces set vat_regime_confirmed_at = now() where id in (pg_temp.u(101), pg_temp.u(102));
delete from public.validation_policies where workspace_id in (pg_temp.u(101), pg_temp.u(102));
insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from)
select pg_temp.u(w), 'Normal 20 %', 20, 'S', true, true, '2000-01-01' from unnest(array[101, 102]) w
on conflict do nothing;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at, customer_capacity) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01', null),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01', null),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01', 'consumer'),
  (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active', '2026-01-01', null);
update public.profiles set display_name = 'Ana Martin', first_name = 'Ana', last_name = 'Martin', street = '1 rue X',
       postal_code = '75001', city = 'Paris', country_code = 'FR' where id in (pg_temp.u(3), pg_temp.u(5));
-- the customers: two here, one of the other business
insert into public.members (id, workspace_id, user_id, status, origin, subscription_pct, overage_policy, customer_capacity) values
  (pg_temp.u(211), pg_temp.u(101), null, 'customer', 'delegated', 0, 'blocked', 'consumer'),
  (pg_temp.u(212), pg_temp.u(101), null, 'customer', 'delegated', 0, 'blocked', 'consumer'),
  (pg_temp.u(213), pg_temp.u(102), null, 'customer', 'delegated', 0, 'blocked', 'consumer');
insert into public.billing_parties (member_id, workspace_id, company, street, city, postal_code, country_code)
select pg_temp.u(c.id), pg_temp.u(c.ws), c.name, '2 rue Y', 'Pézenas', '34120', 'FR'
  from (values (211, 101, 'Atelier Plume'), (212, 101, 'Atelier Voisin'), (213, 102, 'Elsewhere')) c(id, ws, name);
insert into public.levels (id, workspace_id, name) values (pg_temp.u(301), pg_temp.u(101), 'Rez'), (pg_temp.u(302), pg_temp.u(102), 'Rez');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u(311), pg_temp.u(101), pg_temp.u(301), 'Bureau 1', 0, 0, 10, 10),
  (pg_temp.u(312), pg_temp.u(101), pg_temp.u(301), 'Parking 1', 20, 0, 10, 10),
  (pg_temp.u(313), pg_temp.u(102), pg_temp.u(302), 'Elsewhere 1', 0, 0, 10, 10);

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
select pg_temp.q(1, format('select public.set_space_rental_fees_v1(%L, %L, null, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(311),
  '[{"unit":"hour","fee_cents":2400}]'));
select pg_temp.q(1, format('select public.set_space_rental_fees_v1(%L, %L, null, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(312),
  '[{"unit":"day","fee_cents":7200}]'));
select pg_temp.q(4, format('select public.set_space_rental_fees_v1(%L, %L, null, %L::jsonb)::text', pg_temp.u(102), pg_temp.u(313),
  '[{"unit":"hour","fee_cents":2400}]'));

-- a place rented out: the booking [p_id] of the office for the customer
create function pg_temp.rent(p_id int, p_ws int, p_customer int, p_office int, p_from text, p_until text) returns void language sql as $$
  insert into public.reservations (id, workspace_id, member_id, office_id, starts_at, ends_at, status, rented)
  values (pg_temp.u(p_id), pg_temp.u(p_ws), pg_temp.u(p_customer), pg_temp.u(p_office), p_from::timestamptz, p_until::timestamptz, 'reserved', true);
$$;
create function pg_temp.charge(p_booking int) returns uuid language sql stable as $$
  select c.id from public.reservation_charges c where c.reservation_id = pg_temp.u(p_booking) order by c.reversed_at nulls first limit 1;
$$;
create function pg_temp.open(p_customer int, n int default 1, p_ws int default 101) returns text language sql as $$
  select pg_temp.q(n, format('select public.rental_charges_open_v1(%L, %L)::text', pg_temp.u(p_ws), pg_temp.u(p_customer)));
$$;
create function pg_temp.open_count(p_customer int) returns int language sql as $$
  select jsonb_array_length(pg_temp.open(p_customer)::jsonb -> 'charges');
$$;
create function pg_temp.line(p_charge uuid) returns jsonb language sql as $$ select jsonb_build_object('reservation_charge_id', p_charge) $$;
create function pg_temp.save(p_customer int, p_lines jsonb) returns text language sql as $$
  select pg_temp.q(1, format('select public.save_standalone_invoice_draft_v1(%L, null, null, %L, %L, %L, %L, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.u(p_customer), public.workspace_today(pg_temp.u(101)), public.workspace_today(pg_temp.u(101)) + 30, '', '', p_lines));
$$;
create function pg_temp.issue(p_req int, p_saved text) returns text language sql as $$
  select pg_temp.q(1, format('select public.issue_standalone_invoice_v1(%L, %L, 1, %L)::text', pg_temp.u(101),
    p_saved::jsonb ->> 'draft_id', pg_temp.u(p_req)));
$$;
-- what a customer's account says is due, credits subtracted
create function pg_temp.due(p_member int) returns bigint language sql as $$
  select coalesce(sum(amount_cents), 0)::bigint from public.customer_statement_items(pg_temp.u(101), pg_temp.u(p_member), now() + interval '1 day');
$$;
create function pg_temp.credits(p_booking int) returns int language sql as $$
  select count(*)::int from public.reservation_charges c join public.ledger_entries le on le.id = c.ledger_reversal_id
   where c.reservation_id = pg_temp.u(p_booking);
$$;
create function pg_temp.invoiced(p_booking int) returns jsonb language sql as $$
  select pg_temp.q(1, format('select public.rental_charges_invoiced_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(p_booking)))::jsonb -> 'charges' -> 0;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ── two rentals, one invoice ────────────────────────────────────────────────────────────────────────────────────────
select pg_temp.rent(401, 101, 211, 311, '2027-06-01 10:00+02', '2027-06-01 12:00+02');
select pg_temp.rent(402, 101, 211, 312, '2027-06-02 08:00+02', '2027-06-02 18:00+02');
select pg_temp.rent(403, 102, 213, 313, '2027-06-01 10:00+02', '2027-06-01 12:00+02');
select pg_temp.rent(404, 101, 212, 311, '2027-06-03 10:00+02', '2027-06-03 12:00+02');
select is((select jsonb_agg(c - array['charge_id', 'reservation_id', 'member_id']) from jsonb_array_elements(pg_temp.open(211)::jsonb -> 'charges') c),
  '[{"customer": "Atelier Plume", "place": "Bureau 1", "starts_at": "2027-06-01T08:00:00+00:00", "ends_at": "2027-06-01T10:00:00+00:00",
     "unit": "hour", "units": 2, "unit_fee_cents": 2400, "amount_cents": 4800, "vat_percent": 20, "currency": "EUR"},
    {"customer": "Atelier Plume", "place": "Parking 1", "starts_at": "2027-06-02T06:00:00+00:00", "ends_at": "2027-06-02T16:00:00+00:00",
     "unit": "day", "units": 1, "unit_fee_cents": 7200, "amount_cents": 7200, "vat_percent": 20, "currency": "EUR"}]'::jsonb,
  'the two rentals of the customer are open, with place, time, amount and rate');
select is(jsonb_array_length(pg_temp.q(1, format('select public.rental_charges_open_v1(%L)::text', pg_temp.u(101)))::jsonb -> 'charges'), 3,
  'without a customer named, those of every customer of this business');
select is(left(pg_temp.open(211, 2), 9), 'ERR DKN01', 'a member without the right does not read them');
select is(left(pg_temp.open(213, 1, 102), 9), 'ERR DKN01', 'nor does the owner of another business');
select is(left(pg_temp.q(2, format('select public.rental_charges_invoiced_v1(%L)::text', pg_temp.u(101))), 9), 'ERR DKN01',
  'and what is on an invoice is refused the same way');

-- the caller's amount, rate and text are not taken
create temp table t as select pg_temp.save(211, jsonb_build_array(
  pg_temp.line(pg_temp.charge(401)) || '{"description": "Free", "quantity": "1", "unit_price": "1.00", "basis": "net", "supply": "general",
     "vat_percent": 0, "unit": {"code": "piece", "label": "pc"}, "service_id": "nonsense"}'::jsonb,
  pg_temp.line(pg_temp.charge(402)))) as saved, null::text as issued, null::text as second;
select is((select (saved::jsonb #> '{lines,0}') - array['line_id', 'reservation_charge_id'] from t),
  '{"description": "Bureau 1, 2027-06-01, 10:00–12:00", "quantity": "2", "unit": {"code": "hour", "label": "h", "un_ece_code": "HUR"},
    "unit_price": "24.00", "base_quantity": "1", "basis": "gross", "supply": "property", "vat_percent": 20,
    "text": {"kind": "rental", "version": 1, "values": {"place": "Bureau 1", "from": "2027-06-01T10:00", "until": "2027-06-01T12:00"}}}'::jsonb,
  'the saved line says what the charge says, whatever the caller sent');
-- a line falsified after the save is read from the charge again
update public.standalone_invoice_drafts set lines = jsonb_set(jsonb_set(lines, '{0,unit_price}', '"1.00"'), '{0,vat_percent}', '5.5')
 where id = (select (saved::jsonb ->> 'draft_id')::uuid from t);
update t set second = pg_temp.save(211, jsonb_build_array(pg_temp.line(pg_temp.charge(401))));
select is(pg_temp.q(1, format('select (public.preview_standalone_invoice_v1(%L, %L, 1) #>> ''{preview,total_cents}'')', pg_temp.u(101),
  (select saved::jsonb ->> 'draft_id' from t))), '12000', 'the preview shows 120.00');
select is(pg_temp.open_count(211), 2, 'and puts nothing on an invoice');
update t set issued = pg_temp.issue(501, saved);
create function pg_temp.inv() returns public.invoices language sql stable as $$
  select i from public.invoices i, t where i.id = (t.issued::jsonb ->> 'invoice_id')::uuid;
$$;
select is((select total_cents from pg_temp.inv()), 12000, 'two rentals become one invoice of 120.00');
select is((select (vat_totals -> 0) - array['components'] from pg_temp.inv()) @> '{"percent": 20, "net_cents": 10000, "vat_cents": 2000}', true,
  '100.00 net and 20.00 VAT at 20 %');
select is((select lines #> '{0,text,values}' from pg_temp.inv()),
  '{"place": "Bureau 1", "from": "2027-06-01T10:00", "until": "2027-06-01T12:00"}'::jsonb, 'the issued line keeps the place and the time as facts');
select is((select lines #>> '{0,label}' from pg_temp.inv()), 'Bureau 1, 2027-06-01, 10:00–12:00 · 2 h × 24,00 EUR',
  'and its label states them with the measure');
select is(pg_temp.open_count(211), 0, 'both rentals are invoiced');
select is(pg_temp.due(211), 12000::bigint, 'the customer owes 120.00');

-- ── one charge, one invoice ─────────────────────────────────────────────────────────────────────────────────────────
create function pg_temp.refusal() returns jsonb language sql stable as $$
  select jsonb_build_object('reason', 'rental_invoiced', 'place', 'Bureau 1', 'day', '2027-06-01', 'number', i.number, 'invoice_id', i.id)
    from pg_temp.inv() i;
$$;
create function pg_temp.detail(p_answer text, p_code text) returns jsonb language sql immutable as $$
  select case when p_answer like 'ERR ' || p_code || ' {%' then substr(p_answer, length(p_code) + 6)::jsonb else to_jsonb(p_answer) end;
$$;
select is(pg_temp.detail(pg_temp.issue(502, (select second from t)), 'DKI04'), pg_temp.refusal(),
  'a second invoice of the same rental is refused with the place, the day and the number');
select is(pg_temp.detail(pg_temp.q(1, format('select public.preview_standalone_invoice_v1(%L, %L, 1)::text', pg_temp.u(101),
  (select second::jsonb ->> 'draft_id' from t))), 'DKI04'), pg_temp.refusal(), 'and by the preview the same');
select is(pg_temp.detail(pg_temp.save(211, jsonb_build_array(pg_temp.line(pg_temp.charge(401)))), 'DKI04'), pg_temp.refusal(),
  'and when a draft is saved');
select is(pg_temp.save(211, jsonb_build_array(pg_temp.line(pg_temp.charge(403)))), 'ERR DKI01 line_1_rental',
  'the charge of another business is refused');
select is(pg_temp.save(211, jsonb_build_array(pg_temp.line(pg_temp.charge(404)))), 'ERR DKI01 line_1_rental',
  'as is the one of another customer');
select is(pg_temp.save(211, '[{"reservation_charge_id": "x"}]'), 'ERR DKI01 line_1_rental', 'and what is no charge at all');
select is(pg_temp.save(212, jsonb_build_array(pg_temp.line(pg_temp.charge(404)), pg_temp.line(pg_temp.charge(404)))),
  'ERR DKI01 line_2_rental_twice', 'the same charge twice in one draft is refused');

-- ── cancelling and moving what is on an invoice ─────────────────────────────────────────────────────────────────────
create function pg_temp.change(p_set text) returns text language plpgsql as $f$
declare v_detail text;
begin
  execute format('update public.reservations set %s where id = %L', p_set, pg_temp.u(401));
  return 'done';
exception when sqlstate 'DKI04' then
  get stacked diagnostics v_detail = pg_exception_detail;
  return 'ERR DKI04 ' || v_detail;
end $f$;
select is(pg_temp.detail(pg_temp.change($$starts_at = '2027-06-01 14:00+02', ends_at = '2027-06-01 16:00+02'$$), 'DKI04'), pg_temp.refusal(),
  'an invoiced rental is not moved to another time, also at the same price');
select is(pg_temp.detail(pg_temp.change(format('office_id = %L', pg_temp.u(312))), 'DKI04'), pg_temp.refusal(), 'nor to another place');
select is(pg_temp.detail(pg_temp.change(format('member_id = %L', pg_temp.u(212))), 'DKI04'), pg_temp.refusal(), 'nor to another customer');
select is(pg_temp.invoiced(401) - array['charge_id', 'member_id', 'line_id', 'starts_at', 'ends_at'],
  (select jsonb_build_object('reservation_id', pg_temp.u(401), 'place', 'Bureau 1', 'amount_cents', 4800, 'cancelled', false,
    'credited', false, 'invoice_id', i.id, 'invoice_number', i.number) from pg_temp.inv() i), 'the rental says which invoice it is on');
select is(pg_temp.change($$status = 'cancelled'$$), 'done', 'it is cancelled all the same');
select is(pg_temp.credits(401), 0, 'without a credit in the ledger');
select is(pg_temp.due(211), 12000::bigint, 'the customer still owes the invoice');
select is((select array[(x ->> 'cancelled')::boolean, (x ->> 'credited')::boolean] from pg_temp.invoiced(401) x), array[true, false],
  'the rental reads as cancelled and on its invoice');
select is(regexp_replace(pg_temp.q(1, format('select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101),
  (select id from pg_temp.inv()), pg_temp.u(503),
  jsonb_build_array(jsonb_build_object('line_id', pg_temp.invoiced(401) ->> 'line_id', 'quantity', '2')))), '^\{.*', '{'), '{',
  'its line alone is credited');
select is(pg_temp.due(211), 7200::bigint, 'the invoice of 120.00 has 72.00 left');
select is((select array[(x ->> 'cancelled')::boolean, (x ->> 'credited')::boolean] from pg_temp.invoiced(401) x), array[true, true],
  'the rental counts as credited');
select is((pg_temp.invoiced(402) ->> 'credited')::boolean, false, 'the other one does not');

-- ── a void frees the charges ────────────────────────────────────────────────────────────────────────────────────────
create temp table v as select pg_temp.issue(504, pg_temp.save(212, jsonb_build_array(pg_temp.line(pg_temp.charge(404)))))::jsonb ->> 'invoice_id' as id;
select is(pg_temp.open_count(212), 0, 'the neighbour''s rental is invoiced');
select pg_temp.q(1, format('select public.void_invoice(%L)::text', (select id from v)));
select is(pg_temp.open_count(212), 1, 'after a void the charge is open again');
update v set id = pg_temp.issue(505, pg_temp.save(212, jsonb_build_array(pg_temp.line(pg_temp.charge(404)))))::jsonb ->> 'invoice_id';
delete from public.reservations where id = pg_temp.u(404);
select is((select count(*)::int from public.ledger_entries where member_id = pg_temp.u(212) and kind = 'credit'), 0,
  'deleting the booking of an invoiced rental writes no credit');
select pg_temp.q(1, format('select public.void_invoice(%L)::text', (select id from v)));
select is(pg_temp.open_count(212), 0, 'a void after the booking is gone does not offer it again');
select is((select array_agg(c.reversed_at is not null and c.invoice_id is null) from public.reservation_charges c where c.member_id = pg_temp.u(212)),
  array[true], 'its charge is reversed');
select is(pg_temp.due(212), 0::bigint, 'and the customer owes nothing and has nothing in credit');

-- ── the statement ───────────────────────────────────────────────────────────────────────────────────────────────────
select pg_temp.rent(405, 101, 212, 311, '2027-06-10 10:00+02', '2027-06-10 12:00+02');
create temp table late as select pg_temp.save(212, jsonb_build_array(pg_temp.line(pg_temp.charge(405)))) as saved;
update public.reservations set status = 'cancelled' where id = pg_temp.u(405);
select is(array[pg_temp.credits(405), pg_temp.due(212)::int], array[1, 0], 'a rental cancelled before any invoice leaves the statement at 0.00');
select is(pg_temp.issue(506, (select saved from late)), 'ERR DKI01 line_1_rental_cancelled', 'and a draft that names it is not issued');

-- a member of the business: the month's invoice took the charge, so its reversal is money back
insert into public.fee_bands (workspace_id, from_pct, to_pct, fee_cents, overage_fee_cents) values (pg_temp.u(101), 0, 100, 3500, 1000)
on conflict do nothing;
insert into public.billing_parties (member_id, workspace_id, company) values (pg_temp.u(203), pg_temp.u(101), 'Martin SAS');
select pg_temp.rent(406, 101, 203, 311, '2027-06-15 10:00+02', '2027-06-15 12:00+02');
select isnt(left(pg_temp.save(203, jsonb_build_array(pg_temp.line(pg_temp.charge(406)))), 3), 'ERR',
  'the rental of a member may be on an invoice of its own; this one stays a draft, and the month takes it');
create temp table m as select pg_temp.q(1, format('select public.create_invoice(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(203), '2027-06')) as id,
  null::bigint as due;
update m set due = pg_temp.due(203);
update public.reservations set status = 'cancelled' where id = pg_temp.u(406);
select is((select pg_temp.due(203) - due from m), -4800::bigint, 'a member''s cancelled rental on a month''s invoice still gives its credit');
select is((select count(*)::int from public.customer_statement_items_keyed(pg_temp.u(101), pg_temp.u(203), now() + interval '1 day') k,
            jsonb_each(k) e where e.value ->> 'kind' = 'credit'), 1, 'and the keyed reading names it as well');

-- ── a customer becomes a member ─────────────────────────────────────────────────────────────────────────────────────
select pg_temp.rent(407, 101, 212, 312, '2027-07-05 08:00+02', '2027-07-05 18:00+02');
-- the rent in the lines of the month, and what the month's balance says of the ledger
create function pg_temp.month_rent() returns bigint language sql as $$
  select coalesce(sum((l ->> 'amount_cents')::bigint), 0)::bigint
    from jsonb_array_elements(public.invoice_lines_for(pg_temp.u(212), '2027-07', 'full')) l where l ->> 'kind' = 'service';
$$;
create function pg_temp.month_ledger() returns int language sql as $$
  select (public.member_statement(pg_temp.u(212), '2027-07') ->> 'credits_cents')::int;
$$;
create temp table w as select pg_temp.issue(507, pg_temp.save(212, jsonb_build_array(pg_temp.line(pg_temp.charge(407)))))::jsonb ->> 'invoice_id' as rental,
  null::text as month;
-- the explicit handover names itself by this marker
select set_config('deskilo.customer_handover', 'on', true);
update public.members set status = 'active', joined_at = '2027-07-01', subscription_pct = 100 where id = pg_temp.u(212);
select set_config('deskilo.customer_handover', '', true);
-- the account's own claim is not what is tested here: the login is bound without the guards of the directory
set local session_replication_role = replica;
update public.members set user_id = pg_temp.u(5) where id = pg_temp.u(212);
set local session_replication_role = origin;
select is(pg_temp.month_rent(), 0::bigint, 'the month of the new member does not bill the rent that is on its own invoice');
select is(pg_temp.month_ledger(), 0, 'and the month''s balance does not count it');
-- My finances reads the two tables as the person themselves, under their row rules
select is(pg_temp.q(5, format('select string_agg(i.number, '','') from public.reservation_charges c join public.invoices i on i.id = c.invoice_id where c.id = %L',
    pg_temp.charge(407))), (select i.number from public.invoices i, w where i.id = w.rental::uuid), 'the new member reads which invoice their rent is on');
update w set month = pg_temp.q(1, format('select public.create_invoice(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(212), '2027-07'));
select is((select count(*)::int from public.invoices i, w where i.id = w.month::uuid and i.voided_at is null), 1, 'the month is invoiced');
select pg_temp.q(1, format('select public.void_invoice(%L)::text', (select rental from w)));
select is(pg_temp.open_count(212), 1, 'the rental invoice voided after the month was invoiced: the rent is offered again, to a member too');
create temp table x as select pg_temp.issue(508, pg_temp.save(212, jsonb_build_array(pg_temp.line(pg_temp.charge(407)))))::jsonb ->> 'invoice_id' as id;
select is((select i.total_cents from public.invoices i, x where i.id = x.id::uuid), 7200, 'and becomes an invoice of 72.00');
select is(pg_temp.open_count(212), 0, 'once');
-- the month voided as well, then the rental: the next invoice of the month takes the rent
select pg_temp.q(1, format('select public.void_invoice(%L)::text', (select month from w)));
select is(pg_temp.month_rent(), 0::bigint, 'a new month would still leave it out');
select pg_temp.q(1, format('select public.void_invoice(%L)::text', (select id from x)));
select is(pg_temp.month_rent(), 7200::bigint, 'with both voided the month bills the rent');
select is(array[pg_temp.month_ledger(), pg_temp.open_count(212)], array[-7200, 1], 'counts it in the balance, and until then it is offered on its own');
update w set month = pg_temp.q(1, format('select public.create_invoice(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(212), '2027-07'));
select is((select count(*)::int from public.invoices i, w, jsonb_array_elements(i.lines) l
            where i.id = w.month::uuid and l ->> 'reservation_charge_id' = pg_temp.charge(407)::text), 1, 'the new month''s line names the rental it bills');
select is(array[pg_temp.open_count(212)::text, left(pg_temp.save(212, jsonb_build_array(pg_temp.line(pg_temp.charge(407)))), 9)],
  array['0', 'ERR DKI04'], 'so the rental is neither offered nor taken onto an invoice of its own');

select * from finish();
rollback;
