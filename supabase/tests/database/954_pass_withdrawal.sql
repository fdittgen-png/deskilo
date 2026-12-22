-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A person withdraws from a pass they bought online. No market ships a rule: the offer says so, and a notice sent there is
-- kept while nothing moves. With a confirmed row (written here) the offer names the last day; a notice in time gives the
-- places still to come back, ends the pass and credits what was not used: the whole price, or its share once visits were
-- used, a late cancellation counting as one. The same notice twice is one. After the last day, and for a class of a fixed
-- date bought singly, nothing is taken and nothing moves. A used membership is left to a person. Nobody else sends or
-- learns anything. Rolled back.
begin;
select plan(26);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00051750' || lpad(n::text, 4, '0'))::uuid;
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
-- one field of an answer, or the whole refusal
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
-- several fields of an answer in one line
create function pg_temp.fs(p text, variadic k text[]) returns text language sql immutable as $f$
  select string_agg(coalesce(pg_temp.f(p, x), '-'), ' ' order by o) from unnest(k) with ordinality t(x, o)
$f$;
create function pg_temp.offer(n int, p_session int) returns jsonb language sql as $f$
  select pg_temp.run_as(n, format('select public.class_buy_offer_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(p_session)))::jsonb
$f$;
-- what the offer of class s to person n says of the product p
create function pg_temp.terms(n int, s int, p int) returns jsonb language sql as $f$
  select x -> 'withdrawal' from jsonb_array_elements(pg_temp.offer(n, s) -> 'products') x where x ->> 'id' = pg_temp.u(p)::text
$f$;
create function pg_temp.settle(p_invoice uuid, p_cents bigint) returns void language sql as $f$
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status)
  values (pg_temp.u(101), p_invoice, p_cents, 'exact', 'confirmed')
$f$;
-- person n buys product p for class s under request r; [p_pay] settles its invoice. The purchase is named by its class and person
create table pg_temp.bought (n int, s int, id uuid, invoice uuid, pass uuid, booking uuid);
create procedure pg_temp.buy(n int, r int, s int, p int, p_pay boolean default true, p_buyer jsonb default null)
language plpgsql as $f$
declare v text; d public.session_place_purchases;
begin
  v := pg_temp.run_as(n, format('select public.class_buy_v1(%L, %L, %L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(r),
                                pg_temp.u(s), pg_temp.u(p), p_buyer));
  if pg_temp.f(v, 'state') is distinct from 'held' then raise exception 'the test bought nothing: %', v; end if;
  select * into strict d from public.session_place_purchases x where x.id = (v::jsonb ->> 'purchase_id')::uuid;
  insert into pg_temp.bought values (n, s, d.id, d.invoice_id, d.entitlement_id, d.booking_id);
  if p_pay then perform pg_temp.settle(d.invoice_id, d.amount_minor); end if;
end $f$;
create function pg_temp.b(p_n int, p_s int) returns pg_temp.bought language sql as $f$
  select * from pg_temp.bought x where x.n = p_n and x.s = p_s
$f$;
-- person n books class s with what they hold
create procedure pg_temp.book(n int, r int, s int) language plpgsql as $f$
declare v text;
begin
  v := pg_temp.run_as(n, format('select public.class_buy_v1(%L, %L, %L, null)::text', pg_temp.u(101), pg_temp.u(r), pg_temp.u(s)));
  if pg_temp.f(v, 'state') is distinct from 'booked' then raise exception 'the test booked nothing: %', v; end if;
end $f$;
create function pg_temp.withdraw(n int, r int, p_purchase uuid, p_words text default '') returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.class_withdraw_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(r), p_purchase, p_words))
$f$;
-- the purchase was made [p_days] days ago (the row's own dates are kept by a trigger)
create procedure pg_temp.age(p_purchase uuid, p_days int) language plpgsql as $f$
begin
  alter table public.session_place_purchases disable trigger user;
  update public.session_place_purchases set created_datetime = now() - make_interval(days => p_days) where id = p_purchase;
  alter table public.session_place_purchases enable trigger user;
end $f$;
-- the pass, the places and the credit notes of a purchase as they stand: pass state, live places, credit notes and their total
create function pg_temp.stands(p pg_temp.bought) returns text language sql volatile as $f$
  select format('%s %s %s %s', (select e.state from public.session_entitlements e where e.id = p.pass),
    (select count(*) from public.session_entitlement_uses u join public.session_bookings k on k.id = u.booking_id
      where u.entitlement_id = p.pass and u.state = 'used' and k.state in ('booked', 'attended')),
    (select count(*) from public.invoices i where i.credit_of_invoice_id = p.invoice),
    (select coalesce(sum(i.total_cents), 0) from public.invoices i where i.credit_of_invoice_id = p.invoice))
$f$;
-- what each step answered, read by a later statement
create table pg_temp.r (k text primary key, v text);
create function pg_temp.v(p text) returns text language sql as $f$ select v from pg_temp.r where k = p $f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner; 2 Bruno, 3 Clara, 4 Dora, 7 Eve, members; 6 Ana, who teaches; 5 Gaston and 8 Hugo, no members
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'wd-954-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 8) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, default_locale) values
  (pg_temp.u(101), 'Studio Place', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "onlinePayments": true, "services": true, "sessions": true, "sessionPasses": true}',
   '{"member": ["makeReservations"]}', 'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas',
   '34120', '4 avenue de Castelnau, 34120 Pézenas', 'fr');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
