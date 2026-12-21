-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1258: the services an engagement covers and the engagement each session is given under. Dalia is employed for the
-- classes and contracted for the private lessons: her class takes the employment, her lesson the contract. Emil is the
-- owner and a contractor for everything at once: his session takes neither, waits in the list, and the owner chooses one;
-- an engagement of another practitioner and a choice made from an older read are refused, an assistant and another
-- business's owner choose nothing, and an assistant reads the list by its words, with no supplier. A practitioner kept from
-- before takes "not stated", one without any engagement takes none, and neither waits in the list. A session moved to
-- another practitioner takes theirs again. An engagement ended lists its sessions still to come; a completed session keeps
-- the engagement it was given under, even when the engagement ends after it. The services an engagement covers are among
-- those its practitioner gives, are read with the engagement, are not read by a member who does not manage the services,
-- are not written by an assistant, and an older app's save leaves them as they are. Rolled back.
begin;
select plan(31);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004353' || lpad(n::text, 4, '0'))::uuid;
$$;
-- [p_sql] as user [n] (with [p_claims] added to the token), in its own subtransaction: its answer, 'ok' for none, or
-- 'ERR <state>: <message>'
create function pg_temp.as_user(n int, p_sql text, p_claims jsonb default '{}'::jsonb) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims',
    (json_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::jsonb || p_claims)::text, true);
  execute 'set local role authenticated';
  execute p_sql into v;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(nullif(v, ''), 'ok');
exception when others then
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return 'ERR ' || sqlstate || ': ' || sqlerrm;
end $f$;
-- the business's day, and a day [n] days from it
create function pg_temp.d(n int default 0) returns date language sql as $f$
  select public.workspace_today(pg_temp.u(101)) + n
$f$;
-- the save of practitioner [p] giving [p_services], over its revision, with [p_engagements] (null: an older app's)
create function pg_temp.save_sql(p int, p_services int[], p_engagements jsonb) returns text language sql as $f$
  select format(
    $s$select left(public.session_practitioner_save_v1(%L, %L, %L, '', %L::uuid[], '[]'::jsonb, %s%s)::text, 0)$s$,
    pg_temp.u(101), pg_temp.u(p), (select display_name from public.session_practitioners where id = pg_temp.u(p)),
    (select array_agg(pg_temp.u(s)) from unnest(p_services) s)::text,
    (select revision from public.session_practitioners where id = pg_temp.u(p)),
    case when p_engagements is null then '' else format(', %L::jsonb', p_engagements::text) end)
$f$;
-- practitioner [p]'s engagement of [p_kind] that runs on [p_day]
create function pg_temp.engagement(p int, p_kind text, p_day date default null) returns uuid language sql as $f$
  select id from public.session_practitioner_engagements
   where practitioner_id = pg_temp.u(p) and kind = p_kind
     and daterange(valid_from, valid_until, '[)') @> coalesce(p_day, pg_temp.d())
$f$;
-- the word of the engagement session [s] is given under ('-' for none)
create function pg_temp.kind_of(s int) returns text language sql as $f$
  select coalesce((select e.kind from public.sessions x
                     join public.session_practitioner_engagements e on e.id = x.engagement_id
                    where x.id = pg_temp.u(s)), '-')
$f$;
-- session [s] given the engagement [e] over [p_revision] (null: its revision now)
create function pg_temp.set_sql(s int, e uuid, p_revision int default null) returns text language sql as $f$
  select format($s$select left(public.session_engagement_set_v1(%L, %L, %L, %s)::text, 0)$s$,
                pg_temp.u(101), pg_temp.u(s), e,
                coalesce(p_revision, (select revision from public.sessions where id = pg_temp.u(s))))
$f$;
create function pg_temp.open_sql(p_expr text) returns text language sql as $f$
  select format($s$select (%s)::text from jsonb_array_elements(public.session_engagement_open_v1(%L)) x$s$,
                p_expr, pg_temp.u(101))
$f$;
-- session [s] of practitioner [p] giving service [v], [n] days from today at [p_at]
create function pg_temp.session(s int, p int, v int, n int, p_at time) returns void language sql as $f$
  insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
  values (pg_temp.u(s), pg_temp.u(101), pg_temp.u(v), pg_temp.u(p), pg_temp.u(601),
          (pg_temp.d(n) + p_at) at time zone 'Europe/London', (pg_temp.d(n) + p_at + interval '1 hour') at time zone 'Europe/London',
          5, 'single', 'scheduled')
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'engagement4353-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 4) n;
-- 1 the owner, 2 an admin, 3 a member who teaches here, 4 the owner of another business
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Studio 4353', 'GB', 'GBP', 'Europe/London', pg_temp.u(1),
   '{"services": true, "sessions": true, "moneyTab": true, "purchases": true}'),
  (pg_temp.u(102), 'Elsewhere 4353', 'GB', 'GBP', 'Europe/London', pg_temp.u(4),
   '{"services": true, "sessions": true, "moneyTab": true, "purchases": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active'),
  (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active');
insert into public.suppliers (id, workspace_id, supplier_number, name) values
  (pg_temp.u(351), pg_temp.u(101), '1', 'Dalia Okafor Coaching');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 0, 60, 'class', 5, 'on_site'),
  (pg_temp.u(302), pg_temp.u(101), 'Private lesson', 0, 60, 'class', 5, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(601), pg_temp.u(101), 'Studio', 'studio', 10);
