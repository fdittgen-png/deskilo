-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3637 (appointment deposit outcomes, 1196): what becomes of a paid deposit and of an appointment moved or cancelled.
-- Attended, the remainder (the frozen price less the deposit) is invoiced once, naming the deposit invoice by France's
-- word for it (arrhes, 1245), and the two add up to the price. Moved while the free cancellation lasts, the deposit,
-- paid or held, and the price follow the new time and the old one is free again; too late, or another person's booking,
-- is refused. Cancelled late before the
-- owner chose, the deposit is returned by a credit note; after the owner chose (a setting whose history names who chose
-- and when) it is kept as invoiced, or credited with a cancellation indemnity outside the scope of VAT; a no-show is kept
-- the same way; a cancellation in time is always returned; an unpaid deposit is released. A cancelled appointment frees
-- its time, and the person's sessions name the appointment's origin. Rolled back.
begin;
select plan(34);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00036379' || lpad(n::text, 4, '0'))::uuid;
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
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'out3637-' || n || '@example.test',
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
  from generate_series(0, 1) k;

-- ── attended: the remainder ─────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.book(2, 900, '09:00'), 'state'), 'held', 'Bruno holds the 9:00 massage');
do $$ begin perform pg_temp.pay('09:00', 2); end $$;
update public.session_bookings set state = 'attended', checked_in_at = now(), checked_in_via = 'roster'
 where id = (pg_temp.dep('09:00', 2)).booking_id;
update public.sessions set state = 'completed' where id = (pg_temp.dep('09:00', 2)).session_id;
select is((select format('%s %s %s', i.total_cents, i.lines -> 0 ->> 'label', (i.lines -> 0 ->> 'vat_percent')::numeric::int)
             from public.invoices i where i.id = (pg_temp.dep('09:00', 2)).remainder_invoice_id),
          format('4500 ' || public.remainder_line_label('Massage', '%s', 'de', true) || ' 20',
                 (select i.number from public.invoices i where i.id = (pg_temp.dep('09:00', 2)).invoice_id)),
          'attended, the frozen price less the deposit is invoiced, naming the arrhes invoice as France does, in the language of his paper, at the service''s rate');
select is((select format('%s %s', d.outcome, sum(i.total_cents)) from public.session_deposits d
             join public.invoices i on i.id in (d.invoice_id, d.remainder_invoice_id)
            where d.id = (pg_temp.dep('09:00', 2)).id group by d.outcome),
          'applied 6000', 'the deposit and the remainder add up to the price: nothing is charged twice');
select is((select format('%s %s', public.session_deposit_remainder((pg_temp.dep('09:00', 2)).id) = d.remainder_invoice_id,
                         (select count(*) from public.invoices i where i.workspace_id = pg_temp.u(101)))
             from public.session_deposits d where d.id = (pg_temp.dep('09:00', 2)).id),
          't 2', 'asked again, the same remainder answers and no other invoice is issued');

-- ── moved while the free cancellation lasts ─────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.book(3, 901, '10:30'), 'state'), 'held', 'Clara holds the 10:30');
do $$ begin perform pg_temp.pay('10:30', 3); end $$;
do $$ begin
  perform set_config('t.clara_old', (pg_temp.dep('10:30', 3)).booking_id::text, true);
  perform set_config('t.clara_dep', (pg_temp.dep('10:30', 3)).id::text, true);
end $$;
select is(pg_temp.run_as(4, format('select public.reschedule_appointment_once(%L, %L, %L, null, %L)::text', pg_temp.u(101),
            pg_temp.u(902), current_setting('t.clara_old'), pg_temp.at('12:00'))), 'ERR DKO09 unknown',
          'Dora cannot move Clara''s appointment');
select is(pg_temp.f(pg_temp.move(3, 903, current_setting('t.clara_old')::uuid, '12:00'), 'state'), 'booked',
          'Clara moves her paid appointment to 12:00');
select is((select format('%s %s %s %s', d.state, s.state, s.offered_price_minor, b.state)
             from public.session_deposits d join public.sessions s on s.id = d.session_id
             join public.session_bookings b on b.id = d.booking_id
            where d.id = current_setting('t.clara_dep')::uuid and s.starts_at = pg_temp.at('12:00')),
          'paid scheduled 6000 booked', 'her paid deposit and her frozen price follow the new time');
