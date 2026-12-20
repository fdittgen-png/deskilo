-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #5310 (1231): a reservation series keeps its wall time across a clock change. Two workspaces, one in Europe/Paris and
-- one in America/New_York, whose clocks change on other weeks; the session's zone is UTC, as the app's is. The changes
-- are the next ones in each zone, found from the zone's own offsets, so the file never ages into the past.
-- A weekly series 09:00-12:00 over the spring and the autumn change keeps 09:00-12:00 on the clock on every occurrence,
-- and its instants move by the hour the clock moved. An occurrence whose start the clock skips or repeats is resolved
-- by session_wall_instant with the timetable's default policy ('earlier'); one the change leaves no time is skipped,
-- never booked shifted. convert_to_series books through the same path. Rolled back.
begin;
select plan(15);
set local timezone = 'UTC';

create function pg_temp.act_as(p_user uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
end;
$$;
create function pg_temp.u(p text) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-0000005310' || p)::uuid $$;
-- the UTC offset of a zone at noon on a day
create function pg_temp.off(p_zone text, p_day date) returns interval language sql as $$
  select (p_day + time '12:00') - (((p_day + time '12:00') at time zone p_zone) at time zone 'UTC') $$;
-- the next day, ten days ahead at least, on which the zone's clocks go forward (spring) or back (autumn)
create function pg_temp.change(p_zone text, p_spring boolean) returns date language sql as $$
  select min(d)::date
    -- utc-date: the search starts ten days ahead, so a day either way between UTC and the business changes no answer
    from generate_series((current_date + 10)::timestamp, (current_date + 400)::timestamp, interval '1 day') d
   where (case when p_spring then pg_temp.off(p_zone, d::date) > pg_temp.off(p_zone, d::date - 1)
               else pg_temp.off(p_zone, d::date) < pg_temp.off(p_zone, d::date - 1) end) $$;
-- the seat of a zone's workspace
create function pg_temp.seat(p_zone text) returns uuid language sql as $$
  select case when p_zone = 'Europe/Paris' then pg_temp.u('14') else pg_temp.u('24') end $$;
-- a series on that seat, as the owner: the wall times p_from-p_to on p_first, repeated until the end of p_until
create function pg_temp.series(p_zone text, p_first date, p_from time, p_to time, p_pattern text, p_until date)
returns jsonb language plpgsql as $$
declare v jsonb;
begin
  perform pg_temp.act_as(pg_temp.u('a1'));
  v := public.create_series((select s.workspace_id from public.seats s where s.id = pg_temp.seat(p_zone)),
                            pg_temp.seat(p_zone), (p_first + p_from) at time zone p_zone,
                            (p_first + p_to) at time zone p_zone, p_pattern,
                            (p_until + time '23:59') at time zone p_zone, null, null, null);
  reset role;
  return v;
end;
$$;
-- the series' occurrences as the clock reads them, in order: 'HH:MI-HH:MI ...'
create function pg_temp.walls(p_series jsonb, p_zone text) returns text language sql as $$
  select string_agg(to_char(r.starts_at at time zone p_zone, 'HH24:MI') || '-'
                    || to_char(r.ends_at at time zone p_zone, 'HH24:MI'), ' ' order by r.starts_at)
    from public.reservations r
   where r.series_id = (p_series ->> 'series_id')::uuid and r.status = 'reserved' $$;
-- the time between the series' first and last start
create function pg_temp.span(p_series jsonb) returns interval language sql as $$
  select max(r.starts_at) - min(r.starts_at)
    from public.reservations r
   where r.series_id = (p_series ->> 'series_id')::uuid and r.status = 'reserved' $$;
-- the series' start on a local day
create function pg_temp.start_on(p_series jsonb, p_zone text, p_day date) returns timestamptz language sql as $$
  select r.starts_at
    from public.reservations r
   where r.series_id = (p_series ->> 'series_id')::uuid and r.status = 'reserved'
     and (r.starts_at at time zone p_zone)::date = p_day $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u('a1'), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
        'a1@series-wall-time.test', '', now(), now(), now());
do $seed$
declare
  v_paris uuid;
  v_ny uuid;
