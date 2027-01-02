-- SPDX-License-Identifier: AGPL-3.0-or-later
-- An appointment with a price owes it once it was attended, missed or cancelled late where the rule it was booked under
-- makes that cost; booked, cancelled in time or by the business it owes nothing. A deposit is never asked a second time.
-- One press makes the invoice, a second none, and its line says what was missed. What an appointment costs and what its
-- cancellation does to the money is read before the press, and is what the cancellation then does. Appointments before the
-- day the charge begins stay as they were. Rolled back.
begin;
select plan(42);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00161200' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.d(p_day int default 0) returns date language sql stable as $$
  select (now() at time zone 'Europe/Paris')::date + 3 + p_day
$$;
create function pg_temp.at(p_hh text, p_day int default 0) returns timestamptz language sql stable as $$
  select (pg_temp.d(p_day) + p_hh::time) at time zone 'Europe/Paris'
$$;
-- as person n: the statement's text, or the refusal's state and reason
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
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
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
-- person m books the massage at [p_hh] on day [p_day] under request [p_req]
create function pg_temp.book(m int, p_req int, p_hh text, p_day int default 0) returns text language sql as $f$
  select pg_temp.run_as(m, format('select public.book_appointment_once(%L, %L, %L, %L, %L, %L)::text', pg_temp.u(101),
           pg_temp.u(p_req), pg_temp.u(301), pg_temp.u(501), pg_temp.at(p_hh, p_day), pg_temp.u(200 + m)))
$f$;
-- the deposit of person m's live appointment at [p_hh] on day [p_day]
create function pg_temp.dep(p_hh text, m int, p_day int default 0) returns public.session_deposits language sql as $f$
  select d.* from public.session_deposits d join public.sessions s on s.id = d.session_id
    join public.session_bookings b on b.id = d.booking_id
   where s.workspace_id = pg_temp.u(101) and s.starts_at = pg_temp.at(p_hh, p_day) and b.member_id = pg_temp.u(200 + m)
$f$;
-- the deposit invoice of that appointment paid in full
create function pg_temp.pay(p_hh text, m int, p_day int default 0) returns void language sql as $f$
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status)
  values (pg_temp.u(101), (pg_temp.dep(p_hh, m, p_day)).invoice_id, 1500, 'exact', 'confirmed');
$f$;
create function pg_temp.cancel(m int, p_req int, p_booking uuid) returns text language sql as $f$
  select pg_temp.run_as(m, format('select public.cancel_session_booking(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req),
           p_booking))
$f$;
create function pg_temp.move(m int, p_req int, p_booking uuid, p_hh text, p_day int default 0) returns text language sql as $f$
  select pg_temp.run_as(m, format('select public.reschedule_appointment_once(%L, %L, %L, %L, %L)::text', pg_temp.u(101),
           pg_temp.u(p_req), p_booking, pg_temp.u(501), pg_temp.at(p_hh, p_day)))
$f$;
create function pg_temp.times(p_day int default 0) returns text language sql as $f$
  select pg_temp.run_as(2, format(
    $q$select coalesce(string_agg(to_char(f.starts_at at time zone 'Europe/Paris', 'HH24:MI'), ',' order by f.starts_at), '')
         from public.session_free_times_v1(%L, %L, %L, %L) f$q$,
    pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.d(p_day)))
$f$;
-- the booking's free cancellation ended a minute ago
create function pg_temp.past_deadline(p_booking uuid) returns void language sql as $f$
  update public.session_bookings set cancel_deadline = now() - interval '1 minute' where id = p_booking;
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner; 2 Bruno, 3 Clara, 4 Dora, 5 Eli, members
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'appt1612-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, default_locale) values
  (pg_temp.u(101), 'Studio Solde', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "services": true, "sessions": true,
     "sessionAppointments": true, "configurableSettings": true}',
   '{"member": ["makeReservations"]}', 'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas',
   '34120', '4 avenue de Castelnau, 34120 Pézenas', 'fr');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where id = pg_temp.u(101);
delete from public.validation_policies where workspace_id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 1, 'active', '2026-01-01' from generate_series(1, 5) n;
update public.profiles set display_name = 'Person ' || right(id::text, 1), street = '1 rue X', postal_code = '75001',
       city = 'Paris', country_code = 'FR' where id in (select pg_temp.u(n) from generate_series(2, 5) n);
