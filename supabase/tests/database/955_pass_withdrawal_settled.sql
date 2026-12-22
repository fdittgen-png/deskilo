-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The notices of withdrawal on the business's side and a guest's. A credit note that fails leaves the notice standing, open
-- for whoever manages the billing, who tries again; an unpaid place is let go; a guest who left no login behind sends
-- one as a member does and reads it later. Whoever reads the customers' invoices reads the notices, whoever manages the
-- billing settles them, each action only where a notice stands. Both exports carry them. Rolled back.
begin;
select plan(27);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00051751' || lpad(n::text, 4, '0'))::uuid;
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
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'wd-955-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 8) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, default_locale) values
  (pg_temp.u(101), 'Studio Place', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"customRoles": true, "invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "onlinePayments": true, "services": true, "sessions": true, "sessionPasses": true}',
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

create function pg_temp.fault() returns trigger language plpgsql as $f$
begin
  if new.credit_of_invoice_id is not null and current_setting('t.fault', true) = 'on' then raise exception 'the test keeps this credit note'; end if;
  return new;
end $f$;
create trigger zz_test_fault before insert on public.invoices for each row execute function pg_temp.fault();
create function pg_temp.act(n int, p_notice text, p_action text, p_note text default '') returns text language sql as $f$
  select pg_temp.f(pg_temp.run_as(n, format('select public.session_withdrawal_settle_v1(%L, %L, %L, %L)::text', pg_temp.u(101),
                                  pg_temp.f(pg_temp.v(p_notice), 'id'), p_action, p_note)), 'state')
$f$;
insert into public.setting_values (scope, workspace_id, key, value, note)
values ('workspace', pg_temp.u(101), 'sessions.guest_purchases', 'true'::jsonb, 'the studio sells to guests');

-- 10 Fanny manages the billing and issues no invoice
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(10), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'wd-955-10@example.test', '', now(), now(), now());
insert into public.workspace_roles (id, workspace_id, key, permissions) values (pg_temp.u(810), pg_temp.u(101), 'billing', array['manageBilling']);
insert into public.members (id, workspace_id, user_id, status, joined_at) values (pg_temp.u(210), pg_temp.u(101), pg_temp.u(10), 'active', '2026-01-01');
insert into public.workspace_role_members (workspace_id, member_id, role_id) values (pg_temp.u(101), pg_temp.u(210), pg_temp.u(810));
-- 11 Ines manages the billing and issues invoices, nothing else
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(11), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'wd-955-11@example.test', '', now(), now(), now());
insert into public.workspace_roles (id, workspace_id, key, permissions) values (pg_temp.u(811), pg_temp.u(101), 'invoicing', array['manageBilling', 'issueInvoices']);
insert into public.members (id, workspace_id, user_id, status, joined_at) values (pg_temp.u(211), pg_temp.u(101), pg_temp.u(11), 'active', '2026-01-01');
insert into public.workspace_role_members (workspace_id, member_id, role_id) values (pg_temp.u(101), pg_temp.u(211), pg_temp.u(811));
-- how many steps a notice has, and who issued the credit note of a purchase
create function pg_temp.steps(p_notice text) returns bigint language sql volatile as $f$
  select count(*) from public.session_withdrawal_steps s where s.notice_id = pg_temp.f(pg_temp.v(p_notice), 'id')::uuid
$f$;
create function pg_temp.issuer(p pg_temp.bought) returns uuid language sql volatile as $f$
  select i.issuer_member_id from public.invoices i where i.credit_of_invoice_id = p.invoice
$f$;

-- ── no row: the business decides ────────────────────────────────────────────────────────────────────────────────────
call pg_temp.buy(2, 1001, 701, 901);
call pg_temp.buy(3, 1002, 701, 901);
insert into pg_temp.r values ('bruno', pg_temp.withdraw(2, 1101, (pg_temp.b(2, 701)).id));
insert into pg_temp.r values ('clara', pg_temp.withdraw(3, 1102, (pg_temp.b(3, 701)).id));
select is(pg_temp.act(2, 'bruno', 'accept'), 'ERR DKN01', 'a member does not decide their own notice');
select is(pg_temp.act(1, 'bruno', 'refunded'), 'ERR DKO08 not_allowed', 'nothing is refunded before it is decided');
select is(pg_temp.act(1, 'bruno', 'decline'), 'ERR DKO08 not_allowed', 'a notice is not declined without a reason');
select is(pg_temp.act(10, 'bruno', 'accept'), 'ERR DKN01', 'who issues no invoice does not accept: that issues a credit note');
select is(pg_temp.steps('bruno') || ' ' || pg_temp.stands(pg_temp.b(2, 701)), '0 active 1 0 0', 'and nothing is written');
select is(pg_temp.act(10, 'bruno', 'decline', 'The course was over') || ' ' || pg_temp.act(1, 'bruno', 'decline', 'The course was over'),
          'declined declined', 'declined with one, once');
select is(pg_temp.stands(pg_temp.b(2, 701)), 'active 1 0 0', 'the pass goes on');
-- her notice came two hours ago, an hour before her free cancellation ended
alter table public.session_withdrawal_notices disable trigger user;
update public.session_withdrawal_notices set received_at = now() - make_interval(hours => 2) where purchase_id = (pg_temp.b(3, 701)).id;
alter table public.session_withdrawal_notices enable trigger user;
update public.session_bookings set cancel_deadline = now() - make_interval(hours => 1) where id = (pg_temp.b(3, 701)).booking;
select is(pg_temp.act(11, 'clara', 'accept'), 'refund_open', 'an accepted notice is carried out');
select is(pg_temp.stands(pg_temp.b(3, 701)), 'revoked 0 1 -6000', 'as one in time is: how long the decision took costs her nothing');
select is(pg_temp.issuer(pg_temp.b(3, 701)), pg_temp.u(211), 'its credit note issued by the member who accepted it');
select is(pg_temp.act(1, 'clara', 'refunded') || ' ' || pg_temp.act(1, 'clara', 'refunded') || ' ' || pg_temp.act(1, 'clara', 'kept_as_credit'),
          'settled settled ERR DKO08 not_allowed', 'the money is settled once');