delete from public.validation_policies where workspace_id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 1, 'active', '2026-01-01' from unnest(array[1, 2, 3, 4, 6, 7]) n;
update public.profiles set display_name = 'Person ' || right(id::text, 1), street = '1 rue X', postal_code = '75001',
       city = 'Paris', country_code = 'FR' where id in (pg_temp.u(2), pg_temp.u(3), pg_temp.u(4), pg_temp.u(7));
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(601), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
insert into public.services (id, workspace_id, name, price_cents, vat_rate_id, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Pilates', 1500, pg_temp.u(601), 60, 'class', 4, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana', pg_temp.u(206));
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301));
-- 701 to 709: a class a day, from the day after next, open to all accounts
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin,
                             state, offered_price_minor, currency)
select pg_temp.u(700 + n), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401),
       date_trunc('hour', now()) + make_interval(days => n + 1), date_trunc('hour', now()) + make_interval(days => n + 1, hours => 1),
       4, 'single', 'scheduled', 1500, 'EUR' from generate_series(1, 9) n;
insert into public.class_public_workspaces (workspace_id) values (pg_temp.u(101));
insert into public.class_teacher_opt_ins (workspace_id, practitioner_id, member_id, account_id)
values (pg_temp.u(101), pg_temp.u(501), pg_temp.u(206), pg_temp.u(6));
insert into public.class_listings (workspace_id, session_id, practitioner_id, service_id, audience)
select pg_temp.u(101), pg_temp.u(700 + n), pg_temp.u(501), pg_temp.u(301), 'registered' from generate_series(1, 9) n;
-- 901 five classes, 902 one class, 903 a membership without a quota
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, price_minor, currency) values
  (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Cinq cours', 5, 60, 6000, 'EUR'),
  (pg_temp.u(902), pg_temp.u(101), 'single_session', 'Un cours', 1, 60, 1500, 'EUR'),
  (pg_temp.u(903), pg_temp.u(101), 'membership', 'Illimité', null, 30, 5000, 'EUR');

-- ── a market without a confirmed row ────────────────────────────────────────────────────────────────────────────────
select is((select count(*) from public.tax_reference where domain = 'withdrawal_period'), 0::bigint, 'no market ships a rule');
select is(pg_temp.terms(2, 701, 901), '{"state": "none"}'::jsonb, 'the offer says that no rule is recorded');
select ok(not public.tax_reference_valid('withdrawal_period', '{"days": 14, "dated_class_excepted": true}'),
          'a rule nobody confirmed cannot be written');
select ok(not public.tax_reference_valid('withdrawal_period',
            '{"days": 0, "dated_class_excepted": true, "confirmed_by": "x", "confirmed_on": "2026-01-01"}'), 'nor one of no days');
call pg_temp.buy(2, 1001, 701, 901);
insert into pg_temp.r values ('bruno', pg_temp.withdraw(2, 1101, (pg_temp.b(2, 701)).id, '  I changed my mind  '));
select is(pg_temp.fs(pg_temp.v('bruno'), 'state', 'statement', 'pass', 'until', 'credit_minor'),
          'to_decide I changed my mind Cinq cours - -', 'a notice is kept with its words, for a person to decide');
select is(pg_temp.stands(pg_temp.b(2, 701)), 'active 1 0 0', 'and nothing moves: the pass, the place and the invoice stand');
insert into public.tax_reference (domain, country, key, valid_from, value, source, confirmed) values
  ('withdrawal_period', 'FR', 'online_pass', '2026-01-01',
   '{"days": 14, "dated_class_excepted": true, "confirmed_by": "a test", "confirmed_on": "2026-01-01"}', 'this test', false);
select is(pg_temp.terms(3, 702, 901) ->> 'state', 'none', 'a row nobody confirmed is no rule');
update public.tax_reference set confirmed = true where domain = 'withdrawal_period';

-- ── in time, nothing used ───────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.terms(3, 702, 901), jsonb_build_object('state', 'open', 'days', 14, 'until', public.workspace_today(pg_temp.u(101)) + 14),
          'with a row, the offer names the last day');