-- the business writes French; Bruno and Dora read German, and their papers are German (1585)
update public.profiles set preferred_locale = 'de' where id in (pg_temp.u(2), pg_temp.u(4));
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(601), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
-- a massage of an hour at 60.00, a quarter of it as a deposit, 15 minutes kept after, every 30 minutes
insert into public.services (id, workspace_id, name, price_cents, vat_rate_id, duration_minutes, offered_as, usual_capacity,
                             room_kind, delivery, session_buffer_after_minutes, session_step_minutes, session_deposit_percent) values
  (pg_temp.u(301), pg_temp.u(101), 'Massage', 6000, pg_temp.u(601), 60, 'appointment', 1, 'treatment', 'on_site', 15, 30, 25);
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Cabin 1', 'treatment', 1);
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(501), pg_temp.u(101), 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301));
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, on_date, starts, ends, available)
select pg_temp.u(101), pg_temp.u(501), extract(isodow from pg_temp.d(k))::int, null, '09:00', '13:00', true
  from generate_series(0, 6) k;


-- a brushing at 30.00 that asks no deposit
insert into public.services (id, workspace_id, name, price_cents, vat_rate_id, duration_minutes, offered_as, usual_capacity,
                             room_kind, delivery, session_buffer_after_minutes, session_step_minutes, session_deposit_percent) values
  (pg_temp.u(302), pg_temp.u(101), 'Brushing', 3000, pg_temp.u(601), 60, 'appointment', 1, 'treatment', 'on_site', 0, 30, 0);
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(302));

-- person m books a brushing at [p_hh] on day [p_day]: the booking
create function pg_temp.brush(m int, p_hh text, p_day int) returns uuid language sql as $f$
  select (pg_temp.f(pg_temp.run_as(m, format('select public.book_appointment_once(%L, %L, %L, %L, %L, %L)::text', pg_temp.u(101),
           gen_random_uuid(), pg_temp.u(302), pg_temp.u(501), pg_temp.at(p_hh, p_day), pg_temp.u(200 + m))), 'booking_id'))::uuid
$f$;
create function pg_temp.mark(p_booking uuid, p_state text) returns void language sql as $f$
  update public.session_bookings set state = p_state where id = p_booking
$f$;
create function pg_temp.opened(p_booking uuid) returns bigint language sql as $f$ select public.session_place_open_minor(p_booking) $f$;
create function pg_temp.settle(n int, p_req int, p_booking uuid, p_how text default 'invoice') returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_place_settle_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req),
    p_booking, p_how))
$f$;
-- what the business is told is open: how many, and for how much
create function pg_temp.total() returns text language sql as $f$
  select pg_temp.run_as(1, format('select places || '' '' || open_minor from public.session_open_places_v1(%L)', pg_temp.u(101)))
$f$;
create function pg_temp.roster(n int, p_booking uuid) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_roster_v1(%L, %L)::text', pg_temp.u(101),
    (select session_id from public.session_bookings where id = p_booking)))
$f$;
create function pg_temp.terms(n int, p_booking uuid) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_cancel_terms_v1(%L, %L)::text', pg_temp.u(101), p_booking))
$f$;
create function pg_temp.line(p_booking uuid) returns text language sql as $f$
  select (i.lines -> 0 ->> 'label') || ' ' || i.total_cents from public.session_bookings b join public.invoices i on i.id = b.paid_ref
   where b.id = p_booking
$f$;
-- the rules a booking was made under say that [p_rule] costs nothing; a version is kept once written, so the guard rests here
create function pg_temp.costs_nothing(p_booking uuid, p_rule text) returns void language plpgsql as $f$
begin
  set local session_replication_role = replica;
  update public.session_rule_versions r set rules = r.rules || jsonb_build_object(p_rule, 'nothing')
    from public.session_bookings b join public.sessions s on s.id = b.session_id
   where b.id = p_booking and r.workspace_id = b.workspace_id and r.service_id = s.service_id and r.version = b.rule_version;
  set local session_replication_role = origin;
