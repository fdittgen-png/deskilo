-- SPDX-License-Identifier: AGPL-3.0-or-later
-- One code and one decision link two businesses in both directions: the decision names a record of the deciding business
-- or a new one, and the opposite link is confirmed with it. The same decision again makes nothing more; what could not be
-- made is said, and the decision stands. A confirmed link gives the details a business prints on its invoices, a message
-- to the person who agreed to it, and to the customer what it rents: place, times and charge. An ended link gives none of
-- them, and a third business reads nothing. The business that asked is told the answer once. Rolled back.
begin;
select plan(85);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
-- a statement as user n (an assistant acting for them when p_client): its answer, or ERR, the code and P0001's words
create or replace function pg_temp.as_user(n int, p_sql text, p_client boolean default false) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')
    || case when p_client then '{"client_id": "assistant-pair"}'::jsonb else '{}'::jsonb end)::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate || case when sqlstate = 'P0001' then ' ' || sqlerrm else '' end;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
create or replace function pg_temp.j(p text) returns jsonb language sql immutable as $f$
  select case when p like '{%' or p like '[%' then p::jsonb else jsonb_build_object('error', p) end
$f$;
create or replace function pg_temp.keys(p jsonb) returns text language sql immutable as $f$
  select string_agg(k, ' ' order by k) from jsonb_object_keys(p) k
$f$;
create or replace function pg_temp.code(n int, p_ws int, p_req int) returns text language sql as $f$
  select pg_temp.j(pg_temp.as_user(n, format('select public.make_billing_party_link_code_v1(%L, %L)::text',
    pg_temp.u(p_ws), pg_temp.u(p_req)))) ->> 'code'
$f$;
-- the asking business 101 names its customer, or its supplier or teacher, with the code of the other: the link's id
create or replace function pg_temp.ask_customer(n int, p_member int, p_code text, p_req int) returns text language sql as $f$
  select pg_temp.j(pg_temp.as_user(n, format('select public.request_billing_party_link_by_code_v1(%L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_member), p_code, pg_temp.u(p_req)))) ->> 'link_id'
$f$;
create or replace function pg_temp.ask_party(n int, p_kind text, p_subject int, p_code text, p_req int) returns text language sql as $f$
  select pg_temp.j(pg_temp.as_user(n, format('select public.request_party_link_v1(%L, %L, %L, %L, %L)::text',
    pg_temp.u(101), p_kind, pg_temp.u(p_subject), p_code, pg_temp.u(p_req)))) ->> 'link_id'
$f$;
create or replace function pg_temp.decide_customer(n int, p_link text, p_accept boolean, p_mirror text) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.decide_billing_party_link_v1(%L, %L, %L)::text', p_link, p_accept, p_mirror))
$f$;
create or replace function pg_temp.decide_party(n int, p_link text, p_accept boolean, p_mirror text) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.decide_party_link_v1(%L, %L, %L)::text', p_link, p_accept, p_mirror))
$f$;
create or replace function pg_temp.card(n int, p_link text) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.business_card_v1(%L)::text', p_link))
$f$;
create or replace function pg_temp.write_to(n int, p_link text, p_client boolean default false) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.open_linked_business_conversation_v1(%L, %L, %L)::text',
    p_link, 'About invoice 12', pg_temp.u(n)), p_client)
$f$;
create or replace function pg_temp.rentals(n int, p_ws int, p_client boolean default false) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.linked_rentals_v1(%L)::text', pg_temp.u(p_ws)), p_client)
$f$;
create or replace function pg_temp.answers(p_link text) returns jsonb language sql as $f$
  select coalesce(jsonb_agg(jsonb_build_object('ws', e.workspace_id, 'to', e.actor_member_id, 'answer', e.payload ->> 'answer',
                                               'ended', e.payload ->> 'ended', 'type', e.type)), '[]')
    from public.events e where e.payload ->> 'answered_link' = p_link
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- the asking business (101: owner 1, an admin 6, a coworker 4 for its billing customers), the business asked (102: owner 2, an admin 3
-- with no right on suppliers or customers), a third one (103: owner 5)
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'pair-' || n || '@deskilo.test', '',
       now(), now(), now() from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, street, postal_code, city,
                               vat_regime, vat_id, legal_id, role_permissions, feature_flags) values
  (pg_temp.u(101), 'Coworkonti', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(1), 'Hauptstr. 1', '10115', 'Berlin',
   'vat_registered', 'DE123456789', 'HRB 1', '{"admin": ["manageBillingCustomers"], "member": ["manageBillingCustomers"]}',
   '{"invoicing": true, "billingCustomers": true, "supplyExpenses": true, "purchases": true, "placeBooking": true, "spaceRental": true}'),
  (pg_temp.u(102), 'Atelier Plume', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(2), 'Marktstr. 2', '20095', 'Hamburg',
   'not_subject', 'DE987654321', 'HRB 2', '{"admin": ["viewFinances"], "member": []}',
   '{"invoicing": true, "billingCustomers": true, "supplyExpenses": true, "purchases": true}'),
  (pg_temp.u(103), 'Elsewhere', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(5), '', '', '', 'not_subject', '', '', '{}',
   '{"invoicing": true, "billingCustomers": true, "supplyExpenses": true, "purchases": true}');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