-- Dalia, Emil, one kept from before ("not stated") and Fay, added since with no engagement; all give both
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(401), pg_temp.u(101), 'Dalia'), (pg_temp.u(402), pg_temp.u(101), 'Emil'),
  (pg_temp.u(403), pg_temp.u(101), 'Kept'), (pg_temp.u(404), pg_temp.u(101), 'Fay');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(p), pg_temp.u(v) from unnest(array[401, 402, 403, 404]) p, unnest(array[301, 302]) v;
delete from public.session_practitioner_engagements where practitioner_id in (pg_temp.u(401), pg_temp.u(402), pg_temp.u(404));
insert into public.session_practitioner_engagements (workspace_id, practitioner_id, kind)
select pg_temp.u(101), pg_temp.u(403), 'unstated'
 where not exists (select 1 from public.session_practitioner_engagements where practitioner_id = pg_temp.u(403));

-- ── the services an engagement covers ──
select is(pg_temp.as_user(1, pg_temp.save_sql(401, array[301, 302], jsonb_build_array(
            jsonb_build_object('kind', 'employee', 'valid_from', pg_temp.d(-60), 'member_id', pg_temp.u(203),
                               'service_ids', jsonb_build_array(pg_temp.u(301))),
            jsonb_build_object('kind', 'contractor', 'valid_from', pg_temp.d(-60), 'supplier_id', pg_temp.u(351),
                               'service_ids', jsonb_build_array(pg_temp.u(302)))))), 'ok',
          'the owner makes Dalia an employee for the classes and a contractor for the lessons');
select is((select string_agg(e.kind || ':' || sv.name, ',' order by e.kind)
             from public.session_practitioner_engagement_services x
             join public.session_practitioner_engagements e on e.id = x.engagement_id
             join public.services sv on sv.id = x.service_id where e.practitioner_id = pg_temp.u(401)),
          'contractor:Private lesson,employee:Yoga', 'each engagement covers its own service');
select is(pg_temp.as_user(1, pg_temp.save_sql(404, array[301], jsonb_build_array(
            jsonb_build_object('kind', 'owner', 'valid_from', pg_temp.d(-60), 'service_ids', jsonb_build_array(pg_temp.u(302)))))),
          'ERR DKO01: the practitioner gives this service', 'an engagement covers only services its practitioner gives');
select is((select count(*)::int from public.session_practitioner_engagements where practitioner_id = pg_temp.u(404)), 0,
          'and nothing of that save is kept');
select is(pg_temp.as_user(1, pg_temp.save_sql(402, array[301, 302], jsonb_build_array(
            jsonb_build_object('kind', 'owner', 'valid_from', pg_temp.d(-60)),
            jsonb_build_object('kind', 'contractor', 'valid_from', pg_temp.d(-60), 'supplier_id', pg_temp.u(351))))), 'ok',
          'Emil is the owner and a contractor at once, for everything');
select is(pg_temp.as_user(1, format($s$select string_agg(x::text, ',') from jsonb_array_elements(
            public.session_practitioner_engagements_v1(%L, %L)) e, jsonb_array_elements_text(e -> 'service_ids') x
            where e ->> 'kind' = 'employee'$s$, pg_temp.u(101), pg_temp.u(401))), pg_temp.u(301)::text,
          'the reader names the services an engagement covers');

-- ── a session takes its engagement ──
do $$
begin
  perform pg_temp.session(701, 401, 301, 7, '10:00');
  perform pg_temp.session(702, 401, 302, 7, '12:00');
  perform pg_temp.session(703, 402, 301, 8, '10:00');
  perform pg_temp.session(704, 403, 301, 8, '12:00');
  perform pg_temp.session(705, 404, 301, 9, '10:00');
  perform pg_temp.session(706, 401, 301, -3, '10:00');
end $$;
select is(pg_temp.kind_of(701), 'employee', 'Dalia''s class is given as an employee');
select is(pg_temp.kind_of(702), 'contractor', 'and her lesson as a contractor');
select is(pg_temp.kind_of(703), '-', 'with two engagements in force, nothing is guessed');
select is(pg_temp.kind_of(704), 'unstated', 'a practitioner kept from before gives it "not stated"');
select is(pg_temp.kind_of(705), '-', 'one without any engagement gives it under none, as before');

-- ── the list of sessions waiting for a choice ──
select is(pg_temp.as_user(1, pg_temp.open_sql($e$string_agg((x ->> 'practitioner_name') || ':'
            || (select string_agg(c ->> 'kind', '+' order by c ->> 'kind') from jsonb_array_elements(x -> 'choices') c), ',')$e$)),
          'Emil:contractor+owner', 'Emil''s session waits, with both engagements to choose from, and no other');
