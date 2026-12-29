-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The answers a person books a place, a class, an appointment or a room by: each noted name is there, of its kind, empty or
-- missing only where the notes say so. The notes are contracts/consumer/answers/bookings.json; they stand in the block below,
-- which the tool writes. Each case is asked as the person the app asks it as, on a small business that is rolled back.
begin;
select plan(30);

-- answers: written by dart run tool/consumer_answers.dart --write, from here
create temp table answer_notes (notes jsonb) on commit drop;
insert into answer_notes values ($notes${
"book_appointment_once": {"cases":["held for a deposit","without a deposit"],"paths":{"(answer)":"object","booking_id":"text","cancel_deadline":"text","deposit":{"kind":"object","missing":["without a deposit"]},"deposit.amount_minor":"number","deposit.currency":"text","deposit.invoice_id":"text","deposit.number":"text","ends_at":"text","held_until":{"kind":"text","missing":["without a deposit"]},"practitioner_id":"text","replayed":"flag","session_id":"text","starts_at":"text","state":"text"},"not_seen":["late","waiting_position"]},
"book_session_once": {"cases":["booked","asked again","waiting"],"paths":{"(answer)":"object","booking_id":"text","cancel_deadline":{"kind":"text","empty":["waiting"]},"replayed":"flag","state":"text","waiting_position":{"kind":"number","empty":["asked again","booked"]}},"not_seen":["deposit","deposit.amount_minor","deposit.currency","deposit.invoice_id","deposit.number","held_until","late"]},
"booking_prices": {"cases":["bookings with a price"],"paths":{"(answer)":{"kind":"list","least":{"bookings with a price":2}},"[]":"object","[].amount_cents":{"kind":"number","empty":["bookings with a price"]},"[].currency":{"kind":"text","empty":["bookings with a price"]},"[].kind":"text","[].reservation_id":"text"}},
"cancel_session_booking": {"cases":["a place in a class","an appointment with a paid deposit"],"paths":{"(answer)":"object","booking_id":"text","late":"flag","replayed":"flag","state":"text"},"not_seen":["cancel_deadline","deposit","deposit.amount_minor","deposit.currency","deposit.invoice_id","deposit.number","held_until","waiting_position"]},
"class_feed_v1": {"cases":["booked classes","classes of the business","no business"],"paths":{"(answer)":"object","configure":"flag","enabled":"flag","items":{"kind":"list","least":{"booked classes":2,"classes of the business":2}},"items[]":"object","items[].audience":{"kind":"text","empty":["booked classes"]},"items[].booking":{"kind":"text","empty":["classes of the business"]},"items[].capacity":"number","items[].currency":{"kind":"text","empty":["booked classes","classes of the business"]},"items[].deadline":{"kind":"text","empty":["classes of the business"]},"items[].end":"text","items[].id":"text","items[].leaders":{"kind":"list","least":{"classes of the business":1}},"items[].leaders[]":"object","items[].leaders[].name":"text","items[].leaders[].practitioner_id":"text","items[].leaders[].role":"text","items[].left":"number","items[].level":{"kind":"text","empty":["booked classes","classes of the business"]},"items[].name":"text","items[].practitioner":{"kind":"text","empty":["booked classes"]},"items[].price":{"kind":"number","empty":["booked classes","classes of the business"]},"items[].public":"flag","items[].service":"text","items[].service_id":"text","items[].start":"text","items[].state":{"kind":"text","empty":["classes of the business"]},"items[].teacher":{"kind":"text","empty":["booked classes"]},"items[].time_zone":"text","items[].workspace":"text","teachers":{"kind":"list","elements":"not known"}},"not_seen":["teachers[].enabled","teachers[].id","teachers[].name","teachers[].workspace"]},
"convert_to_series": {"cases":["one booking made weekly"],"paths":{"(answer)":"object","booked":{"kind":"list","least":{"one booking made weekly":2}},"booked[]":"text","series_id":"text","skipped":{"kind":"list","least":{"one booking made weekly":2}},"skipped[]":"text"}},
"create_series": {"cases":["three weeks of five"],"paths":{"(answer)":"object","booked":{"kind":"list","least":{"three weeks of five":2}},"booked[]":"text","series_id":"text","skipped":{"kind":"list","least":{"three weeks of five":2}},"skipped[]":"text"}},
"my_reservations_page_v1": {"cases":["three bookings","no booking","more on the next page"],"paths":{"(answer)":"object","has_more":"flag","items":{"kind":"list","least":{"more on the next page":2,"three bookings":2}},"items[]":"object","items[].checked_in_at":{"kind":"text","empty":["more on the next page","three bookings"]},"items[].checked_out_at":{"kind":"text","empty":["more on the next page","three bookings"]},"items[].ends_at":"text","items[].id":"text","items[].place_id":"text","items[].place_kind":"text","items[].place_label":"text","items[].rented":"flag","items[].starts_at":"text","items[].status":"text","items[].workspace_id":"text","items[].workspace_name":"text","next":{"kind":"object","empty":["no booking","three bookings"]},"next.after_id":"text","next.after_start":"text","schema_version":"number"}},
"my_sessions_page_v1": {"cases":["booked, waiting and held","one waited for","no class","the place that came free","more on the next page"],"paths":{"(answer)":"object","has_more":"flag","items":{"kind":"list","least":{"booked, waiting and held":2,"more on the next page":2,"one waited for":2,"the place that came free":2}},"items[]":"object","items[].can_check_in":"flag","items[].cancel_deadline":{"kind":"text","empty":["more on the next page","one waited for"]},"items[].ends_at":"text","items[].id":"text","items[].leaders":{"kind":"list","least":{"more on the next page":1,"one waited for":1,"the place that came free":1}},"items[].leaders[]":"object","items[].leaders[].name":"text","items[].leaders[].practitioner_id":"text","items[].leaders[].role":"text","items[].member_id":"text","items[].offered_until":{"kind":"text","empty":["booked, waiting and held","more on the next page","one waited for","the place that came free"]},"items[].origin":"text","items[].practitioner_name":"text","items[].room_name":"text","items[].service_id":"text","items[].service_name":"text","items[].session_id":"text","items[].starts_at":"text","items[].state":"text","items[].waiting_position":{"kind":"number","empty":["booked, waiting and held","more on the next page","one waited for","the place that came free"]},"items[].workspace_id":"text","items[].workspace_name":"text","next":{"kind":"object","empty":["booked, waiting and held","no class","one waited for","the place that came free"]},"next.after_id":"text","next.after_start":"text","schema_version":"number"}},
"preview_series": {"cases":["three weeks of five","all taken"],"paths":{"(answer)":"object","booked":{"kind":"list","least":{"three weeks of five":2}},"booked[]":"text","skipped":{"kind":"list","least":{"all taken":2,"three weeks of five":2}},"skipped[]":"text"}},
"reservation_request_outcome": {"cases":["booked","never heard of"],"paths":{"(answer)":"object","reservation_id":{"kind":"text","missing":["never heard of"]},"reservation_status":{"kind":"text","missing":["never heard of"]},"retention_days":"number","status":"text"}},
"reserve_session_room_once": {"cases":["a room for an hour"],"paths":{"(answer)":"object","ends_at":"text","reservation_id":"text","starts_at":"text","state":"text"},"not_seen":["late_charge","sessions_left"]},
"session_free_times_v1": {"cases":["a day with free times","nobody is there"],"paths":{"(answer)":{"kind":"list","least":{"a day with free times":2}},"[]":"object","[].ends_at":"text","[].practitioner_id":"text","[].starts_at":"text"}},
"session_places_v1": {"cases":["nobody booked","two classes, one waited for"],"paths":{"(answer)":{"kind":"list","least":{"nobody booked":2,"two classes, one waited for":2}},"[]":"object","[].session_id":"text","[].taken":"number","[].waiting":"number"}}
}$notes$);
-- What the notes are held by: written into each file of answers, the same text in all of them.
-- Ids that read as numbers, so that a case can name a person or a thing.
create function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select ('00000000-0000-4000-8000-00005622' || lpad(n::text, 4, '0'))::uuid
$f$;

