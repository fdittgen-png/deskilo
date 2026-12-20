-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Buying a place in a class holds it while its pass is paid. The offer names the seller, the passes that pay for the
-- class, the free cancellation and the hold time. A free class, and a person whose pass pays for it, book directly with
-- no hold and no invoice. A pass that cannot pay for the class is refused before anything is written. The last place
-- goes to one hold. Settled in time, the place is booked and the pass used once, however often the settlement is told.
-- A hold that ends unpaid releases the place once, credits the invoice, revokes the pass and moves the waiting list.
-- Money for a hold that has ended takes no place: it is late money both sides read, settled by whoever manages the
-- billing. The person may release their own hold, nobody else's. A person holds at most one unpaid place (the
-- business's limit), one per class, and after letting a hold go waits before holding any class again. A pass is activated and
-- used only once its place is paid. A request id reused for another sale is refused, and one invoice backs one
-- purchase. An account that is no member of the business buys nothing and stays no member. Rolled back.
--
-- Two connections, proved on one: pgTAP runs in one session, so each race is replayed as the two orders it can take,
-- and the design is what makes them the only orders. Two buyers of one last place both lock the session's row (the
-- booking core's `for update`) before counting its places, so the second counts the first's hold: the sequential
-- second buyer below is the one that waited. A payment and an expiry at the same instant both decide under the
-- purchase's row lock, the lapse only for a hold that has ended and the settlement only for one that has not: whichever
-- locks first decides, and the other reads the state it left -- the case below where the money comes after the hold
-- ended is the one where the lapse locks second. A settlement told twice finds the purchase paid, and the take is once
-- per booking.
begin;
select plan(42);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00052510' || lpad(n::text, 4, '0'))::uuid;
$$;
-- as person n: the statement's text, or the refusal's state and reason
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || (case when d like '{%' then d::jsonb ->> 'reason' else nullif(d, '') end), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
create function pg_temp.buy(n int, p_req int, p_session int, p_product int) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.class_buy_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req),
                                  pg_temp.u(p_session), case when p_product is null then null else pg_temp.u(p_product) end))
$f$;
create function pg_temp.offer(n int, p_session int) returns jsonb language sql as $f$
  select pg_temp.run_as(n, format('select public.class_buy_offer_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(p_session)))::jsonb
$f$;
-- a server-side statement as the server runs it: its text, or the refusal's state and reason
create function pg_temp.try(p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  execute p_sql into v;
  return coalesce(v, 'null');
exception when others then
  get stacked diagnostics d = pg_exception_detail;
  return 'ERR ' || sqlstate || coalesce(' ' || (case when d like '{%' then d::jsonb ->> 'reason' else nullif(d, '') end), '');
end $f$;
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
-- person n's purchase of class s (each has one)
create function pg_temp.pp(p_session int, n int) returns public.session_place_purchases language sql as $f$
  select d.* from public.session_place_purchases d join public.session_bookings b on b.id = d.booking_id
    join public.members m on m.id = b.member_id
   where d.session_id = pg_temp.u(p_session) and m.user_id = pg_temp.u(n)
$f$;
-- the invoice's match as the server keeps it: [p_cents] paid, confirmed or still waiting for its validator
create function pg_temp.settle(p_invoice uuid, p_cents int, p_status text) returns void language sql as $f$
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status)
  values (pg_temp.u(101), p_invoice, p_cents, 'exact', p_status)
  on conflict (invoice_id) do update set paid_cents = excluded.paid_cents, status = excluded.status
$f$;
-- the hold of that purchase ended a minute ago
create function pg_temp.end_hold(p_session int, n int) returns void language sql as $f$
  update public.session_bookings set held_until = now() - make_interval(mins => 1)
   where id = (pg_temp.pp(p_session, n)).booking_id and state = 'held';
  update public.session_place_purchases set hold_until = now() - make_interval(mins => 1)
   where id = (pg_temp.pp(p_session, n)).id;
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner; 2 Bruno, 3 Clara, 4 Dora (she holds a pass), 7 Eve, members; 6 Ana, who teaches; 5 Gaston, no member.
-- Each row below meets a check the purchase path makes: registered, not anonymous accounts (class_account_v1)
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'buy5251-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 7) n;
-- the features the path asks (sessions, passes, standalone invoices and their credit notes, invoicing on), the seller's
-- essentials for an invoice (VAT regime and number, legal id, address) and members who may book for themselves
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, default_locale) values
  (pg_temp.u(101), 'Studio Place', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "onlinePayments": true, "services": true, "sessions": true, "sessionPasses": true}',
   '{"member": ["makeReservations"]}', 'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas',
   '34120', '4 avenue de Castelnau, 34120 Pézenas', 'fr');
