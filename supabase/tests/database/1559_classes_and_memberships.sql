-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1559: a pass follows the invoice it was sold with. Cancelled as a whole -- voided, or credited up to its total in one note or in several --
-- the pass is no longer valid and no longer waits; what was visited with it stays, and so do the places booked with it. Credited in part
-- nothing changes. A credit note that is voided gives the pass back, unless the customer withdrew or the hold of the place ran out. A pass
-- sold at the desk is due as the terms of payment of the customer, else of the business, say; a place bought online the same day. Rolled back.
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

-- 1 the owner; 2 Bruno, 3 Clara, 4 Dora (she holds a pass), 7 Eve, members; 6 Ana, who teaches; 5 Gaston and 8 Hugo, no members.
-- Each row below meets a check the purchase path makes: registered, not anonymous accounts (class_account_v1)
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'buy5251-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 8) n;
-- the features the path asks (sessions, passes, standalone invoices and their credit notes, invoicing on), the seller's
-- essentials for an invoice (VAT regime and number, legal id, address) and members who may book for themselves
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, default_locale) values
  (pg_temp.u(101), 'Studio Place', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "onlinePayments": true, "services": true, "sessions": true, "sessionPasses": true}',
   '{"member": ["makeReservations"]}', 'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas',
   '34120', '4 avenue de Castelnau, 34120 Pézenas', 'fr');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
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
-- 701 Pilates, one place; 702 Pilates, four; 703 Yoga, free; 704 Pilates, open to all accounts; 705 Pilates, one place;
-- 706 Pilates, one place, 707 Pilates and 708 Yoga, free, open to all accounts
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin,
                             state, offered_price_minor, currency)
select pg_temp.u(700 + n), pg_temp.u(101), pg_temp.u(svc), pg_temp.u(501), pg_temp.u(401),
       date_trunc('hour', now()) + start_after, date_trunc('hour', now()) + start_after + interval '1 hour',
       cap, 'single', 'scheduled', price, case when price is null then null else 'EUR' end
  from (values (1, 301, interval '3 days', 1, 1500::bigint),
               (2, 301, interval '3 days 2 hours', 4, 1500::bigint),
               (3, 302, interval '3 days 4 hours', 4, null::bigint),
               (4, 301, interval '4 days', 4, 1500::bigint),
               (5, 301, interval '5 days', 1, 1500::bigint),
               (6, 301, interval '6 days', 1, 1500::bigint),
               (7, 301, interval '7 days', 4, 1500::bigint),
               (8, 302, interval '8 days', 4, null::bigint)) v(n, svc, start_after, cap, price);
-- the members see every class; 704, 706, 707 and 708 are open to all accounts (the business publishes, Ana consents)
insert into public.class_public_workspaces (workspace_id) values (pg_temp.u(101));
insert into public.class_teacher_opt_ins (workspace_id, practitioner_id, member_id, account_id)
values (pg_temp.u(101), pg_temp.u(501), pg_temp.u(206), pg_temp.u(6));
insert into public.class_listings (workspace_id, session_id, practitioner_id, service_id, audience)
select pg_temp.u(101), pg_temp.u(700 + n), pg_temp.u(501), pg_temp.u(case when n in (3, 8) then 302 else 301 end),
       case when n in (4, 6, 7, 8) then 'registered' else 'members' end
  from generate_series(1, 8) n;
-- 901 a pass of five classes for 60 days; 902 a trial of one day, which cannot reach a class three days ahead
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, price_minor, currency) values
  (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Cinq cours', 5, 60, 6000, 'EUR'),
  (pg_temp.u(902), pg_temp.u(101), 'trial', 'Essai', 1, 1, 1000, 'EUR');
insert into public.session_entitlement_products (id, workspace_id, kind, name, quota_period, quota, price_minor, currency) values
  (pg_temp.u(903), pg_temp.u(101), 'membership', 'Deux cours par semaine', 'week', 2, 5900, 'EUR');

create function pg_temp.sell(p_req int, p_holder int, p_policy text default 'settled', p_reason text default null) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.session_entitlement_sell_v1(%L, %L, %L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_holder), pg_temp.u(901), p_policy, p_reason))
$f$;
-- the pass sold under request r, and its invoice
create function pg_temp.pass(p_req int) returns public.session_entitlements language sql as $f$
  select e.* from public.session_entitlements e where e.request_id = pg_temp.u(p_req)