select is((select format('%s %s', b.state, s.state) from public.session_bookings b join public.sessions s on s.id = b.session_id
            where b.id = current_setting('t.clara_old')::uuid) || ' ' || pg_temp.times(),
          'cancelled cancelled 10:30', 'the old time is cancelled and offered again; nothing else credited');
select is(pg_temp.f(pg_temp.move(3, 903, current_setting('t.clara_old')::uuid, '12:00'), 'replayed'), 'true',
          'the same request answers once');
do $$ begin perform pg_temp.past_deadline((pg_temp.dep('12:00', 3)).booking_id); end $$;
select is(pg_temp.move(3, 904, (pg_temp.dep('12:00', 3)).booking_id, '10:30'), 'ERR DKO08 too_late',
          'after its free cancellation, an appointment is not moved');

-- ── a late cancellation before the owner chose: returned ────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.cancel(3, 905, (pg_temp.dep('12:00', 3)).booking_id), 'late'), 'true', 'Clara cancels late');
select is((select format('%s %s %s', d.outcome, c.total_cents, c.credit_of_invoice_id = d.invoice_id)
             from public.session_deposits d join public.invoices c on c.id = d.credit_note_id
            where d.id = current_setting('t.clara_dep')::uuid),
          'returned -1500 t', 'the owner has chosen nothing: her deposit is returned by a credit note');
select is(pg_temp.times(), '10:30,11:00,11:30,12:00', 'and her time is free again');

-- ── the owner chooses ───────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.run_as(2, format($q$select public.set_setting(%L, 'sessions.kept_deposit_treatment', '"indemnity"'::jsonb, '')::text$q$,
            pg_temp.u(101))) like 'ERR%', true, 'a member does not choose the treatment');
select is(pg_temp.f(pg_temp.run_as(1, format($q$select public.set_setting(%L, 'sessions.kept_deposit_treatment', '"indemnity"'::jsonb,
            'confirmed with our accountant')::text$q$, pg_temp.u(101))), 'status'), 'saved', 'the owner chooses the indemnity');
select is((select format('%s %s', v.changed_by = pg_temp.u(1), v.valid_from <= now()) from public.setting_values v
            where v.workspace_id = pg_temp.u(101) and v.key = 'sessions.kept_deposit_treatment' and v.valid_to is null)
          || ' ' || (select count(*)::text from public.database_authority_audit a
                      where a.action = 'setting_set' and a.detail ->> 'key' = 'sessions.kept_deposit_treatment'
                        and a.actor = 'member:' || pg_temp.u(1)),
          't t 1', 'the choice is recorded with who made it and when');

-- ── a late cancellation after the choice: the indemnity ─────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.book(4, 906, '10:30'), 'state'), 'held', 'Dora holds the 10:30');
do $$ begin
  perform pg_temp.pay('10:30', 4);
  perform set_config('t.dora_dep', (pg_temp.dep('10:30', 4)).id::text, true);
  perform pg_temp.past_deadline((pg_temp.dep('10:30', 4)).booking_id);
end $$;
select is(pg_temp.f(pg_temp.cancel(4, 907, (pg_temp.dep('10:30', 4)).booking_id), 'late'), 'true', 'Dora cancels late');
select is((select format('%s %s %s', d.outcome, c.total_cents, i.total_cents) from public.session_deposits d
             join public.invoices c on c.id = d.credit_note_id join public.invoices i on i.id = d.indemnity_invoice_id
            where d.id = current_setting('t.dora_dep')::uuid),
          'indemnity -1500 1500', 'her deposit is credited and a cancellation indemnity of the same amount issued');
select is((select format('%s|%s|%s|%s', i.lines -> 0 ->> 'label', (i.lines -> 0 ->> 'vat_percent')::numeric::int, i.vat_totals -> 0 ->> 'category',
                         i.vat_totals -> 0 ->> 'exemption_reason')
             from public.session_deposits d join public.invoices i on i.id = d.indemnity_invoice_id
            where d.id = current_setting('t.dora_dep')::uuid),
          public.indemnity_line_label('Massage', 'de') || '|0|O|' || public.indemnity_vat_reason('de'),
          'the indemnity is outside the scope of VAT, in the language of the paper');
