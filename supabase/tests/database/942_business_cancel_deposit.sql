-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Whoever cancels decides (1237). In a French studio whose owner chose to keep a late deposit as invoiced: the person
-- who cancels late loses the deposit; the business that cancels late returns it in full by a credit note, the booking
-- saying the business cancelled; the business's sheet offers a compensation equal to the arrhes, which it may lower, and
-- issues it once as a credit note outside the scope of VAT; more than the arrhes is refused and cancels nothing; a booking
-- the person already cancelled is not cancelled again by the business, so no compensation arises from it. A member
-- who does not manage the bookings is not offered the sheet, and the person's own booking is not the business's to
-- cancel. Where the country names no arrhes, the business's cancellation returns the deposit and offers nothing more.
-- The deposit line is named Arrhes in France and keeps each language's ordinary word elsewhere. Rolled back.
begin;
select plan(30);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00053380' || lpad(n::text, 4, '0'))::uuid;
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
create function pg_temp.book(m int, p_req int, p_hh text, p_day int default 0) returns text language sql as $f$
  select pg_temp.run_as(m, format('select public.book_appointment_once(%L, %L, %L, %L, %L, %L)::text', pg_temp.u(101),
           pg_temp.u(p_req), pg_temp.u(301), pg_temp.u(501), pg_temp.at(p_hh, p_day), pg_temp.u(200 + m)))
$f$;
-- the deposit of person m's appointment at [p_hh] on day [p_day]
create function pg_temp.dep(p_hh text, m int, p_day int default 0) returns public.session_deposits language sql as $f$
  select d.* from public.session_deposits d join public.sessions s on s.id = d.session_id
    join public.session_bookings b on b.id = d.booking_id
   where s.workspace_id = pg_temp.u(101) and s.starts_at = pg_temp.at(p_hh, p_day) and b.member_id = pg_temp.u(200 + m)
$f$;
-- that appointment's deposit paid in full, and its free cancellation ended a minute ago
create function pg_temp.pay_late(p_hh text, m int, p_day int default 0) returns void language sql as $f$
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status)
  values (pg_temp.u(101), (pg_temp.dep(p_hh, m, p_day)).invoice_id, 1500, 'exact', 'confirmed');
  update public.session_bookings set cancel_deadline = now() - interval '1 minute'
   where id = (pg_temp.dep(p_hh, m, p_day)).booking_id;
$f$;
-- that appointment's deposit paid in full, its free cancellation still running
create function pg_temp.pay(p_hh text, m int, p_day int default 0) returns void language sql as $f$
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status)
  values (pg_temp.u(101), (pg_temp.dep(p_hh, m, p_day)).invoice_id, 1500, 'exact', 'confirmed');
$f$;
create function pg_temp.cancel(m int, p_req int, p_booking uuid) returns text language sql as $f$
  select pg_temp.run_as(m, format('select public.cancel_session_booking(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req),
           p_booking))
$f$;
create function pg_temp.offer(m int, p_booking uuid) returns text language sql as $f$
  select pg_temp.run_as(m, format('select public.session_business_cancel_offer_v1(%L, %L)::text', pg_temp.u(101), p_booking))
$f$;
create function pg_temp.biz_cancel(m int, p_req int, p_booking uuid, p_compensation bigint) returns text language sql as $f$
  select pg_temp.run_as(m, format('select public.session_cancel_for_business_v1(%L, %L, %L, %s)::text', pg_temp.u(101),
           pg_temp.u(p_req), p_booking, p_compensation))
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner; 2 Bruno, 3 Clara, 4 Dora, 5 Eli, members
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'biz5338-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, default_locale) values
  (pg_temp.u(101), 'Studio Arrhes', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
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
-- the business writes French; Dora reads German, and her papers are German (1585)
update public.profiles set preferred_locale = 'de' where id = pg_temp.u(4);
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
-- the owner keeps a late deposit as invoiced
do $$ begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
  perform public.set_setting(pg_temp.u(101), 'sessions.kept_deposit_treatment', '"kept_invoiced"'::jsonb, '');
  perform set_config('request.jwt.claims', '', true);
end $$;

-- ── the person cancels late: the deposit is kept ────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.book(2, 900, '09:00'), 'state'), 'held', 'Bruno holds the 9:00 massage');
do $$ begin perform pg_temp.pay_late('09:00', 2); end $$;
select is((select i.lines -> 0 ->> 'label' from public.invoices i where i.id = (pg_temp.dep('09:00', 2)).invoice_id),
          'Arrhes : Massage', 'in France the deposit line is named Arrhes');
