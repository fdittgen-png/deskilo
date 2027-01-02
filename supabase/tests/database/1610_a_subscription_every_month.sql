-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A membership with a price is a monthly subscription (1610): its sale, at the desk and by the client, bills the first month;
-- the night run bills each further month once, run twice, a day late and over the turn of the year; a further month may be
-- used at once and pays for no new booking while the subscription is behind; it ends at the end of a month or with its sale.
begin;
select plan(80);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001610' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
-- the date of the business, at ten in the morning in Paris
create function pg_temp.clock(p_day date) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  update public.workspace_clocks set chosen_at = (p_day + time '10:00') at time zone 'Europe/Paris',
                                     stands_at = (p_day + time '10:00') at time zone 'Europe/Paris' where workspace_id = pg_temp.u(101);
  perform set_config('deskilo.clock', '', true), set_config('request.jwt.claims', '', true);
end $f$;
create function pg_temp.sell(n int, p_req int, p_holder int, p_product int, p_start date default null, p_policy text default 'settled',
                             p_reason text default null) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_entitlement_sell_v1(%L, %L, %L, %L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_holder), pg_temp.u(p_product), p_policy, p_reason, p_start))
$f$;
-- the purchase of an app that showed the monthly terms
create function pg_temp.buy(n int, p_req int, p_session int, p_product int) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.class_buy_v1(%L, %L, %L, %L, p_monthly => true)::text', pg_temp.u(101), pg_temp.u(p_req),
                                  pg_temp.u(p_session), case when p_product is null then null else pg_temp.u(p_product) end))
$f$;
-- the client ends the subscription of a person
create function pg_temp.ends(n int, p_req int, p_holder int) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_subscription_end_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req),
    (select s.id from public.session_subscriptions s where s.member_id = pg_temp.u(p_holder))))
$f$;
-- the months billed of a person, in order, each with its state
create function pg_temp.months(p_holder int) returns text language sql as $f$
  select string_agg(p.period || ' ' || e.state, ', ' order by p.period)
    from public.session_subscription_periods p join public.session_subscriptions s on s.id = p.subscription_id
    join public.session_entitlements e on e.id = p.entitlement_id where s.member_id = pg_temp.u(p_holder)
$f$;
create function pg_temp.invoice(p_holder int, p_period text) returns public.invoices language sql as $f$
  select i.* from public.session_subscription_periods p join public.session_subscriptions s on s.id = p.subscription_id
    join public.invoices i on i.id = p.invoice_id where s.member_id = pg_temp.u(p_holder) and p.period = p_period
$f$;
create function pg_temp.pay(p_holder int, p_period text) returns void language sql as $f$
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status)
  values (pg_temp.u(101), (pg_temp.invoice(p_holder, p_period)).id, 6900, 'exact', 'confirmed')
  on conflict (invoice_id) do update set paid_cents = excluded.paid_cents, status = excluded.status
$f$;
create function pg_temp.sub(p_holder int) returns public.session_subscriptions language sql as $f$
  select s.* from public.session_subscriptions s where s.member_id = pg_temp.u(p_holder)
$f$;
-- how many holdings of the person pay for a class now
create function pg_temp.pays(p_holder int, p_session int) returns int language sql as $f$
  select count(*)::int from public.session_entitlement_payers(pg_temp.u(101), pg_temp.u(p_holder), pg_temp.u(p_session))
$f$;
-- lets the unpaid purchase of the person go, as the end of its hold does
create function pg_temp.release(p_holder int) returns void language sql as $f$
  select public.session_place_purchase_lapse(d.id, true) from public.session_place_purchases d
    join public.session_bookings b on b.id = d.booking_id where b.member_id = pg_temp.u(p_holder)
$f$;
-- the invoices of the person's months that nobody cancelled
create function pg_temp.standing(p_holder int) returns int language sql as $f$
  select count(*)::int from public.session_subscription_periods p join public.session_subscriptions s on s.id = p.subscription_id
   where s.member_id = pg_temp.u(p_holder) and not public.invoice_cancelled_whole(p.invoice_id)
$f$;
-- how a subscription stands: its state, its last day, its months and how many of their invoices are credited in full
create function pg_temp.stands(p_holder int) returns text language sql as $f$
  select format('%s %s / %s / %s', s.state, s.end_date, pg_temp.months(p_holder),
                (select count(*) from public.session_subscription_periods p join public.invoices c on c.credit_of_invoice_id = p.invoice_id
                  where p.subscription_id = s.id and c.total_cents = -6900))
    from public.session_subscriptions s where s.member_id = pg_temp.u(p_holder)
