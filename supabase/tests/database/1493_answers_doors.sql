-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The answers a door opens by, or a person is let in by a tablet, a member or themselves: each noted name is there, of its kind,
-- empty or missing only where the notes say so. The notes are contracts/consumer/answers/doors.json; they stand in the block
-- below, which the tool writes. Each case is asked as the person the app asks it as, on a small business that is rolled back.
begin;
select plan(24);

-- answers: written by dart run tool/consumer_answers.dart --write, from here
create temp table answer_notes (notes jsonb) on commit drop;
insert into answer_notes values ($notes${
"enrol_kiosk_device_v1": {"cases":["a tablet"],"paths":{"(answer)":"object","credential":"text","device_id":"text"}},
"issue_my_badge": {"cases":["a badge of their own"],"paths":{"(answer)":"object","badge_id":"text","token":"text"}},
"kiosk_act": {"cases":["checked in on a free seat","checked out","a whole level waits for a decision"],"paths":{"(answer)":"object","pending":{"kind":"flag","missing":["checked in on a free seat","checked out"]},"reservation_id":"text"}},
"kiosk_devices_v1": {"cases":["no tablet yet","two tablets, one switched off"],"paths":{"(answer)":{"kind":"list","least":{"two tablets, one switched off":2}},"[]":"object","[].enrolled_at":"text","[].enrolled_by":"text","[].id":"text","[].last_used_at":{"kind":"text","empty":["two tablets, one switched off"]},"[].name":"text","[].revoked_at":{"kind":"text","empty":["two tablets, one switched off"]}}},
"kiosk_identify": {"cases":["a member"],"paths":{"(answer)":"object","display_name":"text","has_avatar":"flag","user_id":"text"}},
"my_guest_participations": {"cases":["no visit","one decided, one asked for, one given back"],"paths":{"(answer)":{"kind":"list","least":{"one decided, one asked for, one given back":2}},"[]":"object","[].cancelled_at":{"kind":"text","empty":["one decided, one asked for, one given back"]},"[].decided_at":{"kind":"text","empty":["one decided, one asked for, one given back"]},"[].ends_at":"text","[].id":"text","[].message":"text","[].requested_at":"text","[].revision":"number","[].site_id":{"kind":"text","empty":["one decided, one asked for, one given back"]},"[].site_name":{"kind":"text","empty":["one decided, one asked for, one given back"]},"[].starts_at":"text","[].status":"text","[].workspace_id":"text","[].workspace_name":"text"}},
"sell_guest_pass": {"cases":["two days","paid at the desk"],"paths":{"(answer)":"object","amount_cents":"number","invoice_id":"text","member_id":"text","pass_id":"text","payment_event_id":{"kind":"text","empty":["two days"]},"replayed":"flag","reservation_ids":{"kind":"list","least":{"paid at the desk":1,"two days":2}},"reservation_ids[]":"text","units":"number"}},
"session_check_in_door_v1": {"cases":["the badge at the tablet","asked again"],"paths":{"(answer)":"object","booking_id":"text","checked_in_at":"text","member_id":"text","replayed":"flag","state":"text"},"not_seen":["pending"]},
"session_check_in_me_v1": {"cases":["by themselves"],"paths":{"(answer)":"object","booking_id":"text","replayed":"flag","state":"text"},"not_seen":["cancel_deadline","deposit","deposit.amount_minor","deposit.currency","deposit.invoice_id","deposit.number","held_until","late","waiting_position"]},
"session_check_in_v1": {"cases":["by whoever leads"],"paths":{"(answer)":"object","booking_id":"text","checked_in_at":"text","replayed":"flag","state":"text"},"not_seen":["pending"]},
"session_late_check_in_v1": {"cases":["it waits for a decision","by whoever decides"],"paths":{"(answer)":"object","booking_id":"text","pending":"flag","replayed":"flag","state":"text"},"not_seen":["checked_in_at"]},
"session_mark_attendance_v1": {"cases":["did not come"],"paths":{"(answer)":"object","booking_id":"text","replayed":"flag","state":"text"},"not_seen":["checked_in_at","pending"]},
"session_roster_v1": {"cases":["two booked","paid by invoice","one waits, a place is held for another","one here, one not"],"paths":{"(answer)":"object","capacity":"number","closes_at":"text","ends_at":"text","leaders":{"kind":"list","least":{"one here, one not":2,"one waits, a place is held for another":1,"paid by invoice":1,"two booked":2}},"leaders[]":"object","leaders[].name":"text","leaders[].practitioner_id":"text","leaders[].role":"text","places":{"kind":"list","least":{"one here, one not":2,"one waits, a place is held for another":1,"paid by invoice":1,"two booked":2}},"places[]":"object","places[].booking_id":"text","places[].checked_in_at":{"kind":"text","empty":["one waits, a place is held for another","paid by invoice","two booked"]},"places[].checked_in_via":{"kind":"text","empty":["one waits, a place is held for another","paid by invoice","two booked"]},"places[].currency":"text","places[].member_id":"text","places[].open_minor":{"kind":"number","empty":["one here, one not","one waits, a place is held for another","paid by invoice","two booked"]},"places[].paid_by":{"kind":"object","empty":["one here, one not","two booked"]},"places[].paid_by.credited":{"kind":"flag","missing":["one here, one not","two booked"]},"places[].paid_by.kind":"text","places[].paid_by.left":{"kind":"number","missing":["one waits, a place is held for another","paid by invoice"]},"places[].paid_by.number":{"kind":"text","missing":["one here, one not","two booked"]},"places[].pass_held":"flag","places[].person":"text","places[].state":"text","practitioner":"text","room":"text","service":"text","session_id":"text","starts_at":"text","state":"text","waiting":{"kind":"list","least":{"one waits, a place is held for another":2}},"waiting[]":"object","waiting[].booking_id":"text","waiting[].member_id":"text","waiting[].offered_until":{"kind":"text","empty":["one waits, a place is held for another"]},"waiting[].person":"text","waiting[].position":{"kind":"number","empty":["one waits, a place is held for another"]}},"not_seen":["course_owed","course_owed[].booking_id","course_owed[].course","course_owed[].currency","course_owed[].member_id","course_owed[].open_minor","course_owed[].paid_by","course_owed[].paid_by.credited","course_owed[].paid_by.kind","course_owed[].paid_by.left","course_owed[].paid_by.number","course_owed[].pass_held","course_owed[].person","places[].course"]},
"session_walk_in_v1": {"cases":["somebody new"],"paths":{"(answer)":"object","booking_id":"text","checked_in_at":"text","replayed":"flag","state":"text"},"not_seen":["pending"]}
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
  perform pg_temp.a_business('{"invoicing": true, "services": true, "sessions": true, "sessionPasses": true, "kioskMode": true,
    "kioskEnrolment": true, "qrBadges": true, "placeBooking": true, "levelBooking": true, "guestPasses": true, "guestParticipation": true}');
  perform pg_temp.a_studio(public.workspace_today(pg_temp.u(101)) + 3, '10:00');
  perform pg_temp.a_floor();
  update public.levels set bookable_as_whole = true where id = pg_temp.u(801);
  update public.members set can_reserve_level = true where id = pg_temp.u(203);
  -- the tablet at the door is a member of its own, u(5)
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  values (pg_temp.u(5), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'tablet@answers.test', '', now(), now(), now());
  insert into public.members (id, workspace_id, user_id, is_kiosk, status, joined_at)
  values (pg_temp.u(205), pg_temp.u(101), pg_temp.u(5), true, 'active', '2026-01-01');
  insert into public.member_badges (workspace_id, member_id, token_hash) values
    (pg_temp.u(101), pg_temp.u(202), public.badge_token_hash('badge-of-two')), (pg_temp.u(101), pg_temp.u(203), public.badge_token_hash('badge-of-three'));
  insert into public.sites (id, workspace_id, name) values (pg_temp.u(841), pg_temp.u(101), 'Hall');
  -- the class under way u(751), one that is over u(752), and one about to begin u(753)
  insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, offered_price_minor, currency, state)
  select pg_temp.u(s), pg_temp.u(101), pg_temp.u(302), pg_temp.u(501), pg_temp.u(401), date_trunc('minute', now()) + f * interval '1 minute',
         date_trunc('minute', now()) + t * interval '1 minute', 12, 'single', 2000, 'EUR', h
    from (values (751, -10, 50, 'scheduled'), (752, -3000, -2940, 'completed'), (753, 55, 100, 'scheduled')) v(s, f, t, h);
  insert into public.session_leaders (workspace_id, session_id, practitioner_id, role, position)
  values (pg_temp.u(101), pg_temp.u(751), pg_temp.u(502), 'organiser', 1);
  insert into public.session_bookings (id, workspace_id, session_id, member_id, state, rule_version) values
    (pg_temp.u(761), pg_temp.u(101), pg_temp.u(751), pg_temp.u(202), 'booked', 1),
    (pg_temp.u(762), pg_temp.u(101), pg_temp.u(751), pg_temp.u(203), 'booked', 1),
    (pg_temp.u(763), pg_temp.u(101), pg_temp.u(752), pg_temp.u(202), 'no_show', 1),
    (pg_temp.u(764), pg_temp.u(101), pg_temp.u(752), pg_temp.u(203), 'no_show', 1),
    (pg_temp.u(765), pg_temp.u(101), pg_temp.u(753), pg_temp.u(202), 'booked', 1);
  -- u(202) paid the class under way with a pass and the next one by invoice; u(203) has not paid
  insert into public.session_entitlement_uses (id, workspace_id, entitlement_id, booking_id, period_date)
  values (pg_temp.u(771), pg_temp.u(101), pg_temp.u(952), pg_temp.u(761), public.workspace_today(pg_temp.u(101)));
  insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature)
  values (pg_temp.u(512), pg_temp.u(101), pg_temp.u(202), pg_temp.u(201), 'A-2', 'T', '[]', 2000, 'EUR', 'Company', 'Answers', 'Person', 'sig');
  update public.session_bookings set paid_kind = 'session_entitlement', paid_ref = pg_temp.u(771) where id = pg_temp.u(761);
  update public.session_bookings set paid_kind = 'invoice', paid_ref = pg_temp.u(512) where id = pg_temp.u(765);