begin
  perform pg_temp.act_as(pg_temp.u('a1'));
  v_paris := public.create_workspace('Series wall Paris', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null);
  v_ny := public.create_workspace('Series wall New York', 'US', 'USD', 'America/New_York', 'dev', false, null);
  reset role;
  -- every day and every minute open, far enough ahead for the next autumn change; no closure day in the way
  update public.workspaces
     set booking_rules = booking_rules ||
          '{"open_weekdays":[1,2,3,4,5,6,7],"granularity":"flexible","work_start_minutes":0,"work_end_minutes":1440,"min_duration_minutes":1,"advance_horizon_days":800,"max_series_days":180}'
   where id in (v_paris, v_ny);
  delete from public.closure_days where workspace_id in (v_paris, v_ny);
  -- per workspace: level > office > desk > seat (Paris 11-14, New York 21-24)
  insert into public.levels (id, workspace_id, name) values (pg_temp.u('11'), v_paris, 'L1'), (pg_temp.u('21'), v_ny, 'L1');
  insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
    (pg_temp.u('12'), v_paris, pg_temp.u('11'), 'O1', 0, 0, 10, 10),
    (pg_temp.u('22'), v_ny, pg_temp.u('21'), 'O1', 0, 0, 10, 10);
  insert into public.desks (id, workspace_id, office_id, x, y, w, h) values
    (pg_temp.u('13'), v_paris, pg_temp.u('12'), 1, 1, 4, 2),
    (pg_temp.u('23'), v_ny, pg_temp.u('22'), 1, 1, 4, 2);
  insert into public.seats (id, workspace_id, desk_id, x, y) values
    (pg_temp.u('14'), v_paris, pg_temp.u('13'), 1, 1),
    (pg_temp.u('24'), v_ny, pg_temp.u('23'), 1, 1);
  perform set_config('t.paris', v_paris::text, true);
end;
$seed$;

-- ── a weekly series 09:00-12:00 over each change keeps its wall time; the instants move by the hour ──────────────────
-- the Sunday before the change, the change, the Sunday after
do $s$
begin
  perform set_config('t.ps', pg_temp.series('Europe/Paris', pg_temp.change('Europe/Paris', true) - 7, '09:00', '12:00',
                                            'weekly', pg_temp.change('Europe/Paris', true) + 7)::text, true);
  perform set_config('t.pa', pg_temp.series('Europe/Paris', pg_temp.change('Europe/Paris', false) - 7, '09:00', '12:00',
                                            'weekly', pg_temp.change('Europe/Paris', false) + 7)::text, true);
  perform set_config('t.ns', pg_temp.series('America/New_York', pg_temp.change('America/New_York', true) - 7, '09:00',
                                            '12:00', 'weekly', pg_temp.change('America/New_York', true) + 7)::text, true);
  perform set_config('t.na', pg_temp.series('America/New_York', pg_temp.change('America/New_York', false) - 7, '09:00',
                                            '12:00', 'weekly', pg_temp.change('America/New_York', false) + 7)::text, true);
end;
$s$;
select is(pg_temp.walls(current_setting('t.ps')::jsonb, 'Europe/Paris'), '09:00-12:00 09:00-12:00 09:00-12:00',
  'Paris, spring: three Sundays, 09:00-12:00 on the clock each');
select is(pg_temp.span(current_setting('t.ps')::jsonb), interval '14 days' - interval '1 hour',
  'Paris, spring: the instants move an hour earlier');
select is(pg_temp.walls(current_setting('t.pa')::jsonb, 'Europe/Paris'), '09:00-12:00 09:00-12:00 09:00-12:00',
  'Paris, autumn: three Sundays, 09:00-12:00 on the clock each');
select is(pg_temp.span(current_setting('t.pa')::jsonb), interval '14 days' + interval '1 hour',
  'Paris, autumn: the instants move an hour later');
select is(pg_temp.walls(current_setting('t.ns')::jsonb, 'America/New_York'), '09:00-12:00 09:00-12:00 09:00-12:00',
  'New York, spring (another week): 09:00-12:00 on the clock each');
select is(pg_temp.span(current_setting('t.ns')::jsonb), interval '14 days' - interval '1 hour',
  'New York, spring: the instants move an hour earlier');
select is(pg_temp.walls(current_setting('t.na')::jsonb, 'America/New_York'), '09:00-12:00 09:00-12:00 09:00-12:00',
  'New York, autumn (another week): 09:00-12:00 on the clock each');
select is(pg_temp.span(current_setting('t.na')::jsonb), interval '14 days' + interval '1 hour',
  'New York, autumn: the instants move an hour later');

