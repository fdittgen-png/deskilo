-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4735 M2: the person's calendar address. Made, it is shown once and kept as its hash only; its feed shows the busy
-- times by default, each called by the person's word and nothing else, and the full dates when the person asks, without the
-- requests and the decisions, a booking without a label under the name of its business; a new
-- address replaces the old one, which no longer answers, and a removed one answers nothing; a text that is not an
-- address, the stored hash itself and nothing at all answer nothing. A project's days are days without an hour: named in the
-- full feed, absent from the busy one, where only its work at an hour shows, by the person's word. A person manages only their own address; an
-- assistant, an anonymous caller and a member cannot read a feed. Rolled back.
begin;
select plan(29);

create or replace function pg_temp.seed() returns void language plpgsql as $seed$
declare
  u_p uuid := '00000000-0000-4000-8000-0000047351a1';
  u_x uuid := '00000000-0000-4000-8000-0000047351a3';
  ws_a uuid; m_p uuid; t timestamptz := date_trunc('day', now()) + make_interval(hours => 9);
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
  select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
         'mefeed-' || u || '@deskilo.test', '', now(), now(), now()
    from unnest(array[u_p, u_x]) u;
  insert into public.workspaces (name, country_code, currency_code, timezone, created_by)
  values ('Feed home', 'FR', 'EUR', 'Europe/Paris', u_p) returning id into ws_a;
  insert into public.members (workspace_id, user_id, is_owner, is_admin, status, joined_at)
  values (ws_a, u_p, true, true, 'active', '2026-01-01');
  select id into m_p from public.members where workspace_id = ws_a and user_id = u_p;
  insert into public.reservations (workspace_id, member_id, starts_at, ends_at, status, space_label)
  values (ws_a, m_p, t + make_interval(days => 1), t + make_interval(days => 1, hours => 8), 'reserved', 'Desk 4');
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status, created_at)
  values (ws_a, 'expense', 'submitted', m_p, m_p, '{}'::jsonb, 'pending', t - make_interval(days => 1));
end;
$seed$;
select pg_temp.seed();

create or replace function pg_temp.act(p_user text, p_extra jsonb default '{}') returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    (jsonb_build_object('sub', '00000000-0000-4000-8000-0000047351' || p_user, 'role', 'authenticated') || p_extra)::text,
    true);
end $$;
create or replace function pg_temp.refusal_code(p_sql text) returns text language plpgsql as $$
begin execute p_sql; return null; exception when others then return sqlstate; end $$;
create temp table feed_tokens (name text primary key, token text);
grant all on feed_tokens to authenticated;
grant execute on all functions in schema pg_temp to authenticated;

-- ── the person makes their address ───────────────────────────────────────
select pg_temp.act('a1');
set local role authenticated;
select is((public.me_calendar_feed_v1() ->> 'active')::boolean, false, 'no address before one is made');
insert into feed_tokens select 'first', public.me_calendar_feed_rotate_v1(null, 'Occupé') ->> 'token';
select ok((select token ~ '^[0-9a-f]{64}$' from feed_tokens where name = 'first'), 'the address is 32 random bytes, shown once');
select is(public.me_calendar_feed_v1() ->> 'detail', 'busy', 'it shows the busy times by default');
select is(public.me_calendar_feed_v1() ? 'token', false, 'and is never shown again');
select is(pg_temp.refusal_code($$select * from public.me_calendar_feeds$$), '42501', 'the person does not read the table');
reset role;

select is((select token_hash from public.me_calendar_feeds where user_id = '00000000-0000-4000-8000-0000047351a1'),
          (select encode(extensions.digest(token, 'sha256'), 'hex') from feed_tokens where name = 'first'),
          'only its hash is kept');

-- ── what the feed serves ─────────────────────────────────────────────────
select is((select jsonb_agg(i - 'uid' - 'start' - 'end') from jsonb_array_elements(
             public.me_calendar_feed_read_v1((select token from feed_tokens where name = 'first')) -> 'items') i),
          '[{"title": "Occupé"}]'::jsonb, 'busy: only the booking, called by the person''s word, nothing else');