$f$;
-- the days between today and the due date, on the invoice and on what the reminders read
create function pg_temp.due(p_invoice uuid) returns text language sql as $f$
  select format('%s %s', i.due_on - public.workspace_today(pg_temp.u(101)), m.due_on - public.workspace_today(pg_temp.u(101)))
    from public.invoices i join public.invoice_maturities m on m.invoice_id = i.id where i.id = p_invoice
$f$;
-- the bill of a holder's membership for the month that many months from now, opened with the first one: its invoice
create function pg_temp.month_bill(p_holder int, p_months int) returns uuid language plpgsql as $f$
declare
  v_period text := to_char(public.workspace_today(pg_temp.u(101)) + make_interval(months => p_months), 'YYYY-MM');
begin
  if not exists (select 1 from public.session_subscriptions s where s.member_id = pg_temp.u(p_holder)) then
    perform pg_temp.run_as(1, format('select public.session_subscription_open_v1(%L, %L, %L, %L, %L, %L, %L)::text', pg_temp.u(101),
      pg_temp.u(2000 + p_holder), pg_temp.u(p_holder), pg_temp.u(903), public.workspace_today(pg_temp.u(101)), 'settled', null));
  end if;
  perform public.session_subscription_bill(s, v_period) from public.session_subscriptions s where s.member_id = pg_temp.u(p_holder);
  return (select p.invoice_id from public.session_subscription_periods p join public.session_subscriptions s on s.id = p.subscription_id
           where s.member_id = pg_temp.u(p_holder) and p.period = v_period);
