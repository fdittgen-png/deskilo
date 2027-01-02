-- SPDX-License-Identifier: AGPL-3.0-or-later
-- "Ready" means the first goal can really be done: for every goal the pieces that can be missing, one after the other,
-- then a yes, and right after the yes the action itself through the function the app uses. Rolled back.
begin;
select plan(57);

create temp table held (name text primary key, value text);
create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001420' || lpad(n::text, 4, '0'))::uuid $$;
create function pg_temp.g(p_name text) returns text language sql as $$ select value from held where name = p_name $$;
create function pg_temp.keep(p_name text, p_value text) returns text language sql as $$
  insert into held values (p_name, p_value) on conflict (name) do update set value = excluded.value returning value $$;
-- the person [p_who] runs [p_sql]: its answer, or the code and the words of its refusal
create function pg_temp.says(p_who int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_who), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := concat_ws(' ', 'refused', sqlstate, sqlerrm, nullif(d, ''));
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
-- what the owner reads about the goal [p_goal] of [p_place]: the state, the missing piece and its step
create function pg_temp.can(p_place text, p_goal text) returns text language sql as $f$
  select pg_temp.says(1, format($q$select concat_ws(' ', a ->> 'state', a ->> 'missing', a ->> 'step')
    from public.setup_goal_ready_v1(%L, %L) a$q$, pg_temp.g(p_place), p_goal)) $f$;
create function pg_temp.day_on(p_days int, p_time time default '10:00') returns timestamptz language sql stable as $$
  select (((now() at time zone 'Europe/Paris')::date + p_days) + p_time) at time zone 'Europe/Paris' $$;
-- a business of the kind [p_kind], made by its owner, with that kind's functions
create function pg_temp.opens(p_kind text) returns text language plpgsql as $f$
declare k public.business_kinds; ws text;
begin
  select * into k from public.business_kinds where code = p_kind;
  k.feature_profile := k.feature_profile || '{"membersDirectory": true, "managedProfiles": true}'
    || case when p_kind = 'association' then '{"subscriptionInvoices": true}'::jsonb else '{}'::jsonb end;
  ws := pg_temp.keep(p_kind, pg_temp.says(1, format('select public.create_workspace_once(%L, %L, ''FR'', ''EUR'', ''Europe/Paris'')::text',
    gen_random_uuid(), 'Goal ' || p_kind)));
  return pg_temp.says(1, format('select public.apply_business_kind_v1(%L, %L, %L, '''', %L, %L, %L)::text', ws, gen_random_uuid(), p_kind,
    k.profile_version, k.profile_digest, k.feature_profile));
end
$f$;
create function pg_temp.person(p_place text, p_name text) returns text language sql as $f$
  select pg_temp.keep(p_name, pg_temp.says(1, format('select public.create_managed_member(%L, %L, ''{}'', 100)::text', pg_temp.g(p_place),
    jsonb_build_object('first_name', p_name, 'last_name', 'Client', 'street', '2 rue du Test', 'city', 'Paris', 'postal_code', '75002', 'country_code', 'FR')))) $f$;
create function pg_temp.service(p_place text, p_name text, p_offer text) returns text language sql as $f$
  select pg_temp.keep(p_name, pg_temp.says(1, format('select public.create_service_v1(%L, %L, %L) ->> ''id''', pg_temp.g(p_place), gen_random_uuid(),
    jsonb_build_object('name', p_name, 'price_cents', 0, 'duration_minutes', 60, 'supply_class', 'general'))));
  update public.services set offered_as = p_offer, usual_capacity = 1, room_kind = 'studio', delivery = 'on_site' where id = pg_temp.g(p_name)::uuid;
  select pg_temp.g(p_name) $f$;