-- no approval policy: an invoice issued on the buyer's action is not sent for approval
delete from public.validation_policies where workspace_id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '2026-01-01'),
  (pg_temp.u(206), pg_temp.u(101), pg_temp.u(6), false, false, 'active', '2026-01-01'),
  (pg_temp.u(207), pg_temp.u(101), pg_temp.u(7), false, false, 'active', '2026-01-01');
-- every buyer has a name and an address for the invoice
update public.profiles set display_name = 'Person ' || right(id::text, 1), street = '1 rue X', postal_code = '75001',
       city = 'Paris', country_code = 'FR' where id in (pg_temp.u(2), pg_temp.u(3), pg_temp.u(4), pg_temp.u(7));
-- the default VAT rate the pass's line is taxed at
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(601), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
-- services offered as a class, on site
insert into public.services (id, workspace_id, name, price_cents, vat_rate_id, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Pilates', 1500, pg_temp.u(601), 60, 'class', 4, 'on_site'),
  (pg_temp.u(302), pg_temp.u(101), 'Yoga', 0, pg_temp.u(601), 60, 'class', 4, 'on_site');
-- a session on site has its room, large enough for every class below
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12);
-- the practitioner, linked to her member (the open directory names a teacher who consents) and giving both services
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana', pg_temp.u(206));
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301)), (pg_temp.u(101), pg_temp.u(501), pg_temp.u(302));
-- whole hours from now, days ahead: inside the booking window (14 days), before every deadline, at any hour of the day;
-- one practitioner and one room, so no two classes overlap
-- 701 Pilates, one place; 702 Pilates, four; 703 Yoga, free; 704 Pilates, open to all accounts; 705 Pilates, one place
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin,
                             state, offered_price_minor, currency)
select pg_temp.u(700 + n), pg_temp.u(101), pg_temp.u(svc), pg_temp.u(501), pg_temp.u(401),
       date_trunc('hour', now()) + start_after, date_trunc('hour', now()) + start_after + interval '1 hour',
       cap, 'single', 'scheduled', price, case when price is null then null else 'EUR' end
  from (values (1, 301, interval '3 days', 1, 1500::bigint),
               (2, 301, interval '3 days 2 hours', 4, 1500::bigint),
               (3, 302, interval '3 days 4 hours', 4, null::bigint),
               (4, 301, interval '4 days', 4, 1500::bigint),
               (5, 301, interval '5 days', 1, 1500::bigint)) v(n, svc, start_after, cap, price);
-- the members see every class; 704 is open to all accounts (the business publishes, Ana consents)
insert into public.class_public_workspaces (workspace_id) values (pg_temp.u(101));
insert into public.class_teacher_opt_ins (workspace_id, practitioner_id, member_id, account_id)
values (pg_temp.u(101), pg_temp.u(501), pg_temp.u(206), pg_temp.u(6));
insert into public.class_listings (workspace_id, session_id, practitioner_id, service_id, audience)
select pg_temp.u(101), pg_temp.u(700 + n), pg_temp.u(501), pg_temp.u(case when n = 3 then 302 else 301 end),
       case when n = 4 then 'registered' else 'members' end
  from generate_series(1, 5) n;