-- One French business u(101) with p_flags switched on: u(1) owns it (member u(201)), u(2) and u(3) are its members u(202) and
-- u(203), u(4) belongs to no business. Each area adds what its own cases need.
create function pg_temp.a_business(p_flags jsonb) returns void language plpgsql as $f$
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'person' || n || '@answers.test',
         '', now(), now(), now() from generate_series(1, 4) n;
  update public.profiles p set email = (select u.email from auth.users u where u.id = p.id), display_name = 'Person', company = 'Company', street = 'Street 1', postal_code = '75001', city = 'Paris',
         country_code = 'FR', legal_id = '12345678900012' where p.id in (select pg_temp.u(n) from generate_series(1, 4) n);
  insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, vat_regime, vat_id,
                                 legal_id, street, city, postal_code, address)
  values (pg_temp.u(101), 'Answers', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), p_flags, 'vat_registered', 'FR40303265045',
          '30326504500014', 'Street 2', 'Paris', '75001', 'Street 2, 75001 Paris');
  insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
         (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
         (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '2026-01-01');
end
$f$;

-- A floor in that business: the level u(801) with the room u(811), its desk u(821) and the seats u(831) and u(832). It is open
-- at every hour of every day.
create function pg_temp.a_floor() returns void language sql as $f$
  update public.workspaces set booking_rules = '{"simultaneous_reservations": 2, "open_weekdays": [1,2,3,4,5,6,7], "granularity": "flexible",
    "work_start_minutes": 0, "work_end_minutes": 1440, "min_duration_minutes": 1}' where id = pg_temp.u(101);
  insert into public.levels (id, workspace_id, name) values (pg_temp.u(801), pg_temp.u(101), 'Floor');
  insert into public.offices (id, workspace_id, level_id, name, bookable_as_whole, x, y, w, h)
  values (pg_temp.u(811), pg_temp.u(101), pg_temp.u(801), 'Room', true, 0, 0, 10, 10);
  insert into public.desks (id, workspace_id, office_id, name, x, y, w, h)
  values (pg_temp.u(821), pg_temp.u(101), pg_temp.u(811), 'Desk', 1, 1, 4, 2);
  insert into public.seats (id, workspace_id, desk_id, name, x, y)
  values (pg_temp.u(831), pg_temp.u(101), pg_temp.u(821), 'A1', 1, 1), (pg_temp.u(832), pg_temp.u(101), pg_temp.u(821), 'A2', 2, 1)