insert into public.vat_rates (workspace_id, label, percent, is_default) values (pg_temp.u(101), 'Standard 19 %', 19, true);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01'),
  (pg_temp.u(206), pg_temp.u(101), pg_temp.u(6), false, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(2), true, true, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(102), pg_temp.u(3), false, true, 'active', '2026-01-01'),
  (pg_temp.u(205), pg_temp.u(103), pg_temp.u(5), true, true, 'active', '2026-01-01');
insert into public.members (id, workspace_id, user_id, status, origin, subscription_pct, overage_policy, customer_capacity, joined_at)
select pg_temp.u(n), pg_temp.u(101), null, 'customer', 'delegated', 0, 'blocked', 'business', '2026-01-01' from generate_series(301, 306) n;
insert into public.billing_parties (member_id, workspace_id, company, street, postal_code, city, country_code)
select pg_temp.u(n), pg_temp.u(101), 'Customer ' || n, 'Weg 3', '20095', 'Hamburg', 'DE' from generate_series(301, 306) n;
insert into public.suppliers (id, workspace_id, supplier_number, name) values
  (pg_temp.u(401), pg_temp.u(101), '1', 'Plume'), (pg_temp.u(402), pg_temp.u(101), '2', 'Plume, second record'),
  (pg_temp.u(410), pg_temp.u(103), '1', 'Not the asker''s');
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(451), pg_temp.u(101), 'Inès');

-- ── one code, one decision, both directions ──
select set_config('t.l1', pg_temp.ask_customer(6, 301, pg_temp.code(2, 102, 901), 801), false);
select ok(not (pg_temp.j(pg_temp.as_user(2, format('select public.billing_party_links_asked_v1(%L)::text', pg_temp.u(102)))) -> 0 ? 'match'),
  'no supplier carries the asking business''s tax number: no record is proposed');