-- 901 a pass of five classes for 60 days; 902 a trial of one day, which cannot reach a class three days ahead
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, price_minor, currency) values
  (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Cinq cours', 5, 60, 6000, 'EUR'),
  (pg_temp.u(902), pg_temp.u(101), 'trial', 'Essai', 1, 1, 1000, 'EUR');
insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                         state, source_kind, granted_by_member_id, grant_reason)
select pg_temp.u(101), pg_temp.u(204), p.id, public.session_entitlement_snapshot(p), 5, public.workspace_today(pg_temp.u(101)),
       public.workspace_today(pg_temp.u(101)) + 59, 'active', 'grant', pg_temp.u(201), 'welcome'
  from public.session_entitlement_products p where p.id = pg_temp.u(901);

-- ── the offer ───────────────────────────────────────────────────────────────────────────────────────────────────────
select is((select format('%s|%s|%s|%s|%s', o ->> 'seller', o -> 'products' -> 0 ->> 'name', jsonb_array_length(o -> 'products'),
                         o ->> 'cancel_hours', o ->> 'hold_minutes') from pg_temp.offer(2, 702) o),
          'Studio Place|Cinq cours|1|12|30',
          'Bruno is offered the seller, the one pass that pays for the class, the free cancellation and the hold time');
select is((pg_temp.offer(2, 702) ->> 'covered') || ' ' || (pg_temp.offer(4, 702) ->> 'covered'), 'false true',
          'Bruno holds nothing that pays for it; Dora''s pass does');

-- ── direct bookings: no hold, no invoice ────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.buy(2, 1001, 703, null), 'state'), 'booked', 'the free Yoga is booked directly');
select is(pg_temp.f(pg_temp.buy(4, 1002, 702, 901), 'state'), 'booked', 'Dora, whose pass pays for it, books directly');
select is((select format('%s %s %s', (select count(*) from public.session_place_purchases),
                         (select count(*) from public.invoices where workspace_id = pg_temp.u(101)),
                         (select sessions_left from public.session_entitlements where member_id = pg_temp.u(204)
                                    and source_kind = 'grant'))),
          '0 0 4', 'no purchase, no invoice; one class taken from Dora''s pass');

-- ── refused before anything is written ──────────────────────────────────────────────────────────────────────────────
select is(pg_temp.buy(2, 1003, 702, 902), 'ERR DKO07 product_unknown', 'a trial that would end before the class is refused');
select is((select count(*)::int from public.session_bookings where member_id = pg_temp.u(202) and session_id = pg_temp.u(702))
          + (select count(*)::int from public.invoices where workspace_id = pg_temp.u(101)), 0,
          'and nothing is written: no place, no invoice');

-- ── the last place ──────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.buy(2, 1004, 701, 901), 'state'), 'held', 'Bruno buys the last place of 701: it is held');
select is((select format('%s %s %s %s', b.state, d.hold_until <= now() + interval '30 minutes', i.total_cents,
                         i.member_id = pg_temp.u(202))
             from public.session_place_purchases d join public.session_bookings b on b.id = d.booking_id
             join public.invoices i on i.id = d.invoice_id where d.id = (pg_temp.pp(701, 2)).id),
          'held t 6000 t', 'held for 30 minutes at most, the pass invoiced to Bruno');
-- a second connection would wait on the session's row lock and then count Bruno's hold: the same as coming second
select is(pg_temp.buy(3, 1005, 701, 901), 'ERR DKO08 full', 'Clara, second for the last place, is refused: one hold');
select is(pg_temp.f(pg_temp.buy(2, 1004, 701, 901), 'replayed') || ' ' || pg_temp.buy(2, 1006, 701, 901),
          'true ERR DKO08 purchase_pending', 'the same request answers once; another request cannot hold the class again');
select is((select count(*)::int from public.invoices where workspace_id = pg_temp.u(101)), 1, 'and one invoice only');
-- the business's limit is one unpaid place per person: a second class is refused before anything is written
select is(pg_temp.buy(2, 1011, 702, 901) || ' ' || (select count(*) from public.session_bookings
            where member_id = pg_temp.u(202) and session_id = pg_temp.u(702)),
          'ERR DKO08 too_many_unpaid 0', 'Bruno, holding one unpaid place, cannot hold another: nothing is held');
