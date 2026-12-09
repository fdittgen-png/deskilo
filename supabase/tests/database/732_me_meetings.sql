-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4735 M3: the person's own meetings, within what each person allows. The organiser may invite only someone they share
-- a business with who lets them reach them and see their name: someone who does not, someone they share nothing with
-- and someone who does not exist are refused in the same words, and none of them is offered. A guest sees the
-- meeting in their calendar, accepts it; sees another guest only where that guest lets them see their name, the rest
-- as a number; the organiser sees every guest and their answer. A new time asks again; a meeting called off stays,
-- said so, and takes no answer. A stranger, a guest who is not its organiser and an assistant cannot read or change
-- it, and nobody reads the tables. The person's own export carries the meetings. Rolled back.
begin;
select plan(38);

create or replace function pg_temp.seed() returns void language plpgsql as $seed$
declare
  u_o uuid := '00000000-0000-4000-8000-0000047353a1';
  u_g uuid := '00000000-0000-4000-8000-0000047353a2';
  u_g2 uuid := '00000000-0000-4000-8000-0000047353a3';
  u_h uuid := '00000000-0000-4000-8000-0000047353a4';
  u_s uuid := '00000000-0000-4000-8000-0000047353a5';
  ws_1 uuid; ws_2 uuid; ws_3 uuid;
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
         'meet-' || u || '@deskilo.test', '', now(), now(), now()
    from unnest(array[u_o, u_g, u_g2, u_h, u_s]) u;
  update public.profiles set first_name = 'Olga', last_name = 'Organiser' where id = u_o;
  update public.profiles set first_name = 'Gus', last_name = 'Guest' where id = u_g;
  update public.profiles set first_name = 'Gina', last_name = 'Other' where id = u_g2;
  update public.profiles set first_name = 'Hugo', last_name = 'Hidden' where id = u_h;
  update public.profiles set first_name = 'Sam', last_name = 'Stranger' where id = u_s;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by)
  values ('Meet one', 'FR', 'EUR', 'Europe/Paris', u_o) returning id into ws_1;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by)
  values ('Meet two', 'FR', 'EUR', 'Europe/Paris', u_o) returning id into ws_2;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by)
  values ('Meet three', 'FR', 'EUR', 'Europe/Paris', u_s) returning id into ws_3;
  -- O shares ws_1 with G and H, ws_2 with G2; G and G2 share nothing; S shares nothing with O.
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (ws_1, u_o, true, true, 'active', '2026-01-01'), (ws_1, u_g, false, false, 'active', '2026-01-01'),
         (ws_1, u_h, false, false, 'active', '2026-01-01'), (ws_2, u_o, true, true, 'active', '2026-01-01'),
         (ws_2, u_g2, false, false, 'active', '2026-01-01'), (ws_3, u_s, true, true, 'active', '2026-01-01');
  -- H lets nobody reach them
  insert into public.account_field_audience (user_id, field, audience) values (u_h, 'reachability', 'nobody');
end;
$seed$;
select pg_temp.seed();

create or replace function pg_temp.act(p_user text, p_extra jsonb default '{}') returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    (jsonb_build_object('sub', '00000000-0000-4000-8000-0000047353' || p_user, 'role', 'authenticated') || p_extra)::text,
    true);
end $$;
create or replace function pg_temp.u(p_user text) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-0000047353' || p_user)::uuid $$;
create or replace function pg_temp.err(p_sql text) returns text language plpgsql as $$
begin execute p_sql; return null; exception when others then return sqlstate || ' ' || sqlerrm; end $$;
create or replace function pg_temp.save(p_meeting uuid, p_guests uuid[], p_hours integer default 10)
returns jsonb language sql as $$
  select public.me_meeting_save_v1(p_meeting, 'Project review', date_trunc('day', now()) + make_interval(days => 1, hours => p_hours),
                                   date_trunc('day', now()) + make_interval(days => 1, hours => p_hours + 1),
                                   'Room 2', 'https://meet.example/abc', 'Bring the plan', p_guests)
$$;
create or replace function pg_temp.cal_state() returns text language sql as $$
  select coalesce(string_agg(i ->> 'state' || '@' || to_char((i ->> 'at')::timestamptz at time zone 'UTC', 'HH24'), ','), '')
    from jsonb_array_elements(public.me_calendar_v1(now() - make_interval(days => 3), now() + make_interval(days => 3))
                              -> 'items') i where i ->> 'kind' = 'meeting'
$$;
create temp table meet (id uuid);
create temp table feed_tok (t text);
grant all on meet to authenticated;
grant all on feed_tok to authenticated;
grant execute on all functions in schema pg_temp to authenticated;

