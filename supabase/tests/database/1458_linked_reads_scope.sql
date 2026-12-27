-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What two linked businesses read of each other. The hours of a teacher: a business reads the completed classes held under an
-- engagement whose supplier it is, inside the days of that engagement and from the day the host named; without such an
-- engagement it reads none and is told what is missing. The rented places: the bookings marked as rented and those with a
-- rental charge, from the day the link was confirmed. A link that ended and was made again starts anew. Rolled back.
begin;
select plan(41);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select ('00000000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.as_user(n int, p_sql text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
create or replace function pg_temp.j(p text) returns jsonb language sql immutable as $f$
  select case when p like '{%' or p like '[%' then p::jsonb else jsonb_build_object('error', p) end
$f$;
-- the day n days before today where the host is
create or replace function pg_temp.ago(n int) returns date language sql stable as $f$
  select (now() at time zone 'Europe/Paris')::date - n
$f$;
create or replace function pg_temp.share(p_link int, p_rest text) returns text language sql as $f$
  select pg_temp.as_user(1, format('select public.share_party_link_hours_v1(%L, %s)::text', pg_temp.u(p_link), p_rest))
$f$;
-- the answer of the hours of host 101 to the business p_ws, whose owner n is
create or replace function pg_temp.answer(n int, p_ws int) returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.party_link_hours_v1(%L, %L, %L, %L)::text', pg_temp.u(p_ws), pg_temp.u(101), pg_temp.ago(300), pg_temp.ago(0)))
$f$;
-- which classes it reads, by the days before today: 'Ines 30 20' is one held 30 days ago and one held 20 days ago
create or replace function pg_temp.held(n int, p_ws int) returns text language sql as $f$
  select case when a like 'ERR%' then a else (
    select string_agg(concat_ws(' ', x ->> 'teacher', (select string_agg((pg_temp.ago(0) - (c ->> 'day')::date)::text, ' ' order by c ->> 'day')
                                                         from jsonb_array_elements(x -> 'classes') c)), ', ' order by x ->> 'teacher')
      from jsonb_array_elements(a::jsonb) x) end
    from pg_temp.answer(n, p_ws) a
$f$;
-- what the answer says is missing for a teacher
create or replace function pg_temp.missing(n int, p_ws int, p_teacher text) returns text language sql as $f$
  select coalesce(x ->> 'missing', 'nothing') from jsonb_array_elements(pg_temp.j(pg_temp.answer(n, p_ws))) x where x ->> 'teacher' = p_teacher
$f$;
-- one key of a link as the host reads its teachers' links
create or replace function pg_temp.host_reads(p_link int, p_key text) returns text language sql as $f$
  select coalesce(x ->> p_key, 'nothing') from jsonb_array_elements(pg_temp.j(pg_temp.as_user(1, format('select public.party_links_v1(%L, ''teacher'')::text', pg_temp.u(101))))) x
   where x ->> 'link_id' = pg_temp.u(p_link)::text
$f$;
-- the places a business reads as rented, by the days from today to their start
create or replace function pg_temp.rented(n int, p_ws int) returns text language sql as $f$
  select string_agg(((r ->> 'from')::timestamptz::date - pg_temp.ago(0))::text, ' ' order by r ->> 'from')
    from jsonb_array_elements(pg_temp.j(pg_temp.as_user(n, format('select public.linked_rentals_v1(%L)::text', pg_temp.u(p_ws))))) l,
         jsonb_array_elements(l -> 'rentals') r
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- the host studio (101, owner 1) and three businesses: Ines Yoga (102, owner 2), Agence Est (103, owner 3) and one that is
-- linked with nobody (104, owner 4)
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'scope-' || n || '@deskilo.test', '',
       now(), now(), now() from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
select pg_temp.u(100 + n), (array['Studio Soleil', 'Ines Yoga', 'Agence Est', 'Elsewhere'])[n], 'FR', 'EUR', 'Europe/Paris', pg_temp.u(n),
       '{"services": true, "sessions": true, "moneyTab": true, "billingCustomers": true, "purchases": true}' from generate_series(1, 4) n;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
select pg_temp.u(200 + n), pg_temp.u(100 + n), pg_temp.u(n), true, true, 'active' from generate_series(1, 4) n;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 1500, 60, 'class', 12, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values (pg_temp.u(351), pg_temp.u(101), 'Studio', 'yoga', 12);
insert into public.suppliers (id, workspace_id, supplier_number, name) values
  (pg_temp.u(451), pg_temp.u(101), '1', 'Ines Yoga'), (pg_temp.u(452), pg_temp.u(101), '2', 'Agence Est');
-- Ines works under two engagements, one through each business; Tom is an employee without either; Lea comes through a
-- supplier no link says anything about
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(401), pg_temp.u(101), 'Ines'), (pg_temp.u(402), pg_temp.u(101), 'Tom'), (pg_temp.u(403), pg_temp.u(101), 'Lea');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(p), pg_temp.u(301) from generate_series(401, 403) p;
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(453), pg_temp.u(101), '3', 'Lea Pilates');
do $d$
begin
  insert into public.session_practitioner_engagements (id, workspace_id, practitioner_id, kind, valid_from, valid_until) values
    (pg_temp.u(501), pg_temp.u(101), pg_temp.u(401), 'contractor', pg_temp.ago(200), null),
    (pg_temp.u(502), pg_temp.u(101), pg_temp.u(401), 'supplied', pg_temp.ago(200), null),
    (pg_temp.u(503), pg_temp.u(101), pg_temp.u(403), 'contractor', pg_temp.ago(200), null);
  insert into public.session_practitioner_engagement_suppliers (engagement_id, workspace_id, supplier_id) values
    (pg_temp.u(501), pg_temp.u(101), pg_temp.u(451)), (pg_temp.u(502), pg_temp.u(101), pg_temp.u(452)),
    (pg_temp.u(503), pg_temp.u(101), pg_temp.u(453));