end
$seed$;

-- ── the door of a class ────────────────────────────────────────────
do $cases$
declare
  v_call constant text := format('%%s(%L, %%L, %%L)', pg_temp.u(101));
begin
  perform pg_temp.ask('two booked', pg_temp.u(1), format('session_roster_v1(%L, %L)', pg_temp.u(101), pg_temp.u(751)));
  perform pg_temp.ask('paid by invoice', pg_temp.u(1), format('session_roster_v1(%L, %L)', pg_temp.u(101), pg_temp.u(753)));
  insert into public.session_bookings (id, workspace_id, session_id, member_id, state, rule_version, waiting_position, offered_until) values
    (pg_temp.u(766), pg_temp.u(101), pg_temp.u(753), pg_temp.u(203), 'waiting', 1, 1, null),
    (pg_temp.u(767), pg_temp.u(101), pg_temp.u(753), pg_temp.u(201), 'offered', 1, null, now() + interval '30 minutes');
  perform pg_temp.ask('one waits, a place is held for another', pg_temp.u(1), format('session_roster_v1(%L, %L)', pg_temp.u(101), pg_temp.u(753)));
  perform pg_temp.ask('the badge at the tablet', pg_temp.u(5), format(v_call, 'session_check_in_door_v1', pg_temp.u(641), 'badge-of-two'));
  perform pg_temp.ask('asked again', pg_temp.u(5), format(v_call, 'session_check_in_door_v1', pg_temp.u(641), 'badge-of-two'));
  perform pg_temp.ask('by whoever leads', pg_temp.u(1), format(v_call, 'session_check_in_v1', pg_temp.u(642), pg_temp.u(762)));
  perform pg_temp.ask('one here, one not', pg_temp.u(1), format('session_roster_v1(%L, %L)', pg_temp.u(101), pg_temp.u(751)));
  perform pg_temp.ask('did not come', pg_temp.u(1), format('session_mark_attendance_v1(%L, %L, %L, false)', pg_temp.u(101), pg_temp.u(643), pg_temp.u(762)));
  update public.session_bookings set state = 'booked', checked_in_at = null, checked_in_via = null where id = pg_temp.u(762);
  perform pg_temp.ask('by themselves', pg_temp.u(3), format(v_call, 'session_check_in_me_v1', pg_temp.u(644), pg_temp.u(762)));
  perform pg_temp.ask('somebody new', pg_temp.u(1), format('session_walk_in_v1(%L, %L, %L, null, %L::jsonb)', pg_temp.u(101), pg_temp.u(646), pg_temp.u(751),
    '{"first_name": "New", "last_name": "Person"}'));
  perform pg_temp.ask('it waits for a decision', pg_temp.u(2), format(v_call, 'session_late_check_in_v1', pg_temp.u(647), pg_temp.u(763)));
  perform pg_temp.ask('by whoever decides', pg_temp.u(1), format(v_call, 'session_late_check_in_v1', pg_temp.u(648), pg_temp.u(764)));
