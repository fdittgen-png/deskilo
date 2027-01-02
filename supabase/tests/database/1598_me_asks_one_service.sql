-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What the Me space reads: a booked place or class is in the calendar and in its list, or in neither of them, also as a guest,
-- after leaving, or where a business switched classes off; the server says when a check-in opens; the businesses are named with
-- what Me shows and nothing else; without a person every read refuses. Rolled back.
begin;
select plan(45);

create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('00000000-0000-4000-8000-00001352' || lpad(n::text, 4, '0'))::uuid $$;
create function pg_temp.at(d int, h int) returns timestamptz language sql stable as $$ select date_trunc('day', now() at time zone 'UTC') at time zone 'UTC' + make_interval(days => d, hours => h) $$;
create function pg_temp.act(n int, p_extra jsonb default '{}') returns void language sql as $$
  select set_config('request.jwt.claims', case when n is null then '' else (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated') || p_extra)::text end, true) $$;
create function pg_temp.said(p_sql text) returns text language plpgsql as $$ begin execute p_sql; return 'done'; exception when others then return sqlstate; end $$;
create function pg_temp.stands(n int, p_status text) returns void language sql security definer as $$ update public.members set status = p_status where id = pg_temp.u(n) $$;
create function pg_temp.begins_soon(n int) returns void language sql security definer as $$
  update public.sessions s set starts_at = public.business_now(s.workspace_id) + interval '5 minutes', ends_at = public.business_now(s.workspace_id) + interval '65 minutes'
   where s.id = (select b.session_id from public.session_bookings b where b.id = pg_temp.u(n)) $$;

-- 1 Dana, 2 Milo, 3 who runs the businesses. 101 Kontor Süd (places), 102 Studio Nord (classes; Dana leaves it later), 103 Altbau (she leaves it at once),
-- 104 Hof (switches its classes off), 105 Garten (Dana is a guest of one class there)
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'me1352-' || n || '@example.test', '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, booking_rules) values
  (pg_temp.u(101), 'Kontor Süd', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(3), '{"decisionSurface": true}', '{"granularity": "minutes_30", "open_weekdays": [1, 2, 3, 4, 5, 6, 7], "work_start_minutes": 0, "work_end_minutes": 1440}'),
  (pg_temp.u(102), 'Studio Nord', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(3), '{"services": true, "sessions": true}', '{}'),
  (pg_temp.u(103), 'Altbau', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(3), '{}', '{"granularity": "full_day"}'),
  (pg_temp.u(104), 'Hof', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(3), '{"services": true, "sessions": true, "memberDataExport": false}', '{}'),
  (pg_temp.u(105), 'Garten', 'DE', 'EUR', 'Europe/Berlin', pg_temp.u(3), '{"services": true, "sessions": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + w), pg_temp.u(100 + w), pg_temp.u(1), false, false, 'active', '2026-01-01'::timestamptz from generate_series(1, 4) w
union all select pg_temp.u(210 + w), pg_temp.u(100 + w), pg_temp.u(3), true, true, 'active', '2026-01-01'::timestamptz from generate_series(1, 5) w;
insert into public.members (id, workspace_id, user_id, status, joined_at) values
  (pg_temp.u(221), pg_temp.u(101), pg_temp.u(2), 'active', '2026-01-01'), (pg_temp.u(205), pg_temp.u(105), null, 'customer', '2026-01-01');
update public.workspaces set role_permissions = role_permissions || '{"member": ["makeReservations"]}' where id in (select pg_temp.u(100 + w) from generate_series(1, 5) w);
insert into public.class_guest_keys (workspace_id, member_id, account_id) values (pg_temp.u(105), pg_temp.u(205), pg_temp.u(1));
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery)
select pg_temp.u(300 + w), pg_temp.u(100 + w), 'Yoga', 1500, 60, 'class', 12, 'online' from unnest(array[2, 4, 5]) w;
insert into public.session_practitioners (id, workspace_id, display_name) select pg_temp.u(500 + w), pg_temp.u(100 + w), 'Ana' from unnest(array[2, 4, 5]) w;
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) select pg_temp.u(100 + w), pg_temp.u(500 + w), pg_temp.u(300 + w) from unnest(array[2, 4, 5]) w;
insert into public.sessions (id, workspace_id, service_id, practitioner_id, starts_at, ends_at, capacity, origin, state)
select pg_temp.u(600 + w), pg_temp.u(100 + w), pg_temp.u(300 + w), pg_temp.u(500 + w), pg_temp.at(w, 9), pg_temp.at(w, 10), 8, 'single', 'scheduled' from unnest(array[2, 4, 5]) w;
insert into public.session_bookings (id, workspace_id, session_id, member_id, state) select pg_temp.u(750 + w), pg_temp.u(100 + w), pg_temp.u(600 + w), pg_temp.u(200 + w), 'booked' from unnest(array[2, 4, 5]) w;
insert into public.reservations (id, workspace_id, member_id, starts_at, ends_at, status, space_label) values
  (pg_temp.u(701), pg_temp.u(101), pg_temp.u(201), now() + interval '20 minutes', now() + interval '2 hours', 'reserved', 'Desk 4'),
  (pg_temp.u(702), pg_temp.u(101), pg_temp.u(201), pg_temp.at(3, 9), pg_temp.at(3, 17), 'reserved', 'Desk 4'),
  (pg_temp.u(703), pg_temp.u(103), pg_temp.u(203), pg_temp.at(6, 9), pg_temp.at(6, 17), 'reserved', 'Room 1'),
  (pg_temp.u(704), pg_temp.u(101), pg_temp.u(221), pg_temp.at(3, 9), pg_temp.at(3, 17), 'reserved', 'Desk 5');
update public.workspaces set feature_flags = feature_flags || '{"sessions": false}' where id = pg_temp.u(104);
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name, issuer_name, signature)
values (pg_temp.u(401), pg_temp.u(101), pg_temp.u(201), pg_temp.u(211), 'K-7', 'Rooms', '[]', 5000, 'EUR', 'Dana', 'Kontor Süd', 'Else', 's');
insert into public.ledger_entries (id, workspace_id, member_id, kind, category, amount_cents, description, period, vat_percent) values (pg_temp.u(402), pg_temp.u(101), pg_temp.u(201), 'charge', 'adjustment', 5000, 'Room', to_char(now(), 'YYYY-MM'), 0);
insert into public.reservation_charges (workspace_id, reservation_id, member_id, rental_revision, unit, units, unit_fee_cents, amount_cents, vat_percent, period, description, ledger_charge_id, invoice_id)
values (pg_temp.u(101), pg_temp.u(702), pg_temp.u(201), 1, 'day', 1, 5000, 5000, 0, to_char(now(), 'YYYY-MM'), 'Room', pg_temp.u(402), pg_temp.u(401));