-- ── whom the organiser may invite ────────────────────────────────────────
select pg_temp.act('a1');
set local role authenticated;
select is((select string_agg(p ->> 'name', ',' order by p ->> 'name') from jsonb_array_elements(public.me_meeting_invitable_v1()) p),
          'Gina OTHER,Gus GUEST', 'offered: those they share a business with who let them reach them; not themself');
select is((select count(*)::int from jsonb_array_elements(public.me_meeting_invitable_v1('Hugo'))), 0,
          'not someone who lets nobody reach them');
select is((select count(*)::int from jsonb_array_elements(public.me_meeting_invitable_v1('Sam'))), 0,
          'nor someone they share nothing with');
select is(pg_temp.err($$select pg_temp.save(null, array[pg_temp.u('a4')])$$),
          'DKN03 this person cannot be invited', 'inviting someone who does not allow it is refused');
select is(pg_temp.err($$select pg_temp.save(null, array[pg_temp.u('a5')])$$),
          'DKN03 this person cannot be invited', 'someone not visible to them: the same words');
select is(pg_temp.err($$select pg_temp.save(null, array[gen_random_uuid()])$$),
          'DKN03 this person cannot be invited', 'someone who does not exist: the same words');
select is(pg_temp.err($$select pg_temp.save(null, array[pg_temp.u('a1')])$$),
          'DKN03 this person cannot be invited', 'nor themself');
insert into meet select (pg_temp.save(null, array[pg_temp.u('a2'), pg_temp.u('a3')]) ->> 'id')::uuid;
select ok((select id is not null from meet), 'a meeting with two guests is made');
select is((select string_agg(g ->> 'name' || ':' || (g ->> 'answer'), ',' order by g ->> 'name')
             from jsonb_array_elements(public.me_meeting_v1((select id from meet)) -> 'guests') g),
          'Gina OTHER:pending,Gus GUEST:pending', 'the organiser sees every guest and their answer');
reset role;

-- ── what a guest sees ────────────────────────────────────────────────────
select pg_temp.act('a2');
set local role authenticated;
select is((select public.me_meeting_v1((select id from meet)) ->> 'organiser'), 'Olga ORGANISER',
          'a guest sees who invited them');
select is((select public.me_meeting_v1((select id from meet)) -> 'guests'), '[]'::jsonb,
          'not another guest who does not let them see their name');
select is((select (public.me_meeting_v1((select id from meet)) ->> 'other_guests')::int), 1, 'only that there is one more');
select is(pg_temp.cal_state(), 'pending@' || to_char((date_trunc('day', now()) + make_interval(hours => 10)) at time zone 'UTC', 'HH24'),
          'the meeting is in the guest''s calendar, waiting for their answer');
insert into feed_tok select public.me_calendar_feed_rotate_v1() ->> 'token';
reset role;
select is((select count(*)::int from jsonb_array_elements(public.me_calendar_feed_read_v1((select t from feed_tok)) -> 'items')),
          0, 'a meeting the guest has not accepted stays out of their calendar address');
select pg_temp.act('a2');
set local role authenticated;
select is((public.me_meeting_answer_v1((select id from meet), 'accepted') ->> 'answer'), 'accepted', 'the guest accepts');
reset role;
select is((select count(*)::int from jsonb_array_elements(public.me_calendar_feed_read_v1((select t from feed_tok)) -> 'items')),
          1, 'accepted, it is in their calendar address');