$f$;

-- A studio in that business: the class u(301) with two places, on the timetable u(701) from p_day on, once a week at p_at; the
-- free class u(302) an hour later, whose teacher u(503) is not named in public; the appointment u(303) with a deposit, every day; the rooms u(401) and u(402); the
-- teachers u(501), there on every day, and u(502), who helps.
create function pg_temp.a_studio(p_day date, p_at time) returns void language plpgsql as $f$
begin
  update public.workspaces set role_permissions = '{"member": ["makeReservations"]}', vat_regime_confirmed_at = now()
   where id = pg_temp.u(101);
  delete from public.validation_policies where workspace_id = pg_temp.u(101);
  insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
  values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
  insert into public.services (id, workspace_id, name, price_cents, vat_rate_id, duration_minutes, offered_as, usual_capacity, room_kind,
                               delivery, session_opens_days, session_step_minutes, session_deposit_percent, level) values
    (pg_temp.u(301), pg_temp.u(101), 'Class', 2000, pg_temp.u(301), 60, 'class', 2, 'yoga', 'on_site', 40, null, null, 'Beginners'),
    (pg_temp.u(302), pg_temp.u(101), 'Open class', 0, pg_temp.u(301), 60, 'class', 12, 'yoga', 'on_site', 40, null, null, null),
    (pg_temp.u(303), pg_temp.u(101), 'Massage', 6000, pg_temp.u(301), 60, 'appointment', 1, 'treatment', 'on_site', 40, 30, 25, null);
  -- each member has a pass of ten classes
  insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, category_ids, price_minor, currency)
  values (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Ten classes', 10, 180, '{}', 16000, 'EUR');
  insert into public.session_entitlements (id, workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until, state,
                                           source_kind, granted_by_member_id, grant_reason)
  select pg_temp.u(950 + n), pg_temp.u(101), pg_temp.u(200 + n), pg_temp.u(901), jsonb_build_object('kind', 'session_pass',
         'name', 'Ten classes', 'sessions', 10, 'quota_period', null, 'quota', null, 'validity_days', 180, 'category_ids', '[]'::jsonb),
         10, public.workspace_today(pg_temp.u(101)) - 1, public.workspace_today(pg_temp.u(101)) + 90, 'active', 'grant', pg_temp.u(201), 'welcome'
    from generate_series(1, 3) n;
  insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
    (pg_temp.u(401), pg_temp.u(101), 'Studio', 'yoga', 12), (pg_temp.u(402), pg_temp.u(101), 'Cabin', 'treatment', 1);
  insert into public.session_practitioners (id, workspace_id, display_name, member_id, public_consent) values
    (pg_temp.u(501), pg_temp.u(101), 'Teacher', pg_temp.u(201), true), (pg_temp.u(502), pg_temp.u(101), 'Second teacher', null, true),
    (pg_temp.u(503), pg_temp.u(101), 'Unnamed teacher', null, false);
  update public.session_practitioners set public_consent = true where id = pg_temp.u(501);
  insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
  select pg_temp.u(101), pg_temp.u(p), pg_temp.u(s) from generate_series(501, 503) p, generate_series(301, 303) s;
  insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, starts, ends, available)
  select pg_temp.u(101), pg_temp.u(501), d, '08:00', '20:00', true from generate_series(1, 7) d;
  insert into public.session_timetable_entries (id, workspace_id, service_id, practitioner_id, room_id, weekday, starts_local,
                                                duration_minutes, capacity, valid_from)
  select pg_temp.u(e), pg_temp.u(101), pg_temp.u(s), pg_temp.u(p), pg_temp.u(401), extract(isodow from p_day)::int, t, 60, c, p_day
    from (values (701, 301, 501, p_at, 2), (702, 302, 503, p_at + interval '1 hour', 12)) v(e, s, p, t, c);
  perform public.session_generate(pg_temp.u(e), p_day + 30) from generate_series(701, 702) e;
  insert into public.session_leaders (workspace_id, session_id, practitioner_id, role, position)
  select workspace_id, id, pg_temp.u(502), 'organiser', 1 from public.sessions where entry_id = pg_temp.u(701);