select is(pg_temp.terms(3, 702, 902), '{"state": "excepted"}'::jsonb, 'and that one class of a fixed date is left out');
call pg_temp.buy(3, 1002, 702, 901);
call pg_temp.book(3, 1003, 703);
insert into pg_temp.r values ('stranger', pg_temp.withdraw(8, 1102, (pg_temp.b(3, 702)).id)),
  ('member', pg_temp.withdraw(2, 1103, (pg_temp.b(3, 702)).id)), ('owner', pg_temp.withdraw(1, 1104, (pg_temp.b(3, 702)).id)),
  ('unknown', pg_temp.withdraw(8, 1105, pg_temp.u(9999)));
select is(concat_ws('|', pg_temp.v('stranger'), pg_temp.v('member'), pg_temp.v('owner'), pg_temp.v('unknown')),
          'ERR DKN01|ERR DKN01|ERR DKN01|ERR DKN01', 'nobody but the buyer sends it, and a purchase reads as one that does not exist');
insert into pg_temp.r values ('clara', pg_temp.withdraw(3, 1106, (pg_temp.b(3, 702)).id));
select is(pg_temp.fs(pg_temp.v('clara'), 'state', 'given_back', 'used', 'credit_minor', 'replayed'), 'refund_open 2 0 6000 false',
          'both places go back and the whole price is credited');
select is(pg_temp.stands(pg_temp.b(3, 702)), 'revoked 0 1 -6000', 'the pass has ended, with one credit note');
insert into pg_temp.r values ('clara again', pg_temp.withdraw(3, 1106, (pg_temp.b(3, 702)).id));
insert into pg_temp.r values ('clara twice', pg_temp.withdraw(3, 1107, (pg_temp.b(3, 702)).id, 'again'));
select is(pg_temp.v('clara again')::jsonb - 'replayed', pg_temp.v('clara')::jsonb - 'replayed', 'the same request answers the same notice');
select is(pg_temp.v('clara twice')::jsonb - 'replayed', pg_temp.v('clara')::jsonb - 'replayed', 'another request for it too');
select is(pg_temp.stands(pg_temp.b(3, 702)) || ' ' || (select count(*) from public.session_withdrawal_notices where purchase_id = (pg_temp.b(3, 702)).id),
          'revoked 0 1 -6000 1', 'one notice, one credit note');