end $f$;
create function pg_temp.costs_again(p_booking uuid) returns void language plpgsql as $f$
begin
  set local session_replication_role = replica;
  update public.session_rule_versions r set rules = r.rules || '{"late_cost": "credit", "no_show_cost": "credit"}'
    from public.session_bookings b join public.sessions s on s.id = b.session_id
   where b.id = p_booking and r.workspace_id = b.workspace_id and r.service_id = s.service_id and r.version = b.rule_version;
  set local session_replication_role = origin;
end $f$;
create temp table kept (name text primary key, id uuid);
grant all on kept to authenticated;
create function pg_temp.got(p_name text) returns uuid language sql as $f$ select id from kept where name = p_name $f$;
grant execute on all functions in schema pg_temp to authenticated;
insert into kept select 'a', pg_temp.brush(2, '09:00', 0);
insert into kept select 'missed', pg_temp.brush(3, '10:00', 0);
insert into kept select 'late', pg_temp.brush(4, '11:00', 0);
insert into kept select 'intime', pg_temp.brush(5, '12:00', 0);
insert into kept select 'business', pg_temp.brush(5, '09:00', 1);

-- ── what is open ────────────────────────────────────────────────────────────────────────────────────────────────────
select is((select count(*) from kept where id is not null), 5::bigint, 'five brushings are booked');
select is(pg_temp.total(), 'null', 'appointments that are only booked owe nothing yet');
select is(pg_temp.settle(1, 700, pg_temp.got('a')), 'ERR DKO14 nothing_open', 'and cannot be invoiced yet');
do $$ begin perform pg_temp.mark(pg_temp.got('a'), 'attended'); end $$;
select is(pg_temp.total(), '1 3000', 'attended, the appointment is open for its price');
select is(pg_temp.roster(1, pg_temp.got('a'))::jsonb #>> '{places,0,open_minor}', '3000', 'and its page shows it');
do $$ begin perform pg_temp.mark(pg_temp.got('missed'), 'no_show'); end $$;
select is(pg_temp.opened(pg_temp.got('missed')), 3000::bigint, 'an absence owes the price by the rule it was booked under');
do $$ begin perform pg_temp.costs_nothing(pg_temp.got('missed'), 'no_show_cost'); end $$;
select is(pg_temp.opened(pg_temp.got('missed')), null, 'where the rule says nothing, an absence owes nothing');
do $$ begin perform pg_temp.costs_again(pg_temp.got('missed')); end $$;

-- ── cancelled ───────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.terms(5, pg_temp.got('intime')), 'late') || ' ' || coalesce(pg_temp.f(pg_temp.terms(5, pg_temp.got('intime')), 'charged_minor'), '-'),
          'false -', 'before the press: a cancellation in time costs nothing');
do $$ begin perform pg_temp.cancel(5, 710, pg_temp.got('intime')); perform pg_temp.past_deadline(pg_temp.got('late'));
            perform pg_temp.past_deadline(pg_temp.got('business')); end $$;