end $d$;
-- each class: days before today, teacher, engagement, state
create or replace function pg_temp.class(p_id int, p_ago int, p_teacher int, p_engagement int, p_state text) returns void language sql as $f$
  insert into public.sessions (id, workspace_id, service_id, practitioner_id, engagement_id, room_id, starts_at, ends_at, capacity, origin, state)
  values (pg_temp.u(p_id), pg_temp.u(101), pg_temp.u(301), pg_temp.u(p_teacher), pg_temp.u(p_engagement), pg_temp.u(351),
          (pg_temp.ago(p_ago) + time '09:30') at time zone 'Europe/Paris', (pg_temp.ago(p_ago) + time '10:30') at time zone 'Europe/Paris', 12, 'single', p_state)
$f$;
do $d$
begin
  perform pg_temp.class(601, 100, 401, 501, 'completed'), pg_temp.class(602, 40, 401, 501, 'completed'), pg_temp.class(603, 30, 401, 501, 'completed'),
          pg_temp.class(604, 28, 401, 501, 'scheduled'), pg_temp.class(605, 27, 401, 501, 'cancelled'),
          -- two engagements and none chosen: nobody is guessed
          pg_temp.class(606, 26, 401, null, 'completed'),
          pg_temp.class(611, 39, 401, 502, 'completed'), pg_temp.class(612, 20, 401, 502, 'completed'),
          pg_temp.class(621, 25, 402, null, 'completed'), pg_temp.class(631, 24, 403, 503, 'completed');