-- ── in time, partly used: one visit, and one place cancelled too late ───────────────────────────────────────────────
call pg_temp.buy(3, 1004, 704, 901);
call pg_temp.book(3, 1005, 705);
call pg_temp.book(3, 1006, 706);
update public.session_bookings set state = 'attended' where id = (pg_temp.b(3, 704)).booking;
update public.session_bookings set cancel_deadline = now() - make_interval(mins => 1)
 where session_id = pg_temp.u(705) and member_id = pg_temp.u(203);
select is(pg_temp.withdraw(3, 1106, (pg_temp.b(3, 704)).id), 'ERR DKO10', 'a request id names one purchase only');
insert into pg_temp.r values ('partly', pg_temp.withdraw(3, 1108, (pg_temp.b(3, 704)).id));
select is(pg_temp.fs(pg_temp.v('partly'), 'state', 'given_back', 'used', 'credit_minor'), 'refund_open 1 2 3600',
          'the visit and the late cancellation stay used: three of five classes are credited');
select is((select string_agg(b.state || ' ' || b.cancelled_late::text, ', ' order by b.session_id) from public.session_bookings b
            where b.member_id = pg_temp.u(203) and b.session_id in (pg_temp.u(705), pg_temp.u(706))),
          'cancelled true, cancelled false', 'the places still to come are cancelled under the business''s rule');

-- ── a membership ────────────────────────────────────────────────────────────────────────────────────────────────────
call pg_temp.buy(4, 1007, 707, 903);
update public.session_bookings set state = 'attended' where id = (pg_temp.b(4, 707)).booking;
insert into pg_temp.r values ('dora', pg_temp.withdraw(4, 1109, (pg_temp.b(4, 707)).id));
select is(pg_temp.fs(pg_temp.v('dora'), 'state', 'reason', 'used') || ' ' || pg_temp.stands(pg_temp.b(4, 707)),
          'credit_open membership_used 1 revoked 1 0 0', 'a used membership ends, and what goes back is left to a person');

-- ── the last day, and the day after ─────────────────────────────────────────────────────────────────────────────────
call pg_temp.buy(7, 1008, 708, 903);
call pg_temp.age((pg_temp.b(7, 708)).id, 15);
select is(pg_temp.withdraw(7, 1110, (pg_temp.b(7, 708)).id), 'ERR DKO08 withdraw_closed', 'after the last day none is taken');
select is(pg_temp.stands(pg_temp.b(7, 708)), 'active 1 0 0', 'and nothing moves');
call pg_temp.age((pg_temp.b(7, 708)).id, 14);
insert into pg_temp.r values ('eve', pg_temp.withdraw(7, 1110, (pg_temp.b(7, 708)).id));
select is(pg_temp.fs(pg_temp.v('eve'), 'state', 'credit_minor'), 'refund_open 5000', 'on the last day it is, a membership nobody used credited whole');

-- ── a class of a fixed date bought singly ───────────────────────────────────────────────────────────────────────────
call pg_temp.buy(4, 1009, 709, 902);
select is(pg_temp.withdraw(4, 1111, (pg_temp.b(4, 709)).id), 'ERR DKO08 withdraw_dated_class', 'it is left out');
select is(pg_temp.stands(pg_temp.b(4, 709)), 'active 1 0 0', 'and stays booked');

-- ── the record ──────────────────────────────────────────────────────────────────────────────────────────────────────
select throws_ok($$update public.session_withdrawal_notices set statement = 'x'$$, 'DKO08', null, 'a notice is never changed');
select throws_ok($$delete from public.session_withdrawal_steps$$, 'DKO08', null, 'nor is what followed deleted');

select * from finish();
rollback;