-- ── a start the clock skips or repeats is resolved by session_wall_instant's policy ──────────────────────────────────
-- daily, the day before the change and the change: the first day is the time as sent, the second the policy's answer
do $s$
begin
  perform set_config('t.pg', pg_temp.series('Europe/Paris', pg_temp.change('Europe/Paris', true) - 1, '02:30', '02:40',
                                            'daily', pg_temp.change('Europe/Paris', true))::text, true);
  perform set_config('t.pf', pg_temp.series('Europe/Paris', pg_temp.change('Europe/Paris', false) - 1, '02:30', '04:00',
                                            'daily', pg_temp.change('Europe/Paris', false))::text, true);
  perform set_config('t.ng', pg_temp.series('America/New_York', pg_temp.change('America/New_York', true) - 1, '02:30',
                                            '04:00', 'daily', pg_temp.change('America/New_York', true))::text, true);
  perform set_config('t.nf', pg_temp.series('America/New_York', pg_temp.change('America/New_York', false) - 1, '01:30',
                                            '03:00', 'daily', pg_temp.change('America/New_York', false))::text, true);
end;
$s$;
select is(pg_temp.start_on(current_setting('t.pg')::jsonb, 'Europe/Paris', pg_temp.change('Europe/Paris', true)),
  (select w.instant from public.session_wall_instant(pg_temp.change('Europe/Paris', true), '02:30', 'Europe/Paris',
                                                      'earlier') w),
  'Paris skips 02:30 in spring: the occurrence is session_wall_instant''s earlier answer');
select is(to_char(pg_temp.start_on(current_setting('t.pg')::jsonb, 'Europe/Paris', pg_temp.change('Europe/Paris', true))
                    at time zone 'Europe/Paris', 'HH24:MI'), '03:30',
  'which the clock reads as 03:30 (the offset from before the change)');
select is(pg_temp.start_on(current_setting('t.pf')::jsonb, 'Europe/Paris', pg_temp.change('Europe/Paris', false)),
  (select w.instant from public.session_wall_instant(pg_temp.change('Europe/Paris', false), '02:30', 'Europe/Paris',
                                                      'earlier') w),
  'Paris repeats 02:30 in autumn: the occurrence is the first 02:30');
select is(pg_temp.start_on(current_setting('t.ng')::jsonb, 'America/New_York', pg_temp.change('America/New_York', true)),
  (select w.instant from public.session_wall_instant(pg_temp.change('America/New_York', true), '02:30',
                                                      'America/New_York', 'earlier') w),
  'New York skips 02:30 in spring: session_wall_instant''s earlier answer');
select is(pg_temp.start_on(current_setting('t.nf')::jsonb, 'America/New_York',
                           pg_temp.change('America/New_York', false)),
  (select w.instant from public.session_wall_instant(pg_temp.change('America/New_York', false), '01:30',
                                                      'America/New_York', 'earlier') w),
  'New York repeats 01:30 in autumn: the first 01:30');

-- ── a date the change leaves no time is skipped, not booked shifted ──────────────────────────────────────────────────
-- 02:45-03:15 on the spring change: the start reads 03:45, after the end
do $s$
begin
  perform set_config('t.pe', pg_temp.series('Europe/Paris', pg_temp.change('Europe/Paris', true) - 1, '02:45', '03:15',
                                            'daily', pg_temp.change('Europe/Paris', true))::text, true);
end;
$s$;
select is(jsonb_array_length(current_setting('t.pe')::jsonb -> 'booked') || ' booked, '
          || jsonb_array_length(current_setting('t.pe')::jsonb -> 'skipped') || ' skipped, '
          || coalesce(pg_temp.walls(current_setting('t.pe')::jsonb, 'Europe/Paris'), '-'),
  '1 booked, 1 skipped, 02:45-03:15', 'the day before books 02:45-03:15; the change day is reported skipped');

-- ── convert_to_series books through the same path ──────────────────────────────────────────────────────────────────
-- a booking 06:00-08:00 the Sunday before the autumn change, converted weekly until the change
insert into public.reservations (id, workspace_id, member_id, seat_id, starts_at, ends_at, status)
select pg_temp.u('31'), current_setting('t.paris')::uuid, m.id, pg_temp.u('14'),
       ((pg_temp.change('Europe/Paris', false) - 7) + time '06:00') at time zone 'Europe/Paris',
       ((pg_temp.change('Europe/Paris', false) - 7) + time '08:00') at time zone 'Europe/Paris', 'reserved'
  from public.members m
 where m.workspace_id = current_setting('t.paris')::uuid and m.user_id = pg_temp.u('a1');
do $s$
begin
  perform pg_temp.act_as(pg_temp.u('a1'));
  perform set_config('t.pc', public.convert_to_series(pg_temp.u('31'), 'weekly',
    (pg_temp.change('Europe/Paris', false) + time '23:59') at time zone 'Europe/Paris')::text, true);
  reset role;
end;
$s$;
select is(pg_temp.walls(current_setting('t.pc')::jsonb, 'Europe/Paris'), '06:00-08:00 06:00-08:00',
  'a converted booking keeps 06:00-08:00 on the clock across the autumn change');

select * from finish();
rollback;