$f$;
create function pg_temp.night() returns int language sql as $f$ select public.session_subscriptions_bill_due(pg_temp.u(101)) $f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'monthly1610-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 23) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, default_locale) values
  (pg_temp.u(101), 'Studio Mois', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'dev',
   '{"systemDate": true, "invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "services": true, "sessions": true, "sessionPasses": true}',
   '{"member": ["makeReservations"]}', 'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas',
   '34120', '4 avenue de Castelnau, 34120 Pézenas', 'fr');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
delete from public.validation_policies where workspace_id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 1, 'active', '2026-01-01' from generate_series(1, 21) n;
update public.profiles set display_name = 'Person ' || right(id::text, 1), street = '1 rue X', postal_code = '75001',
       city = 'Paris', country_code = 'FR' where id in (select pg_temp.u(n) from generate_series(2, 21) n);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values
  (pg_temp.u(601), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01'),
  (pg_temp.u(602), pg_temp.u(101), 'Réduit 5,5 %', 5.5, 'S', false, true, '2000-01-01') on conflict do nothing;
insert into public.services (id, workspace_id, name, price_cents, vat_rate_id, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Pilates', 1500, pg_temp.u(602), 60, 'class', 4, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana', pg_temp.u(201));
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301));
-- the business stands on 20 November 2031
do $$ begin perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated', 'aal', 'aal2')::text, true); end $$;
insert into public.workspace_clocks (workspace_id, chosen_at, stands_at, set_by)
values (pg_temp.u(101), '2031-11-20 10:00+01', '2031-11-20 10:00+01', pg_temp.u(1));
do $$ begin perform set_config('deskilo.clock', '', true), set_config('request.jwt.claims', '', true); end $$;
-- 701, 702 and 705 in November, 703 and 704 in December
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin,
                             state, offered_price_minor, currency)
select pg_temp.u(700 + n), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401), s, s + interval '1 hour', 4, 'single',
       'scheduled', 1500, 'EUR'
  from (values (1, '2031-11-25 10:00+01'::timestamptz), (2, '2031-11-26 10:00+01'), (3, '2031-12-02 10:00+01'),
               (4, '2031-12-30 10:00+01'), (5, '2031-11-30 10:00+01'),
               (6, '2032-03-20 10:00+01'), (7, '2032-04-10 10:00+02'),
               (8, '2032-03-31 18:00+02')) v(n, s);