end
$f$;

-- Runs one statement as the person p_user and gives its first value: what a case needs done before it asks.
create function pg_temp.act(p_user uuid, p_sql text) returns text language plpgsql as $f$
declare
  v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  set local role authenticated;
  execute p_sql into v;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;

create temp table answers_asked (function text, name text, answer jsonb, refused text) on commit drop;

-- Asks public.<call> as the person p_user, signed in as the app is, and keeps what came under the name of the case.
create function pg_temp.ask(p_name text, p_user uuid, p_call text) returns jsonb language plpgsql as $f$
declare
  v_function text := split_part(p_call, '(', 1);
  v_answer jsonb;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  set local role authenticated;
  if (select bool_or(p.proretset) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = v_function) then
    execute 'select coalesce(jsonb_agg(to_jsonb(r)), ''[]'') from public.' || p_call || ' r' into v_answer;
  else
    execute 'select to_jsonb(public.' || p_call || ')' into v_answer;
  end if;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  insert into answers_asked values (v_function, p_name, v_answer, null);
  -- Printed only for the tool that takes the notes; what stands here was made up by the test.
  if current_setting('deskilo.answers_show', true) = 'on' then
    raise notice 'ANSWER|%', jsonb_build_object('function', v_function, 'case', p_name, 'answer', v_answer);
  end if;
  return v_answer;
exception when others then
  reset role;
  insert into answers_asked values (v_function, p_name, null, sqlstate || ' ' || sqlerrm);
  if current_setting('deskilo.answers_show', true) = 'on' then
    raise notice 'REFUSED|% "%": % %', v_function, p_name, sqlstate, sqlerrm;
  end if;
  return null;
end
$f$;

-- What p_value at p_path does not keep of p_notes in the case p_name, one line each. p_at is the path with the number of
-- each element, so that one element of a list is found on its own. A name that is not noted is passed over.
create function pg_temp.answer_differs(p_notes jsonb, p_name text, p_path text, p_at text, p_value jsonb)
returns setof text language plpgsql as $f$
declare
  v_note jsonb := p_notes -> p_path;
  v_kind text := case jsonb_typeof(v_note) when 'string' then v_note #>> '{}' else v_note ->> 'kind' end;
  v_is text := case coalesce(jsonb_typeof(p_value), 'null') when 'string' then 'text' when 'boolean' then 'flag'
                 when 'array' then 'list' when 'null' then 'empty' else jsonb_typeof(p_value) end;
  v_below text := case p_path when '(answer)' then '' else p_path || '.' end;
  v_at text := case p_at when '(answer)' then '' else p_at || '.' end;
  v_name text;
  v_least int;
