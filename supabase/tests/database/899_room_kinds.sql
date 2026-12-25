-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The kinds of rooms of a business are a list: whatever spelling a room or a service is written with finds its kind there or
-- adds it, the rows from before are brought to one spelling without losing one, and the free times are found by it.
-- Rolled back.
begin;
select plan(20);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00546630' || lpad(n::text, 4, '0'))::uuid;
$$;
-- [p_sql] as person n (an assistant acting for them with p_agent): its value, or the refusal's state and reason
create function pg_temp.run_as(n int, p_sql text, p_agent boolean default false) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')
    || case when p_agent then '{"client_id": "an-assistant"}'::jsonb else '{}'::jsonb end)::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- the kinds of business w, in the order of the alphabet
create function pg_temp.kinds(w int) returns text language sql stable as $$
  select coalesce(string_agg('[' || k.name || ']', ' ' order by lower(k.name)), 'none')
    from public.session_room_kinds k where k.workspace_id = pg_temp.u(w);
$$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'kinds5466-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
select pg_temp.u(w), 'Studio ' || w, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(o),
       '{"services": true, "sessions": true, "sessionAppointments": true}' from (values (101, 1), (102, 3)) x(w, o);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(102), pg_temp.u(3), true, true, 'active', '2026-01-01');

-- ── the rows from before ──
-- as an installation holds them: typed by hand, twice, with blanks, one kind on a service alone, a room without a kind
insert into public.session_rooms (id, workspace_id, name, capacity)
select pg_temp.u(400 + n::int), pg_temp.u(case n when 6 then 102 else 101 end), name, 12
  from unnest(array['A', 'B', 'C', 'D', 'E', 'Theirs']) with ordinality x(name, n);
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery, session_step_minutes)
select pg_temp.u(300 + n::int), pg_temp.u(101), name, 0, 60, 'appointment', 1, 'on_site', 60
  from unnest(array['Consultation', 'Massage', 'Sauna']) with ordinality x(name, n);
do $$ begin
  alter table public.session_rooms disable trigger user;
  alter table public.services disable trigger user;
  update public.session_rooms r set kind = x.kind, created_datetime = x.made, modified_datetime = x.changed, revision = x.revision
    from (values (401, 'studio', date '2026-01-01', date '2026-02-01', 4), (402, 'Studio ', '2026-01-02', '2026-02-02', 5),
                 (403, 'Studio', '2026-01-03', '2026-02-03', 6), (404, null, '2026-01-04', '2026-02-04', 7),
                 (405, 'Cabin', '2026-01-06', '2026-02-05', 8), (406, 'STUDIO', '2026-01-01', '2026-02-06', 9)) x(id, kind, made, changed, revision)
   where r.id = pg_temp.u(x.id);
  update public.services s set room_kind = x.kind, created_datetime = x.made, modified_datetime = x.changed
    from (values (301, 'STUDIO', date '2026-01-01', date '2026-02-01'), (302, 'cabin', '2026-01-05', '2026-02-02'),
                 (303, 'Wellness', '2026-01-05', '2026-02-03')) x(id, kind, made, changed)
   where s.id = pg_temp.u(x.id);
  alter table public.session_rooms enable trigger user;
  alter table public.services enable trigger user;
end $$;
create temp table before as
  select id, modified_datetime, modified_by_user, revision from public.session_rooms where workspace_id in (pg_temp.u(101), pg_temp.u(102))
  union all select id, modified_datetime, modified_by_user, 0 from public.services where workspace_id = pg_temp.u(101);

-- BEGIN UPGRADE 1366_room_kinds.sql
-- one kind of each spelling in use, letter case and blanks at the ends aside: the spelling most rooms and services have, then
-- the oldest. The rows take the list's spelling; nobody changed them, so their stamps and revisions stay
alter table public.session_rooms disable trigger user;
alter table public.services disable trigger user;
insert into public.session_room_kinds (workspace_id, name)
select distinct on (g.workspace_id, lower(g.name)) g.workspace_id, g.name
  from (select u.workspace_id, btrim(u.name) as name, count(*) as uses, min(u.since) as since
          from (select r.workspace_id, r.kind as name, r.created_datetime as since from public.session_rooms r where r.kind is not null
                union all
                select s.workspace_id, s.room_kind, s.created_datetime from public.services s where s.room_kind is not null) u
         group by u.workspace_id, btrim(u.name)) g
 order by g.workspace_id, lower(g.name), g.uses desc, g.since, g.name
on conflict do nothing;
update public.session_rooms r set kind = k.name
  from public.session_room_kinds k
 where k.workspace_id = r.workspace_id and lower(k.name) = lower(btrim(r.kind)) and r.kind <> k.name;
update public.services s set room_kind = k.name
  from public.session_room_kinds k
 where k.workspace_id = s.workspace_id and lower(k.name) = lower(btrim(s.room_kind)) and s.room_kind <> k.name;