select is(pg_temp.as_user(1, pg_temp.open_sql($e$bool_or(x::text like '%supplier%' or x::text like '%member%')$e$),
                          '{"client_id": "assistant"}'::jsonb), 'false',
          'an assistant reads the list by its words, never a supplier or a member');
select is(pg_temp.as_user(3, pg_temp.open_sql('count(*)')) like 'ERR DKN01%', true,
          'a member who does not manage the services reads no list');

-- ── choosing ──
select is(pg_temp.as_user(1, pg_temp.set_sql(703, pg_temp.engagement(401, 'employee'))),
          'ERR DKO01: This engagement has ended or is not this practitioner''s',
          'another practitioner''s engagement is refused in words');
select is(pg_temp.as_user(1, pg_temp.set_sql(703, pg_temp.engagement(402, 'contractor'),
            (select revision - 1 from public.sessions where id = pg_temp.u(703)))),
          'ERR DKO05: the session changed since it was read', 'a choice made from an older read is refused');
select is(pg_temp.as_user(1, pg_temp.set_sql(703, pg_temp.engagement(402, 'contractor')), '{"client_id": "assistant"}'::jsonb)
          like 'ERR DKN01%', true, 'an assistant chooses nothing');
select is(pg_temp.as_user(4, pg_temp.set_sql(703, pg_temp.engagement(402, 'contractor'))) like 'ERR DKN01%', true,
          'nor does another business''s owner');
select is(pg_temp.kind_of(703), '-', 'and nothing refused is kept');
select is(pg_temp.as_user(1, pg_temp.set_sql(703, pg_temp.engagement(402, 'contractor'))), 'ok',
          'the owner gives Emil''s session his contract');
select is(pg_temp.kind_of(703) || ' ' || (select revision from public.sessions where id = pg_temp.u(703)), 'contractor 2',
          'it is kept, and the session''s revision moves on');
select is(pg_temp.as_user(1, pg_temp.open_sql('count(*)')), '0', 'and nothing waits any more');

-- ── moved, ended, completed ──
update public.sessions set practitioner_id = pg_temp.u(403) where id = pg_temp.u(701);
select is(pg_temp.kind_of(701), 'unstated', 'a session moved to another practitioner takes theirs');
select is(pg_temp.as_user(1, pg_temp.save_sql(401, array[301, 302], jsonb_build_array(jsonb_build_object(
            'id', pg_temp.engagement(401, 'contractor'), 'valid_until', pg_temp.d(1))))), 'ok',
          'the owner ends Dalia''s contract tomorrow');
select is(pg_temp.as_user(1, pg_temp.open_sql($e$string_agg((x ->> 'engagement_kind') || ':'
            || jsonb_array_length(x -> 'choices'), ',')$e$)),
          'contractor:0', 'her lesson after it is listed for reassignment, with no engagement covering it');
select is(pg_temp.kind_of(706), 'employee', 'Dalia''s class three days ago was given as an employee');
update public.sessions set state = 'completed' where id = pg_temp.u(706);
select is(pg_temp.as_user(1, pg_temp.set_sql(706, pg_temp.engagement(401, 'contractor'))),
          'ERR DKO01: a completed session keeps the engagement it was given under', 'a completed session keeps its engagement');
select is(pg_temp.as_user(1, pg_temp.save_sql(401, array[301, 302], jsonb_build_array(
            jsonb_build_object('id', pg_temp.engagement(401, 'employee'), 'valid_until', pg_temp.d(-1)),
            jsonb_build_object('kind', 'employee', 'valid_from', pg_temp.d(-1), 'member_id', pg_temp.u(203))))) || ' '
          || pg_temp.kind_of(706) || ' ' || ((select engagement_id from public.sessions where id = pg_temp.u(706))
                                             = pg_temp.engagement(401, 'employee', pg_temp.d(-3)))::text,
          'ok employee true', 'a change of engagement after it leaves the completed session as it was');

-- ── who reads and writes the services an engagement covers ──
-- an assistant reads no service, so the service's own rule may refuse its write before the deny policy does
select is(pg_temp.as_user(3, $s$select count(*)::text from public.session_practitioner_engagement_services$s$), '0',
          'a member who does not manage the services reads none');
select is(regexp_replace(pg_temp.as_user(1, format($s$insert into public.session_practitioner_engagement_services
            (engagement_id, workspace_id, service_id) values (%L, %L, %L)$s$, pg_temp.engagement(402, 'owner'), pg_temp.u(101),
            pg_temp.u(301)), '{"client_id": "assistant"}'::jsonb), '^ERR (42501|DKN01|DKO01):.*$', 'refused'), 'refused',
          'an assistant writes none');
select is(pg_temp.as_user(1, pg_temp.save_sql(401, array[301, 302], null)) || ' '
          || (select count(*) from public.session_practitioner_engagement_services x
                join public.session_practitioner_engagements e on e.id = x.engagement_id
               where e.practitioner_id = pg_temp.u(401)),
          'ok 2', 'an older app''s save leaves them as they are');

select * from finish();
rollback;