end $d$;
-- the links: Ines's with both businesses and the suppliers', confirmed 50 days ago
insert into public.party_links (id, workspace_id, subject_kind, practitioner_id, supplier_id, target_workspace_id, state, request_id, requested_at, decided_at)
select pg_temp.u(v.id), pg_temp.u(101), v.kind, pg_temp.u(v.teacher), pg_temp.u(v.supplier), pg_temp.u(v.target), 'confirmed', gen_random_uuid(),
       now() - interval '51 days', now() - interval '50 days'
  from (values (701, 'teacher', 401, null, 102), (702, 'teacher', 401, null, 103), (703, 'supplier', null, 451, 102), (704, 'supplier', null, 452, 103),
               (705, 'teacher', 402, null, 102), (706, 'teacher', 403, null, 102)) v(id, kind, teacher, supplier, target);

-- ── each business its own hours ──
-- shared in the database, as a share from before a day could be named
update public.party_links set hours_shared_at = now() - interval '10 days' where id in (pg_temp.u(701), pg_temp.u(702));
select is(pg_temp.held(2, 102) || ' / ' || pg_temp.held(3, 103), 'Ines 40 30 / Ines 39 20',
  'a teacher with two engagements: each business reads its own hours, and only those held');
select is(pg_temp.held(2, 102), 'Ines 40 30', 'a share from before counts from the day its link was confirmed');
select is(pg_temp.held(4, 104), 'ERR DKU04', 'a business that is not linked is told of no host');
select is(pg_temp.held(3, 102), 'ERR DKN01', 'nor does one business read what the other is shared');
select is((select array_agg(k order by k) from jsonb_object_keys(pg_temp.j(pg_temp.answer(2, 102)) #> '{0,classes,0}') k),
  array['day', 'ends_at', 'minutes', 'service', 'starts_at'], 'a class has the keys an app of the last release reads');
select is((select array_agg(k order by k) from jsonb_object_keys(pg_temp.j(pg_temp.answer(2, 102)) -> 0) k),
  array['classes', 'link_id', 'missing', 'shared_from', 'teacher'], 'and a teacher two more, the day and what is missing');
select is(pg_temp.missing(2, 102, 'Ines'), 'nothing', 'with an engagement nothing is missing');
select is(pg_temp.host_reads(701, 'hours_shared_from'), pg_temp.ago(50)::text, 'the host reads the day the share counts from');

-- ── the day the hours are shared from ──
select is(pg_temp.j(pg_temp.share(701, 'true')) ->> 'changed', 'false', 'shared again without a day, a share keeps its day');
select is(pg_temp.host_reads(701, 'hours_shared_from'), pg_temp.ago(50)::text, 'which is still the one it had');
select is(pg_temp.j(pg_temp.share(701, 'false')) ->> 'changed', 'true', 'withdrawn');
select is(pg_temp.held(2, 102), 'ERR DKU04', 'it reads nothing');
select is(pg_temp.host_reads(701, 'hours_shared_from'), 'nothing', 'and has no day');
select is(pg_temp.j(pg_temp.share(701, 'true')) ->> 'hours_shared_from', pg_temp.ago(0)::text, 'switched on, the hours are shared from today');
select is(pg_temp.held(2, 102), 'Ines', 'so none of the days before is read');
select is(pg_temp.j(pg_temp.share(701, format('true, %L', pg_temp.ago(30)))) ->> 'changed', 'true', 'the day is set earlier');
select is(pg_temp.held(2, 102), 'Ines 30', 'and the class of that day is read');
select is(pg_temp.j(pg_temp.share(701, format('true, %L', pg_temp.ago(30)))) ->> 'changed', 'false', 'the same day again changes nothing');
select is(pg_temp.share(701, format('true, %L', pg_temp.ago(-1))), 'ERR DKU07', 'a day that has not come is refused');
select is(pg_temp.share(701, 'true, ''-infinity'''), 'ERR DKU07', 'and so is one without a date');
select is(pg_temp.j(pg_temp.share(701, format('true, %L', pg_temp.ago(150)))) ->> 'hours_shared_from', pg_temp.ago(150)::text, 'a day before the link is the host''s to say');
select is(pg_temp.held(2, 102), 'Ines 100 40 30', 'and the hours since then are read');

-- ── an engagement that ended ──
select lives_ok(format('update public.session_practitioner_engagements set valid_until = %L where id = %L', pg_temp.ago(35), pg_temp.u(501)), 'the engagement ends');
select is(pg_temp.held(2, 102), 'Ines 100 40', 'the hours inside its days are read, the one after them is not');
select is(pg_temp.missing(2, 102, 'Ines'), 'nothing', 'and an engagement that ended is an engagement');
select is(pg_temp.held(3, 103), 'Ines 39 20', 'the other business reads what it read');

-- ── what is missing ──
update public.party_links set hours_shared_at = now() where id in (pg_temp.u(705), pg_temp.u(706));
select is(pg_temp.held(2, 102), 'Ines 100 40, Lea, Tom', 'a shared teacher without an engagement for that business shows no hours');
select is(pg_temp.missing(2, 102, 'Tom') || ' ' || pg_temp.missing(2, 102, 'Lea'), 'engagement engagement', 'and the business is told that one is missing');
select is(pg_temp.host_reads(705, 'hours_missing') || ' ' || pg_temp.host_reads(706, 'hours_missing') || ' ' || pg_temp.host_reads(701, 'hours_missing'),
  'engagement supplier_link nothing', 'the host is told which step is left: the engagement, or the link of its supplier');
update public.party_links set state = 'revoked', revoked_at = now() where id = pg_temp.u(703);
select is(pg_temp.held(2, 102), 'Ines, Lea, Tom', 'without the link of the supplier no hours are those of that business');

-- ── a link ended and made again ──
update public.party_links set state = 'revoked', revoked_at = now() where id = pg_temp.u(702);
select is(pg_temp.held(3, 103), 'ERR DKU04', 'an ended link reads nothing');
insert into public.party_links (id, workspace_id, subject_kind, practitioner_id, target_workspace_id, state, request_id, requested_at, decided_at)
values (pg_temp.u(712), pg_temp.u(101), 'teacher', pg_temp.u(401), pg_temp.u(103), 'confirmed', gen_random_uuid(), now(), now());
select is(pg_temp.held(3, 103), 'ERR DKU04', 'made again it shares nothing by itself');
select is(pg_temp.j(pg_temp.share(712, 'true')) ->> 'hours_shared_from' || ' ' || pg_temp.held(3, 103), pg_temp.ago(0) || ' Ines', 'and starts with the day it is switched on');

-- ── the rented places ──
insert into public.members (id, workspace_id, status) values (pg_temp.u(801), pg_temp.u(101), 'customer');
insert into public.billing_party_links (id, workspace_id, member_id, target_workspace_id, state, request_id, requested_at, decided_at) values
  (pg_temp.u(811), pg_temp.u(101), pg_temp.u(801), pg_temp.u(102), 'confirmed', gen_random_uuid(), now() - interval '11 days', now() - interval '10 days');
insert into public.levels (id, workspace_id, name) values (pg_temp.u(901), pg_temp.u(101), 'Rez');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u(902), pg_temp.u(101), pg_temp.u(901), 'Salle', 0, 0, 10, 10), (pg_temp.u(903), pg_temp.u(101), pg_temp.u(901), 'Bureau', 20, 0, 10, 10);
create or replace function pg_temp.books(p_id int, p_from int, p_until int, p_rented boolean, p_status text) returns void language sql as $f$
  insert into public.reservations (id, workspace_id, company_id, member_id, office_id, starts_at, ends_at, status, rented)
  values (pg_temp.u(p_id), pg_temp.u(101), pg_temp.u(101), pg_temp.u(801), pg_temp.u(902), (pg_temp.ago(-p_from) + time '09:00') at time zone 'Europe/Paris',
          (pg_temp.ago(-p_until) + time '11:00') at time zone 'Europe/Paris', p_status, p_rented)
$f$;
do $d$
begin
  -- the places of the past are written as they stand in the database: what is booked now is booked ahead
  set local session_replication_role = replica;
  perform pg_temp.books(911, -20, -20, true, 'completed'), pg_temp.books(912, -12, -9, true, 'completed'), pg_temp.books(913, -5, -5, true, 'completed'),
          pg_temp.books(914, -4, -4, false, 'completed'), pg_temp.books(915, -3, -3, false, 'completed'),
          pg_temp.books(916, 5, 5, true, 'reserved'), pg_temp.books(917, 6, 6, true, 'cancelled'), pg_temp.books(918, 7, 7, false, 'reserved');
  -- one that was booked as any other and is charged as a rental, and one whose charge was taken back
  insert into public.reservation_charges (workspace_id, company_id, reservation_id, member_id, rental_revision, unit, units, unit_fee_cents, amount_cents, vat_percent,
                                          period, description, ledger_charge_id, ledger_reversal_id, reversed_at)
  values (pg_temp.u(101), pg_temp.u(101), pg_temp.u(915), pg_temp.u(801), 1, 'hour', 2, 1500, 3000, 20, to_char(pg_temp.ago(3), 'YYYY-MM'), 'Salle', gen_random_uuid(), null, null),
         (pg_temp.u(101), pg_temp.u(101), pg_temp.u(918), pg_temp.u(801), 1, 'hour', 2, 1500, 3000, 20, to_char(pg_temp.ago(-7), 'YYYY-MM'), 'Salle', gen_random_uuid(), gen_random_uuid(), now());
  set local session_replication_role = origin;
end $d$;
select is(pg_temp.rented(2, 102), '-12 -5 -3 5',
  'rented are the bookings marked so and those with a rental charge, from the day of the link: one that ran on that day is among them');
select is((select r -> 'charge_cents' from jsonb_array_elements(pg_temp.j(pg_temp.as_user(2, format('select public.linked_rentals_v1(%L)::text', pg_temp.u(102)))) #> '{0,rentals}') r
            where (r ->> 'from')::timestamptz::date = pg_temp.ago(3)), '3000'::jsonb, 'with the charge that stands');
select is((select array_agg(k order by k) from jsonb_object_keys(pg_temp.j(pg_temp.as_user(2, format('select public.linked_rentals_v1(%L)::text', pg_temp.u(102)))) #> '{0,rentals,0}') k),
  array['charge_cents', 'currency', 'from', 'place', 'until'], 'and the keys an app of the last release reads');
select is(pg_temp.rented(4, 104), null, 'a business nobody linked rents nothing');
update public.billing_party_links set state = 'revoked', revoked_at = now() where id = pg_temp.u(811);
select is(pg_temp.rented(2, 102), null, 'an ended link shows none');
insert into public.billing_party_links (id, workspace_id, member_id, target_workspace_id, state, request_id, requested_at, decided_at) values
  (pg_temp.u(812), pg_temp.u(101), pg_temp.u(801), pg_temp.u(102), 'confirmed', gen_random_uuid(), now() - interval '4 days', now() - interval '4 days');
select is(pg_temp.rented(2, 102), '-3 5', 'made again, it shows those from its own day on');

-- ── who may call what ──
select ok(not has_function_privilege('anon', 'public.share_party_link_hours_v1(uuid, boolean, date)', 'execute')
      and not has_function_privilege('anon', 'public.party_link_hours_v1(uuid, uuid, date, date)', 'execute')
      and not has_function_privilege('anon', 'public.linked_rentals_v1(uuid)', 'execute'), 'nobody reads or shares without signing in');
select ok(not has_function_privilege('authenticated', 'public.party_link_engagements(public.party_links)', 'execute')
      and not has_function_privilege('authenticated', 'public.party_link_hours_from(public.party_links)', 'execute')
      and not has_function_privilege('authenticated', 'public.party_link_hours_missing(public.party_links)', 'execute'), 'and the helpers are the server''s own');

select * from finish();
rollback;