create function pg_temp.in_calendar() returns text language sql as $$
  select string_agg(i ->> 'business' || case when (i ->> 'member')::boolean then '' else ' (not a member)' end, ', ' order by i ->> 'at')
    from jsonb_array_elements(public.me_calendar_v1(now(), now() + interval '20 days') -> 'items') i where i ->> 'kind' in ('booking', 'class') $$;
create function pg_temp.in_lists() returns text language sql as $$
  select string_agg(i ->> 'workspace_name' || case when (i ->> 'member')::boolean then '' else ' (not a member)' end, ', ' order by i ->> 'starts_at')
    from (select jsonb_array_elements(public.my_reservations_page_v1(now(), now() + interval '20 days') -> 'items') i
          union all select jsonb_array_elements(public.my_sessions_page_v1(now(), now() + interval '20 days') -> 'items')) x $$;
create function pg_temp.booking(n int) returns jsonb language sql as $$
  select i from jsonb_array_elements(public.my_reservations_page_v1(now() - interval '1 day', now() + interval '20 days') -> 'items') i where i ->> 'id' = pg_temp.u(n)::text $$;

grant execute on all functions in schema pg_temp to authenticated;

select pg_temp.act(1); set local role authenticated;
select lives_ok($$select public.leave_workspace(pg_temp.u(103))$$, 'Dana leaves Altbau, where a booking still stands');
select is(pg_temp.in_calendar(), 'Kontor Süd, Studio Nord, Kontor Süd, Garten (not a member), Altbau (not a member)',
  'the calendar has her booked places and classes, as a guest and after leaving too, and none of a business that switched classes off');
select is(pg_temp.in_lists(), pg_temp.in_calendar(), 'the two lists have the same dates');
select is(pg_temp.booking(701) ->> 'can_check_in', 'true', 'in twenty minutes, with a grid of thirty: the check-in is open');
select is(pg_temp.booking(702) ->> 'can_check_in', 'false', 'three days before, it is not');
select is((pg_temp.booking(702) ->> 'check_in_opens_at')::timestamptz, pg_temp.at(3, 9) - interval '30 minutes', 'and the server says when it opens');
select is((pg_temp.booking(703) ->> 'can_check_in') || ' ' || (pg_temp.said('select public.check_in_reservation(pg_temp.u(703))') = 'done')::text, 'false false',
          'nobody checks in at a business they left: neither the list nor the check-in itself says otherwise');
select is(pg_temp.booking(701) ->> 'timezone', 'Europe/Paris', 'each row names the clock of its business');
select is(pg_temp.said('select public.check_in_reservation(pg_temp.u(702))'), 'DKK17', 'the check-in itself says the same: not open yet');
select pg_temp.stands(201, 'paused');
select is((pg_temp.booking(701) ->> 'can_check_in') || ' ' || (pg_temp.booking(701) ->> 'member') || ' ' || pg_temp.said('select public.check_in_reservation(pg_temp.u(701))'), 'true true done',
          'and open, also while her membership is paused: the list and the check-in say the same');