-- the request id of the sale behind a purchase names that sale only
select is(pg_temp.run_as(1, format('select public.session_entitlement_sell_v1(%L, %L, %L, %L, %L, %L)::text', pg_temp.u(101),
            (select e.request_id from public.session_entitlements e where e.id = (pg_temp.pp(701, 2)).entitlement_id),
            pg_temp.u(203), pg_temp.u(901), 'settled', null)),
          'ERR DKO10', 'a request id reused for another holder is refused');
select is(pg_temp.run_as(1, format('select public.session_entitlement_sell_v1(%L, %L, %L, %L, %L, %L)::text', pg_temp.u(101),
            (select e.request_id from public.session_entitlements e where e.id = (pg_temp.pp(701, 2)).entitlement_id),
            pg_temp.u(202), pg_temp.u(902), 'settled', null)),
          'ERR DKO10', 'and for another product');
-- an unpaid purchase's pass pays for nothing, even made active by hand
do $$ begin
  update public.session_entitlements set state = 'active' where id = (pg_temp.pp(701, 2)).entitlement_id;
end $$;
select is(pg_temp.try(format('select public.session_entitlement_take(%L, %L)::text', pg_temp.u(101), (pg_temp.pp(701, 2)).booking_id)),
          'ERR DKO03 nothing_to_take', 'a pass whose place is not paid cannot be taken');
do $$ begin
  update public.session_entitlements set state = 'pending' where id = (pg_temp.pp(701, 2)).entitlement_id;
end $$;

-- ── the settlement, told twice ──────────────────────────────────────────────────────────────────────────────────────
do $$ begin perform pg_temp.settle((pg_temp.pp(701, 2)).invoice_id, 6000, 'pending'); end $$;
select is((pg_temp.pp(701, 2)).state, 'held', 'a payment waiting for its validator books nothing');
do $$ begin perform pg_temp.settle((pg_temp.pp(701, 2)).invoice_id, 6000, 'confirmed'); end $$;
select is((select format('%s %s %s %s', d.state, b.state, e.state, e.sessions_left)
             from public.session_place_purchases d join public.session_bookings b on b.id = d.booking_id
             join public.session_entitlements e on e.id = d.entitlement_id where d.id = (pg_temp.pp(701, 2)).id),
          'paid booked active 4', 'settled in time: the place is booked and the pass used once');
do $$ begin
  delete from public.invoice_matches where invoice_id = (pg_temp.pp(701, 2)).invoice_id;
  perform pg_temp.settle((pg_temp.pp(701, 2)).invoice_id, 6000, 'confirmed');
  perform public.session_place_purchases_follow((pg_temp.pp(701, 2)).invoice_id);
end $$;
select is((select format('%s %s', count(*) filter (where b.state = 'booked'),
                         (select count(*) from public.session_entitlement_uses u
                           where u.entitlement_id = (pg_temp.pp(701, 2)).entitlement_id and u.state = 'used'))
             from public.session_bookings b where b.session_id = pg_temp.u(701) and b.member_id = pg_temp.u(202)),
          '1 1', 'the settlement told again: one booking and one use');
select throws_ok(format($q$insert into public.session_place_purchases (workspace_id, session_id, booking_id, entitlement_id,
                   invoice_id, request_id, amount_minor, currency, hold_until)
                 select d.workspace_id, d.session_id, b.id, e.id, d.invoice_id, %L, 6000, 'EUR', now()
                   from public.session_place_purchases d, public.session_bookings b, public.session_entitlements e
                  where d.id = %L and b.session_id = %L and b.member_id = %L and e.member_id = %L
                    and e.source_kind = 'grant'$q$,
                 pg_temp.u(1999), (pg_temp.pp(701, 2)).id, pg_temp.u(702), pg_temp.u(204), pg_temp.u(204)),
                 '23505', 'duplicate key value violates unique constraint "session_place_purchases_invoice_id_key"',
                 'one invoice backs one purchase');