begin
  if v_note is null then return; end if;
  if v_is = 'empty' then
    if not coalesce(v_note -> 'empty' ? p_name, false) then
      return next format('%s: noted %s, came empty', p_at, v_kind);
    end if;
    return;
  end if;
  if v_kind not in (v_is, 'not known', 'several kinds') then
    return next format('%s: noted %s, came %s', p_at, v_kind, v_is);
    return;
  end if;
  if v_is = 'list' then
    v_least := coalesce((v_note -> 'least' ->> p_name)::int, 0);
    if jsonb_array_length(p_value) < v_least then
      return next format('%s: noted at least %s elements, came %s', p_at, v_least, jsonb_array_length(p_value));
    end if;
    return query select d from jsonb_array_elements(p_value) with ordinality e(value, n),
      pg_temp.answer_differs(p_notes, p_name, case p_path when '(answer)' then '' else p_path end || '[]',
                             case p_at when '(answer)' then '' else p_at end || '[' || n || ']', e.value) d;
  elsif v_is = 'object' then
    if p_notes ? (v_below || '*') then
      return query select d from jsonb_each(p_value) e,
        pg_temp.answer_differs(p_notes, p_name, v_below || '*', v_at || e.key, e.value) d;
    end if;
    for v_name in
      select substr(k, length(v_below) + 1) from jsonb_object_keys(p_notes) k
       where starts_with(k, v_below) and substr(k, length(v_below) + 1) !~ '[.*]|\[\]' and k <> '(answer)'
    loop
      if p_value ? v_name then
        return query select pg_temp.answer_differs(p_notes, p_name, v_below || v_name, v_at || v_name, p_value -> v_name);
      elsif not coalesce(p_notes -> (v_below || v_name) -> 'missing' ? p_name, false) then
        return next format('%s: noted, came without it', v_at || v_name);
      end if;
    end loop;
  end if;
end
$f$;

-- One test for each case of each noted function.
create function pg_temp.answers_hold() returns setof text language plpgsql as $f$
declare
  v record;
begin
  for v in
    select f.key as function, c.name, a.answer, a.refused, a.function is not null as asked, f.value -> 'paths' as paths
      from answer_notes cross join jsonb_each(notes) f
           cross join jsonb_array_elements_text(f.value -> 'cases') with ordinality c(name, n)
      left join answers_asked a on a.function = f.key and a.name = c.name
     order by f.key collate "C", c.n
  loop
    return next extensions.is(
      case when not v.asked then 'was not asked' when v.refused is not null then 'refused: ' || v.refused
           else (select string_agg(d, '; ') from pg_temp.answer_differs(v.paths, v.name, '(answer)', '(answer)', v.answer) d) end,
      null, format('%s, "%s": every noted name is there, of its kind', v.function, v.name));
  end loop;
end
$f$;
-- answers: to here

do $seed$
begin
  perform pg_temp.a_business('{"invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "services": true,
    "sessions": true, "sessionPasses": true, "sessionAppointments": true, "sessionRoomReservations": true, "classCalendar": true, "configurableSettings": true}');
  perform pg_temp.a_studio(public.workspace_today(pg_temp.u(101)) + 3, '10:00');
  perform pg_temp.a_floor();
end
$seed$;

-- ── places in a coworking space ────────────────────────────────────
do $cases$
declare
  -- a Monday at nine, two weeks from now
  v_day timestamptz := (date_trunc('week', public.workspace_today(pg_temp.u(101))::timestamp) + interval '14 days 9 hours') at time zone 'Europe/Paris';
  v_one constant text := format('%L, %L, %L, %L', pg_temp.u(101), pg_temp.u(831), v_day, v_day + interval '3 hours');
  v_booked uuid;
