-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3636 (1095, studio S7 PR 3b): a copied week. A session copied becomes an entry of one date that names the session it
-- was copied from; its sessions are made when the draft is published. The same session copied into the same date again is
-- refused (DKO01 already_copied) with its position, so a copy sent twice makes nothing twice. A week of three copies whose
-- last clashes applies none. A copy names both the entry and the date or neither, and keeps them when changed. Rolled back.
begin;
select plan(9);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00003695' || lpad(n::text, 4, '0'))::uuid;
$$;
-- a statement as person n; its error with detail and hint, or its value
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text; h text;
begin
  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail, h = pg_exception_hint;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '') || coalesce(' @' || nullif(h, ''), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- the week copied from: a week from today
create function pg_temp.d() returns date language sql stable as $$ select public.workspace_today(pg_temp.u(101)) + 7 $$;
-- a copy of entry p_source's session of the week copied from, into p_days later, as one date
create function pg_temp.copy(p_source int, p_days int) returns jsonb language sql stable as $$
  select jsonb_build_object('kind', 'entry', 'entry', jsonb_build_object('service_id', t.service_id,
    'practitioner_id', t.practitioner_id, 'room_id', t.room_id, 'weekday', extract(isodow from pg_temp.d() + p_days)::int,
    'starts_local', t.starts_local, 'duration_minutes', t.duration_minutes, 'capacity', t.capacity,
    'valid_from', pg_temp.d() + p_days, 'valid_until', pg_temp.d() + p_days,
    'copied_from_entry_id', t.id, 'copied_from_date', pg_temp.d()))
    from public.session_timetable_entries t where t.id = pg_temp.u(p_source);
$$;
-- a draft of these changes saved and published as person 1, in one go
create function pg_temp.publish(p_items jsonb, p_request int) returns text language sql as $$
  select pg_temp.run_as(1, format($s$select public.session_change_set_publish(pg_temp.u(101), (s ->> 'set_id')::uuid, 1,
    pg_temp.u(%s))::text from (select public.session_change_set_save(pg_temp.u(101), null, null, 'Copy', %L::jsonb) s) x$s$,
    p_request, p_items));
$$;
create function pg_temp.entries() returns int language sql stable as $$
  select count(*)::int from public.session_timetable_entries where workspace_id = pg_temp.u(101);
$$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'studio3695-1@example.test',
        '', now(), now(), now());
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Studio copy', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "sessions": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 1500, 60, 'class', 12, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12),
  (pg_temp.u(402), pg_temp.u(101), 'Studio 2', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana'),
  (pg_temp.u(502), pg_temp.u(101), 'Ben');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), p, pg_temp.u(301) from unnest(array[pg_temp.u(501), pg_temp.u(502)]) p;
-- the week copied from: Ana weekly in Studio 1 at 10:00 for four weeks; one date each of Ben in Studio 2 at 10:00 and at
-- 12:00, and of Ana in Studio 2 at 10:00 (as entered then, before her weekly class)
insert into public.session_timetable_entries (id, workspace_id, service_id, practitioner_id, room_id, weekday, starts_local,
  duration_minutes, capacity, valid_from, valid_until)
select pg_temp.u(n), pg_temp.u(101), pg_temp.u(301), pg_temp.u(p), pg_temp.u(r), extract(isodow from pg_temp.d())::int,
       at::time, 60, 12, pg_temp.d(), pg_temp.d() + case when n = 701 then 21 else 0 end
  from (values (701, 501, 401, '10:00'), (702, 502, 402, '10:00'), (703, 502, 402, '12:00'), (704, 501, 402, '10:00'))
       v(n, p, r, at);
select public.session_generate(pg_temp.u(701), public.session_horizon(pg_temp.u(101)));

-- ── a copy ──
select alike(pg_temp.publish(jsonb_build_array(pg_temp.copy(702, 7)), 901), '{%"applied": [{%',
             'a copied session is published');
select is((select copied_from_entry_id::text || ' ' || copied_from_date::text || ' ' || valid_from::text || ' '
                  || valid_until::text from public.session_timetable_entries
            where workspace_id = pg_temp.u(101) and copied_from_entry_id is not null),
          pg_temp.u(702)::text || ' ' || pg_temp.d()::text || ' ' || (pg_temp.d() + 7)::text || ' ' || (pg_temp.d() + 7)::text,
          'it is an entry of one date naming the session it was copied from');
select is((select count(*)::int from public.sessions s join public.session_timetable_entries t on t.id = s.entry_id
            where t.copied_from_entry_id = pg_temp.u(702) and s.state = 'scheduled'
              and (s.starts_at at time zone 'Europe/Paris')::date = pg_temp.d() + 7), 1,
          'its session is made on the new date');
select is(pg_temp.publish(jsonb_build_array(pg_temp.copy(702, 7)), 902),
          'ERR DKO01 already_copied @item:1 ' || (pg_temp.d() + 7)::text,
          'the same session copied into the same date again is refused, with its position');
select is(pg_temp.entries(), 5, 'and makes nothing twice');

-- ── a week of three copies, the last clashing ──
-- Ben at 10:00 and 12:00 into the week after next; Ana's Studio 2 class into next week, where her weekly class in Studio 1
-- already takes her at 10:00
select alike(pg_temp.publish(jsonb_build_array(pg_temp.copy(702, 14), pg_temp.copy(703, 14), pg_temp.copy(704, 7)), 903),
             'ERR DKO02 practitioner_taken @item:3 %', 'a week whose last copy clashes is refused at that copy');
select is(pg_temp.entries(), 5, 'and applies none of it');

-- ── what a copy names ──
select alike(pg_temp.publish(jsonb_build_array(pg_temp.copy(703, 7) #- '{entry,copied_from_date}'), 904),
             'ERR 23514%', 'a copy names the entry and the date, or neither');
select is((select pg_temp.run_as(1, format($s$select public.session_entry_save(pg_temp.u(101), %L, %s, %L::jsonb) ->> 'revision'$s$,
    t.id, t.revision, jsonb_set(pg_temp.copy(702, 7) -> 'entry', '{starts_local}', '"11:00"')))
    from public.session_timetable_entries t where t.copied_from_entry_id = pg_temp.u(702))
  || ' ' || (select copied_from_entry_id::text from public.session_timetable_entries
              where workspace_id = pg_temp.u(101) and copied_from_entry_id is not null),
  '2 ' || pg_temp.u(702)::text, 'a copy changed keeps the session it was copied from');

select * from finish();
rollback;