select ok((select (i ->> 'uid') ~ '^[0-9a-f]{64}@deskilo.app$' from jsonb_array_elements(
             public.me_calendar_feed_read_v1((select token from feed_tokens where name = 'first')) -> 'items') i),
          'each date has a stable uid that names no row');

select pg_temp.act('a1');
set local role authenticated;
select is(public.me_calendar_feed_set_v1('full') ->> 'detail', 'full', 'the person asks for the full dates');
reset role;
select is((select string_agg(i ->> 'title' || '@' || (i ->> 'business'), ',' order by i ->> 'title')
             from jsonb_array_elements(
               public.me_calendar_feed_read_v1((select token from feed_tokens where name = 'first')) -> 'items') i),
          'Desk 4@Feed home', 'full: the booking with its title and business; the request that waits is not a date to keep free');

-- ── whoever books often: a second booking without a label, and a decision taken on every day of a month ──
do $seed$
declare v_ws uuid; v_m uuid; t timestamptz := date_trunc('day', now()) + make_interval(hours => 9);
begin
  select w.id, m.id into v_ws, v_m from public.workspaces w join public.members m on m.workspace_id = w.id where w.name = 'Feed home';
  insert into public.reservations (id, workspace_id, member_id, starts_at, ends_at, status, space_label)
  values ('00000000-0000-4000-8000-0000047351c1', v_ws, v_m, t + make_interval(days => 2), t + make_interval(days => 2, hours => 8), 'reserved', '');
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status, created_at, decided_at)
  select v_ws, 'reservation', 'created', v_m, v_m, '{}'::jsonb, 'confirmed', t - make_interval(days => n), t - make_interval(days => n)
    from generate_series(1, 30) n;
end $seed$;
create function pg_temp.titles() returns text language sql as $f$
  select string_agg(i ->> 'title', ',' order by i ->> 'start') from jsonb_array_elements(
           public.me_calendar_feed_read_v1((select token from feed_tokens where name = 'first')) -> 'items') i
$f$;
select is((select count(*) from jsonb_array_elements(public.me_calendar_page('00000000-0000-4000-8000-0000047351a1', now() - make_interval(days => 40),
             now() + make_interval(days => 5)) -> 'items') i where i ->> 'kind' = 'decision'), 30::bigint, 'the calendar itself holds the thirty decisions');
select is(pg_temp.titles(), 'Desk 4,Feed home', 'full: the two bookings, the one without a label under the name of its business');
select pg_temp.act('a1');
set local role authenticated;
do $$ begin perform public.me_calendar_feed_set_v1('busy'); end $$;
reset role;
select is(pg_temp.titles(), 'Occupé,Occupé', 'busy: the same two');
select pg_temp.act('a1');
set local role authenticated;
do $$ begin perform public.me_calendar_feed_set_v1('full'); end $$;
reset role;
select is(position('reservation.created' in public.me_calendar_feed_read_v1((select token from feed_tokens where name = 'first'))::text), 0,
          'and no code of a request');
delete from public.reservations where id = '00000000-0000-4000-8000-0000047351c1';

-- ── the days and the work of a project ───────────────────────────────────
do $seed$
declare v_ws uuid; v_m uuid; v_d date := (now() at time zone 'Europe/Paris')::date;
begin
  update public.workspaces set feature_flags = feature_flags || '{"standaloneInvoicing": true}' where name = 'Feed home' returning id into v_ws;
  select id into v_m from public.members where workspace_id = v_ws;
  insert into public.freelance_projects (id, workspace_id, customer, title, category, starts, ends)
  values ('00000000-0000-4000-8000-0000047351b1', v_ws, v_m, 'Fair booth', 'Design', v_d + 2, v_d + 4);
  insert into public.project_entries (id, workspace_id, project, kind, label, worker, day, at_time, minutes)
  values (gen_random_uuid(), v_ws, '00000000-0000-4000-8000-0000047351b1', 'Event', 'Kick-off', v_m, v_d + 3,
          (v_d + 3 + time '14:00') at time zone 'Europe/Paris', 90);