begin
  -- two of the five weeks are taken by somebody else, on both seats
  insert into public.reservations (workspace_id, seat_id, member_id, starts_at, ends_at, status)
  select pg_temp.u(101), pg_temp.u(s), pg_temp.u(201), v_day + n * interval '7 days', v_day + n * interval '7 days' + interval '1 hour', 'reserved'
    from generate_series(1, 2) n, generate_series(831, 832) s;
  perform pg_temp.ask('three weeks of five', pg_temp.u(2), format('preview_series(%s, ''weekly'', %L)', v_one, v_day + interval '29 days'));
  perform pg_temp.ask('three weeks of five', pg_temp.u(2), format('create_series(%s, ''weekly'', %L)', v_one, v_day + interval '29 days'));
  perform pg_temp.ask('all taken', pg_temp.u(2), format('preview_series(%s, ''weekly'', %L)', v_one, v_day + interval '29 days'));
  perform pg_temp.act(pg_temp.u(3), format($$select public.create_reservation_once(%L, %L, %L, p_starts_at => %L, p_ends_at => %L)$$,
    pg_temp.u(611), pg_temp.u(101), pg_temp.u(832), v_day, v_day + interval '3 hours'));
  select id into v_booked from public.reservations where member_id = pg_temp.u(203);
  perform pg_temp.ask('booked', pg_temp.u(3), format('reservation_request_outcome(%L, %L)', pg_temp.u(101), pg_temp.u(611)));
  perform pg_temp.ask('never heard of', pg_temp.u(3), format('reservation_request_outcome(%L, %L)', pg_temp.u(101), pg_temp.u(612)));
  perform pg_temp.ask('one booking made weekly', pg_temp.u(3), format('convert_to_series(%L, ''weekly'', %L)', v_booked, v_day + interval '29 days'));
  update public.reservations set checked_in_at = starts_at, checked_out_at = ends_at where id = v_booked;
  perform pg_temp.ask('three bookings', pg_temp.u(3), format('my_reservations_page_v1(%L)', v_day - interval '1 day'));
  perform pg_temp.ask('no booking', pg_temp.u(4), format('my_reservations_page_v1(%L, %L)', v_day - interval '1 day', v_day + interval '20 days'));
  insert into public.reservations (workspace_id, seat_id, member_id, starts_at, ends_at, status)
  select pg_temp.u(101), pg_temp.u(832), pg_temp.u(203), v_day + n * interval '1 day', v_day + n * interval '1 day' + interval '1 hour', 'reserved'
    from generate_series(29, 86) n;
  perform pg_temp.ask('more on the next page', pg_temp.u(3), format('my_reservations_page_v1(%L, %L)', v_day - interval '1 day', v_day + interval '90 days'));
  insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period, vat_percent)
  values (pg_temp.u(521), pg_temp.u(101), pg_temp.u(203), 'charge', 'adjustment', 500, 'Room', to_char(now(), 'YYYY-MM'), 0);
  insert into public.reservation_charges (workspace_id, reservation_id, member_id, rental_revision, unit, units, unit_fee_cents, amount_cents,
                                          vat_percent, period, description, ledger_charge_id)
  select pg_temp.u(101), id, member_id, 1, 'half_day', 1, 500, 500, 0, to_char(now(), 'YYYY-MM'), 'Room', pg_temp.u(521)
    from public.reservations where member_id = pg_temp.u(203) and status = 'reserved' order by starts_at limit 1;
  perform pg_temp.ask('bookings with a price', pg_temp.u(1), format('booking_prices(%L, %L, %L)', pg_temp.u(101), v_day - interval '1 day', v_day + interval '20 days'));
end
$cases$;

-- ── classes, appointments and rooms ────────────────────────────────
do $cases$
declare
  v_today date := public.workspace_today(pg_temp.u(101));
  v_class uuid := (select id from public.sessions where entry_id = pg_temp.u(701) and recurrence_date = v_today + 3);
  v_open uuid := (select id from public.sessions where entry_id = pg_temp.u(702) and recurrence_date = v_today + 3);
  v_day date := v_today + 4;
  v_at timestamptz := (v_day + time '09:00') at time zone 'Europe/Paris';
  v_book constant text := format('book_session_once(%L, %%L, %%L, %%L)', pg_temp.u(101));
  v_cancel constant text := format('cancel_session_booking(%L, %%L, %%L)', pg_temp.u(101));
  v_massage jsonb;