-- paid, Bruno may hold another class; his new pass spent by hand first, or it would book the class directly
do $$ begin
  update public.session_entitlements set sessions_left = 0 where id = (pg_temp.pp(701, 2)).entitlement_id;
end $$;
select is(pg_temp.f(pg_temp.buy(2, 1012, 702, 901), 'state'), 'held', 'his place paid, Bruno can buy again');

-- ── the hold ends unpaid ────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.buy(3, 1007, 705, 901), 'state'), 'held', 'Clara holds the one place of 705');
do $$ begin perform public.session_book_core(pg_temp.u(101), pg_temp.u(705), pg_temp.u(204), true); end $$;
do $$ begin perform pg_temp.end_hold(705, 3); end $$;
select is(public.session_place_purchase_holds_tick()::text, '{"holds_lapsed": 1}', 'her hold ends unpaid');
select is((select format('%s %s %s %s %s', d.state, d.lapse_reason, c.total_cents, b.state, e.state)
             from public.session_place_purchases d join public.invoices c on c.id = d.credit_note_id
             join public.session_bookings b on b.id = d.booking_id join public.session_entitlements e on e.id = d.entitlement_id
            where d.id = (pg_temp.pp(705, 3)).id),
          'lapsed expired -6000 cancelled revoked', 'the place is let go, the invoice credited in full, the pass revoked');
select is((select b.state from public.session_bookings b where b.session_id = pg_temp.u(705) and b.member_id = pg_temp.u(204)),
          'booked', 'and the waiting list moves: Dora, first waiting, takes it with her pass');
select is(public.session_place_purchase_holds_tick()::text, '{"holds_lapsed": 0}', 'released once');

-- ── money after the hold ended ──────────────────────────────────────────────────────────────────────────────────────
-- the lapse locking second: the money is settled first, but for a hold that has already ended
-- her hold ended long enough ago: the wait after a hold let go is over
do $$ begin
  update public.session_place_purchases set lapsed_at = now() - interval '1 hour' where id = (pg_temp.pp(705, 3)).id;
end $$;
select is(pg_temp.f(pg_temp.buy(3, 1008, 702, 901), 'state'), 'held', 'her hold ended, Clara can hold a place of 702');
do $$ begin
  perform pg_temp.end_hold(702, 3);
  perform pg_temp.settle((pg_temp.pp(702, 3)).invoice_id, 6000, 'confirmed');
end $$;
select is((select format('%s %s', d.state, e.state) from public.session_place_purchases d
             join public.session_entitlements e on e.id = d.entitlement_id where d.id = (pg_temp.pp(702, 3)).id),
          'held pending', 'money for a hold that has ended activates no pass, before the hold is even let go');
do $$ begin perform public.session_place_purchase_holds_tick(); end $$;
select is((select format('%s %s %s %s %s', d.state, d.reconcile_state, d.late_minor, b.state, e.state)
             from public.session_place_purchases d join public.session_bookings b on b.id = d.booking_id
             join public.session_entitlements e on e.id = d.entitlement_id where d.id = (pg_temp.pp(702, 3)).id),
          'lapsed open 6000 cancelled revoked', 'money after the hold ended takes no place and keeps no pass: it is late money');
select is((pg_temp.offer(3, 702) -> 'late' -> 0 ->> 'reconcile_state')
          || ' ' || pg_temp.run_as(1, format($q$select x ->> 'kind' from jsonb_array_elements(public.session_deposit_reconciliations_v1(%L)) x$q$,
                                              pg_temp.u(101))),
          'open class_purchase', 'Clara reads it in her offer, the business in its late money');
select is(pg_temp.f(pg_temp.run_as(1, format($q$select public.session_deposit_reconcile_v1(%L, %L, 'kept_as_credit', '')::text$q$,
            pg_temp.u(101), (pg_temp.pp(702, 3)).id)), 'state'), 'kept_as_credit', 'whoever manages the billing keeps it as credit');