create function pg_temp.practitioner(p_place text, p_name text, p_service text, p_hours boolean) returns text language sql as $f$
  select pg_temp.keep(p_name, pg_temp.says(1, format('select public.session_practitioner_save_v1(%L, null, %L, '''', array[%L]::uuid[], %L)::text',
    pg_temp.g(p_place), p_name, pg_temp.g(p_service),
    case when p_hours then (select jsonb_agg(jsonb_build_object('weekday', d, 'starts', '09:00', 'ends', '18:00', 'available', true)) from generate_series(1, 7) d)
         else '[]'::jsonb end))) $f$;
create function pg_temp.class_on(p_name text, p_days int, p_room text) returns text language sql as $f$
  insert into public.sessions (workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, occupied, capacity, origin, state)
  values (pg_temp.g('studio')::uuid, pg_temp.g('class')::uuid, pg_temp.g('teacher')::uuid, pg_temp.g(p_room)::uuid,
    pg_temp.day_on(p_days), pg_temp.day_on(p_days, '11:00'), tstzrange(pg_temp.day_on(p_days), pg_temp.day_on(p_days, '11:00')), 1, 'single', 'scheduled');
  select pg_temp.keep(p_name, (select id::text from public.sessions where workspace_id = pg_temp.g('studio')::uuid and starts_at = pg_temp.day_on(p_days))) $f$;
create function pg_temp.books(p_class text, p_who text) returns text language sql as $f$
  select pg_temp.says(1, format('select public.book_session_once(%L, %L, %L, %L)::text', pg_temp.g('studio'), gen_random_uuid(), pg_temp.g(p_class), pg_temp.g(p_who))) $f$;
-- what the whole guide of [p_place] says: the state of its first goal, the piece and the step that comes next
create function pg_temp.guide(p_place text) returns text language sql as $f$
  select pg_temp.keep('status', pg_temp.says(1, format('select public.workspace_setup_status(%L)::text', pg_temp.g(p_place))));
  select concat_ws(' ', s #>> '{first_goal,goal}', s #>> '{first_goal,can,state}', s #>> '{first_goal,can,missing}', s #>> '{first_goal,can,step}',
    'next', public.setup_goal_next_step(s)) from (select pg_temp.g('status')::jsonb as s) x $f$;
-- the members of [p_place] may book from now on
create function pg_temp.members_book(p_place text) returns void language sql as $f$
  update public.workspaces set role_permissions = role_permissions || '{"member": ["makeReservations"]}' where id = pg_temp.g(p_place)::uuid $f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'goal' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 2) n;
do $d$ declare k text; begin
  foreach k in array array['studio', 'practice', 'coworking', 'association', 'freelancer'] loop perform pg_temp.opens(k); end loop;
end $d$;

-- ── a class ─────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.can('studio', 'class_booking'), 'missing no_class session_timetable', 'a studio without a class: no class is planned');
do $d$ begin
  perform pg_temp.person('studio', 'Ada'); perform pg_temp.person('studio', 'Ben');
  perform pg_temp.service('studio', 'class', 'class');
  perform pg_temp.practitioner('studio', 'teacher', 'class', true);
  insert into public.session_rooms (workspace_id, name, kind, capacity) values (pg_temp.g('studio')::uuid, 'Room 1', 'studio', 10);
  perform pg_temp.keep('room', (select id::text from public.session_rooms where workspace_id = pg_temp.g('studio')::uuid));
end $d$;
select is(pg_temp.can('studio', 'class_booking'), 'missing no_class session_timetable', 'a service, a teacher and a room are no class yet');
do $d$ begin perform pg_temp.class_on('monday', 3, 'room'); end $d$;
select is(pg_temp.can('studio', 'class_booking'), 'missing members_may_not_book member_rights', 'a class, and nobody of the members may book it');
select pg_temp.members_book('studio');
select is(pg_temp.can('studio', 'class_booking'), 'ready', 'a class with a free place, a teacher and a room: ready');
select matches(pg_temp.books('monday', 'Ada'), '"?booked|[0-9a-f-]{36}', 'after ready the class is booked');
select is(pg_temp.can('studio', 'class_booking'), 'missing class_full session_timetable',
  'a studio whose only class is full is not ready, and the answer says so');
update public.sessions set capacity = 2 where id = pg_temp.g('monday')::uuid;
select is(pg_temp.can('studio', 'class_booking'), 'ready', 'one more place: ready');
select doesnt_match(pg_temp.books('monday', 'Ben'), 'refused', 'and the second person is booked');
update public.sessions set capacity = 5 where id = pg_temp.g('monday')::uuid;
update public.session_practitioners set retired_at = now() where id = pg_temp.g('teacher')::uuid;
select is(pg_temp.can('studio', 'class_booking'), 'missing no_teacher session_practitioners', 'the teacher has left: no teacher');
update public.session_practitioners set retired_at = null where id = pg_temp.g('teacher')::uuid;
update public.session_rooms set retired_at = now() where id = pg_temp.g('room')::uuid;
select is(pg_temp.can('studio', 'class_booking'), 'missing no_room session_rooms', 'the room is gone: no room');
update public.services set delivery = 'online' where id = pg_temp.g('class')::uuid;
select is(pg_temp.can('studio', 'class_booking'), 'ready', 'a class given online needs no room');
update public.services set delivery = 'on_site' where id = pg_temp.g('class')::uuid;
do $d$ begin perform pg_temp.class_on('tuesday', 4, 'room'); end $d$;
update public.sessions set capacity = 2 where id = pg_temp.g('monday')::uuid;
select is(pg_temp.can('studio', 'class_booking'), 'missing no_room session_rooms', 'one class is full, the other lacks a room: the one that is furthest answers');
update public.session_rooms set retired_at = null where id = pg_temp.g('room')::uuid;
update public.sessions set state = 'cancelled' where id = pg_temp.g('tuesday')::uuid;
select is(pg_temp.can('studio', 'class_booking'), 'missing class_full session_timetable', 'a cancelled class does not count');
update public.sessions set capacity = 5 where id = pg_temp.g('monday')::uuid;
update public.services set session_opens_days = 1 where id = pg_temp.g('class')::uuid;
select is(pg_temp.can('studio', 'class_booking'), 'missing no_class session_timetable', 'a class nobody may book yet does not count');
select matches(pg_temp.books('monday', 'Ada'), 'refused', 'and the booking says the same');
update public.services set session_opens_days = null where id = pg_temp.g('class')::uuid;

-- ── an appointment ──────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.can('practice', 'appointment'), 'missing no_service session_services', 'a practice without a service');
do $d$ begin perform pg_temp.service('practice', 'visit', 'appointment'); end $d$;
select is(pg_temp.can('practice', 'appointment'), 'missing nobody_offers session_practitioners', 'nobody offers the service');
do $d$ begin perform pg_temp.practitioner('practice', 'doctor', 'visit', false); end $d$;
select is(pg_temp.can('practice', 'appointment'), 'missing no_hours session_practitioners', 'whoever offers it has no hours');
delete from public.session_practitioner_services where practitioner_id = pg_temp.g('doctor')::uuid;
do $d$ begin perform pg_temp.practitioner('practice', 'nurse', 'visit', true); end $d$;
select is(pg_temp.can('practice', 'appointment'), 'missing no_room session_rooms', 'no room of the kind the service is given in');
insert into public.session_rooms (workspace_id, name, kind, capacity) values (pg_temp.g('practice')::uuid, 'Room 1', 'studio', 2);
select is(pg_temp.can('practice', 'appointment'), 'missing members_may_not_book member_rights', 'a free time, and nobody of the members may book it');
select pg_temp.members_book('practice');
select is(pg_temp.can('practice', 'appointment'), 'ready', 'a service, a person with hours and a room: ready');
insert into public.closure_days (workspace_id, day)
select pg_temp.g('practice')::uuid, (pg_temp.day_on(n) at time zone 'Europe/Paris')::date from generate_series(-1, 3) n;
update public.services set session_opens_days = 1 where id = pg_temp.g('visit')::uuid;
select is(pg_temp.can('practice', 'appointment'), 'missing nothing_free session_practitioners', 'closed as far ahead as people may book: nothing is free');
delete from public.closure_days where workspace_id = pg_temp.g('practice')::uuid;
update public.services set session_opens_days = null where id = pg_temp.g('visit')::uuid;
select is(pg_temp.can('practice', 'appointment'), 'ready', 'open again: ready');
select doesnt_match(pg_temp.says(1, format('select public.appointment_book_for_client_v1(%L, %L, %L, %L, %L, null, %L)::text', pg_temp.g('practice'),
    gen_random_uuid(), pg_temp.g('visit'), f ->> 'practitioner_id', f ->> 'starts_at', '{"first_name": "Ada", "last_name": "Client"}'::jsonb)),
  'refused', 'after ready the first free time is booked')
  from jsonb_array_elements(public.session_next_free_times(pg_temp.g('practice')::uuid, pg_temp.g('visit')::uuid, null, now(), 1)) f;

-- ── a place ─────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.can('coworking', 'place_booking'), 'missing no_place places', 'a coworking space without a place');
do $d$ declare ws uuid := pg_temp.g('coworking')::uuid; l uuid; o uuid; d uuid; s uuid; begin
  insert into public.levels (workspace_id, name) values (ws, 'Ground floor') returning id into l;
  insert into public.offices (workspace_id, level_id, name, x, y, w, h) values (ws, l, 'Office 1', 0, 0, 10, 10) returning id into o;
  insert into public.desks (workspace_id, office_id, x, y, w, h) values (ws, o, 1, 1, 4, 2) returning id into d;
  insert into public.seats (workspace_id, desk_id, x, y) values (ws, d, 1, 1) returning id into s;
  perform pg_temp.keep('seat', s::text);
end $d$;
select is(pg_temp.can('coworking', 'place_booking'), 'missing members_may_not_book member_rights', 'a place, and nobody of the members may book it');
select pg_temp.members_book('coworking');
select is(pg_temp.can('coworking', 'place_booking'), 'ready', 'a place, the usual opening days and the usual fees: ready');
update public.seats set blocked_from = now() - interval '1 day', blocked_to = null where id = pg_temp.g('seat')::uuid;
select is(pg_temp.can('coworking', 'place_booking'), 'missing no_place places', 'the only place is blocked: no place');
update public.seats set blocked_from = null where id = pg_temp.g('seat')::uuid;
insert into public.closure_days (workspace_id, day)
select pg_temp.g('coworking')::uuid, (pg_temp.day_on(n) at time zone 'Europe/Paris')::date from generate_series(-1, 5) n;
update public.workspaces set booking_rules = booking_rules || '{"advance_horizon_days": 3}' where id = pg_temp.g('coworking')::uuid;
select is(pg_temp.can('coworking', 'place_booking'), 'missing no_open_day hours', 'closed as far ahead as people may book: no opening day');
update public.workspaces set booking_rules = booking_rules || '{"advance_horizon_days": 30}' where id = pg_temp.g('coworking')::uuid;
select is(pg_temp.can('coworking', 'place_booking'), 'ready', 'the next open day counts, however many closed ones come before it');
delete from public.closure_days where workspace_id = pg_temp.g('coworking')::uuid;
update public.fee_bands set fee_cents = 0, overage_fee_cents = 0 where workspace_id = pg_temp.g('coworking')::uuid;
update public.workspaces set feature_flags = feature_flags || '{"moneyTab": true}' where id = pg_temp.g('coworking')::uuid;
select is(pg_temp.can('coworking', 'place_booking'), 'missing no_price pricing', 'the business charges and has no price');
update public.fee_bands set fee_cents = 10000 where workspace_id = pg_temp.g('coworking')::uuid;
select is(pg_temp.can('coworking', 'place_booking'), 'ready', 'a price: ready');
select doesnt_match(pg_temp.says(1, format('select public.create_reservation_once(%L, %L, p_seat_id => %L, p_starts_at => %L, p_ends_at => %L)::text',
    gen_random_uuid(), pg_temp.g('coworking'), pg_temp.g('seat'), pg_temp.day_on(n), pg_temp.day_on(n, '12:00'))), 'refused', 'after ready the place is booked')
  from (select case extract(isodow from now() at time zone 'Europe/Paris')::int when 5 then 3 when 6 then 2 else 1 end as n) x;
select is(pg_temp.can('coworking', 'place_booking'), 'ready', 'one booking does not take the place for good');

-- ── a membership fee ────────────────────────────────────────────────────────────────────────────────────
update public.fee_bands set fee_cents = 0 where workspace_id = pg_temp.g('association')::uuid;
select is(pg_temp.can('association', 'membership_fee'), 'missing no_fee pricing', 'an association without a fee');
do $d$ begin perform pg_temp.says(1, format('select coalesce(public.replace_fee_bands(%L, %L)::text, '''')', pg_temp.g('association'),
  '[{"from_pct": 0, "to_pct": 100, "fee_cents": 1000, "overage_fee_cents": 0}]'::jsonb)); end $d$;
select is(pg_temp.can('association', 'membership_fee'), 'missing nobody_on_fee invite', 'nobody but the owner: nobody is on the fee');
do $d$ begin perform pg_temp.person('association', 'Mia'); end $d$;
select is(pg_temp.can('association', 'membership_fee'), 'missing no_identity legal_identity', 'the invoice of the fee needs the address');
update public.workspaces set street = '1 rue du Test', city = 'Paris', postal_code = '75001', legal_id = '30326504500017' where id = pg_temp.g('association')::uuid;
select is(pg_temp.can('association', 'membership_fee'), 'missing no_vat legal_identity', 'and the answer about VAT');
update public.workspaces set vat_regime = 'not_subject', vat_regime_confirmed_at = now() where id = pg_temp.g('association')::uuid;
select is(pg_temp.can('association', 'membership_fee'), 'ready', 'a fee, a member on it and the details: ready');
do $d$ begin perform pg_temp.keep('fee invoice', pg_temp.says(1, format('select public.request_invoice_issue_v1(%L, %L, to_char(now() at time zone ''Europe/Paris'', ''YYYY-MM''), %L)::text',
  pg_temp.g('association'), pg_temp.g('Mia'), gen_random_uuid()))); end $d$;
select ok(exists (select 1 from public.invoices i cross join lateral jsonb_array_elements(i.lines) l
                   where i.workspace_id = pg_temp.g('association')::uuid and l ->> 'kind' = 'subscription'), 'after ready the fee is invoiced: ' || pg_temp.g('fee invoice'));

-- ── an invoice ──────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.can('freelancer', 'invoice'), 'missing no_identity legal_identity', 'a freelancer without an address');
update public.workspaces set street = '1 rue du Test', city = 'Paris', postal_code = '75001', legal_id = '30326504500017', vat_id = 'FR40303265045'
 where id = pg_temp.g('freelancer')::uuid;