alter table public.session_rooms enable trigger user;
alter table public.services enable trigger user;
-- END UPGRADE

select is(pg_temp.kinds(101), '[cabin] [Studio] [Wellness]', 'one kind of each spelling: the one used most, then the oldest');
select is(pg_temp.kinds(102), '[STUDIO]', 'another business keeps its own');
select is((select string_agg(coalesce(kind, '-'), ' ' order by name collate "C") from public.session_rooms where workspace_id = pg_temp.u(101)),
          'Studio Studio Studio - cabin', 'every room keeps its kind, and one without a kind stays without');
select is((select string_agg(room_kind, ' ' order by name collate "C") from public.services where workspace_id = pg_temp.u(101)),
          'Studio cabin Wellness', 'and every service');
select is((select count(*)::int from before b
            where not exists (select 1 from public.session_rooms r where r.id = b.id and r.modified_datetime = b.modified_datetime
                                 and r.modified_by_user is not distinct from b.modified_by_user and r.revision = b.revision)
              and not exists (select 1 from public.services s where s.id = b.id and s.modified_datetime = b.modified_datetime
                                 and s.modified_by_user is not distinct from b.modified_by_user)),
          0, 'nobody changed them: their stamps and revisions stay');

-- ── free times are found ──
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(501), pg_temp.u(101), 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301));
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, starts, ends, available)
select pg_temp.u(101), pg_temp.u(501), d, '09:00', '12:00', true from generate_series(1, 7) d;
create function pg_temp.times() returns text language sql as $$
  select pg_temp.run_as(2, format('select count(*)::text from public.session_free_times_v1(%L, %L, %L, %L)', pg_temp.u(101), pg_temp.u(301),
    pg_temp.u(501), public.workspace_today(pg_temp.u(101)) + 3));
$$;
select is(pg_temp.times(), '3', 'a service typed STUDIO finds the times of the rooms typed "studio" and "Studio "');

-- ── an app of the last release writes text ──
select is(pg_temp.run_as(1, format('insert into public.session_rooms (workspace_id, name, kind, capacity) values (%L, ''F'', ''  sTuDiO '', 4) returning kind',
                                   pg_temp.u(101))), 'Studio', 'a spelling of a kind there is takes the list''s own');
select is(pg_temp.run_as(1, format('update public.services set room_kind = ''WELLNESS'' where id = %L returning room_kind', pg_temp.u(301))),
          'Wellness', 'on a service too');
select is(pg_temp.times(), '0', 'no room is of that kind: no time is free');
select is(pg_temp.run_as(1, format('update public.session_rooms set kind = '' Hot room '' where id = %L returning kind', pg_temp.u(404))),
          'Hot room', 'a new spelling is kept without its blanks');
select is(pg_temp.kinds(101), '[cabin] [Hot room] [Studio] [Wellness]', 'and joins the list, once');
select is(pg_temp.run_as(1, format('update public.session_rooms set kind = null where id = %L returning coalesce(kind, ''any'')', pg_temp.u(404)))
            || ' ' || pg_temp.kinds(101), 'any [cabin] [Hot room] [Studio] [Wellness]', 'a kind nobody uses stays in the list');
select is(pg_temp.run_as(1, format('update public.session_rooms set kind = ''  '' where id = %L returning kind', pg_temp.u(404))),
          'ERR 23514', 'a blank is no kind');
select is(pg_temp.run_as(1, format('update public.session_rooms set kind = %L where id = %L returning kind', repeat('x', 41), pg_temp.u(404))),
          'ERR 23514', 'nor is a text too long for one');
select is(pg_temp.kinds(101), '[cabin] [Hot room] [Studio] [Wellness]', 'neither joined the list');

-- ── who reads and who writes ──
select is(pg_temp.run_as(2, 'select string_agg(name, '' '' order by name collate "C") from public.session_room_kinds'), 'Hot room Studio Wellness cabin',
          'a member reads the kinds of their business and of no other');
select is(pg_temp.run_as(1, format('insert into public.session_room_kinds (workspace_id, name) values (%L, ''Mine'') returning name', pg_temp.u(101))),
          'ERR 42501', 'nobody writes the list directly, not even the owner');
select is(pg_temp.run_as(2, format('insert into public.session_rooms (workspace_id, name, kind) values (%L, ''G'', ''Attic'') returning kind',
                                   pg_temp.u(101))), 'ERR 42501', 'a member without the right writes no room');
select is(pg_temp.kinds(101), '[cabin] [Hot room] [Studio] [Wellness]', 'and leaves no kind behind');
select is((select count(*)::int from public.export_tables where table_name = 'session_room_kinds' and required_permission is null), 1,
          'the kinds are exported with the rooms');

select * from finish();
rollback;
