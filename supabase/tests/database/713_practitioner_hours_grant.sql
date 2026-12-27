-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4690 step 4 (practitioner hours grant): a teacher's link to the business they run reads nothing by itself. The host
-- shares, explicitly, the classes the teacher held; the business reads them beside the host as its customer: the
-- teacher's name, and per class held its day, times, minutes and service, nothing else, where the
-- class was completed under an engagement through that business and since the day the host names (1458). Without
-- a shared, confirmed teacher link it is refused (DKU04); a reader needs a billing customers' right; an assistant
-- shares nothing. A span is at most a year. Withdrawn, or the link ended, the read is refused again. Rolled back.
begin;
select plan(16);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.as_user(n int, p_sql text, p_client boolean default false) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')
    || case when p_client then '{"client_id": "assistant-4690"}'::jsonb else '{}'::jsonb end)::text, true);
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
create or replace function pg_temp.share(n int, p_link int, p_share boolean, p_client boolean default false) returns text
language sql as $f$
  select pg_temp.as_user(n, format('select public.share_party_link_hours_v1(%L, %L)::text', pg_temp.u(p_link), p_share), p_client)
$f$;
create or replace function pg_temp.hours(n int, p_ws int, p_from text default '2026-11-01', p_to text default '2026-11-30')
returns text language sql as $f$
  select pg_temp.as_user(n, format('select public.party_link_hours_v1(%L, %L, %L::date, %L::date)::text',
    pg_temp.u(p_ws), pg_temp.u(101), p_from, p_to))
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- the host studio (101: owner 1, a coworker 4 who manages the services), Inès's business (102: owner 2, a plain
-- member 3), another business (103: owner 5)
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'hours4690-' || n || '@deskilo.test', '',
       now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Soleil', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "sessions": true}',
   '{"member": ["manageServices"]}'),
  (pg_temp.u(102), 'Inès Yoga', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(2), '{}', '{}'),
  (pg_temp.u(103), 'Elsewhere', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(5), '{}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(2), true, true, 'active'),
  (pg_temp.u(203), pg_temp.u(102), pg_temp.u(3), false, false, 'active'),
  (pg_temp.u(205), pg_temp.u(103), pg_temp.u(5), true, true, 'active');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 1500, 60, 'class', 12, 'on_site');
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(401), pg_temp.u(101), 'Inès'),
  (pg_temp.u(402), pg_temp.u(101), 'Tom');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(401), pg_temp.u(301)), (pg_temp.u(101), pg_temp.u(402), pg_temp.u(301));
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(451), pg_temp.u(101), '1', 'Mats');
-- Inès works for the studio through her business, its supplier
do $d$
begin
  insert into public.session_practitioner_engagements (id, workspace_id, practitioner_id, kind, valid_from) values
    (pg_temp.u(471), pg_temp.u(101), pg_temp.u(401), 'contractor', '2026-10-01');
  insert into public.session_practitioner_engagement_suppliers (engagement_id, workspace_id, supplier_id) values
    (pg_temp.u(471), pg_temp.u(101), pg_temp.u(451));
end $d$;
-- the classes: two held, one cancelled, one ahead, one of another
-- teacher, one before the span
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values (pg_temp.u(351), pg_temp.u(101), 'Studio', 'yoga', 12);
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state) values
  (pg_temp.u(501), pg_temp.u(101), pg_temp.u(301), pg_temp.u(401), pg_temp.u(351), '2026-11-03 09:30+01', '2026-11-03 10:30+01', 12, 'single', 'completed'),
  (pg_temp.u(502), pg_temp.u(101), pg_temp.u(301), pg_temp.u(401), pg_temp.u(351), '2026-11-10 09:30+01', '2026-11-10 10:15+01', 12, 'single', 'completed'),
  (pg_temp.u(503), pg_temp.u(101), pg_temp.u(301), pg_temp.u(401), pg_temp.u(351), '2026-11-17 09:30+01', '2026-11-17 10:30+01', 12, 'single', 'cancelled'),
  (pg_temp.u(504), pg_temp.u(101), pg_temp.u(301), pg_temp.u(401), pg_temp.u(351), now() + interval '1 day', now() + interval '1 day 1 hour', 12, 'single', 'scheduled'),
  (pg_temp.u(505), pg_temp.u(101), pg_temp.u(301), pg_temp.u(402), pg_temp.u(351), '2026-11-04 09:30+01', '2026-11-04 10:30+01', 12, 'single', 'completed'),
  (pg_temp.u(506), pg_temp.u(101), pg_temp.u(301), pg_temp.u(401), pg_temp.u(351), '2026-10-27 09:30+01', '2026-10-27 10:30+01', 12, 'single', 'completed');