select is(pg_temp.opened(pg_temp.got('intime')), null, 'cancelled in time, it owes nothing');
select is(pg_temp.f(pg_temp.terms(4, pg_temp.got('late')), 'charged_minor'), '3000', 'before the press: late, the price may be charged');
select is(pg_temp.terms(3, pg_temp.got('late')), 'ERR DKO09 unknown', 'another person is told nothing about it');
do $$ begin perform pg_temp.cancel(4, 711, pg_temp.got('late')); perform pg_temp.cancel(1, 712, pg_temp.got('business')); end $$;
select is(pg_temp.opened(pg_temp.got('late')), 3000::bigint, 'cancelled late by the person, the appointment owes its price');
select is(pg_temp.opened(pg_temp.got('business')), null, 'cancelled by the business, it owes nothing, late as it is');
select is(pg_temp.total(), '3 9000', 'the business is told of all three: attended, missed, cancelled late');
select is(pg_temp.roster(1, pg_temp.got('late'))::jsonb #>> '{cancelled_owed,0,open_minor}', '3000', 'the page of the late cancellation opens and shows what it owes');
select is(pg_temp.roster(1, pg_temp.got('intime')), 'ERR DKO14 unknown', 'the page of a cancellation in time does not open');
do $$ begin perform pg_temp.costs_nothing(pg_temp.got('late'), 'late_cost'); end $$;
select is(pg_temp.opened(pg_temp.got('late')), null, 'where the rule says nothing, a late cancellation owes nothing');
do $$ begin perform pg_temp.costs_again(pg_temp.got('late')); end $$;

-- ── one press, one invoice ──────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.settle(2, 720, pg_temp.got('a')), 'ERR DKN01', 'the client cannot invoice it');
select is(pg_temp.f(pg_temp.settle(1, 721, pg_temp.got('a')), 'replayed'), 'false', 'the desk invoices the attended appointment');
select is(pg_temp.f(pg_temp.settle(1, 721, pg_temp.got('a')), 'booking_id'), pg_temp.got('a')::text, 'the same press again answers the same');
select is(pg_temp.f(pg_temp.settle(1, 722, pg_temp.got('a')), 'replayed'), 'true', 'a second press finds it paid');
select is((select count(*) from public.invoices where workspace_id = pg_temp.u(101)), 1::bigint, 'there is one invoice');
select is(pg_temp.line(pg_temp.got('a')), 'Brushing 3000', 'it names the service at the agreed price');
do $$ begin perform pg_temp.settle(1, 723, pg_temp.got('missed')); perform pg_temp.settle(1, 724, pg_temp.got('late')); end $$;
select is(pg_temp.line(pg_temp.got('missed')), 'Rendez-vous manqué : Brushing 3000', 'the invoice of an absence says so, in French');
select is(pg_temp.line(pg_temp.got('late')), 'Späte Absage: Brushing 3000', 'that of a late cancellation too, in the language of the paper');
select is(pg_temp.total(), 'null', 'nothing is open any more');
select is(pg_temp.roster(1, pg_temp.got('late'))::jsonb #>> '{cancelled_owed,0,paid_by,kind}', 'invoice', 'the page of the late cancellation says what settled it');
update public.session_bookings set state = 'booked' where id = pg_temp.got('a');
update public.invoices set voided_at = now() where id = (select paid_ref from public.session_bookings where id = pg_temp.got('missed'));
select is(pg_temp.opened(pg_temp.got('missed')), 3000::bigint, 'an invoice voided opens the price again');

-- ── what is said before the booking, and a deposit ──────────────────────────────────────────────────────────────────
select is(pg_temp.run_as(2, format('select concat_ws('' '', t ->> ''price_minor'', t ->> ''duration_minutes'', t ->> ''deposit_minor'', t ->> ''arrhes'',
            (t ->> ''hold_until'')::timestamptz > now()) from public.appointment_terms_v1(%L, %L) t', pg_temp.u(101), pg_temp.u(301))),
          '6000 60 1500 true t', 'before the press: price, length, the deposit in the word of its invoice, and until when it is due');
select is(pg_temp.run_as(2, format('select concat_ws('' '', t ->> ''deposit_minor'', coalesce(t ->> ''hold_until'', ''-'')) from public.appointment_terms_v1(%L, %L) t',
            pg_temp.u(101), pg_temp.u(302))), '0 -', 'without a deposit no day is named');
update public.members set status = 'exited' where id = pg_temp.u(205);
select is(pg_temp.run_as(5, format('select public.appointment_terms_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(301))), 'ERR DKN01',
          'whoever is no active member reads no terms');
do $$ begin perform pg_temp.book(2, 730, '09:00', 2); perform pg_temp.pay('09:00', 2, 2);
            perform pg_temp.book(3, 731, '11:00', 2); perform pg_temp.pay('11:00', 3, 2); end $$;
select is(pg_temp.f(pg_temp.terms(2, (pg_temp.dep('09:00', 2, 2)).booking_id), 'deposit_minor') || ' '
          || pg_temp.f(pg_temp.terms(2, (pg_temp.dep('09:00', 2, 2)).booking_id), 'deposit_kept'), '1500 false', 'in time, the paid deposit comes back');
do $$ begin perform pg_temp.mark((pg_temp.dep('09:00', 2, 2)).booking_id, 'attended'); end $$;
select is(pg_temp.opened((pg_temp.dep('09:00', 2, 2)).booking_id), null, 'attended with a paid deposit, its rest comes with the end of the appointment');
update public.sessions set state = 'completed' where id = (pg_temp.dep('09:00', 2, 2)).session_id;
select is((pg_temp.dep('09:00', 2, 2)).outcome || coalesce(pg_temp.opened((pg_temp.dep('09:00', 2, 2)).booking_id)::text, ' -'), 'applied -',
          'the rest is invoiced, and the price is not asked a second time');
do $$ begin perform pg_temp.past_deadline((pg_temp.dep('11:00', 3, 2)).booking_id); end $$;
-- nobody chose yet how a kept deposit is treated, so it is returned, and the price is what the late cancellation costs
select is((select concat_ws(' ', t ->> 'late', t ->> 'deposit_kept', t ->> 'charged_minor') from (select pg_temp.terms(3, (pg_temp.dep('11:00', 3, 2)).booking_id)::jsonb as t) x),
          'true false 6000', 'late, and no treatment chosen: the deposit comes back and the price may be charged');
do $$ begin perform pg_temp.cancel(3, 732, (pg_temp.dep('11:00', 3, 2)).booking_id); end $$;
select is((select d.outcome || ' ' || pg_temp.opened(d.booking_id) from public.session_deposits d join public.session_bookings b on b.id = d.booking_id
            where b.member_id = pg_temp.u(203) and d.workspace_id = pg_temp.u(101)), 'returned 6000', 'and so it happens');

-- ── the day the charge begins ───────────────────────────────────────────────────────────────────────────────────────
-- what an appointment of Clara that began at [p_start] owes in the state [p_state], and what its page says is still open
create function pg_temp.began(p_start timestamptz, p_state text) returns text language plpgsql as $f$
declare v_s uuid; v text;
begin
  select session_id into v_s from public.session_bookings where id = pg_temp.got('early');
  begin
    set local session_replication_role = replica;
    update public.sessions set starts_at = p_start, ends_at = p_start + interval '1 hour' where id = v_s;
    update public.session_bookings set state = p_state where id = pg_temp.got('early');
    set local session_replication_role = origin;
    v := concat_ws(' ', coalesce(pg_temp.opened(pg_temp.got('early'))::text, '-'), public.session_worth_open(v_s)::text,
                   coalesce(public.session_place_payment(pg_temp.got('early')) ->> 'open_minor', '-'));
    raise exception using errcode = 'ZZ001', message = v;
  exception when sqlstate 'ZZ001' then return sqlerrm;
  end;
end $f$;
insert into kept select 'early', pg_temp.brush(3, '11:00', 1);
select is(pg_temp.began('2027-01-01 00:00+01', 'attended'), '3000 {to_pay} 3000', 'from 1 January 2027 on, in the time zone of the business, an attended appointment owes its price');
select is(pg_temp.began('2026-12-31 23:30+01', 'attended'), '- {to_pay} -', 'one of the day before owes nothing here, and the month still says that it is not paid');
select is(pg_temp.began('2026-12-31 23:30+01', 'no_show'), '- {} -', 'an absence of the day before stays as it was: nothing is said of it');
select is(pg_temp.began('2026-12-31 23:30+01', 'booked'), '- {to_pay} -', 'and one only booked is told as it was');

-- ── what is said before a cancellation is what it then does ─────────────────────────────────────────────────────────
create function pg_temp.charged_from(p_day date) returns void language plpgsql as $f$
begin
  execute format('create or replace function public.appointment_charged_from() returns date language sql immutable as $q$ select %L::date $q$', p_day);
end $f$;
-- something the case needs, written as it stands; the guards of the tables rest meanwhile
create function pg_temp.given(p_what text) returns void language plpgsql as $f$
declare v_b uuid := pg_temp.got('ask'); v_e uuid := gen_random_uuid();
        v_co uuid := (select m.company_id from public.members m where m.id = pg_temp.u(204));
begin
  set local session_replication_role = replica;
  if p_what in ('pass', 'given back') then
    insert into public.session_entitlements (id, workspace_id, company_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                             state, source_kind, granted_by_member_id, grant_reason)
    values (v_e, pg_temp.u(101), v_co, pg_temp.u(204), pg_temp.u(901), '{"kind": "session_pass", "name": "Ten", "sessions": 10, "category_ids": []}', 9,
            public.workspace_today(pg_temp.u(101)) - 10, public.workspace_today(pg_temp.u(101)) + 60, 'active', 'grant', pg_temp.u(201), 'welcome');
    insert into public.session_entitlement_uses (id, workspace_id, company_id, entitlement_id, booking_id, period_date, units, state, given_back_at)
    values (pg_temp.u(950), pg_temp.u(101), v_co, v_e, v_b, public.workspace_today(pg_temp.u(101)), 1,
            case p_what when 'pass' then 'used' else 'given_back' end, case p_what when 'pass' then null else now() end);
    if p_what = 'pass' then
      update public.session_bookings set paid_kind = 'session_entitlement', paid_ref = pg_temp.u(950) where id = v_b;
    end if;
  elsif p_what = 'invoice' then
    update public.session_bookings set paid_kind = 'invoice', paid_ref = (select b.paid_ref from public.session_bookings b where b.id = pg_temp.got('a')) where id = v_b;
  elsif p_what = 'course' then
    insert into public.session_course_series (id, workspace_id, company_id, site_id, service_id, title, occurrences)
    select pg_temp.u(952), m.workspace_id, m.company_id, m.site_id, pg_temp.u(302), 'Course', 5 from public.members m where m.id = pg_temp.u(204);
    insert into public.session_enrolments (id, workspace_id, company_id, site_id, member_id, course_series_id, state, price_minor, currency, first_starts_at)
    select pg_temp.u(951), m.workspace_id, m.company_id, m.site_id, m.id, pg_temp.u(952), 'active', 9000, 'EUR', now() from public.members m where m.id = pg_temp.u(204);
    update public.session_bookings set enrolment_id = pg_temp.u(951) where id = v_b;
  elsif p_what = 'deposit kept' then
    insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'sessions.kept_deposit_treatment', '"kept_invoiced"');
  elsif p_what = 'begun' then
    update public.sessions set starts_at = now() - interval '5 minutes', ends_at = now() + interval '55 minutes'
     where id = (select session_id from public.session_bookings where id = v_b);
  elsif p_what = 'in time' then
    update public.session_bookings set cancel_deadline = now() + interval '1 day' where id = v_b;
  elsif p_what = 'no cost' then
    perform pg_temp.costs_nothing(v_b, 'late_cost');
  elsif p_what = 'before the day' then
    perform pg_temp.charged_from((now() + interval '30 days')::date);
  end if;
  set local session_replication_role = origin;
end $f$;
-- person [p_m] reads the terms of Dora's late cancellation and cancels: what was said, and what is open after it
create function pg_temp.said_and_done(p_what text, p_m int default 4) returns text language plpgsql as $f$
declare v_said text; v_answer text; v_b uuid := pg_temp.got(case when p_what like 'deposit%' then 'deposit' else 'ask' end);
begin
  perform pg_temp.given(p_what);
  v_said := coalesce(pg_temp.f(pg_temp.terms(p_m, v_b), 'charged_minor'), '-');
  v_answer := pg_temp.cancel(p_m, 790, v_b);
  raise exception using errcode = 'ZZ001', message = format('%s: %s %s%s', p_what, v_said, coalesce(pg_temp.opened(v_b)::text, '-'),
                                                            case when v_answer like 'ERR%' then ' ' || v_answer else '' end);
exception when sqlstate 'ZZ001' then return sqlerrm;
end $f$;
insert into kept select 'ask', pg_temp.brush(4, '12:00', 1);
do $$ begin perform pg_temp.past_deadline(pg_temp.got('ask')); perform pg_temp.book(4, 791, '09:00', 3); perform pg_temp.pay('09:00', 4, 3); end $$;
insert into kept select 'deposit', (pg_temp.dep('09:00', 4, 3)).booking_id;
do $$ begin perform pg_temp.past_deadline(pg_temp.got('deposit')); end $$;
select is((select string_agg(pg_temp.said_and_done(w), ', ' order by n)
             from unnest(array['late', 'in time', 'no cost', 'pass', 'invoice', 'course', 'given back', 'before the day', 'deposit kept',
                               'deposit returned', 'begun']) with ordinality c(w, n)),
          'late: 3000 3000, in time: - -, no cost: - -, pass: - -, invoice: - -, course: - -, given back: - -, before the day: - -, '
          || 'deposit kept: - -, deposit returned: 6000 6000, begun: - - ERR DKO09 closed',
          'the price named before a cancellation is the price open after it, in every case');
select is(pg_temp.said_and_done('by the desk', 1), 'by the desk: - -', 'and the desk, which cancels for the business, reads that nothing is charged');

select * from finish();
rollback;