select is(pg_temp.can('freelancer', 'invoice'), 'missing no_vat legal_identity', 'the question about VAT is not answered');
update public.workspaces set vat_regime = 'not_subject', vat_regime_confirmed_at = now() where id = pg_temp.g('freelancer')::uuid;
select is(pg_temp.can('freelancer', 'invoice'), 'missing no_customer', 'nobody to invoice: no step of the setup enters a customer');
do $d$ begin perform pg_temp.keep('buyer', pg_temp.says(1, format('select public.billing_customer_create_v1(%L, %L)::text', pg_temp.g('freelancer'),
  '{"first_name": "Ada", "last_name": "Client", "street": "2 rue du Test", "city": "Paris", "postal_code": "75002", "country_code": "FR"}'::jsonb))); end $d$;
select is(pg_temp.can('freelancer', 'invoice'), 'ready', 'a customer: ready');
with b as (insert into public.sample_data_batches (workspace_id, request_id) values (pg_temp.g('freelancer')::uuid, gen_random_uuid()) returning id)
insert into public.sample_data_records (batch_id, workspace_id, table_name, record_id)
select b.id, pg_temp.g('freelancer')::uuid, 'members', pg_temp.g('buyer')::uuid from b;
select is(pg_temp.can('freelancer', 'invoice'), 'missing no_customer', 'a sample customer is none');
delete from public.sample_data_records where record_id = pg_temp.g('buyer')::uuid;
do $d$ declare d jsonb; begin
  perform pg_temp.service('freelancer', 'work', null);
  d := pg_temp.says(1, format('select public.save_standalone_invoice_draft_v1(%L, null, null, %L, %L, %L, '''', '''', %L)::text', pg_temp.g('freelancer'), pg_temp.g('buyer'),
    (now() at time zone 'Europe/Paris')::date, (now() at time zone 'Europe/Paris')::date + 30, jsonb_build_array(jsonb_build_object('description', 'Work', 'quantity', '1',
      'unit_price', '60', 'basis', 'gross', 'supply', 'general', 'base_quantity', '1', 'unit', '{"code": "piece", "label": "pc", "un_ece_code": "H87"}'::jsonb))))::jsonb;
  perform pg_temp.keep('invoice', pg_temp.says(1, format('select public.issue_standalone_invoice_v1(%L, %L, %L, %L) ->> ''invoice_id''',
    pg_temp.g('freelancer'), d ->> 'draft_id', d ->> 'revision', gen_random_uuid())));