end $f$;
-- the owner credits that quantity of the only line of an invoice: the credit note, or the refusal
create function pg_temp.credit(p_invoice uuid, p_req int, p_quantity text) returns text language sql as $f$
  select pg_temp.f(pg_temp.run_as(1, format('select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101),
    p_invoice, pg_temp.u(p_req), jsonb_build_array(jsonb_build_object('line_id', i.lines #>> '{0,commercial,line_id}', 'quantity', p_quantity)))),
    'invoice_id') from public.invoices i where i.id = p_invoice
$f$;
create function pg_temp.void(p_invoice uuid) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.void_invoice(%L)::text', p_invoice))
$f$;
-- the credit note of an invoice that is not voided
create function pg_temp.note(p_invoice uuid) returns uuid language sql as $f$
  select c.id from public.invoices c where c.credit_of_invoice_id = p_invoice and c.voided_at is null
$f$;
create function pg_temp.uses(p_pass uuid) returns text language sql as $f$
  select coalesce(string_agg(u.state || ' ' || b.state, ',' order by u.id), 'none')
    from public.session_entitlement_uses u join public.session_bookings b on b.id = u.booking_id where u.entitlement_id = p_pass
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- ── when it is due ──
do $$ begin perform pg_temp.sell(1001, 202); end $$;
select is(pg_temp.due((pg_temp.pass(1001)).source_invoice_id), '14 14', 'a pass sold at the desk is due after the days every invoice has where the business set none');
select is(pg_temp.due(pg_temp.month_bill(203, 0)), '14 14', 'and so is the month of a membership');
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'dunning.first_after_days', '21'::jsonb);
do $$ begin perform pg_temp.sell(1002, 202); end $$;
select is(pg_temp.due((pg_temp.pass(1002)).source_invoice_id), '21 21', 'as the business says');
select is(pg_temp.due(pg_temp.month_bill(204, 0)), '21 21', 'the month of a membership too');
select is(pg_temp.due(pg_temp.month_bill(203, 0)), '14 14', 'a month billed before keeps the day it was due');
insert into public.payment_term_profiles (id, workspace_id, code, label, due_days, is_default) values
  (pg_temp.u(971), pg_temp.u(101), 't_own', 'Own 45', 45, false);
update public.members set payment_term_profile_id = pg_temp.u(971) where id = pg_temp.u(202);
do $$ begin perform pg_temp.sell(1003, 202); end $$;
select is(pg_temp.due((pg_temp.pass(1003)).source_invoice_id), '21 21', 'the terms of a customer count only while the business uses them');
update public.workspaces set feature_flags = feature_flags || '{"paymentTermProfiles": true}' where id = pg_temp.u(101);
do $$ begin perform pg_temp.sell(1004, 202); perform pg_temp.sell(1005, 202, 'credit', 'pays at the end of the month'); end $$;
select is(pg_temp.due((pg_temp.pass(1004)).source_invoice_id), '45 45', 'the customer''s own terms come first');
select is(pg_temp.due((pg_temp.pass(1005)).source_invoice_id), '45 45', 'and for a pass valid at once, paid later');
insert into public.payment_term_profiles (id, workspace_id, code, label, due_days, is_default) values
  (pg_temp.u(972), pg_temp.u(101), 't_month', 'Own 30', 30, false);
update public.members set payment_term_profile_id = pg_temp.u(972) where id = pg_temp.u(207);
select is(pg_temp.due(pg_temp.month_bill(207, 0)), '30 30', 'the month of a membership is due after the customer''s own days');
select is(pg_temp.due(pg_temp.month_bill(207, 3)),
          (select format('%s %s', d, d) from (select (date_trunc('month', public.workspace_today(pg_temp.u(101))) + interval '3 months')::date
                                                    - public.workspace_today(pg_temp.u(101)) as d) x),
          'a month billed ahead is never due before its first day');
update public.payment_term_profiles set due_days = 365, end_of_month = true where id = pg_temp.u(971);
select is(pg_temp.due(pg_temp.month_bill(202, 0)), '365 365', 'nor a month of a membership after the year a document allows');
do $$ begin perform pg_temp.sell(1006, 202); end $$;
select is(pg_temp.due((pg_temp.pass(1006)).source_invoice_id), '365 365', 'a term that ends with a month ends within the year a document allows');
select is((select d.due_on from public.invoice_terms_due(pg_temp.u(101), pg_temp.u(202), date '2026-01-31') d), date '2027-01-31',
          'the days and the end of the month are those of the profile');
do $$ begin perform pg_temp.buy(7, 1010, 702, 901); end $$;
select is(pg_temp.due((pg_temp.pp(702, 7)).invoice_id), '0 0', 'a place bought online is due the same day: it is held for minutes');

-- ── sold at the desk, then cancelled ──
select is((pg_temp.pass(1001)).state, 'pending', 'a pass sold at the desk waits for its money');
select is(pg_temp.void((pg_temp.pass(1001)).source_invoice_id), '', 'its invoice is voided');
select is((pg_temp.pass(1001)).state || ' ' || (pg_temp.pass(1001)).revision, 'revoked 2', 'and the pass waits no longer');
do $$ begin perform pg_temp.settle((pg_temp.pass(1002)).source_invoice_id, 6000, 'confirmed'); end $$;
select is((pg_temp.pass(1002)).state, 'active', 'another is paid and valid');
select isnt(pg_temp.credit((pg_temp.pass(1002)).source_invoice_id, 1101, '0.4'), null, 'credited in part');
select is((pg_temp.pass(1002)).state, 'active', 'it stays valid');
do $$ begin perform pg_temp.settle((pg_temp.pass(1002)).source_invoice_id, 6000, 'confirmed'); perform pg_temp.credit((pg_temp.pass(1002)).source_invoice_id, 1102, '0.6'); end $$;
select is((pg_temp.pass(1002)).state, 'revoked', 'the rest credited too, the notes add up to the total and the pass has ended');
do $$ begin perform pg_temp.credit((pg_temp.pass(1003)).source_invoice_id, 1103, '0.5'); end $$;
select is((pg_temp.pass(1003)).state, 'pending', 'credited in part before it is paid, it waits on');
select is((pg_temp.pass(1005)).state, 'active', 'a pass sold on credit is valid at once');
do $$ begin perform pg_temp.credit((pg_temp.pass(1005)).source_invoice_id, 1104, '1'); end $$;
select is((pg_temp.pass(1005)).state, 'revoked', 'and ends when its invoice is credited as a whole');
update public.workspaces set feature_flags = feature_flags || '{"sessionPasses": false}' where id = pg_temp.u(101);
do $$ begin perform pg_temp.void((pg_temp.pass(1004)).source_invoice_id); end $$;
select is((pg_temp.pass(1004)).state, 'revoked', 'it ends also while the business has the passes turned off');
update public.workspaces set feature_flags = feature_flags || '{"sessionPasses": true}' where id = pg_temp.u(101);

-- ── the credit note is voided: the invoice stands again ──
select is(pg_temp.void(pg_temp.note((pg_temp.pass(1005)).source_invoice_id)), '', 'the credit note is voided');
select is((pg_temp.pass(1005)).state, 'active', 'the pass sold on credit is valid again');
do $$ begin perform pg_temp.credit((pg_temp.pass(1006)).source_invoice_id, 1106, '1'); end $$;
select is((pg_temp.pass(1006)).state, 'revoked', 'a pass that waited has ended');
do $$ begin perform pg_temp.void(pg_temp.note((pg_temp.pass(1006)).source_invoice_id)); end $$;
select is((pg_temp.pass(1006)).state, 'pending', 'and waits for its money again');

-- ── bought by the customer, visited, then cancelled ──
do $$ begin perform pg_temp.settle((pg_temp.pp(702, 7)).invoice_id, 6000, 'confirmed'); end $$;
create function pg_temp.online() returns text language sql as $f$
  select e.state || ' ' || e.sessions_left || ' ' || pg_temp.uses(e.id) from public.session_entitlements e where e.id = (pg_temp.pp(702, 7)).entitlement_id
$f$;
select is(pg_temp.online(), 'active 4 used booked', 'paid by the customer, the pass is valid and paid the first place');
do $$ begin perform pg_temp.credit((pg_temp.pp(702, 7)).invoice_id, 1107, '1'); end $$;
select is(pg_temp.online(), 'revoked 4 used booked', 'cancelled as a whole it has ended; its use and the place booked with it stay');
do $$ begin perform pg_temp.void(pg_temp.note((pg_temp.pp(702, 7)).invoice_id)); end $$;
select is(pg_temp.online(), 'active 4 used booked', 'the credit note voided, it is valid as before');
insert into public.session_withdrawal_notices (workspace_id, purchase_id, entitlement_id, invoice_id, account_id, request_id, pass_name, purchased_on, market, rule)
select d.workspace_id, d.id, d.entitlement_id, d.invoice_id, pg_temp.u(7), pg_temp.u(1012), 'Cinq cours', public.workspace_today(d.workspace_id), 'FR', 'none'
  from pg_temp.pp(702, 7) d;
do $$ begin perform pg_temp.credit((pg_temp.pp(702, 7)).invoice_id, 1109, '1'); perform pg_temp.void(pg_temp.note((pg_temp.pp(702, 7)).invoice_id)); end $$;
select is(pg_temp.online(), 'revoked 4 used booked', 'where the customer withdrew, the credit note voided gives nothing back');
do $$ begin perform pg_temp.buy(3, 1011, 702, 901); perform pg_temp.end_hold(702, 3); perform public.session_place_purchase_holds_tick(); end $$;
select is((pg_temp.pp(702, 3)).state || ' ' || (select e.state from public.session_entitlements e where e.id = (pg_temp.pp(702, 3)).entitlement_id),
          'lapsed revoked', 'a hold that ran out ends its pass');
do $$ begin perform pg_temp.void(pg_temp.note((pg_temp.pp(702, 3)).invoice_id)); end $$;
select is((select e.state from public.session_entitlements e where e.id = (pg_temp.pp(702, 3)).entitlement_id), 'revoked',
          'and its credit note voided gives nothing back');

-- ── what the update puts right ──
do $$ begin perform pg_temp.sell(1007, 203); perform pg_temp.sell(1008, 203); perform pg_temp.sell(1009, 203); end $$;
do $$ begin perform pg_temp.void((pg_temp.pass(1007)).source_invoice_id); perform pg_temp.credit((pg_temp.pass(1008)).source_invoice_id, 1108, '0.5'); end $$;
-- as it was kept before, in a business that has been put to rest since
update public.session_entitlements set state = 'pending' where request_id = pg_temp.u(1007);
insert into public.businesses_at_rest (workspace_id, reason) values (pg_temp.u(101), 'other');
do $$ begin perform set_config('deskilo.at_rest', '', true), set_config('deskilo.rest_lets', '', true); end $$;
-- BEGIN UPGRADE 1559_classes_and_memberships_say_what_is_true.sql
do $repair$
declare
  v_lets text := coalesce(current_setting('deskilo.rest_lets', true), '');
  v_ended int;
begin
  -- a business at rest takes no write; its passes are put right with the others, and it refuses the next write as before
  perform set_config('deskilo.rest_lets', array_to_string(array(select r.workspace_id from public.businesses_at_rest r), ','), true);
  update public.session_entitlements e set state = 'revoked', revision = e.revision + 1
   where e.source_kind = 'sale' and e.state <> 'revoked' and public.invoice_cancelled_whole(e.source_invoice_id);
  get diagnostics v_ended = row_count;
  perform set_config('deskilo.rest_lets', v_lets, true);
  raise notice 'passes ended with their cancelled invoice: %', v_ended;
end $repair$;
-- END UPGRADE
select is(format('%s %s %s', (pg_temp.pass(1007)).state, (pg_temp.pass(1008)).state, (pg_temp.pass(1009)).state), 'revoked pending pending',
          'only the pass of the invoice cancelled as a whole is ended, also in a business at rest');
select throws_ok(format('update public.session_entitlements set revision = revision + 1 where request_id = %L', pg_temp.u(1009)), 'DKR24', null,
                 'and that business refuses the next write as before');
delete from public.businesses_at_rest where workspace_id = pg_temp.u(101);
do $$ begin perform set_config('deskilo.at_rest', '', true); end $$;
select is((select count(*)::int from public.session_entitlements e where e.workspace_id = pg_temp.u(101) and e.source_kind = 'sale'
            and (e.state = 'revoked') is distinct from public.invoice_cancelled_whole(e.source_invoice_id)
            and e.id not in ((pg_temp.pp(702, 3)).entitlement_id, (pg_temp.pp(702, 7)).entitlement_id)), 0, 'every other pass agrees with its invoice');
select is(public.invoice_cancelled_whole(pg_temp.u(999)), false, 'an invoice that does not exist is not cancelled');

-- ── whose calls these are ──
select is((select count(*)::int from unnest(array['public.invoice_cancelled_whole(uuid)', 'public.invoice_terms_due(uuid, uuid, date)',
             'public.session_entitlements_on_cancellation()']) f
            where has_function_privilege('anon', f, 'execute') or has_function_privilege('authenticated', f, 'execute')), 0,
          'the server alone asks them');
select is((select count(*)::int from pg_trigger where tgname in ('session_entitlements_on_credit_note', 'session_entitlements_on_void') and tgenabled = 'O'),
          2, 'a credit note and a void both tell the pass');
select is(pg_temp.f(pg_temp.sell(1001, 202), 'replayed'), 'true', 'a sale asked again after its cancellation is the same sale');

select * from finish();
rollback;