end
$cases$;

-- ── the tablet of a coworking space ────────────────────────────────
do $cases$
declare
  v_from timestamptz := date_trunc('hour', now());
  v_act constant text := format('kiosk_act(%L, %%L, %%L, %%L, %L, %L)', pg_temp.u(101), v_from, v_from + interval '1 hour');
begin
  perform pg_temp.ask('a member', pg_temp.u(5), format('kiosk_identify(%L, ''badge-of-two'')', pg_temp.u(101)));
  perform pg_temp.ask('checked in on a free seat', pg_temp.u(5), format(v_act, 'badge-of-two', 'check_in', pg_temp.u(831)));
  perform pg_temp.ask('checked out', pg_temp.u(5), format(v_act, 'badge-of-two', 'check_out', pg_temp.u(831)));
  insert into public.validation_policies (workspace_id, event_type, required_count) values (pg_temp.u(101), 'space_reservation', 1);
  perform pg_temp.ask('a whole level waits for a decision', pg_temp.u(5), format('kiosk_act(%L, ''badge-of-three'', ''reserve'', null, %L, %L, %L)', pg_temp.u(101),
    v_from + interval '2 days', v_from + interval '49 hours', pg_temp.u(801)));
  perform pg_temp.ask('a badge of their own', pg_temp.u(2), format('issue_my_badge(%L, ''Card'')', pg_temp.u(101)));
  perform pg_temp.ask('no tablet yet', pg_temp.u(1), format('kiosk_devices_v1(%L)', pg_temp.u(101)));
  perform pg_temp.ask('a tablet', pg_temp.u(1), format('enrol_kiosk_device_v1(%L, ''Door'')', pg_temp.u(101)));
  perform pg_temp.act(pg_temp.u(1), format('select public.enrol_kiosk_device_v1(%L, ''Old door'')', pg_temp.u(101)));
  update public.kiosk_devices set revoked_at = now(), last_used_at = now() where workspace_id = pg_temp.u(101) and name = 'Old door';
  perform pg_temp.ask('two tablets, one switched off', pg_temp.u(1), format('kiosk_devices_v1(%L)', pg_temp.u(101)));