-- Inès's link to her business and the supplier's, both confirmed (1108)
insert into public.party_links (id, workspace_id, subject_kind, practitioner_id, supplier_id, target_workspace_id, state,
                                request_id, requested_at, decided_at) values
  (pg_temp.u(601), pg_temp.u(101), 'teacher', pg_temp.u(401), null, pg_temp.u(102), 'confirmed', gen_random_uuid(), now(), now()),
  (pg_temp.u(602), pg_temp.u(101), 'supplier', null, pg_temp.u(451), pg_temp.u(102), 'confirmed', gen_random_uuid(), now(), now());

-- ── before the grant ──
select is(pg_temp.hours(2, 102), 'ERR DKU04', 'the link alone reads nothing: unshared, the hours are refused');

-- ── the grant ──
select is(pg_temp.share(4, 601, true, true), 'ERR DKN01', 'an assistant shares nothing');
select is(pg_temp.share(2, 601, true), 'ERR DKU04', 'the business asked does not grant itself the host''s hours');
select is(pg_temp.share(4, 602, true), 'ERR DKU04', 'a supplier''s link has no hours to share');
select is(pg_temp.j(pg_temp.share(4, 601, true)) ->> 'changed', 'true', 'who manages the services shares a teacher''s hours');
select is(pg_temp.j(pg_temp.share(4, 601, true)) ->> 'changed', 'false', 'the same answer again changes nothing');
select ok((select hours_shared_by = pg_temp.u(204) from public.party_links where id = pg_temp.u(601)), 'who granted it is kept');
select is(pg_temp.j(pg_temp.as_user(4, format('select public.party_links_v1(%L, %L)::text', pg_temp.u(101), 'teacher')))
            -> 0 ->> 'hours_shared', 'true', 'the host reads that the teacher''s hours are shared');

-- ── the read ──
update public.party_links set hours_shared_from = '2026-10-01' where id = pg_temp.u(601);
select is(jsonb_array_length(pg_temp.j(pg_temp.hours(2, 102)) -> 0 -> 'classes'), 2,
  'the business reads the classes held in the span: completed, of this teacher, nothing ahead');
select is(pg_temp.j(pg_temp.hours(2, 102)) -> 0 ->> 'teacher', 'Inès', 'with the teacher''s name');
select is((select array_agg(k order by k) from jsonb_object_keys(pg_temp.j(pg_temp.hours(2, 102)) -> 0 -> 'classes' -> 0) k),
  array['day', 'ends_at', 'minutes', 'service', 'starts_at'], 'a class says its day, times, minutes and service, nothing else');
select is((select sum((c ->> 'minutes')::int)::int from jsonb_array_elements(pg_temp.j(pg_temp.hours(2, 102)) -> 0 -> 'classes') c),
  105, 'the minutes add up: an hour and three quarters');
select is(pg_temp.hours(3, 102), 'ERR DKN01', 'a plain member of the business reads none');
select is(pg_temp.hours(2, 102, '2026-01-01', '2027-06-30'), 'ERR DKU07', 'a span is at most a year');
select is(pg_temp.hours(5, 103), 'ERR DKU04', 'another business learns nothing of the host');

-- ── withdrawn, or the link ended ──
select pg_temp.share(4, 601, false);
update public.party_links set hours_shared_at = now(), hours_shared_by = null, state = 'revoked', revoked_at = now()
 where id = pg_temp.u(601);
select is(pg_temp.hours(2, 102), 'ERR DKU04', 'once the link ended, a grant still on it reads nothing');

select * from finish();
rollback;