insert into public.class_public_workspaces (workspace_id) values (pg_temp.u(101));
insert into public.class_teacher_opt_ins (workspace_id, practitioner_id, member_id, account_id)
values (pg_temp.u(101), pg_temp.u(501), pg_temp.u(201), pg_temp.u(1));
insert into public.class_listings (workspace_id, session_id, practitioner_id, service_id, audience)
select pg_temp.u(101), pg_temp.u(700 + n), pg_temp.u(501), pg_temp.u(301), case when n = 8 then 'registered' else 'members' end
  from generate_series(1, 8) n;
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, price_minor, currency, catalogue_item_id) values
  (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Cinq cours', 5, 60, 6000, 'EUR', null),
  (pg_temp.u(903), pg_temp.u(101), 'membership', 'Abonnement', null, null, 6900, 'EUR', pg_temp.u(301)),
  (pg_temp.u(904), pg_temp.u(101), 'membership', 'Offert', null, null, 0, 'EUR', null);

-- ── the sale at the desk, 20 November ──
select is(pg_temp.sell(2, 1001, 203, 903), 'ERR DKN01', 'a member who issues no invoice sells no subscription');
select set_config('t.a', pg_temp.sell(1, 1001, 203, 903), false);
select is((select string_agg(k, ',' order by k collate "C") from jsonb_object_keys(current_setting('t.a')::jsonb) k),
  'entitlement_id,invoice_id,replayed,state', 'the answer keeps its shape');
select is(pg_temp.months(203), '2031-11 pending', 'the sale bills its month, which waits for its money');
select is((select e.valid_from || ' ' || e.valid_until || ' ' || e.source_invoice_id::text from public.session_entitlements e
            where e.id = pg_temp.f(current_setting('t.a'), 'entitlement_id')::uuid),
  '2031-11-01 2031-11-30 ' || pg_temp.f(current_setting('t.a'), 'invoice_id'), 'the whole calendar month, on its own invoice');
select is((select format('%s %s %s', i.total_cents, i.lines::text like '%"Abonnement 2031-11"%', i.lines::text like '%"MON"%')
             from pg_temp.invoice(203, '2031-11') i), '6900 t t', 'the whole price, per month, for the month it names');
select is(pg_temp.f(pg_temp.sell(1, 1001, 203, 903), 'replayed') || ' ' || (select count(*) from public.session_subscriptions)
          || ' ' || (select count(*) from public.invoices where workspace_id = pg_temp.u(101)), 'true 1 1', 'the same request sells once');
select is(pg_temp.sell(1, 1001, 202, 903), 'ERR DKO10', 'the same request never sells to somebody else');
select is(pg_temp.night(), 0, 'the night after the sale bills nothing');
select is(pg_temp.pays(203, 702), 0, 'unpaid, the first month pays for no class');

-- ── the client buys it with a class ──
select is(pg_temp.buy(4, 1002, 703, 903), 'ERR DKO07 {"reason": "product_unknown"}', 'a month from today pays for no class of the next month');
select is(pg_temp.f(pg_temp.buy(4, 1002, 701, 903), 'state'), 'held', 'the client buys it for a class of this month');
select is(pg_temp.months(204) || ' ' || (pg_temp.invoice(204, '2031-11')).due_on, '2031-11 pending 2031-11-20',
  'a subscription too, its first invoice due today');
select is(pg_temp.f(pg_temp.buy(4, 1002, 701, 903), 'replayed') || ' ' || (select count(*) from public.session_subscriptions
           where member_id = pg_temp.u(204)), 'true 1', 'the same purchase sells once');
do $$ begin perform pg_temp.pay(204, '2031-11'); end $$;
select is(pg_temp.months(204) || ' ' || (select b.state from public.session_bookings b where b.member_id = pg_temp.u(204)),
  '2031-11 active booked', 'paid: the month counts and the place is booked');
select is(pg_temp.f(pg_temp.buy(7, 1003, 701, 903), 'state'), 'held', 'another client buys it');
do $$ begin perform pg_temp.release(207); end $$;
select is(pg_temp.months(207) || ' ' || (pg_temp.sub(207)).state, '2031-11 revoked cancelled',
  'never paid, the purchase takes its subscription with it');

-- ── terms of a sale ──
select is(pg_temp.f(pg_temp.sell(1, 1004, 208, 903, null, 'credit', 'Paie vendredi'), 'state'), 'active', 'on credit it is valid at once');
select is(pg_temp.sell(1, 1005, 205, 903, '2031-12-10'), 'ERR DKO07 {"reason": "subscription_start"}', 'it starts today or on the first of the next month');
select is(pg_temp.sell(1, 1005, 205, 901, '2031-12-01'), 'ERR DKO07 {"reason": "subscription_start"}', 'a pass has no later start');
select is(pg_temp.f(pg_temp.sell(1, 1005, 205, 903, '2031-12-01'), 'state') || ' ' || pg_temp.months(205)
          || ' ' || ((pg_temp.invoice(205, '2031-12')).due_on >= date '2031-12-01')::text, 'pending 2031-12 pending true',
  'from the next month: that month is invoiced at the sale and due in it');
do $$ begin perform pg_temp.sell(1, 1006, 206, 904); end $$;
select is((select format('%s %s %s', e.state, e.source_invoice_id is null, e.valid_until is null) from public.session_entitlements e
            where e.request_id = pg_temp.u(1006)) || ' '
          || (select count(*) from public.session_subscriptions where member_id = pg_temp.u(206)), 'active t t 0',
  'a membership without a price stays what it was: no invoice, no end, no subscription');
select is(pg_temp.f(pg_temp.sell(1, 1007, 209, 903), 'state'), 'pending', 'a sale by mistake');
do $$ begin perform pg_temp.run_as(1, format('select public.issue_invoice_credit_note_v1(%L, %L, %L, %L::jsonb)::text', pg_temp.u(101), i.id,
  pg_temp.u(1008), jsonb_build_array(jsonb_build_object('line_id', i.lines #>> '{0,commercial,line_id}', 'quantity', '1'))))
  from pg_temp.invoice(209, '2031-11') i; end $$;
select is(pg_temp.months(209) || ' ' || (pg_temp.sub(209)).state, '2031-11 revoked cancelled', 'its invoice cancelled, the subscription ends');

-- ── the second month ──
do $$ begin perform pg_temp.clock('2031-11-29'); end $$;
select is(pg_temp.f(pg_temp.buy(10, 1020, 705, 903), 'state') || ' ' || pg_temp.f(pg_temp.buy(11, 1021, 705, 903), 'state')
          || ' ' || pg_temp.f(pg_temp.buy(12, 1022, 705, 903), 'state'), 'held held held', 'three buy it on the last days of the month');
select is(pg_temp.night(), 2, 'before the month ends the next one is billed, behind a first month that was paid or sold on credit');
select is(pg_temp.months(203) || ' / ' || pg_temp.months(210), '2031-11 pending / 2031-11 pending',
  'while the first month waits for its money or is only held, no further month is billed');
do $$ begin perform pg_temp.release(210); end $$;
select is(format('%s %s %s %s', pg_temp.months(210), (pg_temp.sub(210)).state, pg_temp.pays(210, 703), pg_temp.standing(210)),
  '2031-11 revoked cancelled 0 0', 'released unpaid: the subscription is ended, the next month gives nothing, no invoice stays open');
-- a further month that exists all the same counts no more than its first
do $$ begin perform public.session_subscription_bill(pg_temp.sub(211), '2031-12'); end $$;
do $$ begin perform pg_temp.release(211); end $$;
select is(format('%s %s', (pg_temp.sub(211)).state, pg_temp.pays(211, 703)), 'cancelled 0', 'whatever further months there are, it ends and they give no booking');
-- bought, paid, the next month billed in advance, then withdrawn
do $$ begin perform pg_temp.pay(212, '2031-11'); end $$;
select is(pg_temp.night(), 1, 'the next month of the one who paid');
do $$ begin perform pg_temp.run_as(12, format('select public.class_withdraw_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(1023),
  (select d.id from public.session_place_purchases d join public.session_bookings b on b.id = d.booking_id where b.member_id = pg_temp.u(212)), '')); end $$;
select is((pg_temp.sub(212)).state, 'active', 'a notice the business still has to decide ends nothing');
do $$ begin perform public.session_withdrawal_follow(n.id, m) from public.session_withdrawal_notices n, public.members m
  where n.account_id = pg_temp.u(12) and m.id = pg_temp.u(201); end $$;
select is(format('%s %s %s', pg_temp.months(212), (pg_temp.sub(212)).state, pg_temp.pays(212, 703)),
  '2031-11 revoked, 2031-12 revoked cancelled 0', 'a withdrawal ends the subscription and the month billed in advance');
select is((select count(*)::int from public.invoices c where c.credit_of_invoice_id = (pg_temp.invoice(212, '2031-12')).id and c.total_cents = -6900), 1,
  'the invoice of that month is credited in full, once');
select is(pg_temp.night(), 0, 'run again, billed once');
select is(pg_temp.months(205) || ' / ' || pg_temp.months(207), '2031-12 pending / 2031-11 revoked',
  'what was sold ahead stands once; the ended one is not billed');
do $$ begin perform public.session_subscription_bill(pg_temp.sub(203), '2031-12'); end $$;
select is((select i.total_cents || ' ' || (i.vat_totals = (pg_temp.invoice(203, '2031-11')).vat_totals)::text || ' ' || (i.vat_totals::text like '%5.5%')::text
             from pg_temp.invoice(203, '2031-12') i), '6900 true true', 'the same price at the same rate of its service');
select is(pg_temp.pays(203, 703), 0, 'the first month still waits for its money, so the next one pays for nothing yet');
do $$ begin perform pg_temp.pay(203, '2031-11'); end $$;
select is(pg_temp.pays(203, 703), 1, 'paid, the next month may be used at once');
select is(pg_temp.f(pg_temp.buy(3, 1010, 703, null), 'state'), 'booked', 'and books a class');

-- ── past its due date ──
do $$ begin perform pg_temp.clock((pg_temp.invoice(203, '2031-12')).due_on); end $$;
select is(pg_temp.pays(203, 704), 1, 'on the day it is due it still pays');
do $$ begin perform pg_temp.clock((pg_temp.invoice(203, '2031-12')).due_on + 1); end $$;
select is(pg_temp.pays(203, 704), 0, 'the day after, unpaid, it pays for no new booking');
select is((select b.state from public.session_bookings b where b.member_id = pg_temp.u(203)) || ' ' || pg_temp.months(203),
  'booked 2031-11 active, 2031-12 active', 'what was booked stays');
do $$ begin perform pg_temp.pay(203, '2031-12'); end $$;
select is(pg_temp.pays(203, 704), 1, 'paid late, it pays again at once');

-- ── a day late, over the turn of the year ──
do $$ begin perform pg_temp.clock('2032-01-02'); end $$;
select is(pg_temp.night() > 0, true, 'the run that missed the end of the month');
select is(pg_temp.night(), 0, 'and runs again');
select is(pg_temp.months(203), '2031-11 active, 2031-12 active, 2032-01 active', 'one invoice for each month');

-- ── the end ──
select is(pg_temp.run_as(3, format('select public.session_subscription_change_v1(%L, %L, %L, 1, ''cancel'', ''2032-02-01'')::text',
  pg_temp.u(101), pg_temp.u(1011), (pg_temp.sub(203)).id)), 'ERR DKN01', 'the client does not end it with the command of the desk');
select is(pg_temp.f(pg_temp.run_as(1, format('select public.session_subscription_change_v1(%L, %L, %L, 1, ''cancel'', ''2032-02-01'')::text',
  pg_temp.u(101), pg_temp.u(1011), (pg_temp.sub(203)).id)), 'state') || ' ' || (pg_temp.sub(203)).end_date, 'cancelled 2032-01-31',
  'the studio ends it with the last day of the month invoiced');

-- ── a sale on 31 January ──
do $$ begin perform pg_temp.clock('2032-01-31'); end $$;
select is(pg_temp.f(pg_temp.sell(1, 1012, 202, 903), 'state'), 'pending', 'sold on 31 January');
do $$ begin perform pg_temp.pay(202, '2032-01'); end $$;
do $$ begin perform pg_temp.night(), pg_temp.night(); end $$;
do $$ begin perform pg_temp.clock('2032-03-01'); end $$;
do $$ begin perform pg_temp.night(), pg_temp.night(); end $$;
select is(pg_temp.months(202), '2032-01 active, 2032-02 active, 2032-03 active', 'January, February, March, each once');
select is(pg_temp.months(203), '2031-11 active, 2031-12 active, 2032-01 active', 'the ended one has no further month and keeps what it had');

-- ── who ends it, and what was billed in advance ──
do $$ begin perform pg_temp.clock('2032-03-10'); end $$;
select is(pg_temp.f(pg_temp.run_as(13, format('select public.class_buy_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(1030),
  pg_temp.u(706), pg_temp.u(903))), 'state') || ' ' || pg_temp.stands(213), 'held cancelled 2032-03-31 / 2032-03 pending / 0',
  'an app that does not say it showed the monthly terms buys one month, which ends by itself');
select is(pg_temp.f(pg_temp.buy(14, 1031, 706, 903), 'state') || ' ' || pg_temp.stands(214), 'held active  / 2032-03 pending / 0',
  'with the monthly terms it goes on');
select is((select count(*)::int from generate_series(15, 21) n, lateral (select pg_temp.sell(1, 1040 + n, 200 + n, 903) a) x
            where pg_temp.f(x.a, 'state') = 'pending'), 7, 'seven more at the desk');
do $$ begin perform pg_temp.pay(200 + n, '2032-03') from generate_series(13, 21) n; end $$;
do $$ begin perform pg_temp.clock('2032-03-30'); end $$;
do $$ begin perform pg_temp.night(); end $$;
select is(pg_temp.months(213) || ' / ' || pg_temp.months(214), '2032-03 active / 2032-03 active, 2032-04 active',
  'the one month is not followed by another, the monthly one is');
do $$ begin perform pg_temp.pay(214, '2032-04'); end $$;
select is(pg_temp.ends(15, 1050, 214), 'ERR DKN01', 'nobody ends the subscription of somebody else');
select is(pg_temp.f(pg_temp.ends(14, 1050, 214), 'end_date') || ' ' || pg_temp.stands(214),
  '2032-03-31 cancelled 2032-03-31 / 2032-03 active, 2032-04 revoked / 1',
  'ended by the client with the month that runs; the next one, billed and paid in advance, is credited');
select is(pg_temp.f(pg_temp.ends(14, 1050, 214), 'replayed') || ' ' || pg_temp.f(pg_temp.ends(14, 1051, 214), 'replayed') || ' '
  || (select count(*) from public.session_subscription_changes c where c.subscription_id = (pg_temp.sub(214)).id), 'true true 1',
  'the same request, and a second one, find the end that stands');
select is(pg_temp.ends(15, 1050, 215), 'ERR DKO10', 'a request ends one subscription');
select is(pg_temp.f(pg_temp.run_as(1, format('select public.session_subscription_change_v1(%L, %L, %L, 1, ''cancel'', ''2032-04-01'')::text',
  pg_temp.u(101), pg_temp.u(1052), (pg_temp.sub(215)).id)), 'state') || ' ' || pg_temp.stands(215),
  'cancelled cancelled 2032-03-31 / 2032-03 active, 2032-04 revoked / 1', 'ended by the desk the same way');
update public.members set status = 'paused' where id = pg_temp.u(216);
select is(pg_temp.f(pg_temp.ends(16, 1053, 216), 'state') || ' ' || pg_temp.stands(216),
  'cancelled cancelled 2032-03-31 / 2032-03 active, 2032-04 revoked / 1', 'a paused member ends it too');
select is(pg_temp.run_as(17, format('select ''done'' from public.leave_workspace(%L)', pg_temp.u(101))) || ' ' || pg_temp.stands(217),
  'done cancelled 2032-03-31 / 2032-03 active, 2032-04 revoked / 1', 'who leaves ends it');
do $$ begin perform pg_temp.run_as(1, format('select public.request_member_status_change(%L, %L)::text', pg_temp.u(218), 'exited')); end $$;
select is((select m.status::text from public.members m where m.id = pg_temp.u(218)) || ' ' || pg_temp.stands(218),
  'exited cancelled 2032-03-31 / 2032-03 active, 2032-04 revoked / 1', 'who is removed has none that goes on');
select is(pg_temp.run_as(19, format('select ''done'' from public.erase_my_membership(%L)', pg_temp.u(101))) || ' ' || pg_temp.stands(219),
  'done cancelled 2032-03-31 / 2032-03 active, 2032-04 revoked / 1', 'nor has who erases the membership');
select is((select count(*)::int from public.session_subscription_changes c where c.changed_by_member_id is null
            and c.subscription_id in ((pg_temp.sub(217)).id, (pg_temp.sub(218)).id, (pg_temp.sub(219)).id)), 3, 'each end is written down once');
-- something is booked with the month billed in advance
select is(pg_temp.f(pg_temp.buy(20, 1054, 707, null), 'state'), 'booked', 'a class of April, booked with April');
select is(pg_temp.f(pg_temp.ends(20, 1055, 220), 'end_date') || ' ' || pg_temp.stands(220),
  '2032-03-31 cancelled 2032-03-31 / 2032-03 active, 2032-04 active / 0', 'a month something is booked with stays, and its invoice');
select is(pg_temp.pays(220, 707), 1, 'and what is invoiced goes on paying');
do $$ begin perform pg_temp.run_as(20, format('select public.cancel_session_booking(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(1059), b.id))
  from public.session_bookings b where b.member_id = pg_temp.u(220); end $$;
do $$ begin perform pg_temp.night(); end $$;
select is(pg_temp.stands(220), 'cancelled 2032-03-31 / 2032-03 active, 2032-04 revoked / 1',
  'the booking given back before the month begins, the night run credits it');
-- two customers who are no members bought online
insert into public.setting_values (scope, workspace_id, key, value, note)
values ('workspace', pg_temp.u(101), 'sessions.guest_purchases', 'true'::jsonb, 'the studio sells to guests');
create function pg_temp.guest(n int) returns public.session_subscriptions language sql as $f$
  select s.* from public.session_subscriptions s join public.class_guest_keys g on g.member_id = s.member_id where g.account_id = pg_temp.u(n)
$f$;
create function pg_temp.guest_ends(n int, p_req int, p_of int) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_subscription_end_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req), (pg_temp.guest(p_of)).id))
$f$;
select is((select string_agg(pg_temp.f(pg_temp.run_as(n, format('select public.class_buy_v1(%L, %L, %L, %L, %L::jsonb, true)::text', pg_temp.u(101),
    pg_temp.u(1060 + n), pg_temp.u(708), pg_temp.u(903), '{"first_name": "Gaston", "last_name": "Roux", "street": "2 rue Y", "postal_code": "69001", "city": "Lyon", "country_code": "fr"}')),
    'state'), ' ') from generate_series(22, 23) n) || ' ' || (pg_temp.guest(22)).state, 'held held active', 'two customers without membership buy it online');
select is(pg_temp.guest_ends(23, 1070, 22), 'ERR DKN01', 'neither ends the subscription of the other');
select is(pg_temp.f(pg_temp.guest_ends(22, 1071, 22), 'end_date') || ' ' || (pg_temp.guest(22)).state || ' ' || (pg_temp.guest(23)).state,
  '2032-03-31 cancelled active', 'each ends the own one');
-- a subscription that is paused
do $$ begin perform pg_temp.run_as(1, format('select public.session_subscription_change_v1(%L, %L, %L, 1, ''pause'', ''2032-05-01'')::text',
  pg_temp.u(101), pg_temp.u(1072), (pg_temp.sub(202)).id)); end $$;
select is(pg_temp.f(pg_temp.run_as(1, format('select public.session_subscription_change_v1(%L, %L, %L, 2, ''cancel'', ''2032-07-01'')::text',
  pg_temp.u(101), pg_temp.u(1073), (pg_temp.sub(202)).id)), 'state') || ' ' || (pg_temp.sub(202)).end_date || ' ' || (pg_temp.sub(202)).state_from,
  'cancelled 2032-06-30 2032-05-01', 'the desk ends one that is paused, and it stays paused until then');
do $$ begin perform pg_temp.run_as(1, format('select public.session_subscription_change_v1(%L, %L, %L, 1, ''pause'', ''2032-04-01'')::text',
  pg_temp.u(101), pg_temp.u(1056), (pg_temp.sub(221)).id)); end $$;
select is(pg_temp.f(pg_temp.ends(21, 1057, 221), 'state') || ' ' || (pg_temp.sub(221)).end_date, 'cancelled 2032-03-31', 'a paused subscription is ended too');
do $$ begin perform pg_temp.clock('2032-05-02'); end $$;
do $$ begin perform pg_temp.night(); end $$;
select is(pg_temp.months(221) || ' / ' || pg_temp.months(202), '2032-03 active, 2032-04 revoked / 2032-01 active, 2032-02 active, 2032-03 active, 2032-04 active',
  'and neither has an invoice for May');
select is(pg_temp.months(214) || ' / ' || pg_temp.months(217), '2032-03 active, 2032-04 revoked / 2032-03 active, 2032-04 revoked',
  'what was ended has no further month');

-- ── nobody gains a right ──
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace
            and p.proname in ('session_month_renewed', 'session_month_held_back', 'session_subscription_month', 'session_subscription_bill',
                              'session_subscription_sell', 'session_entitlement_sell_core', 'session_entitlement_sell_from', 'session_subscription_follow_month',
                              'session_subscription_undone', 'session_subscription_waits', 'session_subscription_later_months_back',
                              'session_subscription_settle_end', 'session_subscription_month_end', 'session_subscription_end',
                              'session_subscriptions_end_with_member')
            and (has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('anon', p.oid, 'execute'))), 0,
  'the steps behind the sale are called by no client');
select is((select string_agg(format('%s %s', has_function_privilege('authenticated', p.oid, 'execute'), has_function_privilege('anon', p.oid, 'execute')), ',')
             from pg_proc p where p.proname in ('session_entitlement_sell_v1', 'class_buy_v1', 'session_subscription_end_v1')), 't f,t f,t f',
  'one command each for the sale, the purchase and the end, for signed-in people');
select is(pg_temp.run_as(99, format('select public.session_subscription_end_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(1058),
  (pg_temp.sub(202)).id)), 'ERR DKN01', 'an account that is not there ends nothing');
select is(pg_temp.run_as(3, 'select count(*)::text from public.session_subscriptions'), '1', 'a client reads their own subscription and no other');
select is(pg_temp.run_as(3, 'select count(*)::text from public.session_subscription_periods'), '3', 'and its months');
select * from finish();
rollback;