end $seed$;
create function pg_temp.feed() returns jsonb language sql as $f$
  select public.me_calendar_feed_read_v1((select token from feed_tokens where name = 'first')) -> 'items'
$f$;
select is((select string_agg(concat_ws('|', i ->> 'title', (i ->> 'day')::date - (now() at time zone 'Europe/Paris')::date, i ->> 'all_day',
                                       coalesce(i ->> 'end', 'no end'), i ->> 'number'), ',' order by i ->> 'day')
             from jsonb_array_elements(pg_temp.feed()) i where i ->> 'title' = 'Fair booth'),
          'Fair booth|2|true|no end,Fair booth|4|true|no end', 'full: the first and the last day of a project, as dates');
select is((select count(distinct i ->> 'uid') from jsonb_array_elements(pg_temp.feed()) i where i ->> 'title' in ('Fair booth', 'Kick-off')),
          3::bigint, 'each with a uid of its own');
select pg_temp.act('a1');
set local role authenticated;
do $$ begin perform public.me_calendar_feed_set_v1('busy'); end $$;
reset role;
select is((select jsonb_agg(i - 'uid' - 'start' - 'end') from jsonb_array_elements(pg_temp.feed()) i),
          '[{"title": "Occupé"}, {"title": "Occupé"}]'::jsonb,
          'busy: the booking and the work at an hour, by the person''s word; a day without an hour takes no time');
select is(position('Fair' in pg_temp.feed()::text) + position('Kick' in pg_temp.feed()::text), 0, 'and no title of a project');
set local role authenticated;
do $$ begin perform public.me_calendar_feed_set_v1('full'); end $$;
reset role;
select is(jsonb_array_length(pg_temp.feed()), 4, 'full again: the booking and the dates of the project');

-- ── addresses that answer nothing ────────────────────────────────────────
select is(public.me_calendar_feed_read_v1(
            (select token_hash from public.me_calendar_feeds where user_id = '00000000-0000-4000-8000-0000047351a1')),
          null, 'the stored hash is no address');
select is(public.me_calendar_feed_read_v1('not-an-address'), null, 'nor a text that is not one');
select is(public.me_calendar_feed_read_v1(null), null, 'nor nothing');

select pg_temp.act('a1');
set local role authenticated;
insert into feed_tokens select 'second', public.me_calendar_feed_rotate_v1() ->> 'token';
reset role;
select is(public.me_calendar_feed_read_v1((select token from feed_tokens where name = 'first')), null,
          'a replaced address answers nothing');
select isnt(public.me_calendar_feed_read_v1((select token from feed_tokens where name = 'second')), null,
            'its replacement answers, showing what the person chose');

-- ── another person, an assistant, nobody ─────────────────────────────────
select pg_temp.act('a3');
set local role authenticated;
select is((public.me_calendar_feed_revoke_v1() ->> 'active')::boolean, false, 'a stranger removes only their own');
reset role;
select isnt(public.me_calendar_feed_read_v1((select token from feed_tokens where name = 'second')), null,
            'so the person''s address still answers');

select pg_temp.act('a1', '{"client_id": "assistant"}'::jsonb);
set local role authenticated;
select is(pg_temp.refusal_code($$select public.me_calendar_feed_rotate_v1()$$), 'DKN01',
          'an assistant does not make the address');
select is(pg_temp.refusal_code($$select public.me_calendar_feed_read_v1('00')$$), '42501',
          'a signed-in caller cannot read a feed');
reset role;

select pg_temp.act('a1');
set local role authenticated;
select public.me_calendar_feed_revoke_v1();
reset role;
select is(public.me_calendar_feed_read_v1((select token from feed_tokens where name = 'second')), null,
          'a removed address answers nothing');

select * from finish();
rollback;