select pg_temp.stands(201, 'active');
select is(pg_temp.booking(704), null, 'the booking of Milo is not in her list');
select is(public.my_booking_invoice_v1(pg_temp.u(702)), '{"invoice": "K-7"}', 'the invoice the rent of a booking stands on');
select is(public.my_booking_invoice_v1(pg_temp.u(703)), '{"invoice": null}', 'none where none was written, also after leaving');
select is(pg_temp.said('select public.my_booking_invoice_v1(pg_temp.u(704))'), 'DKN04', 'nothing about the booking of Milo');
select lives_ok($$select public.cancel_reservation(pg_temp.u(703))$$, 'she calls off what stood at Altbau');
select is(pg_temp.in_calendar(), 'Kontor Süd, Studio Nord, Kontor Süd, Garten (not a member)', 'and it leaves her calendar');

select is(pg_temp.said($$select public.check_in_my_class_v1(pg_temp.u(921), pg_temp.u(752))$$), 'DKO14', 'a class is checked in to by its booking alone, when it is time');
-- the class is moved to begin in five minutes, and everything is taken back afterwards
create function pg_temp.checked_in_twice() returns text language plpgsql as $$
declare v_first jsonb; v_again jsonb;
begin
  perform pg_temp.begins_soon(752);
  v_first := public.check_in_my_class_v1(pg_temp.u(928), pg_temp.u(752));
  v_again := public.check_in_my_class_v1(pg_temp.u(928), pg_temp.u(752));
  raise exception using errcode = 'ZZ001', message = concat_ws(' ', v_first ->> 'state', v_first ->> 'replayed', v_again ->> 'state', v_again ->> 'replayed');
exception when sqlstate 'ZZ001' then return sqlerrm;
end $$;
select is(pg_temp.checked_in_twice(), 'attended false attended true', 'a check-in sent twice is done once, and the first answer comes again');
select public.leave_workspace(pg_temp.u(102));
select is(pg_temp.said($$select public.check_in_my_class_v1(pg_temp.u(925), pg_temp.u(752))$$), 'DKO14', 'who left checks in at the door');
select is(pg_temp.said($$select public.cancel_my_class_v1(pg_temp.u(922), pg_temp.u(752))$$), 'done', 'and calls off the class that still stands there');
select is(pg_temp.said($$select public.cancel_my_class_v1(pg_temp.u(922), pg_temp.u(752))$$), 'done', 'the same request again is answered again');
select pg_temp.act(3);
select is(pg_temp.said($$select public.cancel_my_class_v1(pg_temp.u(923), pg_temp.u(755))$$) || ' ' || pg_temp.said($$select public.cancel_my_class_v1(pg_temp.u(924), pg_temp.u(799))$$), 'DKO09 DKO09',
          'who runs the business calls off other people''s places on its own pages, not here; one that does not exist is answered alike');
select pg_temp.act(1, '{"client_id": "assistant"}');
select is(pg_temp.said($$select public.cancel_session_booking(pg_temp.u(105), pg_temp.u(926), pg_temp.u(755))$$), 'DKO09', 'an assistant calls off no place of hers');
select pg_temp.act(1);
select is(pg_temp.in_calendar(), 'Kontor Süd, Kontor Süd, Garten (not a member)', 'the class is gone from her calendar, the one as a guest is not');
select is(pg_temp.said($$select public.cancel_session_booking(pg_temp.u(105), pg_temp.u(927), pg_temp.u(755))$$), 'done', 'the released button takes back her place as a guest');
select is(pg_temp.in_calendar(), 'Kontor Süd, Kontor Süd', 'and it leaves her calendar');
select is((select string_agg(i ->> 'name' || ' ' || (i ->> 'status') || ' ' || (i ->> 'role') || ' ' || (i ->> 'doors'), ', ') from jsonb_array_elements(public.my_businesses_v1() -> 'items') i),
  'Hof active member [], Kontor Süd active member ["attention", "export"]', 'her businesses, with where she stands and what Me may offer her there; not those she left');
select is((select string_agg(k, ' ' order by k collate "C") from jsonb_object_keys(public.my_businesses_v1() -> 'items' -> 0) k),
  'country currency doors house_id id kind look member name network_id pair_id role status test_side timezone without_account', 'and nothing else of them');