select pg_temp.act('a2');
set local role authenticated;
select is(pg_temp.err(format('select public.me_meeting_save_v1(%L, ''Mine now'', now(), now() + interval ''1 hour'', '''', '''', '''', null)',
                             (select id from meet))),
          'DKN04 no such meeting', 'a guest does not change the meeting');
reset role;
select pg_temp.act('a3');
set local role authenticated;
select is((select (public.me_meeting_v1((select id from meet)) ->> 'other_guests')::int), 1,
          'the other guest does not see them either');
reset role;

-- ── a stranger, someone not invited, an assistant, the tables ────────────
select pg_temp.act('a5');
set local role authenticated;
select is(pg_temp.err(format('select public.me_meeting_v1(%L)', (select id from meet))), 'DKN04 no such meeting',
          'a stranger cannot read the meeting');
select is(pg_temp.err(format('select public.me_meeting_v1(%L)', gen_random_uuid())), 'DKN04 no such meeting',
          'in the same words as a meeting that does not exist');
select is(pg_temp.err(format('select public.me_meeting_answer_v1(%L, ''accepted'')', (select id from meet))),
          'DKN04 no such meeting', 'nor answer it');
select is(pg_temp.err('select count(*) from public.me_meetings'), '42501 permission denied for table me_meetings',
          'nobody reads the meetings table');
reset role;
select pg_temp.act('a4');
set local role authenticated;
select is(pg_temp.err(format('select public.me_meeting_v1(%L)', (select id from meet))), 'DKN04 no such meeting',
          'someone of the same business who was not invited cannot read it');
reset role;
select pg_temp.act('a1', '{"client_id": "assistant"}'::jsonb);
set local role authenticated;
select is(left(pg_temp.err($$select public.me_meeting_invitable_v1()$$), 5), 'DKN01', 'an assistant arranges nothing');
reset role;

-- ── a start in the past, consent withdrawn, a block ──────────────────────
select pg_temp.act('a1');
set local role authenticated;
select is(left(pg_temp.err($$select pg_temp.save(null, array[pg_temp.u('a2')], -48)$$), 5), 'DKN02',
          'a new meeting does not start in the past');
select is(left(pg_temp.err(format('select pg_temp.save(%L, array[pg_temp.u(''a2'')], -48)', (select id from meet))), 5),
          'DKN02', 'nor is a meeting moved into the past');
select is(left(pg_temp.err($$select public.me_meeting_save_v1(null, 'Over', now() - interval '50 minutes',
                                                               now() - interval '10 minutes', '', '', '', null)$$), 5),
          'DKN02', 'nor is a meeting set that is already over');
reset role;
-- an ended meeting set again counts among the 200 to come, and so do those called off until they end
insert into public.me_meetings (organiser, title, starts_at, ends_at, place, link, note, cancelled_at)
select pg_temp.u('a1'), 'Filler', now() + make_interval(days => 2), now() + make_interval(days => 2, hours => 1), '', '', '',
       now()
  from generate_series(1, 199);
insert into public.me_meetings (organiser, title, starts_at, ends_at, place, link, note)
values (pg_temp.u('a1'), 'Ended', now() - interval '3 days', now() - interval '3 days' + interval '1 hour', '', '', '');
create temp table ended as select id from public.me_meetings where title = 'Ended';
grant all on ended to authenticated;
select pg_temp.act('a1');
set local role authenticated;
select is(left(pg_temp.err(format('select pg_temp.save(%L, array[]::uuid[])',
                                  (select id from ended))), 5),
          'DKN02', 'an ended meeting set again is held to the 200 to come');
reset role;
delete from public.me_meetings where title in ('Filler', 'Ended');
insert into public.account_field_audience (user_id, field, audience) values (pg_temp.u('a3'), 'reachability', 'nobody');
select pg_temp.act('a1');
set local role authenticated;
select pg_temp.save((select id from meet), array[pg_temp.u('a2'), pg_temp.u('a3')]);
select is((select jsonb_array_length(public.me_meeting_v1((select id from meet)) -> 'guests')), 1,
          'a guest who since stopped allowing it leaves the meeting when it is next saved');
reset role;
insert into public.account_blocks (blocker, blocked) values (pg_temp.u('a2'), pg_temp.u('a1'));
select pg_temp.act('a2');
set local role authenticated;
select is(pg_temp.err(format('select public.me_meeting_v1(%L)', (select id from meet))), 'DKN04 no such meeting',
          'a guest who blocked the organiser no longer sees the meeting');
select is(pg_temp.cal_state(), '', 'nor finds it in their calendar');
reset role;
delete from public.account_blocks where blocker = pg_temp.u('a2');

-- ── a new time, a meeting called off ─────────────────────────────────────
select pg_temp.act('a1');
set local role authenticated;
select pg_temp.save((select id from meet), array[pg_temp.u('a2')], 14);
select is((select string_agg(g ->> 'answer', ',') from jsonb_array_elements(public.me_meeting_v1((select id from meet)) -> 'guests') g),
          'pending', 'a new time asks the guest again');
select is((public.me_meeting_cancel_v1((select id from meet)) ->> 'cancelled')::boolean, true, 'the organiser calls it off');
select is((select jsonb_array_length(public.export_my_personal_data_v1() -> 'meetings')), 1,
          'the organiser''s own export carries the meeting');
reset role;
select pg_temp.act('a2');
set local role authenticated;
select is(pg_temp.cal_state(), 'cancelled@' || to_char((date_trunc('day', now()) + make_interval(hours => 14)) at time zone 'UTC', 'HH24'),
          'the guest''s calendar says it is called off, at its new time');
select is(pg_temp.err(format('select public.me_meeting_answer_v1(%L, ''accepted'')', (select id from meet))),
          'DKN04 no such meeting', 'a meeting called off takes no acceptance');
select is(public.me_meeting_answer_v1((select id from meet), 'declined') ->> 'answer', 'declined',
          'but its guest declines it');
select is(pg_temp.cal_state(), '', 'and it leaves their calendar');
reset role;

select * from finish();
rollback;