end $d$;
select ok(exists (select 1 from public.invoices i where i.id::text = pg_temp.g('invoice')), 'after ready the invoice is issued: ' || pg_temp.g('invoice'));

-- ── the guide, the step that comes next, and the list of the pieces ─────────────────────────────────────
delete from public.session_notices where workspace_id = pg_temp.g('studio')::uuid;
delete from public.session_bookings where workspace_id = pg_temp.g('studio')::uuid;
update public.session_rooms set retired_at = now() where id = pg_temp.g('room')::uuid;
select is(pg_temp.guide('studio'), 'class_booking missing no_room session_rooms next session_rooms',
  'the guide carries the answer, and the step that repairs it comes before the order of the goal');
select ok(not (pg_temp.g('status')::jsonb -> 'first_goal' -> 'can' ? 'goal'), 'the answer in the guide does not name the goal twice');
select is((select count(*)::int from jsonb_each_text(public.setup_goal_missing_steps()) m
            where m.value is not null and not exists (select 1 from jsonb_array_elements(public.setup_step_catalogue()) c where c ->> 'id' = m.value)),
  0, 'every step a missing piece names is a step of the setup');

-- ── who may ask, and a check that fails ─────────────────────────────────────────────────────────────────
select is((select count(*) || ' ' || string_agg(distinct left(pg_temp.says(2, format('select public.setup_goal_ready_v1(%L, %L)::text', pg_temp.g('studio'), goal)), 13), ', ')
             from unnest(array['class_booking', 'appointment', 'place_booking', 'membership_fee', 'invoice', 'quote', 'time']) goal), '7 refused DKN01',
  'somebody else''s business is not read, whichever of the seven goals is asked for');