select is(pg_temp.card(1, current_setting('t.l1')), 'ERR DKU04', 'a link only asked for shows no card');
select is(pg_temp.write_to(1, current_setting('t.l1')), 'ERR DKU04', 'and opens no conversation');
select set_config('t.a1', pg_temp.decide_customer(2, current_setting('t.l1'), true, 'new'), false);
select is(pg_temp.j(current_setting('t.a1')) ->> 'state', 'confirmed', 'the decision confirms the link');
select is(pg_temp.j(current_setting('t.a1')) #>> '{mirror,state}', 'made', 'and makes the supplier');
select is(pg_temp.keys(pg_temp.j(current_setting('t.a1')) -> 'mirror'), 'link_id record_id state', 'the answer names the link and the record');
select set_config('t.m1', pg_temp.j(current_setting('t.a1')) #>> '{mirror,link_id}', false);
select is((select concat_ws('|', l.workspace_id, l.target_workspace_id, l.subject_kind, l.state, l.requested_by, d.workspace_id, d.decided_by)
             from public.party_links l join public.party_link_decisions d on d.link_id = l.id where l.id = current_setting('t.m1')::uuid),
  concat_ws('|', pg_temp.u(102), pg_temp.u(101), 'supplier', 'confirmed', pg_temp.u(202), pg_temp.u(101), pg_temp.u(206)),
  'the opposite link is confirmed: asked by who decided, decided by who asked');
select is((select concat_ws('|', name, street, postal_code, city, country_code, tax_identifier) from public.suppliers
            where workspace_id = pg_temp.u(102)), 'Coworkonti|Hauptstr. 1|10115|Berlin|DE|DE123456789',
  'the supplier is written from what the asking business states');
select is((select count(*)::int from public.events where workspace_id = pg_temp.u(101) and type = 'party_link_requested'), 0,
  'the opposite link asks nothing of the asking business');
select is(pg_temp.answers(current_setting('t.l1')), jsonb_build_array(jsonb_build_object('ws', pg_temp.u(101), 'to', pg_temp.u(206),
  'answer', 'confirmed', 'ended', 'confirmed', 'type', 'billing_party_link_requested')), 'who asked is told the answer, already ended');
select is(pg_temp.as_user(6, format('select count(*)::text from public.events where payload ->> %L = %L', 'answered_link', current_setting('t.l1'))),
  '1', 'and reads it');
select set_config('t.a2', pg_temp.decide_customer(2, current_setting('t.l1'), true, 'new'), false);
select is(pg_temp.j(current_setting('t.a2')) -> 'mirror', jsonb_build_object('state', 'linked', 'link_id', current_setting('t.m1'),
  'record_id', pg_temp.j(current_setting('t.a1')) #>> '{mirror,record_id}'), 'the same decision again answers what stands');
select is((select count(*)::int from public.suppliers where workspace_id = pg_temp.u(102)), 1, 'and there is one supplier');
select is(jsonb_array_length(pg_temp.answers(current_setting('t.l1'))), 1, 'and one notice');
select is(pg_temp.j(pg_temp.as_user(2, format('select public.billing_party_links_asked_v1(%L)::text', pg_temp.u(102)))) -> 0 -> 'match' ->> 'name',
  'Coworkonti', 'the list names the supplier with that tax number');
select ok(not (pg_temp.j(pg_temp.as_user(3, format('select public.billing_party_links_asked_v1(%L)::text', pg_temp.u(102)))) -> 0 ? 'match'),
  'but not to an admin who does not manage the suppliers');

-- ── the card ──
select is(pg_temp.keys(pg_temp.j(pg_temp.card(1, current_setting('t.l1')))),
  'charges_vat city country_code currency legal_id legal_name postal_code street vat_id', 'the card has these keys and no other');
select is(pg_temp.j(pg_temp.card(4, current_setting('t.l1'))), jsonb_build_object('legal_name', 'Atelier Plume', 'street', 'Marktstr. 2',
  'postal_code', '20095', 'city', 'Hamburg', 'country_code', 'DE', 'vat_id', 'DE987654321', 'legal_id', 'HRB 2', 'currency', 'EUR',
  'charges_vat', false), 'whoever manages the customers reads what the linked business states');
select is(pg_temp.j(pg_temp.card(2, current_setting('t.m1'))) ->> 'legal_name', 'Coworkonti', 'and the other side reads the asker''s over the opposite link');
select is(pg_temp.j(pg_temp.card(2, current_setting('t.m1'))) ->> 'charges_vat', 'true', 'which charges VAT');
select is(pg_temp.card(2, current_setting('t.l1')), 'ERR DKU04', 'the business asked reads no card over the asker''s record');
select is(pg_temp.card(3, current_setting('t.m1')), 'ERR DKU04', 'nor does an admin who may not read the suppliers');
select is(pg_temp.card(5, current_setting('t.l1')), 'ERR DKU04', 'a third business reads nothing');
select is(pg_temp.card(1, pg_temp.u(999)::text), 'ERR DKU04', 'an unknown link is the same refusal');
select is(pg_temp.as_user(1, format('select public.business_card_v1(%L)::text', current_setting('t.l1')), true), 'ERR DKU04', 'an assistant reads none');

-- the card is what an invoice prints for the seller
update public.members set customer_capacity = 'business' where id = pg_temp.u(204);
update public.profiles set first_name = 'Synthetic', last_name = 'Customer', company = 'Customer GmbH', country_code = 'DE',
       street = 'Marktstr. 2', city = 'Hamburg', postal_code = '20095' where id = pg_temp.u(4);
insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, vat_percent)
values (pg_temp.u(101), pg_temp.u(204), 'charge', 'adjustment', 11900, 'Desk licence', '2026-09', 19);
select ok(pg_temp.as_user(1, format('select public.create_invoice(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(204), '2026-09')) not like 'ERR%',
  'the asking business issues an invoice');
select is((select jsonb_build_array(i.parties #> '{seller,name}', i.parties #> '{seller,street}', i.parties #> '{seller,postal_code}',
                    i.parties #> '{seller,city}', i.parties #> '{seller,country}', i.parties #> '{seller,vat_id}', i.parties #> '{seller,legal_id}')
             from public.invoices i where i.member_id = pg_temp.u(204)),
  (select jsonb_build_array(c -> 'legal_name', c -> 'street', c -> 'postal_code', c -> 'city', c -> 'country_code', c -> 'vat_id', c -> 'legal_id')
     from pg_temp.j(pg_temp.card(2, current_setting('t.m1'))) c), 'and its seller is the card, word for word');

-- ── a message to the person who agreed ──
select set_config('t.conv', pg_temp.write_to(6, current_setting('t.l1')), false);
select is((select request_state || '|' || (requested_by is null) from public.account_conversations where id::text = current_setting('t.conv')),
  'accepted|true', 'the first message to who confirmed is accepted and no request');
select ok((select pg_temp.u(2) in (user_a, user_b) and pg_temp.u(6) in (user_a, user_b) from public.account_conversations
            where id::text = current_setting('t.conv')), 'it is between the one who asked and the one who confirmed');
select is(pg_temp.write_to(2, current_setting('t.m1')), current_setting('t.conv'), 'and the answer over the opposite link is the same conversation');
select is(pg_temp.write_to(5, current_setting('t.l1')), 'ERR DKU04', 'a third business writes to nobody');
select ok(pg_temp.write_to(1, current_setting('t.l1'), true) like 'ERR P0001%', 'nor does an assistant');
select is(pg_temp.as_user(1, format('select public.open_linked_business_conversation_v1(%L, %L, %L)::text', current_setting('t.l1'), 'Hi', pg_temp.u(2))),
  'ERR P0001 account changed', 'another account than the expected one is refused');
select is(pg_temp.as_user(1, format('select public.open_linked_business_conversation_v1(%L, %L, %L)::text', current_setting('t.l1'), ' ', pg_temp.u(1))),
  'ERR P0001 invalid message', 'an empty message is refused');
select pg_temp.as_user(2, format('select public.set_visibility(%L, %L)::text', 'reachability', 'nobody'));
select is(pg_temp.write_to(1, current_setting('t.l1')), 'ERR P0001 recipient unavailable', 'who chose nobody is not written to first');
select pg_temp.as_user(2, format('select public.set_visibility(%L, %L)::text', 'reachability', 'my_spaces'));
select pg_temp.as_user(2, format('select public.block_account(%L)::text', pg_temp.u(1)));
select is(pg_temp.write_to(1, current_setting('t.l1')), 'ERR P0001 recipient unavailable', 'nor who blocked the sender');
update public.members set status = 'paused' where id = pg_temp.u(206);
select is(pg_temp.write_to(2, current_setting('t.m1')), 'ERR P0001 recipient unavailable', 'nor who is no longer active there');
update public.members set status = 'active' where id = pg_temp.u(206);

-- ── what the linked customer rents ──
insert into public.levels (id, workspace_id, name) values (pg_temp.u(501), pg_temp.u(101), 'Rez');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values (pg_temp.u(502), pg_temp.u(101), pg_temp.u(501), 'Salle', 0, 0, 10, 10);
select pg_temp.as_user(1, format('select public.set_space_rental_fees_v1(%L, %L, null, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(502),
  '[{"unit": "hour", "fee_cents": 3000}]'));
create or replace function pg_temp.rent(p_req int, p_customer int, p_from text, p_to text) returns text language sql as $f$
  select pg_temp.j(pg_temp.as_user(1, format('select public.space_rental_book_v1(%L, %L, %L, %L, null, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_customer), pg_temp.u(502), p_from, p_to))) ->> 'reservation_id'
$f$;
select set_config('t.r1', pg_temp.rent(851, 301, '2027-01-12 09:00+01', '2027-01-12 11:00+01'), false);
select set_config('t.r2', pg_temp.rent(852, 301, '2027-01-13 09:00+01', '2027-01-13 11:00+01'), false);
select set_config('t.r3', pg_temp.rent(853, 302, '2027-01-14 09:00+01', '2027-01-14 11:00+01'), false);
select is(pg_temp.keys(pg_temp.j(pg_temp.rentals(2, 102)) -> 0), 'business link_id rentals', 'a linked customer reads its rentals by link');
select is(jsonb_array_length(pg_temp.j(pg_temp.rentals(2, 102)) -> 0 -> 'rentals'), 2, 'its own two, not another customer''s');
select is(pg_temp.keys(pg_temp.j(pg_temp.rentals(2, 102)) #> '{0,rentals,0}'), 'charge_cents currency from place until',
  'each with place, times and charge and no other key');
select is((pg_temp.j(pg_temp.rentals(2, 102)) #> '{0,rentals,1}') - 'from' - 'until',
  '{"place": "Rez · Salle", "charge_cents": 6000, "currency": "EUR"}'::jsonb, 'the place and the charge of the booking');
update public.reservations set status = 'cancelled' where id = current_setting('t.r2')::uuid;
select is(jsonb_array_length(pg_temp.j(pg_temp.rentals(2, 102)) -> 0 -> 'rentals'), 1, 'a cancelled booking is no rental');
select is(pg_temp.rentals(3, 102), 'ERR DKN01', 'an admin who does not manage the purchases reads none');
select is(pg_temp.rentals(2, 102, true), 'ERR DKN01', 'nor does an assistant');
select is(pg_temp.rentals(2, 101), 'ERR DKN01', 'nor anybody of another business');
select is(pg_temp.rentals(5, 103), '[]', 'a business nobody linked rents nothing');

-- ── ended ──
select pg_temp.as_user(1, format('select public.revoke_billing_party_link_v1(%L)::text', current_setting('t.l1')));
select is(pg_temp.card(1, current_setting('t.l1')), 'ERR DKU04', 'an ended link shows no card');
select is(pg_temp.write_to(4, current_setting('t.l1')), 'ERR DKU04', 'opens no conversation');
select is(pg_temp.rentals(2, 102), '[]', 'and gives no rentals');
select is(pg_temp.j(pg_temp.card(2, current_setting('t.m1'))) ->> 'city', 'Berlin', 'the opposite link stands until it is ended itself');

-- ── what is not made ──
select set_config('t.l2', pg_temp.ask_customer(1, 302, pg_temp.code(2, 102, 902), 802), false);
select is(pg_temp.decide_customer(2, current_setting('t.l2'), false, 'new'), 'ERR DKU07', 'a refusal takes no record');
select is(pg_temp.decide_customer(2, current_setting('t.l2'), true, 'any'), 'ERR DKU07', 'a word that is no record is refused');
select is(pg_temp.j(pg_temp.decide_customer(3, current_setting('t.l2'), true, 'new')) - 'link_id' - 'requested_at' - 'decided_at' - 'target_workspace_id',
  '{"state": "confirmed", "revoked_at": null, "replayed": false, "mirror": {"state": "not_made", "reason": "right"}}'::jsonb,
  'without the right the link is confirmed and the answer says so');
select pg_temp.as_user(2, format('select public.revoke_party_link_v1(%L)::text', current_setting('t.m1')));
select is(pg_temp.j(pg_temp.decide_customer(2, current_setting('t.l2'), true, 'new')) -> 'mirror', '{"state": "not_made", "reason": "tax_id_taken"}'::jsonb,
  'a tax number another supplier has makes no second one');
select is(pg_temp.j(pg_temp.decide_customer(2, current_setting('t.l2'), true, pg_temp.u(410)::text)) -> 'mirror',
  '{"state": "not_made", "reason": "unknown_record"}'::jsonb, 'a record of another business is unknown');
select is((select count(*)::int from public.suppliers where workspace_id = pg_temp.u(102)), 1, 'none of them left a record');
select is(pg_temp.j(pg_temp.decide_customer(2, current_setting('t.l2'), true, (select id::text from public.suppliers where workspace_id = pg_temp.u(102))))
  #>> '{mirror,state}', 'linked', 'a link accepted without an opposite one gets it later, with a record that exists');
select is(jsonb_array_length(pg_temp.answers(current_setting('t.l2'))), 1, 'the asker heard of it once');
select pg_temp.as_user(2, format('select public.revoke_party_link_v1(%L)::text', id)) from public.party_links
 where workspace_id = pg_temp.u(102) and state = 'confirmed';
select is(pg_temp.j(pg_temp.decide_customer(2, current_setting('t.l2'), true, 'new')) -> 'mirror', '{"state": "not_made", "reason": "ended"}'::jsonb,
  'an opposite link that was ended is not written a second time');

-- ── the buyer's side: a supplier's link makes a customer ──
select set_config('t.l3', pg_temp.ask_party(1, 'supplier', 401, pg_temp.code(2, 102, 903), 803), false);
select set_config('t.a3', pg_temp.decide_party(2, current_setting('t.l3'), true, 'new'), false);
select is(pg_temp.j(current_setting('t.a3')) #>> '{mirror,state}', 'made', 'the supplier''s link makes a billing customer');
select is((select concat_ws('|', b.company, b.city, b.vat_id, b.legal_id, l.state, d.decided_by) from public.billing_party_links l
             join public.billing_parties b on b.member_id = l.member_id join public.billing_party_link_decisions d on d.link_id = l.id
            where l.id::text = pg_temp.j(current_setting('t.a3')) #>> '{mirror,link_id}'),
  concat_ws('|', 'Coworkonti', 'Berlin', 'DE123456789', 'HRB 1', 'confirmed', pg_temp.u(201)), 'from the asking business''s details, linked and confirmed');
select is(pg_temp.answers(current_setting('t.l3')) -> 0 ->> 'type', 'party_link_requested', 'and the asker is told by the notice of that kind');
select is(pg_temp.j(pg_temp.as_user(2, format('select public.party_links_asked_v1(%L)::text', pg_temp.u(102)))) -> 0 -> 'match' ->> 'name',
  'Coworkonti', 'the list names the customer with that tax number');

-- ── a request that already waits the other way ──
select set_config('t.wait', pg_temp.j(pg_temp.as_user(2, format('select public.request_party_link_v1(%L, %L, %L, %L, %L)::text', pg_temp.u(102), 'supplier',
  (select id from public.suppliers where workspace_id = pg_temp.u(102)), pg_temp.code(1, 101, 904), pg_temp.u(804)))) ->> 'link_id', false);
select set_config('t.l4', pg_temp.ask_customer(1, 303, pg_temp.code(2, 102, 905), 805), false);
select is(pg_temp.j(pg_temp.decide_customer(2, current_setting('t.l4'), true, 'new')) #>> '{mirror,link_id}', current_setting('t.wait'),
  'the opposite request that waits is the one confirmed');
select is((select payload ->> 'ended' from public.events where payload ->> 'link' = current_setting('t.wait')), 'confirmed', 'and its notice ends');

-- ── the agreement of the asking business: taken back, or not an admin's ──
create or replace function pg_temp.supplier() returns text language sql as $f$
  select id::text from public.suppliers where workspace_id = pg_temp.u(102)
$f$;
create or replace function pg_temp.end_supplier_links() returns void language sql as $f$
  select pg_temp.as_user(2, format('select public.revoke_party_link_v1(%L)::text', id)) from public.party_links
   where workspace_id = pg_temp.u(102) and state in ('requested', 'confirmed')
$f$;
-- business 102 asks the business of a code to be its supplier: the link's id
create or replace function pg_temp.ask_back(p_code text, p_req int) returns text language sql as $f$
  select pg_temp.j(pg_temp.as_user(2, format('select public.request_party_link_v1(%L, %L, %L, %L, %L)::text', pg_temp.u(102), 'supplier',
    pg_temp.supplier(), p_code, pg_temp.u(p_req)))) ->> 'link_id'
$f$;
create or replace function pg_temp.match(p_link text) returns jsonb language sql as $f$
  select e -> 'match' from jsonb_array_elements(pg_temp.j(pg_temp.as_user(2, format('select public.billing_party_links_asked_v1(%L)::text',
    pg_temp.u(102))))) e where e ->> 'link_id' = p_link
$f$;
select pg_temp.end_supplier_links();
select set_config('t.l7', pg_temp.ask_customer(1, 305, pg_temp.code(2, 102, 911), 811), false);
select set_config('t.back', pg_temp.ask_back(pg_temp.code(1, 101, 912), 812), false);
select pg_temp.decide_party(1, current_setting('t.back'), false, 'none');
update public.party_links set decided_at = now() + interval '1 hour' where id = current_setting('t.back')::uuid;
select is(pg_temp.j(pg_temp.decide_customer(2, current_setting('t.l7'), true, pg_temp.supplier())) -> 'mirror',
  '{"state": "not_made", "reason": "ended"}'::jsonb, 'a refusal by the asking business after it asked: the opposite link is not made');
select is((select count(*)::int from public.party_links where workspace_id = pg_temp.u(102) and state in ('requested', 'confirmed')), 0,
  'and none stands');
update public.party_links set decided_at = now() - interval '1 hour' where id = current_setting('t.back')::uuid;
select set_config('t.a7', pg_temp.decide_customer(2, current_setting('t.l7'), true, pg_temp.supplier()), false);
select is(pg_temp.j(current_setting('t.a7')) #>> '{mirror,state}', 'linked', 'a refusal from before it asked does not count');
select is(pg_temp.answers(pg_temp.j(current_setting('t.a7')) #>> '{mirror,link_id}') -> 0 ->> 'ws', pg_temp.u(101)::text,
  'an opposite link made later is told to the asking business');
select pg_temp.decide_customer(2, current_setting('t.l7'), true, pg_temp.supplier());
select is(jsonb_array_length(pg_temp.answers(pg_temp.j(current_setting('t.a7')) #>> '{mirror,link_id}')), 1, 'once');
select pg_temp.as_user(1, format('select public.revoke_party_link_v1(%L)::text', pg_temp.j(current_setting('t.a7')) #>> '{mirror,link_id}'));
update public.party_links set revoked_at = now() + interval '1 hour' where id::text = pg_temp.j(current_setting('t.a7')) #>> '{mirror,link_id}';
select set_config('t.l8', pg_temp.ask_customer(4, 306, pg_temp.code(2, 102, 913), 813), false);
select is(pg_temp.j(pg_temp.decide_customer(2, current_setting('t.l8'), true, pg_temp.supplier())) #>> '{mirror,reason}', 'ended',
  'an end by the asking business after it asked counts the same');
update public.party_links set revoked_at = now() - interval '1 hour' where id::text = pg_temp.j(current_setting('t.a7')) #>> '{mirror,link_id}';
select set_config('t.a8', pg_temp.decide_customer(2, current_setting('t.l8'), true, pg_temp.supplier()), false);
select is(pg_temp.j(current_setting('t.a8')) #>> '{mirror,state}', 'asked', 'who asked is no admin: the opposite link is asked');
select is((select state from public.party_links where id::text = pg_temp.j(current_setting('t.a8')) #>> '{mirror,link_id}'), 'requested',
  'it waits for a decision');
select is((select count(*)::int from public.events where workspace_id = pg_temp.u(101) and type = 'party_link_requested'
             and payload ->> 'link' = pg_temp.j(current_setting('t.a8')) #>> '{mirror,link_id}' and not (payload ? 'ended')), 1,
  'and the asking business gets the notice that asks');
select is(pg_temp.as_user(4, format('select count(*)::text from public.events where payload ->> %L = %L', 'answered_link', current_setting('t.l8'))),
  '1', 'who asked reads the answer without managing the members');
select is(pg_temp.j(pg_temp.decide_party(1, pg_temp.j(current_setting('t.a8')) #>> '{mirror,link_id}', true, 'none')) ->> 'state', 'confirmed',
  'an admin of the asking business confirms it');
select pg_temp.end_supplier_links();
select set_config('t.l9', pg_temp.ask_customer(4, 304, pg_temp.code(2, 102, 914), 814), false);
select ok(pg_temp.j(pg_temp.decide_customer(2, current_setting('t.l9'), true, 'none')) ->> 'state' = 'confirmed', 'a link of the coworker is confirmed alone');
update public.members set is_admin = true where id = pg_temp.u(204);
select is(pg_temp.j(pg_temp.decide_customer(2, current_setting('t.l9'), true, pg_temp.supplier())) #>> '{mirror,state}', 'linked',
  'once who asked is an admin, the opposite link stands at once');
update public.members set is_admin = false where id = pg_temp.u(204);

-- ── a record that is linked to another business ──
select pg_temp.end_supplier_links();
update public.suppliers set name = 'Old name' where workspace_id = pg_temp.u(102);
select pg_temp.as_user(1, format('select public.revoke_billing_party_link_v1(%L)::text', current_setting('t.l9')));
select set_config('t.l10', pg_temp.ask_customer(1, 304, pg_temp.code(2, 102, 915), 815), false);
select is(pg_temp.match(current_setting('t.l10')), jsonb_build_object('id', pg_temp.supplier(), 'name', 'Old name', 'business', 'Coworkonti'),
  'a record that fits is given with its own name and the one the asking business states');
select pg_temp.ask_back(pg_temp.code(5, 103, 916), 816);
select ok(pg_temp.match(current_setting('t.l10')) is null, 'a record linked to another business is not proposed');
select is(pg_temp.j(pg_temp.decide_customer(2, current_setting('t.l10'), true, pg_temp.supplier())) -> 'mirror',
  '{"state": "not_made", "reason": "linked_elsewhere"}'::jsonb, 'and not taken');
select pg_temp.as_user(1, format('select public.revoke_billing_party_link_v1(%L)::text', current_setting('t.l10')));

-- ── refused, a teacher, an older app ──
select set_config('t.l5', pg_temp.ask_customer(1, 304, pg_temp.code(2, 102, 906), 806), false);
select is(pg_temp.j(pg_temp.as_user(2, format('select public.decide_billing_party_link_v1(%L, false)::text', current_setting('t.l5')))) ->> 'state',
  'refused', 'a call with two arguments decides as before');
select pg_temp.as_user(2, format('select public.decide_billing_party_link_v1(%L, false)::text', current_setting('t.l5')));
select is(pg_temp.answers(current_setting('t.l5')), jsonb_build_array(jsonb_build_object('ws', pg_temp.u(101), 'to', pg_temp.u(201),
  'answer', 'refused', 'ended', 'refused', 'type', 'billing_party_link_requested')), 'a refusal is told once, too');
select set_config('t.l6', pg_temp.ask_party(1, 'teacher', 451, pg_temp.code(2, 102, 907), 807), false);
select is(pg_temp.decide_party(2, current_setting('t.l6'), true, 'new'), 'ERR DKU07', 'a teacher''s link has no opposite one');
select is(pg_temp.j(pg_temp.as_user(2, format('select public.decide_party_link_v1(%L, true)::text', current_setting('t.l6')))) #>> '{mirror,state}',
  'none', 'and is confirmed without');

select * from finish();
rollback;