select is((select coalesce(i.lines #>> '{0,commercial,sells}', '-') from public.session_deposits d
             join public.invoices i on i.id = d.indemnity_invoice_id where d.id = current_setting('t.dora_dep')::uuid),
          '-', 'an indemnity sells nothing');

-- ── the next day: kept as invoiced on a no-show, returned in time, an unpaid one released, a held one moved ──────────
do $$ begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
  perform public.set_setting(pg_temp.u(101), 'sessions.kept_deposit_treatment', '"kept_invoiced"'::jsonb, '');
  perform set_config('request.jwt.claims', '', true);
end $$;
select is(pg_temp.f(pg_temp.book(5, 908, '09:00', 1), 'state'), 'held', 'Eli holds the 9:00 the next day');
do $$ begin perform pg_temp.pay('09:00', 5, 1); end $$;
update public.session_bookings set state = 'no_show' where id = (pg_temp.dep('09:00', 5, 1)).booking_id;
update public.sessions set state = 'completed' where id = (pg_temp.dep('09:00', 5, 1)).session_id;
select is((select format('%s %s %s', d.outcome, d.credit_note_id is null, d.remainder_invoice_id is null)
             from public.session_deposits d where d.id = (pg_temp.dep('09:00', 5, 1)).id),
          'kept_invoiced t t', 'he does not come: his deposit is kept as invoiced, nothing credited, nothing more invoiced');
select is(pg_temp.f(pg_temp.book(3, 909, '11:00', 1), 'state'), 'held', 'Clara holds the 11:00 the next day');
do $$ begin perform pg_temp.pay('11:00', 3, 1); perform set_config('t.clara2', (pg_temp.dep('11:00', 3, 1)).id::text, true); end $$;
select is(pg_temp.f(pg_temp.cancel(3, 910, (pg_temp.dep('11:00', 3, 1)).booking_id), 'late'), 'false', 'Clara cancels in time');
select is((select d.outcome from public.session_deposits d where d.id = current_setting('t.clara2')::uuid), 'returned',
          'cancelled in time, a deposit is returned whatever the owner chose');
select is(pg_temp.f(pg_temp.book(4, 911, '10:30', 1), 'state'), 'held', 'Dora holds the 10:30 the next day, unpaid');
do $$ begin perform set_config('t.dora_held', (pg_temp.dep('10:30', 4, 1)).id::text, true); end $$;
select is(pg_temp.f(pg_temp.move(4, 912, (pg_temp.dep('10:30', 4, 1)).booking_id, '11:30', 1), 'state'), 'held',
          'Dora moves her unpaid appointment to 11:30: still held');
select is((select format('%s %s %s %s', d.state, s.state, s.starts_at = pg_temp.at('11:30', 1), d.hold_until = s.hold_until)
             from public.session_deposits d join public.sessions s on s.id = d.session_id
            where d.id = current_setting('t.dora_held')::uuid),
          'held held_for_payment t t', 'her deposit follows the new time, held until the same moment');
select is(pg_temp.f(pg_temp.cancel(4, 913, (pg_temp.dep('11:30', 4, 1)).booking_id), 'state'), 'cancelled',
          'Dora cancels it unpaid');
select is((select format('%s %s %s', d.state, c.total_cents, s.state) from public.session_deposits d
             join public.invoices c on c.id = d.credit_note_id join public.sessions s on s.id = d.session_id
            where d.id = current_setting('t.dora_held')::uuid),
          'lapsed -1500 cancelled', 'the unpaid deposit invoice is credited in full and the time freed');

-- ── Me reads the origin ─────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.run_as(2, format($q$select string_agg(e ->> 'origin', ',') from jsonb_array_elements(
            public.my_sessions_page_v1(%L, %L) -> 'items') e$q$, now() - interval '1 day', now() + interval '10 days')),
          'appointment', 'Bruno''s sessions name his appointment as one');
select is((select bool_or(has_function_privilege('authenticated', p.oid, 'execute'))
             from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.proname in ('session_deposit_conclude', 'session_deposit_remainder',
                                                         'session_deposit_release', 'session_deposit_indemnity_issue',
                                                         'appointment_book_core', 'appointment_session_place')),
          false, 'the outcomes and the shared cores are not a client''s to call');

select * from finish();
rollback;