begin
  perform pg_temp.ask('nobody booked', pg_temp.u(2), format('session_places_v1(%L, %L, %L)', pg_temp.u(101), v_today, v_today + 5));
  perform pg_temp.ask('booked', pg_temp.u(2), format(v_book, pg_temp.u(621), v_class, pg_temp.u(202)));
  perform pg_temp.ask('asked again', pg_temp.u(2), format(v_book, pg_temp.u(621), v_class, pg_temp.u(202)));
  perform pg_temp.act(pg_temp.u(1), 'select public.' || format(v_book, pg_temp.u(622), v_class, pg_temp.u(201)));
  perform pg_temp.ask('waiting', pg_temp.u(3), format(v_book, pg_temp.u(623), v_class, pg_temp.u(203)));
  perform pg_temp.act(pg_temp.u(2), 'select public.' || format(v_book, pg_temp.u(624), v_open, pg_temp.u(202)));
  perform pg_temp.ask('two classes, one waited for', pg_temp.u(2), format('session_places_v1(%L, %L, %L)', pg_temp.u(101), v_today, v_today + 5));
  perform pg_temp.ask('a day with free times', pg_temp.u(2), format('session_free_times_v1(%L, %L, %L, %L)', pg_temp.u(101), pg_temp.u(303), pg_temp.u(501), v_day));
  perform pg_temp.ask('nobody is there', pg_temp.u(2), format('session_free_times_v1(%L, %L, %L, %L)', pg_temp.u(101), pg_temp.u(303), pg_temp.u(502), v_day));
  v_massage := pg_temp.ask('held for a deposit', pg_temp.u(2), format('book_appointment_once(%L, %L, %L, %L, %L, %L)', pg_temp.u(101), pg_temp.u(625),
    pg_temp.u(303), pg_temp.u(501), v_at, pg_temp.u(202)));
  update public.services set session_deposit_percent = null where id = pg_temp.u(303);
  perform pg_temp.ask('without a deposit', pg_temp.u(3), format('book_appointment_once(%L, %L, %L, %L, %L, %L)', pg_temp.u(101), pg_temp.u(626),
    pg_temp.u(303), pg_temp.u(501), v_at + interval '3 hours', pg_temp.u(203)));
  perform pg_temp.ask('booked, waiting and held', pg_temp.u(2), format('my_sessions_page_v1(%L)', now()));
  perform pg_temp.ask('one waited for', pg_temp.u(3), format('my_sessions_page_v1(%L)', now()));
  perform pg_temp.ask('no class', pg_temp.u(4), format('my_sessions_page_v1(%L)', now()));
  perform pg_temp.ask('booked classes', pg_temp.u(2), 'class_feed_v1()');
  perform pg_temp.ask('classes of the business', pg_temp.u(1), format('class_feed_v1(%L)', pg_temp.u(101)));
  perform pg_temp.ask('no business', pg_temp.u(4), 'class_feed_v1()');
  perform pg_temp.ask('a place in a class', pg_temp.u(2), format(v_cancel, pg_temp.u(627),
    (select id from public.session_bookings where session_id = v_open and member_id = pg_temp.u(202))));
  perform pg_temp.act(pg_temp.u(2), 'select public.' || format(v_cancel, pg_temp.u(630),
    (select id from public.session_bookings where session_id = v_class and member_id = pg_temp.u(202))));
  update public.session_bookings set state = 'offered', waiting_position = null, offered_until = now() + interval '1 hour'
   where session_id = v_class and member_id = pg_temp.u(203);
  perform pg_temp.ask('the place that came free', pg_temp.u(3), format('my_sessions_page_v1(%L)', now()));
  perform pg_temp.act(pg_temp.u(1), format('select public.take_invoice_payment_v1(%L, %L, 1500, ''cash'', %L, '''', %L)', pg_temp.u(101),
    v_massage -> 'deposit' ->> 'invoice_id', v_today, pg_temp.u(631)));
  perform pg_temp.ask('an appointment with a paid deposit', pg_temp.u(2), format(v_cancel, pg_temp.u(628), v_massage ->> 'booking_id'));
  perform pg_temp.ask('a room for an hour', pg_temp.u(1), format('reserve_session_room_once(%L, %L, %L, ''business'', %L, %L)', pg_temp.u(101), pg_temp.u(629),
    pg_temp.u(402), v_at + interval '1 day', v_at + interval '25 hours'));
  -- a page holds fifty
  insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
  select pg_temp.u(2000 + n), pg_temp.u(101), pg_temp.u(302), pg_temp.u(502), pg_temp.u(401), v_at + n * interval '1 hour' + interval '40 days',
         v_at + (n + 1) * interval '1 hour' + interval '40 days', 5, 'single', 'scheduled' from generate_series(1, 52) n;
  insert into public.session_bookings (workspace_id, session_id, member_id, state)
  select pg_temp.u(101), pg_temp.u(2000 + n), pg_temp.u(203), 'booked' from generate_series(1, 52) n;
  perform pg_temp.ask('more on the next page', pg_temp.u(3), format('my_sessions_page_v1(%L, %L)', now(), now() + interval '60 days'));
end
$cases$;

select pg_temp.answers_hold();
select * from finish();
rollback;