select is(pg_temp.f(pg_temp.cancel(2, 901, (pg_temp.dep('09:00', 2)).booking_id), 'late'), 'true', 'Bruno cancels late');
select is((select format('%s %s %s', d.outcome, d.credit_note_id is null, b.cancelled_side) from public.session_deposits d
             join public.session_bookings b on b.id = d.booking_id where d.id = (pg_temp.dep('09:00', 2)).id),
          'kept_invoiced t person', 'he cancelled: his deposit is kept as the owner chose, nothing credited');

-- ── the business cancels late: the deposit is returned in full ──────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.book(3, 902, '10:30'), 'state'), 'held', 'Clara holds the 10:30');
do $$ begin perform pg_temp.pay_late('10:30', 3); end $$;
select is(pg_temp.f(pg_temp.cancel(1, 903, (pg_temp.dep('10:30', 3)).booking_id), 'side') || ' '
          || pg_temp.f(pg_temp.cancel(1, 903, (pg_temp.dep('10:30', 3)).booking_id), 'late'),
          'business false', 'the owner cancels Clara''s appointment after its deadline: the business cancels, not late');
select is((select format('%s %s %s %s', d.outcome, c.total_cents, c.credit_of_invoice_id = d.invoice_id, b.cancelled_side)
             from public.session_deposits d join public.invoices c on c.id = d.credit_note_id
             join public.session_bookings b on b.id = d.booking_id where d.id = (pg_temp.dep('10:30', 3)).id),
          'returned -1500 t business', 'whatever the deadline and the owner''s choice, her deposit is returned by a credit note');

-- ── the business's sheet on arrhes: the compensation ────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.book(4, 904, '12:00'), 'state'), 'held', 'Dora holds the 12:00');
do $$ begin perform pg_temp.pay_late('12:00', 4); end $$;
select is(pg_temp.offer(5, (pg_temp.dep('12:00', 4)).booking_id), 'ERR DKO09 unknown',
          'a member who does not manage the bookings is not offered the business''s sheet');
select is(pg_temp.offer(2, (pg_temp.dep('09:00', 2)).booking_id), 'ERR DKO09 unknown',
          'nor is a booking that is no longer live');
select is((select format('%s %s %s %s', o ->> 'arrhes', o ->> 'deposit_state', o ->> 'deposit_minor', o ->> 'compensation_minor')
             from (select pg_temp.offer(1, (pg_temp.dep('12:00', 4)).booking_id)::jsonb o) x),
          'true paid 1500 1500', 'the owner is offered a compensation equal to the arrhes');
select is(pg_temp.biz_cancel(1, 905, (pg_temp.dep('12:00', 4)).booking_id, 1600), 'ERR DKO08 compensation',
          'more than the arrhes is refused');
select is((select b.state from public.session_bookings b where b.id = (pg_temp.dep('12:00', 4)).booking_id), 'booked',
          'and a refused compensation cancels nothing');
select is(pg_temp.biz_cancel(2, 906, (pg_temp.dep('09:00', 2)).booking_id, 0), 'ERR DKO09 unknown',
          'a person does not cancel their own booking as the business');
select is(pg_temp.f(pg_temp.biz_cancel(1, 907, (pg_temp.dep('12:00', 4)).booking_id, 1200), 'side'), 'business',
          'the owner cancels Dora''s appointment, the compensation lowered to 12.00');
select is((select format('%s|%s|%s|%s|%s|%s', d.outcome, c.total_cents, i.total_cents, i.credit_of_invoice_id = d.invoice_id,
                         i.lines -> 0 ->> 'label', i.vat_totals -> 0 ->> 'category')
             from public.session_deposits d join public.invoices c on c.id = d.credit_note_id
             join public.invoices i on i.id = d.compensation_invoice_id where d.id = (pg_temp.dep('12:00', 4)).id),
          'returned|-1500|-1200|t|' || public.arrhes_compensation_line_label('Massage', 'de') || '|O',
          'her arrhes are returned and the compensation is credited apart, outside the scope of VAT, in the language of her paper');