-- ── a credit note that fails, and one somebody issued before ────────────────────────────────────────────────────────
insert into public.tax_reference (domain, country, key, valid_from, value, source, confirmed) values
  ('withdrawal_period', 'FR', 'online_pass', '2026-01-01',
   '{"days": 14, "dated_class_excepted": true, "confirmed_by": "a test", "confirmed_on": "2026-01-01"}', 'this test', true);
call pg_temp.buy(4, 1003, 702, 901);
do $$ begin perform set_config('t.fault', 'on', true); end $$;
insert into pg_temp.r values ('dora', pg_temp.withdraw(4, 1103, (pg_temp.b(4, 702)).id));
select is(pg_temp.fs(pg_temp.v('dora'), 'state', 'reason', 'given_back', 'credit_minor'), 'credit_open failed 1 -',
          'the notice stands, its place given back, the credit still open');
select is(pg_temp.stands(pg_temp.b(4, 702)), 'revoked 0 0 0', 'the pass has ended and no credit note exists');
do $$ begin perform set_config('t.fault', '', true); end $$;
select is(pg_temp.act(10, 'dora', 'retry') || ' ' || pg_temp.steps('dora') || ' ' || pg_temp.stands(pg_temp.b(4, 702)),
          'ERR DKN01 1 revoked 0 0 0', 'who issues no invoice does not try it again, and nothing is written');
select is(pg_temp.act(1, 'dora', 'retry'), 'refund_open', 'tried again, it is credited');
select is(pg_temp.stands(pg_temp.b(4, 702)), 'revoked 0 1 -6000', 'once');

-- ── an unpaid place, and a purchase that ended ──────────────────────────────────────────────────────────────────────
call pg_temp.buy(7, 1004, 703, 901, false);
insert into pg_temp.r values ('eve', pg_temp.withdraw(7, 1104, (pg_temp.b(7, 703)).id));
select is(pg_temp.fs(pg_temp.v('eve'), 'state', 'last_step') || ' ' || pg_temp.stands(pg_temp.b(7, 703)), 'settled released revoked 0 1 -6000',
          'an unpaid place is let go and its invoice credited: no money is open');

-- ── a guest ─────────────────────────────────────────────────────────────────────────────────────────────────────────
call pg_temp.buy(5, 1005, 704, 901, true,
  '{"first_name": "Gaston", "last_name": "Roux", "street": "2 rue Y", "postal_code": "69001", "city": "Lyon", "country_code": "fr"}');
-- the business stops selling to guests: a notice does not depend on it
update public.setting_values set value = 'false'::jsonb where workspace_id = pg_temp.u(101) and key = 'sessions.guest_purchases';
insert into pg_temp.r values ('list before', pg_temp.run_as(5, 'select (public.class_passes_v1() -> 0)::text'));
select is(pg_temp.fs(pg_temp.v('list before'), 'pass', 'can_send', 'upcoming', 'notice'), 'Cinq cours true 1 -', 'Gaston reads his pass and that he can send a notice');
insert into pg_temp.r values ('gaston', pg_temp.withdraw(5, 1105, (pg_temp.b(5, 704)).id, 'Bonjour'));
select is(pg_temp.fs(pg_temp.v('gaston'), 'state', 'credit_minor'), 'refund_open 6000', 'and sends it');
select is(pg_temp.issuer(pg_temp.b(5, 704)) = (select g.member_id from public.class_guest_keys g where g.workspace_id = pg_temp.u(101) and g.account_id = pg_temp.u(5)), true, 'credited on his own action: no member of the business acted');
insert into pg_temp.r values ('list after', pg_temp.run_as(5, 'select (public.class_passes_v1() -> 0)::text'));
select is(pg_temp.v('list after')::jsonb -> 'notice', pg_temp.v('gaston')::jsonb - 'replayed', 'the acknowledgement stays readable, with its time');
select is(pg_temp.run_as(8, 'select public.class_passes_v1()::text'), '[]', 'a stranger reads none');

-- ── who reads ───────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.run_as(2, format('select public.session_withdrawals_v1(%L)::text', pg_temp.u(101))) || ' '
          || pg_temp.run_as(2, 'select count(*)::text from public.session_withdrawal_notices'), 'ERR DKN01 0',
          'a member without the finances reads no notice of the business');
select is(pg_temp.run_as(1, format('select string_agg(x ->> ''state'', '' '')::text from jsonb_array_elements(public.session_withdrawals_v1(%L)) x', pg_temp.u(101)))
            like 'refund_open refund_open %', true, 'whoever reads the invoices reads them, the open ones first');
select is(pg_temp.run_as(1, 'select count(*)::text from public.session_withdrawal_notices'), '5', 'and the rows themselves');

-- ── the exports ─────────────────────────────────────────────────────────────────────────────────────────────────────
select ok(pg_temp.run_as(2, format('select public.export_my_data(%L)::text', pg_temp.u(101))) like '%"The course was over"%',
          'a person''s own export carries their notice and what followed');
select is((select count(*) from public.export_tables where table_name like 'session_withdrawal_%' and required_permission = 'viewFinances'), 2::bigint,
          'the business''s export carries both tables');

select * from finish();
rollback;