end
$cases$;

-- ── guests ─────────────────────────────────────────────────────────
do $cases$
declare
  v_day timestamptz := (public.workspace_today(pg_temp.u(101)) + 3 + time '09:00') at time zone 'Europe/Paris';
  v_offer text;
  v_visit constant text := format('select public.request_guest_visit(%L, %L, %L, %L, %%L, ''Hello'')', pg_temp.u(101), pg_temp.u(841), v_day, v_day + interval '2 hours');
begin
  perform pg_temp.ask('no visit', pg_temp.u(4), 'my_guest_participations()');
  perform pg_temp.act(pg_temp.u(4), format(v_visit, pg_temp.u(651)));
  perform pg_temp.act(pg_temp.u(1), format('select public.decide_guest_visit(%L, true)', (select id from public.guest_participations limit 1)));
  perform pg_temp.act(pg_temp.u(4), format('select public.request_guest_visit(%L, null, %L, %L, %L)', pg_temp.u(101), v_day + interval '1 day', v_day + interval '26 hours', pg_temp.u(652)));
  perform pg_temp.act(pg_temp.u(4), format('select public.request_guest_visit(%L, null, %L, %L, %L)', pg_temp.u(101), v_day + interval '2 days', v_day + interval '50 hours', pg_temp.u(655)));
  perform pg_temp.act(pg_temp.u(4), format('select public.cancel_my_guest_visit(%L)', (select id from public.guest_participations where client_request_id = pg_temp.u(655))));
  perform pg_temp.ask('one decided, one asked for, one given back', pg_temp.u(4), 'my_guest_participations()');
  v_offer := pg_temp.act(pg_temp.u(1), format('select public.save_guest_pass_offer(%L, null, ''Day pass'', ''day'', 2400, null, true)', pg_temp.u(101)));
  perform pg_temp.ask('two days', pg_temp.u(1), format('sell_guest_pass(%L, %L, %L::jsonb, %L, %L, %L, %L, false, '''', 2)', pg_temp.u(101), v_offer,
    '{"first_name": "Day", "last_name": "Guest"}', pg_temp.u(832), v_day, v_day + interval '8 hours', pg_temp.u(653)));
  perform pg_temp.ask('paid at the desk', pg_temp.u(1), format('sell_guest_pass(%L, %L, %L::jsonb, %L, %L, %L, %L, true, ''cash'', 1)', pg_temp.u(101), v_offer,
    '{"first_name": "Paid", "last_name": "Guest"}', pg_temp.u(831), v_day, v_day + interval '8 hours', pg_temp.u(654)));
end
$cases$;

select pg_temp.answers_hold();
select * from finish();
rollback;