select matches(pg_temp.can('studio', 'fly'), 'refused DKG11 .*unknown', 'a goal that does not exist is refused');
select matches(pg_temp.can('freelancer', 'place_booking'), 'refused DKG11 .*switched_off', 'so is a goal whose function is off');
create or replace function public.session_booking_rules(p_workspace_id uuid, p_service_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $f$ begin raise exception 'broken'; end $f$;
select is(pg_temp.can('studio', 'class_booking'), 'unknown', 'a check that fails is unknown, not missing and not ready');
-- a refusal inside the check is no refusal of the reader, who has been judged before
create or replace function public.session_booking_rules(p_workspace_id uuid, p_service_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $f$ begin raise exception 'not you' using errcode = 'DKN01'; end $f$;
select is(pg_temp.guide('studio'), 'class_booking unknown next', 'a refusal inside the check does not take the guide away');
select is(pg_temp.guide('studio') || ' ' || (jsonb_array_length(pg_temp.g('status')::jsonb -> 'steps') > 20), 'class_booking unknown next true',
  'and the rest of the guide goes on');

-- ── once the goal has happened, nothing is checked any more ─────────────────────────────────────────────
create or replace function public.setup_goal_ready(p_workspace_id uuid, p_goal text) returns jsonb
language plpgsql stable security definer set search_path = public as $f$ begin raise exception 'the check was asked'; end $f$;
select matches(pg_temp.says(1, format('select public.workspace_setup_status(%L)::text', pg_temp.g('studio'))), 'the check was asked',
  'a goal that has not happened is checked');
select is(pg_temp.guide('freelancer') || ' ' || (pg_temp.g('status')::jsonb -> 'first_goal' -> 'reached') || ' '
    || (pg_temp.g('status')::jsonb -> 'first_goal' -> 'can'), 'invoice next true null',
  'a goal that has happened is not checked: its answer is null');

select * from finish();
rollback;