-- ── the person releases their own hold ──────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.buy(7, 1009, 702, 901), 'state'), 'held', 'Eve holds a place of 702');
select is(pg_temp.run_as(2, format('select public.class_buy_cancel_v1(%L, %L)::text', pg_temp.u(101), (pg_temp.pp(702, 7)).id)),
          'ERR DKO08 not_allowed', 'Bruno cannot release it');
select is(pg_temp.f(pg_temp.run_as(7, format('select public.class_buy_cancel_v1(%L, %L)::text', pg_temp.u(101),
            (pg_temp.pp(702, 7)).id)), 'state'), 'lapsed', 'Eve releases it');
select is((select format('%s %s %s', d.lapse_reason, b.state, d.credit_note_id is not null)
             from public.session_place_purchases d join public.session_bookings b on b.id = d.booking_id
            where d.id = (pg_temp.pp(702, 7)).id),
          'released cancelled t', 'the place is let go as a hold that ends, the invoice credited');
select is(pg_temp.buy(7, 1013, 702, 901), 'ERR DKO08 purchase_cooldown',
          'Eve, who let it go a moment ago, waits before holding it again');
-- turning to another class does not shorten the wait: nothing is held or invoiced
select is(pg_temp.buy(7, 1015, 704, 901) || ' ' || (select count(*) from public.session_bookings
            where member_id = pg_temp.u(207) and session_id = pg_temp.u(704))
          || ' ' || (select count(*) from public.invoices i where i.member_id = pg_temp.u(207) and i.total_cents > 0),
          'ERR DKO08 purchase_cooldown 0 1', 'nor may she hold another class: nothing held, no second invoice');
-- a lapse after the pass was used: the used part stays invoiced, the pass is revoked all the same
do $$ begin
  insert into public.session_entitlement_uses (workspace_id, entitlement_id, booking_id, period_date, units)
  select pg_temp.u(101), (pg_temp.pp(702, 2)).entitlement_id, b.id, public.workspace_today(pg_temp.u(101)), 1
    from public.session_bookings b where b.session_id = pg_temp.u(703) and b.member_id = pg_temp.u(202);
end $$;
select is(pg_temp.f(pg_temp.run_as(2, format('select public.class_buy_cancel_v1(%L, %L)::text', pg_temp.u(101),
            (pg_temp.pp(702, 2)).id)), 'state'), 'lapsed', 'Bruno releases his place of 702');
select is((select format('%s %s', (d.credit_note_id is null)::text, e.state) from public.session_place_purchases d
             join public.session_entitlements e on e.id = d.entitlement_id where d.id = (pg_temp.pp(702, 2)).id),
          'true revoked', 'its pass used once, nothing is credited back, and the pass is revoked');

-- ── an account that is no member ───────────────────────────────────────────────────────────────────────────────────
-- buying as a guest is a later item: refused by name, before any place, guest record or invoice is written
select is(pg_temp.buy(5, 1014, 704, 901)
          || ' ' || ((select count(*) from public.session_bookings where session_id = pg_temp.u(704))
                     + (select count(*) from public.session_place_purchases where session_id = pg_temp.u(704)))
          || ' ' || (select count(*) from public.members m where m.workspace_id = pg_temp.u(101) and m.user_id is null),
          'ERR DKO08 guest_purchase_off 0 0', 'Gaston, no member, is refused: nothing is held, no guest record is invoiced');
select ok(not exists (select 1 from public.members m where m.workspace_id = pg_temp.u(101) and m.user_id = pg_temp.u(5)),
          'and he is still no member of the business');
select is((select bool_or(has_function_privilege('authenticated', p.oid, 'execute'))
             from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.proname in ('session_book_core', 'session_entitlement_sell_core',
                    'class_buyer_of', 'session_place_purchase_lapse', 'session_place_purchases_follow',
                    'session_place_purchase_holds_tick', 'session_place_purchase_late', 'session_rule_setting')),
          false, 'the hold, the lapse and the server''s sale are not a client''s to call');

select * from finish();
rollback;