select is((select i ->> 'member' from jsonb_array_elements(public.my_businesses_v1() -> 'items') i where i ->> 'name' = 'Kontor Süd'), pg_temp.u(201)::text, 'her own number there, under which she declares a payment');
select is(public.my_businesses_v1() ->> 'operator', 'false', 'she does not answer for this installation');
select pg_temp.act(2);
select is(jsonb_array_length(public.my_businesses_v1() -> 'items'), 1, 'Milo reads his one business');
reset role;
insert into public.platform_admins (user_id) values (pg_temp.u(2));
insert into storage.objects (bucket_id, name) values ('floor-plans', pg_temp.u(101) || '/brand/emblem.png');
update public.workspaces set branding = '{"symbol_text": "KS", "seed_color": "#2E7D32", "pattern": "dots"}' where id = pg_temp.u(101);
select is((select string_agg(k, ' ' order by k collate "C") from jsonb_object_keys(public.my_businesses_v1() #> '{items,0,look}') k), 'emblem seed_color symbol_text', 'without a look of its own a business still has its letters, its colour and its picture');
update public.workspaces set feature_flags = feature_flags || '{"workspaceBranding": true}' where id = pg_temp.u(101);
select is(public.my_businesses_v1() ->> 'operator', 'true', 'who answers for the installation is told so');
select is((select string_agg(k, ' ' order by k collate "C") from jsonb_object_keys(public.my_businesses_v1() #> '{items,0,look}') k), 'emblem pattern seed_color symbol_text', 'with a look of its own its pattern too; the look says that there is a picture, not where it is kept');

select pg_temp.act(null);
select is(pg_temp.said('select public.my_waiting_v1()'), 'DKN01', 'nobody signed in is not "nothing waits"');
select is(pg_temp.said('select public.my_businesses_v1()'), 'P0001', 'nor "no business"');
select pg_temp.act(1, '{"client_id": "assistant"}');
select is(pg_temp.said('select public.my_waiting_v1()') || ' ' || pg_temp.said('select public.my_businesses_v1()'), 'DKN01 P0001', 'an assistant is refused, not told that nothing is there');

-- 105 has its class guest and one person without an account
insert into public.members (id, workspace_id, user_id, status, joined_at, managed_name) values (pg_temp.u(231), pg_temp.u(105), null, 'active', '2026-01-01', 'Ana');
update public.workspaces set feature_flags = feature_flags || '{"sessionPasses": true, "invoicing": true, "invoiceCreditNotes": true, "standaloneInvoicing": true}' where id = pg_temp.u(105);
insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, reservation_id, status) values
  (pg_temp.u(101), 'space_reservation', 'created', pg_temp.u(201), pg_temp.u(201), pg_temp.u(702), 'pending'), (pg_temp.u(101), 'space_reservation', 'approved', pg_temp.u(201), pg_temp.u(201), pg_temp.u(701), 'confirmed');
select pg_temp.act(3); set local role authenticated;
select is((select (i ->> 'without_account') || ' ' || (i -> 'doors' @> '["holdings", "business_money"]')::text from jsonb_array_elements(public.my_businesses_v1() -> 'items') i where i ->> 'name' = 'Garten'),
  '1 true', 'who runs a business is told how many of its people have no account, and has the door to its passes and figures');
select pg_temp.act(1);
select is((select string_agg((i ->> 'without_account') || ' ' || (i -> 'doors' @> '["business_money"]')::text, ', ') from jsonb_array_elements(public.my_businesses_v1() -> 'items') i), '0 false, 0 false', 'nobody else');
select is((pg_temp.booking(701) ->> 'decision_pending') || ' ' || (pg_temp.booking(702) ->> 'decision_pending'), 'false true', 'a booking says whether somebody still decides about it');
reset role;

select pg_temp.act(null);
-- the day a place is booked for opens at midnight of its business where places are booked by the day
select is(public.reservation_check_in_opens_at(pg_temp.u(103), pg_temp.at(10, 8)), date_trunc('day', pg_temp.at(10, 8) at time zone 'Europe/Berlin') at time zone 'Europe/Berlin', 'by the day: from midnight in Berlin');
select is(public.reservation_check_in_opens_at(pg_temp.u(101), pg_temp.at(10, 8)), pg_temp.at(10, 8) - interval '30 minutes', 'by the half hour: half an hour before');
select ok(not has_function_privilege('authenticated', 'public.me_own_members(uuid)', 'execute')
      and not has_function_privilege('authenticated', 'public.me_bookings_page(uuid, timestamptz, timestamptz, uuid, text, timestamptz, uuid)', 'execute')
      and not has_function_privilege('authenticated', 'public.me_classes_page(uuid, timestamptz, timestamptz, uuid, text, timestamptz, uuid)', 'execute'), 'nobody names another person to a core');
select ok(not has_function_privilege('anon', 'public.my_businesses_v1()', 'execute'), 'an anonymous caller reads no businesses');
select ok((select bool_and(prosecdef) from pg_proc where proname in ('me_bookings_page', 'me_classes_page', 'my_reservations_page_v1')), 'the lists run with the rights of their owner and name the person themselves');
select * from finish();
rollback;