select is((select concat_ws(' ', a.lines #>> '{0,commercial,sells}', coalesce(i.lines #>> '{0,commercial,sells}', '-'))
             from public.session_deposits d join public.invoices a on a.id = d.invoice_id
             join public.invoices i on i.id = d.compensation_invoice_id where d.id = (pg_temp.dep('12:00', 4)).id),
          'service -', 'the deposit was for a service, the compensation sells nothing');
select is(pg_temp.biz_cancel(1, 907, (pg_temp.dep('12:00', 4)).booking_id, 1500), 'ERR DKO10',
          'the same request with another amount is another request: refused');
select is(pg_temp.f(pg_temp.biz_cancel(1, 907, (pg_temp.dep('12:00', 4)).booking_id, 1200), 'compensation_invoice_id')
          = (pg_temp.dep('12:00', 4)).compensation_invoice_id::text
          and (select count(*) from public.invoices i where i.credit_of_invoice_id = (pg_temp.dep('12:00', 4)).invoice_id) = 2,
          true, 'replayed, the same request answers the same compensation: exactly one compensation line');

-- ── a booking the person already cancelled is not the business's to cancel ─────────────────────────────────────────
select is(pg_temp.f(pg_temp.book(2, 911, '11:00', 1), 'state'), 'held', 'Bruno holds the 11:00 the next day');
do $$ begin perform pg_temp.pay('11:00', 2, 1); end $$;
select is(pg_temp.f(pg_temp.cancel(2, 912, (pg_temp.dep('11:00', 2, 1)).booking_id), 'late'), 'false', 'Bruno cancels in time');
select is(pg_temp.biz_cancel(1, 913, (pg_temp.dep('11:00', 2, 1)).booking_id, 1500), 'ERR DKO09 unknown',
          'the business cannot cancel it again to give a compensation');
select is(pg_temp.biz_cancel(1, 912, (pg_temp.dep('11:00', 2, 1)).booking_id, 0), 'ERR DKO09 unknown',
          'nor under the person''s own request');
select is((select format('%s %s %s', d.outcome, d.compensation_invoice_id is null,
                         (select count(*) from public.invoices i where i.credit_of_invoice_id = d.invoice_id))
             from public.session_deposits d where d.id = (pg_temp.dep('11:00', 2, 1)).id),
          'returned t 1', 'his deposit is returned once and no compensation exists');

-- ── a country whose catalogue names no arrhes: the deposit returned, nothing more offered ────────────────────────────────────────────
select is(pg_temp.f(pg_temp.book(5, 908, '09:00', 1), 'state'), 'held', 'Eli holds the 9:00 the next day');
do $$ begin perform pg_temp.pay_late('09:00', 5, 1); end $$;
-- a country whose catalogue names no arrhes: the business's country and currency are fixed once it has invoiced, so
-- the row that makes France's deposits arrhes is taken away instead (rolled back with the rest)
delete from public.tax_reference where domain = 'issuing_gate' and country = 'FR' and key = 'appointment_deposit_arrhes';
select is((select format('%s %s', o ->> 'arrhes', o ->> 'compensation_minor')
             from (select pg_temp.offer(1, (pg_temp.dep('09:00', 5, 1)).booking_id)::jsonb o) x),
          'false 0', 'where the country names no arrhes, the sheet offers no compensation');
select is(pg_temp.biz_cancel(1, 909, (pg_temp.dep('09:00', 5, 1)).booking_id, 500), 'ERR DKO08 compensation',
          'and none is issued');
select is(pg_temp.f(pg_temp.biz_cancel(1, 910, (pg_temp.dep('09:00', 5, 1)).booking_id, 0), 'late'), 'false',
          'the business cancels late, asking no compensation');
select is((select format('%s %s', d.outcome, d.compensation_invoice_id is null)
             from public.session_deposits d where d.id = (pg_temp.dep('09:00', 5, 1)).id),
          'returned t', 'the deposit is returned in full, and nothing more');
select is(public.deposit_document_label('Massage', 'fr', false) || '|' || public.deposit_document_label('Massage', 'en', false),
          'Acompte : Massage|Deposit: Massage', 'elsewhere the deposit line keeps each language''s ordinary word');

select * from finish();
rollback;
